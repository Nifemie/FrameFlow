import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/asset_transform.dart';
import '../models/image_item.dart';
import 'animation_transform_evaluator.dart';

/// Renders image and color-background [ImageItem] clips using Flutter's
/// `dart:ui` Canvas so every animation preset, direction, easing curve,
/// scale, rotation, opacity, fit mode, and bounding-box clip matches the
/// studio preview 1:1 while avoiding FFmpeg's slow `-loop 1` + `zoompan` path.
class ImageClipRenderer {
  /// Renders [item] to [outputPath] via [ffmpegPath].
  /// Returns true if the output file was produced successfully.
  static Future<bool> renderClip({
    required String ffmpegPath,
    required ImageItem item,
    required int width,
    required int height,
    required int fps,
    required bool transparentBg,
    required String outputPath,
    required Directory tempDir,
    required int clipIndex,
    required void Function(double ratio) onProgress,
    bool Function()? isCancelled,
    void Function(Process proc)? onProcessStarted,
    String videoCodec = 'libx264',
    String preset = 'ultrafast',
    int? crf,
  }) async {
    final evenW = width & ~1;
    final evenH = height & ~1;
    final durSec = max(0.2, item.durationMs / 1000.0);
    final durStr = durSec.toStringAsFixed(3);

    ui.Image? srcImage;
    ui.Image? blurredBgImage;

    try {
      if (!item.isColorBackground) {
        final file = File(item.filePath);
        if (!file.existsSync()) return false;
        final bytes = await file.readAsBytes();
        // Decode once; cap extreme >2x resolutions so per-frame sampling stays fast.
        final probeCodec = await ui.instantiateImageCodec(bytes);
        final probeFrame = await probeCodec.getNextFrame();
        final natW = probeFrame.image.width;
        final natH = probeFrame.image.height;
        if (natW > evenW * 2 || natH > evenH * 2) {
          probeFrame.image.dispose();
          probeCodec.dispose();
          final aspect = natW / max(1, natH);
          final targetW = aspect >= 1.0 ? (evenW * 2) : null;
          final targetH = aspect < 1.0 ? (evenH * 2) : null;
          final scaledCodec = await ui.instantiateImageCodec(
            bytes,
            targetWidth: targetW,
            targetHeight: targetH,
          );
          final scaledFrame = await scaledCodec.getNextFrame();
          srcImage = scaledFrame.image;
          scaledCodec.dispose();
        } else {
          srcImage = probeFrame.image;
          probeCodec.dispose();
        }

        if (item.fitMode == ImageFitMode.blurredBackground) {
          blurredBgImage = await _renderBlurredBackground(srcImage, evenW, evenH);
        }
      }

      // Fast static path: render 1 PNG frame and let FFmpeg `-tune stillimage` loop it.
      if (item.animations.isEmpty) {
        final pngBytes = await _renderFramePng(
          item: item,
          srcImage: srcImage,
          blurredBgImage: blurredBgImage,
          width: evenW,
          height: evenH,
          elapsedMs: 0,
          transparentBg: transparentBg,
        );
        if (pngBytes == null) return false;
        final frameFile = File('${tempDir.path}\\static_frame_$clipIndex.png');
        await frameFile.writeAsBytes(pngBytes, flush: true);

        final args = <String>[
          '-y',
          '-loop', '1',
          '-framerate', '$fps',
          '-i', frameFile.path,
          if (!transparentBg) ...[
            '-f', 'lavfi',
            '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
          ],
          '-t', durStr,
          '-r', '$fps',
          if (transparentBg) ...[
            '-c:v', 'qtrle',
            '-pix_fmt', 'argb',
          ] else ...[
            '-c:v', videoCodec,
            if (videoCodec == 'libx264' || videoCodec == 'libx265') ...[
              '-preset', preset,
              if (videoCodec == 'libx264') '-tune', 'stillimage',
              '-crf', '${crf ?? 14}',
            ],
            '-pix_fmt', 'yuv420p',
            '-c:a', 'aac', '-ar', '44100', '-ac', '2',
          ],
          outputPath,
        ];

        final proc = await Process.start(ffmpegPath, args);
        onProcessStarted?.call(proc);
        proc.stdout.drain<void>().catchError((_) {});
        proc.stderr.drain<void>().catchError((_) {});
        final code = await proc.exitCode;
        onProgress(1.0);
        return code == 0 && File(outputPath).existsSync();
      }

      // Animated path: pipe exact `dart:ui` RGBA frames into FFmpeg.
      final totalFrames = max(1, (durSec * fps).round());
      final args = <String>[
        '-y',
        '-f', 'rawvideo',
        '-pix_fmt', 'rgba',
        '-s', '${evenW}x$evenH',
        '-r', '$fps',
        '-i', 'pipe:0',
        if (!transparentBg) ...[
          '-f', 'lavfi',
          '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
        ],
        '-t', durStr,
        if (transparentBg) ...[
          '-c:v', 'qtrle',
          '-pix_fmt', 'argb',
        ] else ...[
          '-c:v', videoCodec,
          if (videoCodec == 'libx264' || videoCodec == 'libx265') ...[
            '-preset', preset,
            '-crf', '${crf ?? 14}',
          ],
          '-pix_fmt', 'yuv420p',
          '-c:a', 'aac', '-ar', '44100', '-ac', '2',
        ],
        outputPath,
      ];

      final proc = await Process.start(ffmpegPath, args);
      onProcessStarted?.call(proc);
      proc.stdout.drain<void>().catchError((_) {});
      proc.stderr.drain<void>().catchError((_) {});

      bool pipeBroken = false;
      proc.exitCode.then((_) {
        pipeBroken = true;
      });

      for (int f = 0; f < totalFrames; f++) {
        if (isCancelled?.call() == true || pipeBroken) break;
        final elapsedMs = ((f * 1000.0) / fps).round().clamp(0, item.durationMs);
        final rgba = await _renderFrameRgba(
          item: item,
          srcImage: srcImage,
          blurredBgImage: blurredBgImage,
          width: evenW,
          height: evenH,
          elapsedMs: elapsedMs,
          transparentBg: transparentBg,
        );
        if (rgba == null || pipeBroken) break;
        try {
          proc.stdin.add(rgba);
          if (f % 10 == 9) {
            await proc.stdin.flush();
          }
        } catch (_) {
          pipeBroken = true;
          break;
        }
        if (f % 4 == 0 || f == totalFrames - 1) {
          onProgress(((f + 1) / totalFrames).clamp(0.0, 0.99));
        }
      }

      try {
        await proc.stdin.flush();
        await proc.stdin.close();
      } catch (_) {}

      final exitCode = await proc.exitCode;
      onProgress(1.0);
      return exitCode == 0 && File(outputPath).existsSync();
    } finally {
      srcImage?.dispose();
      blurredBgImage?.dispose();
    }
  }

  /// Renders an animated video [ImageItem] using the exact same
  /// [AnimationTransformEvaluator] math and bounding-box clipping as the
  /// viewport [PreviewCanvas].
  static Future<bool> renderAnimatedVideoClip({
    required String ffmpegPath,
    required ImageItem item,
    required int width,
    required int height,
    required int fps,
    required bool transparentBg,
    required bool hasAudio,
    required bool isMuted,
    required String outputPath,
    required void Function(double ratio) onProgress,
    bool Function()? isCancelled,
    void Function(Process proc)? onProcessStarted,
    String videoCodec = 'libx264',
    String preset = 'ultrafast',
    int crf = 14,
  }) async {
    final evenW = width & ~1;
    final evenH = height & ~1;
    final durSec = max(0.2, item.durationMs / 1000.0);
    final durStr = durSec.toStringAsFixed(3);
    final startSec = (item.sourceStartOffsetMs / 1000.0).toStringAsFixed(3);
    final totalFrames = max(1, (durSec * fps).round());
    final frameByteLen = evenW * evenH * 4;

    final String decodeScaleFilter;
    if (item.fitMode == ImageFitMode.fill) {
      decodeScaleFilter =
          'scale=$evenW:$evenH:force_original_aspect_ratio=increase,crop=$evenW:$evenH,setsar=1,format=rgba';
    } else {
      decodeScaleFilter =
          'scale=$evenW:$evenH:force_original_aspect_ratio=decrease,pad=$evenW:$evenH:(ow-iw)/2:(oh-ih)/2:color=black@0.0,setsar=1,format=rgba';
    }

    final decodeProc = await Process.start(ffmpegPath, [
      '-y',
      '-ss', startSec,
      '-t', durStr,
      '-i', item.filePath,
      '-vf', decodeScaleFilter,
      '-r', '$fps',
      '-f', 'rawvideo',
      '-pix_fmt', 'rgba',
      'pipe:1',
    ]);
    onProcessStarted?.call(decodeProc);
    decodeProc.stderr.drain<void>().catchError((_) {});

    final useSourceAudio = !transparentBg && hasAudio && !isMuted;
    final encodeArgs = <String>[
      '-y',
      '-f', 'rawvideo',
      '-pix_fmt', 'rgba',
      '-s', '${evenW}x$evenH',
      '-r', '$fps',
      '-i', 'pipe:0',
      if (useSourceAudio) ...[
        '-ss', startSec,
        '-t', durStr,
        '-i', item.filePath,
      ] else if (!transparentBg) ...[
        '-f', 'lavfi',
        '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
      ],
      '-t', durStr,
      if (transparentBg) ...[
        '-an',
        '-c:v', 'qtrle',
        '-pix_fmt', 'argb',
      ] else ...[
        '-map', '0:v',
        '-map', '1:a',
        '-c:v', videoCodec,
        if (videoCodec == 'libx264' || videoCodec == 'libx265') ...[
          '-preset', preset,
          '-crf', '$crf',
        ],
        '-pix_fmt', 'yuv420p',
        '-c:a', 'aac', '-ar', '44100', '-ac', '2',
        if (useSourceAudio)
          '-af', 'apad=whole_dur=$durStr,aresample=async=1000',
      ],
      outputPath,
    ];

    final encodeProc = await Process.start(ffmpegPath, encodeArgs);
    onProcessStarted?.call(encodeProc);
    encodeProc.stdout.drain<void>().catchError((_) {});
    encodeProc.stderr.drain<void>().catchError((_) {});

    bool encodeBroken = false;
    encodeProc.exitCode.then((_) => encodeBroken = true);

    ui.Image? lastFrameImg;
    final builder = BytesBuilder(copy: false);
    int frameIdx = 0;

    Future<ui.Image> decodeRgbaImage(Uint8List rgba) {
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        rgba,
        evenW,
        evenH,
        ui.PixelFormat.rgba8888,
        c.complete,
      );
      return c.future;
    }

    try {
      await for (final chunk in decodeProc.stdout) {
        if (isCancelled?.call() == true || encodeBroken) break;
        builder.add(chunk);
        while (builder.length >= frameByteLen && frameIdx < totalFrames) {
          if (isCancelled?.call() == true || encodeBroken) break;
          final all = builder.takeBytes();
          final frameBytes = Uint8List.sublistView(all, 0, frameByteLen);
          if (all.length > frameByteLen) {
            builder.add(Uint8List.sublistView(all, frameByteLen));
          }
          final decoded = await decodeRgbaImage(frameBytes);
          lastFrameImg?.dispose();
          lastFrameImg = decoded;

          final elapsedMs = ((frameIdx * 1000.0) / fps).round().clamp(0, item.durationMs);
          final outRgba = await _renderFrameRgba(
            item: item,
            srcImage: decoded,
            blurredBgImage: null,
            width: evenW,
            height: evenH,
            elapsedMs: elapsedMs,
            transparentBg: transparentBg,
          );
          if (outRgba != null && !encodeBroken) {
            encodeProc.stdin.add(outRgba);
            if (frameIdx % 10 == 9) {
              await encodeProc.stdin.flush();
            }
          }
          frameIdx++;
          if (frameIdx % 4 == 0 || frameIdx == totalFrames) {
            onProgress((frameIdx / totalFrames).clamp(0.0, 0.99));
          }
        }
      }

      // Pad remaining frames if decoder ended slightly early.
      while (frameIdx < totalFrames &&
          lastFrameImg != null &&
          isCancelled?.call() != true &&
          !encodeBroken) {
        final elapsedMs = ((frameIdx * 1000.0) / fps).round().clamp(0, item.durationMs);
        final outRgba = await _renderFrameRgba(
          item: item,
          srcImage: lastFrameImg,
          blurredBgImage: null,
          width: evenW,
          height: evenH,
          elapsedMs: elapsedMs,
          transparentBg: transparentBg,
        );
        if (outRgba != null && !encodeBroken) {
          encodeProc.stdin.add(outRgba);
        }
        frameIdx++;
      }

      try {
        await encodeProc.stdin.flush();
        await encodeProc.stdin.close();
      } catch (_) {}

      await decodeProc.exitCode;
      final exitCode = await encodeProc.exitCode;
      onProgress(1.0);
      return exitCode == 0 && File(outputPath).existsSync();
    } finally {
      lastFrameImg?.dispose();
    }
  }

  static Future<ui.Image> _renderBlurredBackground(
    ui.Image src,
    int width,
    int height,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(
      recorder,
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    final dstRect = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    final srcSize = Size(src.width.toDouble(), src.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, srcSize, dstRect.size);
    final srcSub = Alignment.center.inscribe(fitted.source, Offset.zero & srcSize);
    final dstSub = Alignment.center.inscribe(fitted.destination, dstRect);

    final blurPaint = Paint()
      ..filterQuality = FilterQuality.low
      ..imageFilter = ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28);
    canvas.drawImageRect(src, srcSub, dstSub, blurPaint);
    canvas.drawRect(dstRect, Paint()..color = const Color(0x4D000000));

    final pic = recorder.endRecording();
    final img = await pic.toImage(width, height);
    pic.dispose();
    return img;
  }

  static Size _computeBaseSize(
    Size canvasSize,
    Size? naturalImageSize,
    ImageFitMode fitMode,
  ) {
    final cW = canvasSize.width;
    final cH = canvasSize.height;
    if (naturalImageSize != null &&
        naturalImageSize.height > 0 &&
        (fitMode == ImageFitMode.fit || fitMode == ImageFitMode.blurredBackground)) {
      final imgAspect = naturalImageSize.width / naturalImageSize.height;
      final canvasAspect = cW / cH;
      if (imgAspect > canvasAspect) {
        return Size(cW, cW / imgAspect);
      } else {
        return Size(cH * imgAspect, cH);
      }
    } else if (naturalImageSize != null && fitMode == ImageFitMode.center) {
      return Size(min(cW, naturalImageSize.width), min(cH, naturalImageSize.height));
    }
    return canvasSize;
  }

  static void _drawAssetContent({
    required ui.Canvas canvas,
    required ImageItem item,
    required ui.Image? srcImage,
    required ui.Image? blurredBgImage,
    required Size canvasSize,
    required double opacity,
  }) {
    final rect = Offset.zero & canvasSize;
    if (item.isColorBackground) {
      final gradient = item.backgroundGradient;
      if (gradient != null) {
        canvas.drawRect(rect, Paint()..shader = gradient.withOpacity(opacity.clamp(0.0, 1.0)).createShader(rect));
        return;
      }
      final baseColor = item.backgroundColor ?? const Color(0xFF000000);
      canvas.drawRect(
        rect,
        Paint()..color = baseColor.withValues(alpha: baseColor.a * opacity),
      );
      return;
    }
    if (srcImage == null) return;

    final paint = Paint()
      ..filterQuality = FilterQuality.high
      ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
    final srcSize = Size(srcImage.width.toDouble(), srcImage.height.toDouble());

    if (item.fitMode == ImageFitMode.blurredBackground && blurredBgImage != null) {
      canvas.drawImage(blurredBgImage, Offset.zero, paint);
    }

    final BoxFit boxFit;
    switch (item.fitMode) {
      case ImageFitMode.fit:
      case ImageFitMode.blurredBackground:
        boxFit = BoxFit.contain;
        break;
      case ImageFitMode.fill:
        boxFit = BoxFit.cover;
        break;
      case ImageFitMode.center:
        boxFit = BoxFit.none;
        break;
    }

    final fitted = applyBoxFit(boxFit, srcSize, canvasSize);
    final srcSub = Alignment.center.inscribe(fitted.source, Offset.zero & srcSize);
    final dstSub = Alignment.center.inscribe(fitted.destination, rect);
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawImageRect(srcImage, srcSub, dstSub, paint);
    canvas.restore();
  }

  static Future<ui.Image?> _renderFrameImage({
    required ImageItem item,
    required ui.Image? srcImage,
    required ui.Image? blurredBgImage,
    required int width,
    required int height,
    required int elapsedMs,
    required bool transparentBg,
  }) async {
    final canvasSize = Size(width.toDouble(), height.toDouble());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, Offset.zero & canvasSize);

    if (!transparentBg) {
      canvas.drawRect(Offset.zero & canvasSize, Paint()..color = const Color(0xFF000000));
    }

    final natSize = srcImage != null
        ? Size(srcImage.width.toDouble(), srcImage.height.toDouble())
        : null;

    if (item.animations.isNotEmpty) {
      final animT = AnimationTransformEvaluator.evaluate(
        baseTransform: AssetTransform.identity,
        animations: item.animations,
        clipElapsedMs: elapsedMs,
        clipDurationMs: item.durationMs,
      );

      final baseT = item.transform;
      final baseSize = _computeBaseSize(canvasSize, natSize, item.fitMode);
      final cx = canvasSize.width * 0.5;
      final cy = canvasSize.height * 0.5;

      canvas.save();
      canvas.translate(cx + baseT.positionX * cx, cy + baseT.positionY * cy);
      canvas.rotate(baseT.rotation);
      canvas.scale(baseT.scaleX, baseT.scaleY);

      // Clip to the asset's base bounding box so all animations & directions stay in bounds.
      canvas.clipRect(Rect.fromCenter(
        center: Offset.zero,
        width: baseSize.width,
        height: baseSize.height,
      ));

      canvas.translate(
        animT.positionX * baseSize.width * 0.5,
        animT.positionY * baseSize.height * 0.5,
      );
      canvas.rotate(animT.rotation);
      canvas.scale(animT.scaleX, animT.scaleY);
      canvas.translate(-cx, -cy);

      _drawAssetContent(
        canvas: canvas,
        item: item,
        srcImage: srcImage,
        blurredBgImage: blurredBgImage,
        canvasSize: canvasSize,
        opacity: (baseT.opacity * animT.opacity).clamp(0.0, 1.0),
      );
      canvas.restore();
    } else {
      final evalT = item.transform;

      final cx = canvasSize.width * 0.5;
      final cy = canvasSize.height * 0.5;
      canvas.save();
      canvas.translate(cx + evalT.positionX * cx, cy + evalT.positionY * cy);
      canvas.rotate(evalT.rotation);
      canvas.scale(evalT.scaleX, evalT.scaleY);
      canvas.translate(-cx, -cy);

      _drawAssetContent(
        canvas: canvas,
        item: item,
        srcImage: srcImage,
        blurredBgImage: blurredBgImage,
        canvasSize: canvasSize,
        opacity: evalT.opacity.clamp(0.0, 1.0),
      );
      canvas.restore();
    }

    final pic = recorder.endRecording();
    final img = await pic.toImage(width, height);
    pic.dispose();
    return img;
  }

  static Future<Uint8List?> _renderFramePng({
    required ImageItem item,
    required ui.Image? srcImage,
    required ui.Image? blurredBgImage,
    required int width,
    required int height,
    required int elapsedMs,
    required bool transparentBg,
  }) async {
    final img = await _renderFrameImage(
      item: item,
      srcImage: srcImage,
      blurredBgImage: blurredBgImage,
      width: width,
      height: height,
      elapsedMs: elapsedMs,
      transparentBg: transparentBg,
    );
    if (img == null) return null;
    try {
      final bd = await img.toByteData(format: ui.ImageByteFormat.png);
      return bd?.buffer.asUint8List();
    } finally {
      img.dispose();
    }
  }

  static Future<Uint8List?> _renderFrameRgba({
    required ImageItem item,
    required ui.Image? srcImage,
    required ui.Image? blurredBgImage,
    required int width,
    required int height,
    required int elapsedMs,
    required bool transparentBg,
  }) async {
    final img = await _renderFrameImage(
      item: item,
      srcImage: srcImage,
      blurredBgImage: blurredBgImage,
      width: width,
      height: height,
      elapsedMs: elapsedMs,
      transparentBg: transparentBg,
    );
    if (img == null) return null;
    try {
      final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      return bd?.buffer.asUint8List();
    } finally {
      img.dispose();
    }
  }
}
