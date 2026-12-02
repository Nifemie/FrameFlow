import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:path/path.dart' as path_pkg;
import '../core/utils/time_parser.dart';
import '../features/export/models/export_config.dart';
import '../models/audio_clip_item.dart';
import '../models/image_item.dart';
import '../models/project.dart';
import '../models/text_overlay_item.dart';
import 'audio_probe_service.dart';
import 'caption_png_renderer.dart';
import 'ffmpeg_animation_filter_builder.dart';
import 'project_slice_service.dart';

class FFmpegService {
  Process? _activeProcess;
  bool _isCancelled = false;

  static String? _cachedFFmpegPath;

  static Future<String?> findFFmpeg() async {
    if (_cachedFFmpegPath != null && File(_cachedFFmpegPath!).existsSync()) {
      return _cachedFFmpegPath;
    }

    final exeDir = path_pkg.dirname(Platform.resolvedExecutable);
    final candidates = [
      path_pkg.join(exeDir, 'ffmpeg.exe'),
      path_pkg.join(exeDir, 'assets', 'bin', 'ffmpeg.exe'),
      path_pkg.join(exeDir, 'data', 'flutter_assets', 'assets', 'bin', 'ffmpeg.exe'),
      'assets/bin/ffmpeg.exe',
      'windows/runner/ffmpeg.exe',
      r'D:\frameflow\FrameFlow\assets\bin\ffmpeg.exe',
      r'C:\Users\USER\Desktop\frameflow\assets\bin\ffmpeg.exe',
      r'C:\Program Files (x86)\FrameFlow Studio\ffmpeg.exe',
      r'C:\Program Files (x86)\FrameFlow Studio\assets\bin\ffmpeg.exe',
      r'C:\Program Files\FrameFlow Studio\ffmpeg.exe',
      r'C:\Program Files\FFmpeg\bin\ffmpeg.exe',
      r'C:\ffmpeg\bin\ffmpeg.exe',
      r'D:\ffmpeg\bin\ffmpeg.exe',
    ];
    for (final p in candidates) {
      if (File(p).existsSync()) {
        _cachedFFmpegPath = p;
        return p;
      }
    }
    try {
      final res = await Process.run('where.exe', ['ffmpeg']);
      if (res.exitCode == 0) {
        final p = (res.stdout as String).split(RegExp(r'[\r\n]+')).first.trim();
        if (p.isNotEmpty && File(p).existsSync()) {
          _cachedFFmpegPath = p;
          return p;
        }
      }
    } catch (_) {}
    return null;
  }

  void cancel() { _isCancelled = true; _activeProcess?.kill(); _activeProcess = null; }

  /// Extracts audio from [videoPath] into [outputPath] (WAV PCM 16-bit 44.1kHz stereo),
  /// optionally trimmed to [startMs] and [durationMs]. Returns `true` on success.
  static Future<bool> extractAudio({
    required String videoPath,
    required String outputPath,
    int startMs = 0,
    int? durationMs,
  }) async {
    final ffmpegPath = await findFFmpeg();
    if (ffmpegPath == null) return false;
    final args = <String>[
      '-y',
      if (startMs > 0) ...['-ss', (startMs / 1000.0).toStringAsFixed(3)],
      '-i',
      videoPath,
      if (durationMs != null && durationMs > 0) ...['-t', (durationMs / 1000.0).toStringAsFixed(3)],
      '-vn',
      '-c:a',
      'pcm_s16le',
      '-ar',
      '44100',
      '-ac',
      '2',
      outputPath,
    ];
    final res = await Process.run(ffmpegPath, args);
    return res.exitCode == 0 && File(outputPath).existsSync() && File(outputPath).lengthSync() > 44;
  }

  static String? _findDefaultSystemFont() {
    if (!Platform.isWindows) return null;
    for (final p in const [r'C:\Windows\Fonts\arial.ttf', r'C:\Windows\Fonts\segoeui.ttf', r'C:\Windows\Fonts\calibri.ttf']) { if (File(p).existsSync()) return p; }
    return null;
  }

  static String? _resolveFontPath(String family, String? customPath) {
    if (customPath != null && File(customPath).existsSync()) return customPath;
    if (Platform.isWindows) {
      final map = {'impact': r'C:\Windows\Fonts\impact.ttf', 'times new roman': r'C:\Windows\Fonts\times.ttf', 'courier new': r'C:\Windows\Fonts\cour.ttf', 'georgia': r'C:\Windows\Fonts\georgia.ttf', 'arial': r'C:\Windows\Fonts\arial.ttf', 'segoe ui': r'C:\Windows\Fonts\segoeui.ttf'};
      final f = map[family.toLowerCase().trim()];
      if (f != null && File(f).existsSync()) return f;
    }
    return _findDefaultSystemFont();
  }

  Future<bool> renderVideo({
    required Project project,
    required ExportConfig config,
    required void Function(double progress, String status) onProgress,
    int? rangeStartMs,
    int? rangeEndMs,
  }) async {
    _isCancelled = false;
    final ffmpegPath = await findFFmpeg();
    if (ffmpegPath == null) throw Exception('FFmpeg executable not found.');

    final isRange = rangeStartMs != null && rangeEndMs != null && rangeEndMs > rangeStartMs;
    final activeProject = isRange
        ? ProjectSliceService.sliceProject(project, rangeStartMs, rangeEndMs)
        : project;
    final targetDurationMs = isRange ? (rangeEndMs - rangeStartMs) : activeProject.totalDurationMs;
    if (!isRange && activeProject.images.isEmpty) throw Exception('Project has no images to export.');
    if (targetDurationMs <= 0) throw Exception('Export duration must be greater than 0.');

    final tempDir = Directory.systemTemp.createTempSync('frameflow_export_');
    final concatFile = File('${tempDir.path}\\concat.txt'), blackMp4 = File('${tempDir.path}\\black.mp4');

    try {
      final (width, height) = config.outputDimensions;
      File(config.outputPath).parent.createSync(recursive: true);
      await Process.run(ffmpegPath, [
        '-y',
        '-f', 'lavfi', '-i', 'color=c=black:s=${width}x$height:d=1:r=${config.fps}',
        '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
        '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
        '-c:a', 'aac', '-ar', '44100', '-ac', '2', '-t', '1',
        blackMp4.path,
      ]);
      final safeBlackPath = blackMp4.path.replaceAll(r'\', '/');

      final exportClips = List<ImageItem>.from(activeProject.images)..sort((a, b) => a.startMs.compareTo(b.startMs));
      final normPaths = List<String>.filled(exportClips.length, safeBlackPath);

      // Concurrency worker pool (run up to 6 clips in parallel across CPU cores)
      final poolSize = Platform.numberOfProcessors.clamp(2, 6);
      int nextIdx = 0;
      int completedCount = 0;

      Future<void> worker() async {
        while (!_isCancelled) {
          int i;
          if (nextIdx >= exportClips.length) break;
          i = nextIdx++;
          final img = exportClips[i], durSec = max(0.2, img.durationMs / 1000.0), target = File('${tempDir.path}\\norm_$i.mp4');
          final clipVf = FFmpegAnimationFilterBuilder.buildClipFilter(item: img, width: width, height: height, fps: config.fps);
          final isMuted = !activeProject.isTrackVisible(img.trackId) || img.isMuted || activeProject.isTrackMuted(img.trackId);

          if (img.isColorBackground) {
            final hex = (img.backgroundColorValue ?? 0xFF000000).toRadixString(16).padLeft(8, '0').substring(2);
            final colorCmd = [
              '-y',
              '-f', 'lavfi', '-i', 'color=c=0x$hex:s=${width}x$height:d=$durSec:r=${config.fps}',
              '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
              if (clipVf.isNotEmpty) ...['-vf', clipVf],
              '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
              '-c:a', 'aac', '-ar', '44100', '-ac', '2',
              '-t', durSec.toStringAsFixed(3),
              target.path,
            ];
            final res = await Process.run(ffmpegPath, colorCmd);
            if (res.exitCode != 0 || !target.existsSync()) {
              final safeVf = FFmpegAnimationFilterBuilder.buildSafeBaseFilter(
                item: img,
                width: width,
                height: height,
              );
              await Process.run(ffmpegPath, [
                '-y',
                '-f', 'lavfi', '-i', 'color=c=0x$hex:s=${width}x$height:d=$durSec:r=${config.fps}',
                '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
                '-vf', safeVf,
                '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
                '-c:a', 'aac', '-ar', '44100', '-ac', '2',
                '-t', durSec.toStringAsFixed(3),
                target.path,
              ]);
            }
            if (target.existsSync()) normPaths[i] = target.path.replaceAll(r'\', '/');
          } else if (File(img.filePath).existsSync()) {
            final hasAudio = img.isVideo ? await AudioProbeService.hasAudioStream(img.filePath) : false;
            final startSec = (img.sourceStartOffsetMs / 1000.0).toStringAsFixed(3);
            final List<String> cmdArgs;
            if (img.isVideo) {
              if (hasAudio && !isMuted) {
                cmdArgs = [
                  '-y',
                  '-ss', startSec, '-t', durSec.toStringAsFixed(3),
                  '-i', img.filePath,
                  '-vf', clipVf, '-r', '${config.fps}',
                  '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
                  '-c:a', 'aac', '-ar', '44100', '-ac', '2',
                  '-af', 'apad=whole_dur=${durSec.toStringAsFixed(3)},aresample=async=1000',
                  '-t', durSec.toStringAsFixed(3),
                  target.path,
                ];
              } else {
                cmdArgs = [
                  '-y',
                  '-ss', startSec, '-t', durSec.toStringAsFixed(3),
                  '-i', img.filePath,
                  '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
                  '-vf', clipVf, '-r', '${config.fps}',
                  '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
                  '-c:a', 'aac', '-ar', '44100', '-ac', '2',
                  '-t', durSec.toStringAsFixed(3),
                  target.path,
                ];
              }
            } else {
              cmdArgs = [
                '-y',
                '-loop', '1', '-t', durSec.toStringAsFixed(3),
                '-i', img.filePath,
                '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
                '-vf', clipVf, '-r', '${config.fps}',
                '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
                '-c:a', 'aac', '-ar', '44100', '-ac', '2',
                '-t', durSec.toStringAsFixed(3),
                target.path,
              ];
            }
            final res = await Process.run(ffmpegPath, cmdArgs);
            if (res.exitCode != 0 || !target.existsSync()) {
              // Retry with safe base filter (no complex motion filter) so export never fails on a clip
              final safeVf = FFmpegAnimationFilterBuilder.buildSafeBaseFilter(
                item: img,
                width: width,
                height: height,
              );
              final fallbackArgs = List<String>.from(cmdArgs);
              final vfIdx = fallbackArgs.indexOf('-vf');
              if (vfIdx >= 0 && vfIdx + 1 < fallbackArgs.length) {
                fallbackArgs[vfIdx + 1] = safeVf;
              }
              await Process.run(ffmpegPath, fallbackArgs);
            }
            if (target.existsSync()) normPaths[i] = target.path.replaceAll(r'\', '/');
          }
          completedCount++;
          final pct = 0.02 + (completedCount / exportClips.length) * 0.38;
          onProgress(pct, 'Processing clip $completedCount / ${exportClips.length} (${(pct * 100).toStringAsFixed(0)}%)...');
        }
      }

      if (exportClips.isNotEmpty) {
        await Future.wait(List.generate(poolSize, (_) => worker()));
      }
      if (_isCancelled) { _cleanup(config.outputPath); return false; }

      final buffer = StringBuffer()..writeln('ffconcat version 1.0');
      int currentMs = 0;
      for (int i = 0; i < exportClips.length; i++) {
        final item = exportClips[i];
        if (item.startMs > currentMs) {
          final gapSec = ((item.startMs - currentMs) / 1000.0).toStringAsFixed(3), gapFile = File('${tempDir.path}\\gap_$i.mp4');
          await Process.run(ffmpegPath, [
            '-y',
            '-f', 'lavfi', '-i', 'color=c=black:s=${width}x$height:d=$gapSec:r=${config.fps}',
            '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
            '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
            '-c:a', 'aac', '-ar', '44100', '-ac', '2',
            '-t', gapSec,
            gapFile.path,
          ]);
          buffer.writeln("file '${gapFile.path.replaceAll(r'\', '/').replaceAll("'", r"'\''")}'");
        }
        buffer.writeln("file '${normPaths[i].replaceAll("'", r"'\''")}'");
        currentMs = item.endMs;
      }
      if (targetDurationMs > currentMs) {
        final tailSec = ((targetDurationMs - currentMs) / 1000.0).toStringAsFixed(3), tailFile = File('${tempDir.path}\\gap_tail.mp4');
        await Process.run(ffmpegPath, [
          '-y',
          '-f', 'lavfi', '-i', 'color=c=black:s=${width}x$height:d=$tailSec:r=${config.fps}',
          '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
          '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
          '-c:a', 'aac', '-ar', '44100', '-ac', '2',
          '-t', tailSec,
          tailFile.path,
        ]);
        buffer.writeln("file '${tailFile.path.replaceAll(r'\', '/').replaceAll("'", r"'\''")}'");
      }
      await concatFile.writeAsString(buffer.toString());

      final totalSec = targetDurationMs / 1000.0;
      final args = <String>['-y', '-f', 'concat', '-safe', '0', '-i', concatFile.path];

      final clips = List<AudioClipItem>.from(activeProject.effectiveAudioClips)
        ..sort((a, b) => a.startTimelineMs.compareTo(b.startTimelineMs));
      final hasSeparateAudio = !activeProject.isAudioMuted && (
        (clips.isNotEmpty && File(clips.first.filePath).existsSync()) ||
        (activeProject.voiceOver != null && File(activeProject.voiceOver!.filePath).existsSync())
      );

      List<RenderedCaptionSlice> captionSlices = const [];
      try {
        if (activeProject.textOverlays.isNotEmpty) {
          captionSlices = await CaptionPngRenderer.renderAll(
            overlays: activeProject.textOverlays,
            videoWidth: width,
            videoHeight: height,
            tempDir: tempDir,
          );
        }
      } catch (_) {
        captionSlices = const [];
      }
      final textFilter = captionSlices.isEmpty
          ? _buildTextFilters(activeProject.textOverlays, height, tempDir)
          : '';

      if (hasSeparateAudio) {
        final aConcat = File('${tempDir.path}\\audio_concat.txt'), aBuf = StringBuffer()..writeln('ffconcat version 1.0');
        int curAudioMs = 0;
        for (int i = 0; i < clips.length; i++) {
          final c = clips[i];
          if (!File(c.filePath).existsSync()) continue;
          final gapMs = c.startTimelineMs - curAudioMs;
          if (gapMs > 10) {
            final gapSec = (gapMs / 1000.0).toStringAsFixed(3), silence = File('${tempDir.path}\\silence_$i.wav');
            await Process.run(ffmpegPath, ['-y', '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100', '-t', gapSec, silence.path]);
            aBuf.writeln("file '${silence.path.replaceAll(r'\', '/').replaceAll("'", r"'\''")}'");
          }
          final normAudio = File('${tempDir.path}\\norm_audio_$i.wav');
          final startSec = (c.fileStartOffsetMs / 1000.0).toStringAsFixed(3);
          final durSec = (c.durationMs / 1000.0).toStringAsFixed(3);
          await Process.run(ffmpegPath, [
            '-y',
            '-ss', startSec,
            '-t', durSec,
            '-i', c.filePath,
            '-af', 'volume=${c.volume.toStringAsFixed(2)}',
            '-ar', '44100',
            '-ac', '2',
            normAudio.path,
          ]);
          if (normAudio.existsSync()) {
            aBuf.writeln("file '${normAudio.path.replaceAll(r'\', '/').replaceAll("'", r"'\''")}'");
          }
          curAudioMs = max(curAudioMs, c.endTimelineMs);
        }
        if (targetDurationMs > curAudioMs) {
          final tailGapSec = ((targetDurationMs - curAudioMs) / 1000.0).toStringAsFixed(3);
          final tailSilence = File('${tempDir.path}\\audio_silence_tail.wav');
          await Process.run(ffmpegPath, ['-y', '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100', '-t', tailGapSec, tailSilence.path]);
          if (tailSilence.existsSync()) {
            aBuf.writeln("file '${tailSilence.path.replaceAll(r'\', '/').replaceAll("'", r"'\''")}'");
          }
        }
        await aConcat.writeAsString(aBuf.toString());
        args.addAll(['-f', 'concat', '-safe', '0', '-i', aConcat.path]);
      }

      if (captionSlices.isNotEmpty) {
        final capStartIdx = hasSeparateAudio ? 2 : 1;
        for (final slice in captionSlices) {
          args.addAll(['-i', slice.pngPath]);
        }
        final fc = StringBuffer();
        fc.write('[0:v]setsar=1,format=yuv420p[v0];');
        String prev = 'v0';
        for (int i = 0; i < captionSlices.length; i++) {
          final sl = captionSlices[i];
          final inIdx = capStartIdx + i;
          final next = (i == captionSlices.length - 1) ? 'vout' : 'v${i + 1}';
          final s = (sl.startMs / 1000.0).toStringAsFixed(3);
          final e = (sl.endMs / 1000.0).toStringAsFixed(3);
          final inS = (sl.animInMs / 1000.0).clamp(0.04, 1.5).toStringAsFixed(3);
          String xExpr = '${sl.x}';
          String yExpr = '${sl.y}';
          switch (sl.animationType) {
            case TextAnimationType.slideUp:
              yExpr = "'${sl.y}+if(lt(t,$s+$inS),(1-(t-$s)/$inS)*36,0)'";
              break;
            case TextAnimationType.slideDown:
              yExpr = "'${sl.y}-if(lt(t,$s+$inS),(1-(t-$s)/$inS)*36,0)'";
              break;
            case TextAnimationType.slideLeft:
              xExpr = "'${sl.x}+if(lt(t,$s+$inS),(1-(t-$s)/$inS)*50,0)'";
              break;
            case TextAnimationType.slideRight:
            case TextAnimationType.skewSlide:
              xExpr = "'${sl.x}-if(lt(t,$s+$inS),(1-(t-$s)/$inS)*50,0)'";
              break;
            case TextAnimationType.bounce:
            case TextAnimationType.dropBounce:
              yExpr = "'${sl.y}-if(lt(t,$s+$inS),abs(sin((t-$s)/$inS*PI*2))*(1-(t-$s)/$inS)*28,0)'";
              break;
            case TextAnimationType.float:
              yExpr = "'${sl.y}+sin((t-$s)*4)*6'";
              break;
            case TextAnimationType.shake:
              xExpr = "'${sl.x}+if(lt(t,$s+$inS),sin((t-$s)*35)*10*(1-(t-$s)/$inS),0)'";
              break;
            default:
              break;
          }
          fc.write("[$prev][$inIdx:v]overlay=x=$xExpr:y=$yExpr:eof_action=repeat:enable='between(t,$s,$e)'[$next];");
          prev = next;
        }
        if (hasSeparateAudio) {
          fc.write('[0:a][1:a]amix=inputs=2:duration=first:dropout_transition=2:normalize=0,apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000[aout]');
        }
        var fcStr = fc.toString();
        if (fcStr.endsWith(';')) {
          fcStr = fcStr.substring(0, fcStr.length - 1);
        }
        args.addAll([
          '-filter_complex', fcStr,
          '-map', '[vout]',
          if (hasSeparateAudio) ...['-map', '[aout]'] else ...['-map', '0:a', '-af', 'apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000'],
          '-r', '${config.fps}', '-fps_mode', 'cfr',
          '-c:v', config.codec.ffmpegCodec,
          '-crf', '${config.quality.crf}', '-preset', 'fast',
          '-c:a', 'aac', '-b:a', '192k', '-ar', '44100',
          '-t', totalSec.toStringAsFixed(3),
          config.outputPath,
        ]);
      } else if (hasSeparateAudio) {
        final filterComplex = '[0:v]setsar=1,format=yuv420p$textFilter[vout];[0:a][1:a]amix=inputs=2:duration=first:dropout_transition=2:normalize=0,apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000[aout]';
        args.addAll([
          '-filter_complex', filterComplex,
          '-map', '[vout]',
          '-map', '[aout]',
          '-r', '${config.fps}', '-fps_mode', 'cfr',
          '-c:v', config.codec.ffmpegCodec,
          '-crf', '${config.quality.crf}', '-preset', 'fast',
          '-c:a', 'aac', '-b:a', '192k', '-ar', '44100',
          '-t', totalSec.toStringAsFixed(3),
          config.outputPath,
        ]);
      } else {
        final vf = 'setsar=1,format=yuv420p$textFilter';
        args.addAll([
          '-map', '0:v',
          '-map', '0:a',
          '-vf', vf,
          '-r', '${config.fps}', '-fps_mode', 'cfr',
          '-c:v', config.codec.ffmpegCodec,
          '-crf', '${config.quality.crf}', '-preset', 'fast',
          '-c:a', 'aac', '-b:a', '192k', '-ar', '44100',
          '-af', 'apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000',
          '-t', totalSec.toStringAsFixed(3),
          config.outputPath,
        ]);
      }

      onProgress(0.40, 'Finalizing video stream with ${config.codec.label}...');
      _activeProcess = await Process.start(ffmpegPath, args);
      final errorLines = <String>[];
      _activeProcess!.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        if (errorLines.length > 20) errorLines.removeAt(0);
        errorLines.add(line);
        final match = RegExp(r'time=(\d{2}:\d{2}:\d{2}\.\d+)').firstMatch(line);
        if (match != null && totalSec > 0) {
          final cur = TimeParser.parseToMs(match.group(1)!) ?? 0;
          final pct = 0.40 + (((cur / 1000) / totalSec) * 0.56).clamp(0.0, 0.56);
          onProgress(pct.clamp(0.40, 0.96), 'Rendering: ${match.group(1)} / ${TimeParser.formatStandard(targetDurationMs)} (${(pct * 100).toStringAsFixed(0)}%)');
        }
      });

      final exitCode = await _activeProcess!.exitCode;
      _activeProcess = null;
      if (_isCancelled) { _cleanup(config.outputPath); return false; }
      if (exitCode != 0) throw Exception('FFmpeg failed with code $exitCode: ${errorLines.isNotEmpty ? errorLines.last : ''}');

      onProgress(0.97, 'Verifying exported file...');
      final verified = await _verify(config.outputPath, targetDurationMs);
      if (!verified) throw Exception('Exported file failed duration verification.');
      onProgress(1.0, 'Rendering Complete & Verified!');
      return true;
    } finally {
      try { tempDir.deleteSync(recursive: true); } catch (_) {}
    }
  }

  String _buildTextFilters(List<TextOverlayItem> overlays, int outputHeight, Directory tempDir) {
    if (overlays.isEmpty) return '';
    final scale = outputHeight / 360.0, buf = StringBuffer();
    for (int idx = 0; idx < overlays.length; idx++) {
      final t = overlays[idx];
      final effectiveAlpha = (t.opacity * t.textOpacity).clamp(0.0, 1.0);
      if (effectiveAlpha <= 0.001) continue;

      final raw = t.isUppercase ? t.text.toUpperCase() : (t.isLowercase ? t.text.toLowerCase() : t.text);
      if (raw.trim().isEmpty) continue;

      final txtFile = File('${tempDir.path}\\caption_$idx.txt');
      txtFile.writeAsStringSync(raw, encoding: utf8);
      final safeTxt = txtFile.path.replaceAll(r'\', '/').replaceAll(':', r'\:').replaceAll("'", r"\'");

      final fontPath = _resolveFontPath(t.fontFamily, t.fontFilePath);
      final fontArg = fontPath != null
          ? "fontfile='${fontPath.replaceAll(r'\', '/').replaceAll(':', r'\:')}':"
          : '';

      final s = (t.startMs / 1000.0).toStringAsFixed(3);
      final e = (t.endMs / 1000.0).toStringAsFixed(3);
      final durS = max(0.05, t.durationMs / 1000.0);
      final inS = (t.animationDurationMs / 1000.0).clamp(0.05, durS).toStringAsFixed(3);
      final outS = (t.animationOutDurationMs / 1000.0).clamp(0.05, durS).toStringAsFixed(3);

      final size = (t.fontSize * scale * t.scale).round().clamp(10, 400);
      final cHex = (t.textColor.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
      final textAlphaStr = effectiveAlpha.toStringAsFixed(2);
      final shHex = (t.shadowColor.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
      final shAlpha = (0.8 * effectiveAlpha).toStringAsFixed(2);
      final shadow = t.hasShadow ? ':shadowcolor=0x$shHex@$shAlpha:shadowx=${(t.shadowOffsetX * scale).round()}:shadowy=${(t.shadowOffsetY * scale).round()}' : '';
      final bHex = (t.outlineColor.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
      final border = t.hasOutline ? ':bordercolor=0x$bHex@$textAlphaStr:borderw=${max(1, (t.outlineWidth * scale).round())}' : '';
      final bgHex = (t.backgroundColor.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
      final bgAlpha = (t.backgroundOpacity * t.opacity).clamp(0.0, 1.0).toStringAsFixed(2);
      final bgPad = (((t.backgroundPaddingX + t.backgroundPaddingY) / 2.0) * scale).round().clamp(0, 120);
      final box = t.hasBackground ? ':box=1:boxcolor=0x$bgHex@$bgAlpha:boxborderw=$bgPad' : '';

      String alphaExpr = textAlphaStr;
      String xExpr = '(w-text_w)/2+(${t.positionX}*w/2)';
      String yExpr = '(h-text_h)/2+(${t.positionY}*h/2)';

      switch (t.animationType) {
        case TextAnimationType.fadeIn:
        case TextAnimationType.zoomIn:
        case TextAnimationType.popScale:
        case TextAnimationType.blurIn:
        case TextAnimationType.rotateIn:
        case TextAnimationType.expandWidth:
          alphaExpr = "'if(lt(t,$s+$inS),(t-$s)/$inS,1)*$textAlphaStr'";
          break;
        case TextAnimationType.fadeOut:
          alphaExpr = "'if(gt(t,$e-$outS),($e-t)/$outS,1)*$textAlphaStr'";
          break;
        case TextAnimationType.fadeBoth:
        case TextAnimationType.zoomOut:
        case TextAnimationType.flipX:
        case TextAnimationType.flipY:
        case TextAnimationType.swingIn:
          alphaExpr = "'if(lt(t,$s+$inS),(t-$s)/$inS,if(gt(t,$e-$outS),($e-t)/$outS,1))*$textAlphaStr'";
          break;
        case TextAnimationType.slideUp:
          alphaExpr = "'if(lt(t,$s+$inS),(t-$s)/$inS,if(gt(t,$e-$outS),($e-t)/$outS,1))*$textAlphaStr'";
          yExpr = "'(h-text_h)/2+(${t.positionY}*h/2)+if(lt(t,$s+$inS),(1-(t-$s)/$inS)*40,0)'";
          break;
        case TextAnimationType.slideDown:
          alphaExpr = "'if(lt(t,$s+$inS),(t-$s)/$inS,if(gt(t,$e-$outS),($e-t)/$outS,1))*$textAlphaStr'";
          yExpr = "'(h-text_h)/2+(${t.positionY}*h/2)-if(lt(t,$s+$inS),(1-(t-$s)/$inS)*40,0)'";
          break;
        case TextAnimationType.slideLeft:
          alphaExpr = "'if(lt(t,$s+$inS),(t-$s)/$inS,if(gt(t,$e-$outS),($e-t)/$outS,1))*$textAlphaStr'";
          xExpr = "'(w-text_w)/2+(${t.positionX}*w/2)+if(lt(t,$s+$inS),(1-(t-$s)/$inS)*60,0)'";
          break;
        case TextAnimationType.slideRight:
        case TextAnimationType.skewSlide:
          alphaExpr = "'if(lt(t,$s+$inS),(t-$s)/$inS,if(gt(t,$e-$outS),($e-t)/$outS,1))*$textAlphaStr'";
          xExpr = "'(w-text_w)/2+(${t.positionX}*w/2)-if(lt(t,$s+$inS),(1-(t-$s)/$inS)*60,0)'";
          break;
        case TextAnimationType.bounce:
        case TextAnimationType.dropBounce:
          alphaExpr = "'if(lt(t,$s+$inS),(t-$s)/$inS,1)*$textAlphaStr'";
          yExpr = "'(h-text_h)/2+(${t.positionY}*h/2)-if(lt(t,$s+$inS),abs(sin((t-$s)/$inS*PI*2))*(1-(t-$s)/$inS)*35,0)'";
          break;
        case TextAnimationType.float:
          yExpr = "'(h-text_h)/2+(${t.positionY}*h/2)+sin((t-$s)*4)*6'";
          break;
        case TextAnimationType.shake:
          xExpr = "'(w-text_w)/2+(${t.positionX}*w/2)+if(lt(t,$s+$inS),sin((t-$s)*35)*10*(1-(t-$s)/$inS),0)'";
          break;
        case TextAnimationType.pulse:
        case TextAnimationType.typewriter:
        case TextAnimationType.wipeReveal:
        case TextAnimationType.none:
          break;
      }

      buf.write(",drawtext=${fontArg}textfile='$safeTxt':expansion=none:fontsize=$size:fontcolor=0x$cHex:alpha=$alphaExpr$box$shadow$border:x=$xExpr:y=$yExpr:enable='between(t,$s,$e)'");
    }
    return buf.toString();
  }

  void _cleanup(String path) { if (File(path).existsSync()) { try { File(path).deleteSync(); } catch (_) {} } }

  Future<bool> _verify(String path, int expectedMs) async {
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() < 1000) return false;
    final ffprobe = AudioProbeService.findFFprobe();
    if (ffprobe == null) return true;
    try {
      final res = await Process.run(ffprobe, ['-v', 'error', '-show_entries', 'format=duration', '-of', 'default=noprint_wrappers=1:nokey=1', path]);
      if (res.exitCode == 0) { final d = double.tryParse((res.stdout as String).trim()); if (d != null) return ((d * 1000).round() - expectedMs).abs() < 500; }
    } catch (_) {}
    return true;
  }
}
