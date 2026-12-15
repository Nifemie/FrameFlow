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
import '../models/timeline_track_item.dart';
import 'audio_probe_service.dart';
import 'caption_png_renderer.dart';
import 'caption_timing_helper.dart';
import 'ffmpeg_animation_filter_builder.dart';
import 'image_clip_renderer.dart';
import 'project_slice_service.dart';

class FFmpegService {
  Process? _activeProcess;
  final Set<Process> _activeWorkerProcesses = {};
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

  void cancel() {
    _isCancelled = true;
    _activeProcess?.kill();
    _activeProcess = null;
    for (final p in _activeWorkerProcesses.toList()) {
      try {
        p.kill();
      } catch (_) {}
    }
    _activeWorkerProcesses.clear();
  }

  Future<int> _runFFmpegWithProgress(
    String ffmpegPath,
    List<String> args,
    double expectedDurSec,
    void Function(double ratio) onClipProgress,
  ) async {
    final proc = await Process.start(ffmpegPath, args);
    _activeWorkerProcesses.add(proc);
    proc.stdout.drain<void>().catchError((_) {});
    final timeRegex = RegExp(r'time=(\d{2}:\d{2}:\d{2}\.\d+)');
    final sub = proc.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      if (expectedDurSec > 0) {
        final match = timeRegex.firstMatch(line);
        if (match != null) {
          final curMs = TimeParser.parseToMs(match.group(1)!) ?? 0;
          final ratio = ((curMs / 1000.0) / expectedDurSec).clamp(0.0, 0.99);
          onClipProgress(ratio);
        }
      }
    });
    try {
      return await proc.exitCode;
    } finally {
      await sub.cancel();
      _activeWorkerProcesses.remove(proc);
    }
  }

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
    if (targetDurationMs <= 0) throw Exception('Export duration must be greater than 0.');

    final tempDir = Directory.systemTemp.createTempSync('frameflow_export_');
    final concatFile = File('${tempDir.path}\\concat.txt');

    try {
      final (width, height) = config.outputDimensions;
      File(config.outputPath).parent.createSync(recursive: true);

      // Bottom-to-top visible video/bg tracks (matches PreviewPanel Z-order).
      final bottomToTopVideoTracks = activeProject.effectiveTracks.reversed
          .where((t) => t.isVideoOrBg && t.isVisible)
          .toList();
      final trackOrderMap = <String, int>{
        for (int idx = 0; idx < bottomToTopVideoTracks.length; idx++)
          bottomToTopVideoTracks[idx].id: idx,
      };
      final visibleClips = activeProject.images
          .where((img) => activeProject.isTrackVisible(img.trackId))
          .toList()
        ..sort((a, b) {
          final la = trackOrderMap[a.trackId] ?? 0;
          final lb = trackOrderMap[b.trackId] ?? 0;
          if (la != lb) return la.compareTo(lb);
          return a.startMs.compareTo(b.startMs);
        });

      final baseTrackId = bottomToTopVideoTracks.isNotEmpty
          ? bottomToTopVideoTracks.first.id
          : null;
      final baseClips = <ImageItem>[];
      final upperClips = <ImageItem>[];
      for (final img in visibleClips) {
        if (baseTrackId == null || img.trackId == baseTrackId) {
          baseClips.add(img);
        } else {
          upperClips.add(img);
        }
      }

      // Normalize all visible clips in parallel (up to 6 cores).
      // Base clips encode to H.264 MP4; upper overlay clips encode to RGBA MOV
      // with transparent background so scaled/rotated overlays composite cleanly.
      final allClips = [...baseClips, ...upperClips];
      final isUpperClip = [
        ...List.filled(baseClips.length, false),
        ...List.filled(upperClips.length, true),
      ];
      final normPaths = List<String?>.filled(allClips.length, null);
      final upperVideoAudioPaths = <({String path, int startMs})>[];

      final poolSize = Platform.numberOfProcessors.clamp(2, 6);
      int nextIdx = 0;
      int completedCount = 0;
      final clipRatios = List<double>.filled(allClips.length, 0.0);

      void emitClipPoolProgress(int clipIndex, double ratio) {
        clipRatios[clipIndex] = ratio.clamp(0.0, 1.0);
        double sum = 0.0;
        for (final r in clipRatios) {
          sum += r;
        }
        final avg = allClips.isEmpty ? 1.0 : (sum / allClips.length);
        final pct = 0.02 + avg * 0.36;
        onProgress(
          pct.clamp(0.02, 0.38),
          'Processing clip ${min(completedCount + 1, allClips.length)} / ${allClips.length} (${(avg * 100).round()}%)...',
        );
      }

      if (allClips.isNotEmpty) {
        onProgress(0.01, 'Preparing ${allClips.length} clip(s)...');
      }

      Future<void> worker() async {
        while (!_isCancelled) {
          if (nextIdx >= allClips.length) break;
          final i = nextIdx++;
          final img = allClips[i];
          final upper = isUpperClip[i];
          final durSec = max(0.2, img.durationMs / 1000.0);
          final target = File('${tempDir.path}\\norm_$i.${upper ? 'mov' : 'mp4'}');
          final clipVf = FFmpegAnimationFilterBuilder.buildClipFilter(
            item: img,
            width: width,
            height: height,
            fps: config.fps,
            transparentBg: upper,
          );
          final isMuted = !activeProject.isTrackVisible(img.trackId) ||
              img.isMuted ||
              activeProject.isTrackMuted(img.trackId);

          if (!img.isVideo) {
            final isSingleDirect = allClips.length == 1 &&
                upperClips.isEmpty &&
                !upper &&
                img.startMs == 0 &&
                targetDurationMs <= img.endMs + 50 &&
                activeProject.effectiveAudioClips.isEmpty &&
                activeProject.textOverlays.isEmpty;
            final ok = await ImageClipRenderer.renderClip(
              ffmpegPath: ffmpegPath,
              item: img,
              width: width,
              height: height,
              fps: config.fps,
              transparentBg: upper,
              outputPath: target.path,
              tempDir: tempDir,
              clipIndex: i,
              onProgress: (r) => emitClipPoolProgress(i, r),
              isCancelled: () => _isCancelled,
              onProcessStarted: (p) => _activeWorkerProcesses.add(p),
              videoCodec: isSingleDirect ? config.codec.ffmpegCodec : 'libx264',
              preset: isSingleDirect ? 'fast' : 'ultrafast',
              crf: isSingleDirect ? config.quality.crf : 14,
            );
            if (ok && target.existsSync()) {
              normPaths[i] = target.path.replaceAll(r'\', '/');
            }
          } else if (File(img.filePath).existsSync()) {
            final hasAudio = await AudioProbeService.hasAudioStream(img.filePath);
            final startSec = (img.sourceStartOffsetMs / 1000.0).toStringAsFixed(3);
            bool renderedExact = false;
            if (img.animations.isNotEmpty) {
              renderedExact = await ImageClipRenderer.renderAnimatedVideoClip(
                ffmpegPath: ffmpegPath,
                item: img,
                width: width,
                height: height,
                fps: config.fps,
                transparentBg: upper,
                hasAudio: hasAudio,
                isMuted: isMuted,
                outputPath: target.path,
                onProgress: (r) => emitClipPoolProgress(i, r),
                isCancelled: () => _isCancelled,
                onProcessStarted: (p) => _activeWorkerProcesses.add(p),
              );
              if (renderedExact && upper && hasAudio && !isMuted) {
                final upperWav = File('${tempDir.path}\\upper_vid_audio_$i.wav');
                final aRes = await Process.run(ffmpegPath, [
                  '-y',
                  '-ss', startSec, '-t', durSec.toStringAsFixed(3),
                  '-i', img.filePath,
                  '-vn', '-ar', '44100', '-ac', '2',
                  upperWav.path,
                ]);
                if (aRes.exitCode == 0 && upperWav.existsSync()) {
                  upperVideoAudioPaths.add((path: upperWav.path, startMs: img.startMs));
                }
              }
            }
            if (renderedExact && target.existsSync()) {
              normPaths[i] = target.path.replaceAll(r'\', '/');
            } else if (!_isCancelled) {
            final List<String> cmdArgs;
            if (!upper && hasAudio && !isMuted) {
              cmdArgs = [
                '-y',
                '-ss', startSec, '-t', durSec.toStringAsFixed(3),
                '-i', img.filePath,
                '-vf', clipVf, '-r', '${config.fps}',
                '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '14', '-pix_fmt', 'yuv420p',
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
                if (!upper) ...['-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100'],
                '-vf', clipVf, '-r', '${config.fps}',
                if (upper) ...['-an', '-c:v', 'qtrle', '-pix_fmt', 'argb']
                else ...[
                  '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '14', '-pix_fmt', 'yuv420p',
                  '-c:a', 'aac', '-ar', '44100', '-ac', '2',
                ],
                '-t', durSec.toStringAsFixed(3),
                target.path,
              ];
              if (upper && hasAudio && !isMuted) {
                final upperWav = File('${tempDir.path}\\upper_vid_audio_$i.wav');
                final aRes = await Process.run(ffmpegPath, [
                  '-y',
                  '-ss', startSec, '-t', durSec.toStringAsFixed(3),
                  '-i', img.filePath,
                  '-vn', '-ar', '44100', '-ac', '2',
                  upperWav.path,
                ]);
                if (aRes.exitCode == 0 && upperWav.existsSync()) {
                  upperVideoAudioPaths.add((path: upperWav.path, startMs: img.startMs));
                }
              }
            }
            final exitCode = await _runFFmpegWithProgress(
              ffmpegPath,
              cmdArgs,
              durSec,
              (r) => emitClipPoolProgress(i, r),
            );
            if (_isCancelled) break;
            if (exitCode != 0 || !target.existsSync()) {
              final safeVf = FFmpegAnimationFilterBuilder.buildSafeBaseFilter(
                item: img,
                width: width,
                height: height,
                transparentBg: upper,
              );
              final fallbackArgs = List<String>.from(cmdArgs);
              final vfIdx = fallbackArgs.indexOf('-vf');
              if (vfIdx >= 0 && vfIdx + 1 < fallbackArgs.length) {
                fallbackArgs[vfIdx + 1] = safeVf;
              }
              await _runFFmpegWithProgress(
                ffmpegPath,
                fallbackArgs,
                durSec,
                (r) => emitClipPoolProgress(i, r),
              );
            }
            if (target.existsSync()) normPaths[i] = target.path.replaceAll(r'\', '/');
            }
          }
          completedCount++;
          emitClipPoolProgress(i, 1.0);
        }
      }

      if (allClips.isNotEmpty) {
        await Future.wait(List.generate(poolSize, (_) => worker()));
      }
      if (_isCancelled) {
        _cleanup(config.outputPath);
        return false;
      }

      // Build base video track ffconcat (fills gaps with black up to targetDurationMs).
      final buffer = StringBuffer()..writeln('ffconcat version 1.0');
      int currentMs = 0;
      for (int i = 0; i < baseClips.length; i++) {
        final item = baseClips[i];
        final clipPath = normPaths[i];
        if (clipPath == null) continue;
        if (item.startMs > currentMs) {
          final gapSec = ((item.startMs - currentMs) / 1000.0).toStringAsFixed(3);
          final gapFile = File('${tempDir.path}\\gap_$i.mp4');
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
        buffer.writeln("file '${clipPath.replaceAll("'", r"'\''")}'");
        currentMs = item.endMs;
      }
      if (targetDurationMs > currentMs || baseClips.isEmpty) {
        final tailMs = max(200, targetDurationMs - currentMs);
        final tailSec = (tailMs / 1000.0).toStringAsFixed(3);
        final tailFile = File('${tempDir.path}\\gap_tail.mp4');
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

      // Multi-track audio: group visible/unmuted audio clips by trackId into WAV lanes,
      // plus any unmuted upper-track video audio.
      final validAudioClips = activeProject.effectiveAudioClips
          .where((c) =>
              File(c.filePath).existsSync() &&
              activeProject.isTrackVisible(c.trackId) &&
              !activeProject.isTrackMuted(c.trackId))
          .toList()
        ..sort((a, b) => a.startTimelineMs.compareTo(b.startTimelineMs));

      onProgress(0.39, 'Building timeline & audio tracks...');
      final audioLanesByTrack = <String, List<AudioClipItem>>{};
      for (final c in validAudioClips) {
        audioLanesByTrack.putIfAbsent(c.trackId, () => []).add(c);
      }

      final audioLaneFiles = <String>[];
      int laneIdx = 0;
      for (final entry in audioLanesByTrack.entries) {
        final laneClips = entry.value;
        final aConcat = File('${tempDir.path}\\audio_concat_$laneIdx.txt');
        final aBuf = StringBuffer()..writeln('ffconcat version 1.0');
        int curAudioMs = 0;
        for (int i = 0; i < laneClips.length; i++) {
          final c = laneClips[i];
          final gapMs = c.startTimelineMs - curAudioMs;
          if (gapMs > 10) {
            final gapSec = (gapMs / 1000.0).toStringAsFixed(3);
            final silence = File('${tempDir.path}\\silence_${laneIdx}_$i.wav');
            await Process.run(ffmpegPath, [
              '-y',
              '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
              '-t', gapSec,
              silence.path,
            ]);
            aBuf.writeln("file '${silence.path.replaceAll(r'\', '/').replaceAll("'", r"'\''")}'");
          }
          final normAudio = File('${tempDir.path}\\norm_audio_${laneIdx}_$i.wav');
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
          final tailSilence = File('${tempDir.path}\\audio_silence_tail_$laneIdx.wav');
          await Process.run(ffmpegPath, [
            '-y',
            '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=44100',
            '-t', tailGapSec,
            tailSilence.path,
          ]);
          if (tailSilence.existsSync()) {
            aBuf.writeln("file '${tailSilence.path.replaceAll(r'\', '/').replaceAll("'", r"'\''")}'");
          }
        }
        await aConcat.writeAsString(aBuf.toString());
        audioLaneFiles.add(aConcat.path);
        laneIdx++;
      }

      // Build unified audio mix file if we have separate audio lanes or upper video audio.
      final hasExtraAudio = audioLaneFiles.isNotEmpty || upperVideoAudioPaths.isNotEmpty;
      String? mixedAudioPath;
      if (hasExtraAudio) {
        final mixWav = File('${tempDir.path}\\mixed_audio.wav');
        final mixArgs = <String>['-y'];
        final mixFc = StringBuffer();
        int inputCount = 0;
        for (final lanePath in audioLaneFiles) {
          mixArgs.addAll(['-f', 'concat', '-safe', '0', '-i', lanePath]);
          mixFc.write('[$inputCount:a]aresample=44100[a$inputCount];');
          inputCount++;
        }
        for (final uv in upperVideoAudioPaths) {
          mixArgs.addAll(['-i', uv.path]);
          final dMs = max(0, uv.startMs);
          mixFc.write('[$inputCount:a]adelay=$dMs|$dMs,aresample=44100[a$inputCount];');
          inputCount++;
        }
        for (int k = 0; k < inputCount; k++) {
          mixFc.write('[a$k]');
        }
        mixFc.write('amix=inputs=$inputCount:duration=longest:normalize=0,apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000[aout]');
        mixArgs.addAll([
          '-filter_complex', mixFc.toString(),
          '-map', '[aout]',
          '-t', totalSec.toStringAsFixed(3),
          '-ar', '44100', '-ac', '2',
          mixWav.path,
        ]);
        final mixRes = await Process.run(ffmpegPath, mixArgs);
        if (mixRes.exitCode == 0 && mixWav.existsSync()) {
          mixedAudioPath = mixWav.path;
        }
      }

      // Check text track visibility before rendering caption slices.
      final timelineTextTracks = activeProject.effectiveTracks
          .where((t) => t.type == TrackType.text)
          .toList();
      final legacyTextTrackId = timelineTextTracks.firstOrNull?.id;
      final visibleTextTracks = timelineTextTracks.where((t) => t.isVisible).toList();
      final orderedTextOverlays = timelineTextTracks.isEmpty
          ? activeProject.textOverlays
          : [
              for (final track in visibleTextTracks.reversed)
                for (final overlay in activeProject.textOverlays)
                  if (overlay.trackId == track.id ||
                      (overlay.trackId == null && track.id == legacyTextTrackId))
                    overlay,
            ];
      final isTextVisible = timelineTextTracks.isEmpty || visibleTextTracks.isNotEmpty;

      List<RenderedCaptionSlice> captionSlices = const [];
      if (isTextVisible && orderedTextOverlays.isNotEmpty) {
        onProgress(0.40, 'Rendering ${orderedTextOverlays.length} caption(s)...');
        try {
          captionSlices = await CaptionPngRenderer.renderAll(
            overlays: orderedTextOverlays,
            videoWidth: width,
            videoHeight: height,
            tempDir: tempDir,
          );
        } catch (_) {
          captionSlices = const [];
        }
      }
      final textFilter = (isTextVisible && captionSlices.isEmpty)
          ? _buildTextFilters(orderedTextOverlays, height, tempDir)
          : '';

      // Collect upper video/image overlay ops + caption slice overlay ops in Z-order.
      final overlayOps = <({
        String path,
        int startMs,
        int endMs,
        int x,
        int y,
        TextAnimationType animType,
        int animInMs,
        int animOutMs,
        int animAnchorStartMs,
        int animAnchorEndMs,
        bool isVideoClip,
      })>[];

      for (int j = 0; j < upperClips.length; j++) {
        final clip = upperClips[j];
        final p = normPaths[baseClips.length + j];
        if (p == null) continue;
        overlayOps.add((
          path: p,
          startMs: clip.startMs,
          endMs: clip.endMs,
          x: 0,
          y: 0,
          animType: TextAnimationType.none,
          animInMs: 0,
          animOutMs: 0,
          animAnchorStartMs: clip.startMs,
          animAnchorEndMs: clip.endMs,
          isVideoClip: true,
        ));
      }
      for (final sl in captionSlices) {
        overlayOps.add((
          path: sl.pngPath,
          startMs: sl.startMs,
          endMs: sl.endMs,
          x: sl.x,
          y: sl.y,
          animType: sl.animationType,
          animInMs: sl.animInMs,
          animOutMs: sl.animOutMs,
          animAnchorStartMs: sl.animAnchorStartMs,
          animAnchorEndMs: sl.animAnchorEndMs,
          isVideoClip: false,
        ));
      }

      // First pass: merge base video concat + mixed audio (if any) into base_av.mp4
      // when we have batched overlays, OR run single-pass directly to config.outputPath.
      const int maxOverlaysPerPass = 45;

      Future<void> runSingleCompositePass({
        required String baseInputPath,
        required bool baseIsConcat,
        required String? extraAudioPath,
        required List<dynamic> opsBatch,
        required String outPath,
        required bool isFinalPass,
        String fallbackDrawText = '',
      }) async {
        final args = <String>['-y'];
        if (baseIsConcat) {
          args.addAll(['-f', 'concat', '-safe', '0', '-i', baseInputPath]);
        } else {
          args.addAll(['-i', baseInputPath]);
        }
        int nextIn = 1;
        int? extraAudioIdx;
        if (extraAudioPath != null) {
          args.addAll(['-i', extraAudioPath]);
          extraAudioIdx = nextIn++;
        }

        if (opsBatch.isNotEmpty) {
          final fc = StringBuffer();
          fc.write('[0:v]setsar=1,format=yuv420p[v0];');
          String prev = 'v0';
          for (int i = 0; i < opsBatch.length; i++) {
            final op = opsBatch[i];
            args.addAll(['-i', op.path as String]);
            final inIdx = nextIn++;
            final next = (i == opsBatch.length - 1) ? 'vout' : 'v${i + 1}';
            final s = ((op.startMs as int) / 1000.0).toStringAsFixed(3);
            final e = ((op.endMs as int) / 1000.0).toStringAsFixed(3);
            // v23: the style's animation runs across the whole caption
            // (time-stretched to its length) instead of re-triggering on
            // every word slice. $aS/$aE anchor the entrance/exit to the
            // caption's own window; the slice window still gates visibility.
            final inS = (max(30, op.animInMs as int) / 1000.0).toStringAsFixed(3);
            final outS = (max(1, op.animOutMs as int) / 1000.0).toStringAsFixed(3);
            final aS = ((op.animAnchorStartMs as int) / 1000.0).toStringAsFixed(3);
            final aE = ((op.animAnchorEndMs as int) / 1000.0).toStringAsFixed(3);
            String xExpr = '${op.x}';
            String yExpr = '${op.y}';
            switch (op.animType as TextAnimationType) {
              case TextAnimationType.slideUp:
                yExpr = "'${op.y}+if(lt(t,$aS+$inS),(1-(t-$aS)/$inS)*36,0)-if(gt(t,$aE-$outS),((t-($aE-$outS))/$outS)*36,0)'";
                break;
              case TextAnimationType.slideDown:
                yExpr = "'${op.y}-if(lt(t,$aS+$inS),(1-(t-$aS)/$inS)*36,0)-if(gt(t,$aE-$outS),((t-($aE-$outS))/$outS)*36,0)'";
                break;
              case TextAnimationType.slideLeft:
                xExpr = "'${op.x}+if(lt(t,$aS+$inS),(1-(t-$aS)/$inS)*50,0)-if(gt(t,$aE-$outS),((t-($aE-$outS))/$outS)*50,0)'";
                break;
              case TextAnimationType.slideRight:
              case TextAnimationType.skewSlide:
                xExpr = "'${op.x}-if(lt(t,$aS+$inS),(1-(t-$aS)/$inS)*50,0)-if(gt(t,$aE-$outS),((t-($aE-$outS))/$outS)*50,0)'";
                break;
              case TextAnimationType.bounce:
              case TextAnimationType.dropBounce:
                yExpr = "'${op.y}-if(lt(t,$aS+$inS),abs(sin((t-$aS)/$inS*PI*2))*(1-(t-$aS)/$inS)*28,0)'";
                break;
              case TextAnimationType.float:
                yExpr = "'${op.y}+sin((t-$aS)*4)*6'";
                break;
              case TextAnimationType.shake:
                xExpr = "'${op.x}+if(lt(t,$aS+$inS),sin((t-$aS)*35)*10*(1-(t-$aS)/$inS),0)'";
                break;
              default:
                break;
            }
            if (op.isVideoClip as bool) {
              final ovLbl = 'ov$i';
              fc.write('[$inIdx:v]setpts=PTS-STARTPTS+$s/TB[$ovLbl];');
              fc.write("[$prev][$ovLbl]overlay=x=$xExpr:y=$yExpr:eof_action=pass:enable='between(t,$s,$e)'[$next];");
            } else {
              // Caption slices are half-open [start, end) states. `between`
              // is inclusive at both ends and can composite adjacent word
              // images together on a transition frame.
              fc.write("[$prev][$inIdx:v]overlay=x=$xExpr:y=$yExpr:eof_action=repeat:enable='gte(t,$s)*lt(t,$e)'[$next];");
            }
            prev = next;
          }
          if (extraAudioIdx != null) {
            fc.write('[0:a][$extraAudioIdx:a]amix=inputs=2:duration=first:dropout_transition=2:normalize=0,apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000[aout]');
          }
          var fcStr = fc.toString();
          if (fcStr.endsWith(';')) {
            fcStr = fcStr.substring(0, fcStr.length - 1);
          }
          args.addAll([
            '-filter_complex', fcStr,
            '-map', '[vout]',
            if (extraAudioIdx != null) ...['-map', '[aout]']
            else if (isFinalPass) ...['-map', '0:a', '-af', 'apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000']
            else ...['-map', '0:a'],
          ]);
        } else if (extraAudioIdx != null) {
          final fcStr = '[0:v]setsar=1,format=yuv420p$fallbackDrawText[vout];[0:a][$extraAudioIdx:a]amix=inputs=2:duration=first:dropout_transition=2:normalize=0,apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000[aout]';
          args.addAll([
            '-filter_complex', fcStr,
            '-map', '[vout]',
            '-map', '[aout]',
          ]);
        } else {
          final vf = 'setsar=1,format=yuv420p$fallbackDrawText';
          args.addAll([
            '-map', '0:v',
            '-map', '0:a',
            '-vf', vf,
            '-af', 'apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000',
          ]);
        }

        args.addAll([
          '-r', '${config.fps}', '-fps_mode', 'cfr',
          '-c:v', isFinalPass ? config.codec.ffmpegCodec : 'libx264',
          '-crf', '${isFinalPass ? config.quality.crf : 14}',
          '-preset', isFinalPass ? 'fast' : 'ultrafast',
          '-c:a', 'aac', '-b:a', '192k', '-ar', '44100',
          '-t', totalSec.toStringAsFixed(3),
          outPath,
        ]);

        _activeProcess = await Process.start(ffmpegPath, args);
        _activeProcess!.stdout.drain<void>().catchError((_) {});
        final errorLines = <String>[];
        _activeProcess!.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
          if (errorLines.length > 20) errorLines.removeAt(0);
          errorLines.add(line);
          if (isFinalPass) {
            final match = RegExp(r'time=(\d{2}:\d{2}:\d{2}\.\d+)').firstMatch(line);
            if (match != null && totalSec > 0) {
              final cur = TimeParser.parseToMs(match.group(1)!) ?? 0;
              final pct = 0.40 + (((cur / 1000) / totalSec) * 0.56).clamp(0.0, 0.56);
              onProgress(
                pct.clamp(0.40, 0.96),
                'Rendering: ${match.group(1)} / ${TimeParser.formatStandard(targetDurationMs)} (${(pct * 100).toStringAsFixed(0)}%)',
              );
            }
          }
        });
        final exitCode = await _activeProcess!.exitCode;
        _activeProcess = null;
        if (_isCancelled) return;
        if (exitCode != 0) {
          throw Exception('FFmpeg failed with code $exitCode: ${errorLines.isNotEmpty ? errorLines.last : ''}');
        }
      }

      onProgress(0.40, 'Finalizing video stream with ${config.codec.label}...');
      final canDirectCopySingle = baseClips.length == 1 &&
          !baseClips.first.isVideo &&
          upperClips.isEmpty &&
          overlayOps.isEmpty &&
          !hasExtraAudio &&
          textFilter.isEmpty &&
          baseClips.first.startMs == 0 &&
          targetDurationMs <= baseClips.first.endMs + 50 &&
          normPaths.isNotEmpty &&
          normPaths[0] != null &&
          File(normPaths[0]!).existsSync();

      if (canDirectCopySingle) {
        await File(normPaths[0]!).copy(config.outputPath);
      } else if (targetDurationMs >= 4000 &&
          textFilter.isEmpty &&
          captionSlices.isEmpty) {
        // Keep PNG caption overlays in one continuous FFmpeg timeline. The
        // chunk path seeks/rebases the base video, and its per-chunk overlay
        // timestamps can make later caption states disappear at chunk edges.
        // Chunk only projects without rendered caption slices.
        // Parallel chunked final render: split timeline into frame-aligned
        // chunks, composite+encode each chunk directly at target CRF/codec
        // across CPU cores, then stitch with `-c:v copy` (zero quality loss).
        final totalFrames = max(1, ((totalSec * config.fps).round()));
        final maxChunksByDuration = max(1, targetDurationMs ~/ 2000);
        final chunkCount = min(
          Platform.numberOfProcessors.clamp(2, 4),
          maxChunksByDuration,
        );

        final chunkPaths = List<String?>.filled(chunkCount, null);
        final chunkRatios = List<double>.filled(chunkCount, 0.0);

        void emitChunkProgress(int cIdx, double ratio) {
          chunkRatios[cIdx] = ratio.clamp(0.0, 1.0);
          final avg = chunkRatios.reduce((a, b) => a + b) / chunkCount;
          final pct = 0.40 + avg * 0.52;
          onProgress(
            pct.clamp(0.40, 0.92),
            'Rendering 4K/HD chunks in parallel (${(avg * 100).round()}%)...',
          );
        }

        Future<void> renderChunk(int c) async {
          if (_isCancelled) return;
          final startFrame = (c * totalFrames) ~/ chunkCount;
          final endFrame = ((c + 1) * totalFrames) ~/ chunkCount;
          final frameCount = endFrame - startFrame;
          if (frameCount <= 0) return;

          final chunkStartSec = startFrame / config.fps;
          final chunkDurSec = frameCount / config.fps;
          final chunkStartMs = (chunkStartSec * 1000.0).round();
          final chunkEndMs = ((endFrame / config.fps) * 1000.0).round();

          final chunkOps = overlayOps
              .where((op) => op.endMs > chunkStartMs && op.startMs < chunkEndMs)
              .toList();

          // If this chunk exceeds overlay batch limit, fall back cleanly later.
          if (chunkOps.length > maxOverlaysPerPass) {
            throw StateError('Chunk $c exceeds overlay batch limit');
          }

          final chunkOut = '${tempDir.path}\\final_chunk_$c.mp4';
          final args = <String>[
            '-y',
            '-ss', chunkStartSec.toStringAsFixed(6),
            '-t', chunkDurSec.toStringAsFixed(6),
            '-f', 'concat', '-safe', '0', '-i', concatFile.path,
          ];

          int nextIn = 1;
          if (chunkOps.isNotEmpty) {
            final fc = StringBuffer();
            fc.write('[0:v]setsar=1,format=yuv420p[v0];');
            String prev = 'v0';
            for (int i = 0; i < chunkOps.length; i++) {
              final op = chunkOps[i];
              final relStartMs = op.startMs - chunkStartMs;
              final visStartSec = (max(0, relStartMs) / 1000.0).toStringAsFixed(3);
              final visEndSec =
                  (min(chunkEndMs - chunkStartMs, op.endMs - chunkStartMs) / 1000.0)
                      .toStringAsFixed(3);

              if (op.isVideoClip) {
                final seekInOpSec =
                    (max(0, chunkStartMs - op.startMs) / 1000.0).toStringAsFixed(3);
                args.addAll(['-ss', seekInOpSec, '-i', op.path]);
              } else {
                args.addAll(['-i', op.path]);
              }
              final inIdx = nextIn++;
              final next = (i == chunkOps.length - 1) ? 'vout' : 'v${i + 1}';
              final opDurMs = max(60, op.endMs - op.startMs);
              final scaledOpAnim = CaptionTimingHelper.resolveRelativeAnimDurations(
                animInMs: op.animInMs,
                animOutMs: 0,
                actualDurationMs: opDurMs,
                maxBudgetRatio: 0.75,
              );
              final inS = (max(30, scaledOpAnim.inMs) / 1000.0).toStringAsFixed(3);
              final sOrig = (relStartMs / 1000.0).toStringAsFixed(3);

              String xExpr = '${op.x}';
              String yExpr = '${op.y}';
              switch (op.animType) {
                case TextAnimationType.slideUp:
                  yExpr = "'${op.y}+if(lt(t,$sOrig+$inS),(1-(t-$sOrig)/$inS)*36,0)'";
                  break;
                case TextAnimationType.slideDown:
                  yExpr = "'${op.y}-if(lt(t,$sOrig+$inS),(1-(t-$sOrig)/$inS)*36,0)'";
                  break;
                case TextAnimationType.slideLeft:
                  xExpr = "'${op.x}+if(lt(t,$sOrig+$inS),(1-(t-$sOrig)/$inS)*50,0)'";
                  break;
                case TextAnimationType.slideRight:
                case TextAnimationType.skewSlide:
                  xExpr = "'${op.x}-if(lt(t,$sOrig+$inS),(1-(t-$sOrig)/$inS)*50,0)'";
                  break;
                case TextAnimationType.bounce:
                case TextAnimationType.dropBounce:
                  yExpr = "'${op.y}-if(lt(t,$sOrig+$inS),abs(sin((t-$sOrig)/$inS*PI*2))*(1-(t-$sOrig)/$inS)*28,0)'";
                  break;
                case TextAnimationType.float:
                  yExpr = "'${op.y}+sin((t-$sOrig)*4)*6'";
                  break;
                case TextAnimationType.shake:
                  xExpr = "'${op.x}+if(lt(t,$sOrig+$inS),sin((t-$sOrig)*35)*10*(1-(t-$sOrig)/$inS),0)'";
                  break;
                default:
                  break;
              }
              if (op.isVideoClip) {
                final ovLbl = 'ov$i';
                fc.write('[$inIdx:v]setpts=PTS-STARTPTS+$visStartSec/TB[$ovLbl];');
                fc.write(
                    "[$prev][$ovLbl]overlay=x=$xExpr:y=$yExpr:eof_action=pass:enable='between(t,$visStartSec,$visEndSec)'[$next];");
              } else {
                fc.write(
                    "[$prev][$inIdx:v]overlay=x=$xExpr:y=$yExpr:eof_action=repeat:enable='gte(t,$visStartSec)*lt(t,$visEndSec)'[$next];");
              }
              prev = next;
            }
            var fcStr = fc.toString();
            if (fcStr.endsWith(';')) fcStr = fcStr.substring(0, fcStr.length - 1);
            args.addAll(['-filter_complex', fcStr, '-map', '[vout]']);
          } else {
            args.addAll(['-map', '0:v', '-vf', 'setsar=1,format=yuv420p']);
          }

          args.addAll([
            '-an',
            '-r', '${config.fps}', '-fps_mode', 'cfr',
            '-g', '${config.fps}',
            '-c:v', config.codec.ffmpegCodec,
            '-crf', '${config.quality.crf}',
            '-preset', 'fast',
            '-t', chunkDurSec.toStringAsFixed(6),
            chunkOut,
          ]);

          final code = await _runFFmpegWithProgress(
            ffmpegPath,
            args,
            chunkDurSec,
            (r) => emitChunkProgress(c, r),
          );
          if (code != 0 || !File(chunkOut).existsSync()) {
            throw Exception('Chunk $c failed with exit code $code');
          }
          chunkPaths[c] = chunkOut.replaceAll(r'\', '/');
          emitChunkProgress(c, 1.0);
        }

        bool chunkedOk = false;
        try {
          await Future.wait(List.generate(chunkCount, (c) => renderChunk(c)));
          if (!_isCancelled && chunkPaths.every((p) => p != null)) {
            onProgress(0.93, 'Stitching chunks losslessly (-c:v copy)...');
            final chunkConcat = File('${tempDir.path}\\chunks_concat.txt');
            final cBuf = StringBuffer()..writeln('ffconcat version 1.0');
            for (final p in chunkPaths) {
              cBuf.writeln("file '${p!.replaceAll("'", r"'\''")}'");
            }
            await chunkConcat.writeAsString(cBuf.toString());

            final stitchArgs = <String>[
              '-y',
              '-f', 'concat', '-safe', '0', '-i', chunkConcat.path,
              '-f', 'concat', '-safe', '0', '-i', concatFile.path,
              if (mixedAudioPath != null) ...['-i', mixedAudioPath],
              '-map', '0:v',
              if (mixedAudioPath != null) ...[
                '-filter_complex',
                '[1:a][2:a]amix=inputs=2:duration=first:dropout_transition=2:normalize=0,apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000[aout]',
                '-map', '[aout]',
              ] else ...[
                '-map', '1:a',
                '-af', 'apad=whole_dur=${totalSec.toStringAsFixed(3)},aresample=async=1000',
              ],
              '-c:v', 'copy',
              '-c:a', 'aac', '-b:a', '192k', '-ar', '44100',
              '-t', totalSec.toStringAsFixed(3),
              config.outputPath,
            ];
            final stitchRes = await Process.run(ffmpegPath, stitchArgs);
            chunkedOk = stitchRes.exitCode == 0 && File(config.outputPath).existsSync();
          }
        } catch (_) {
          chunkedOk = false;
        }

        if (!chunkedOk && !_isCancelled) {
          // Clean fallback to standard composite if chunked path hits an edge case.
          if (overlayOps.length <= maxOverlaysPerPass) {
            await runSingleCompositePass(
              baseInputPath: concatFile.path,
              baseIsConcat: true,
              extraAudioPath: mixedAudioPath,
              opsBatch: overlayOps,
              outPath: config.outputPath,
              isFinalPass: true,
              fallbackDrawText: textFilter,
            );
          } else {
            String currentVideo = concatFile.path;
            bool currentIsConcat = true;
            String? pendingAudio = mixedAudioPath;
            final totalBatches = (overlayOps.length / maxOverlaysPerPass).ceil();
            for (int b = 0; b < totalBatches; b++) {
              if (_isCancelled) {
                _cleanup(config.outputPath);
                return false;
              }
              final start = b * maxOverlaysPerPass;
              final end = min(overlayOps.length, start + maxOverlaysPerPass);
              final batch = overlayOps.sublist(start, end);
              final isFinal = b == totalBatches - 1;
              final batchOut = isFinal
                  ? config.outputPath
                  : '${tempDir.path}\\pass_$b.mp4';
              await runSingleCompositePass(
                baseInputPath: currentVideo,
                baseIsConcat: currentIsConcat,
                extraAudioPath: pendingAudio,
                opsBatch: batch,
                outPath: batchOut,
                isFinalPass: isFinal,
              );
              currentVideo = batchOut;
              currentIsConcat = false;
              pendingAudio = null;
            }
          }
        }
      } else if (overlayOps.length <= maxOverlaysPerPass) {
        await runSingleCompositePass(
          baseInputPath: concatFile.path,
          baseIsConcat: true,
          extraAudioPath: mixedAudioPath,
          opsBatch: overlayOps,
          outPath: config.outputPath,
          isFinalPass: true,
          fallbackDrawText: textFilter,
        );
      } else {
        String currentVideo = concatFile.path;
        bool currentIsConcat = true;
        String? pendingAudio = mixedAudioPath;
        final totalBatches = (overlayOps.length / maxOverlaysPerPass).ceil();
        for (int b = 0; b < totalBatches; b++) {
          if (_isCancelled) {
            _cleanup(config.outputPath);
            return false;
          }
          final start = b * maxOverlaysPerPass;
          final end = min(overlayOps.length, start + maxOverlaysPerPass);
          final batch = overlayOps.sublist(start, end);
          final isFinal = b == totalBatches - 1;
          final batchOut = isFinal
              ? config.outputPath
              : '${tempDir.path}\\pass_$b.mp4';
          onProgress(
            0.40 + (b / totalBatches) * 0.40,
            'Compositing layer batch ${b + 1} / $totalBatches...',
          );
          await runSingleCompositePass(
            baseInputPath: currentVideo,
            baseIsConcat: currentIsConcat,
            extraAudioPath: pendingAudio,
            opsBatch: batch,
            outPath: batchOut,
            isFinalPass: isFinal,
          );
          currentVideo = batchOut;
          currentIsConcat = false;
          pendingAudio = null;
        }
      }

      if (_isCancelled) {
        _cleanup(config.outputPath);
        return false;
      }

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
