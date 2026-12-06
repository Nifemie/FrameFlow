import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'audio_probe_service.dart';
import 'ffmpeg_service.dart';

class VideoMetadataService {
  static final Map<String, Size> _dimensionsCache = {};
  static final Map<String, int> _durationCache = {};
  static final Map<String, String> _thumbnailCache = {};
  static final Map<String, List<({int ms, String path})>> _filmstripFrames = {};
  static final Map<String, int> _filmstripDurations = {};
  static final Map<String, Future<void>> _pendingFilmstrips = {};
  static final Map<String, String> _audioTrackCache = {};
  static final Set<String> _pendingThumbnails = {};
  static final Set<String> _pendingAudioTracks = {};
  static int _activeFfmpegJobs = 0;
  static const int _maxConcurrentFfmpegJobs = 2;
  static final Queue<Completer<void>> _ffmpegWaitQueue = Queue<Completer<void>>();

  static Future<T> _withFfmpegSlot<T>(Future<T> Function() task) async {
    if (_activeFfmpegJobs >= _maxConcurrentFfmpegJobs) {
      final c = Completer<void>();
      _ffmpegWaitQueue.add(c);
      await c.future;
    }
    _activeFfmpegJobs++;
    try {
      return await task();
    } finally {
      _activeFfmpegJobs--;
      if (_ffmpegWaitQueue.isNotEmpty) {
        _ffmpegWaitQueue.removeFirst().complete();
      }
    }
  }

  static Size? getCachedDimensions(String path) => _dimensionsCache[path];
  static int? getCachedDuration(String path) => _durationCache[path];
  static String? getCachedThumbnail(String path) => _thumbnailCache[path];
  static String? getCachedAudioTrack(String path) => _audioTrackCache[path];

  static bool hasFilmstrip(String videoPath) {
    final frames = _filmstripFrames[videoPath];
    return frames != null && frames.isNotEmpty;
  }

  /// Returns the nearest pre-extracted crisp filmstrip frame for [videoPath] at [timestampMs].
  static String? getCachedFrameAt(String videoPath, int timestampMs) {
    final frames = _filmstripFrames[videoPath];
    if (frames == null || frames.isEmpty) return null;
    String bestPath = frames.first.path;
    int bestDiff = (frames.first.ms - timestampMs).abs();
    for (int i = 1; i < frames.length; i++) {
      final diff = (frames[i].ms - timestampMs).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestPath = frames[i].path;
      }
    }
    return bestPath;
  }

  /// Extracts up to 16 evenly-spaced crisp (160px) filmstrip frames for
  /// [videoPath] in a single FFmpeg pass so timeline tiles load fast.
  static Future<bool> ensureFilmstrip(String videoPath, int durationMs) async {
    final safeDurMs = durationMs > 0 ? durationMs : 5000;
    final prevDurMs = _filmstripDurations[videoPath] ?? 0;
    final needsRefreshForDuration = safeDurMs > (prevDurMs * 1.5);

    if (!needsRefreshForDuration &&
        _filmstripFrames.containsKey(videoPath) &&
        _filmstripFrames[videoPath]!.isNotEmpty) {
      return false;
    }
    if (_pendingFilmstrips.containsKey(videoPath)) {
      await _pendingFilmstrips[videoPath];
      return _filmstripFrames[videoPath]?.isNotEmpty ?? false;
    }

    final completer = Completer<void>();
    _pendingFilmstrips[videoPath] = completer.future;

    try {
      final ffmpeg = await FFmpegService.findFFmpeg();
      if (ffmpeg == null) return false;

      final tempDir = await getTemporaryDirectory();
      final thumbsDir = Directory('${tempDir.path}\\frameflow_thumbs');
      if (!thumbsDir.existsSync()) thumbsDir.createSync(recursive: true);

      final safeName = p.basenameWithoutExtension(videoPath).replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final hash = videoPath.hashCode.abs();
      final totalSec = max(1.0, safeDurMs / 1000.0);
      const targetFrames = 16;
      final stepSec = max(0.35, totalSec / targetFrames);
      final durTag = (safeDurMs ~/ 1000);
      final pattern = '${thumbsDir.path}\\fs2_${safeName}_${hash}_${durTag}_%03d.jpg';

      // Reuse already extracted frames on disk if present
      final existing = <({int ms, String path})>[];
      for (int idx = 1; idx <= 24; idx++) {
        final padded = idx.toString().padLeft(3, '0');
        final f = File('${thumbsDir.path}\\fs2_${safeName}_${hash}_${durTag}_$padded.jpg');
        if (f.existsSync() && f.lengthSync() > 0) {
          existing.add((ms: ((idx - 0.5) * stepSec * 1000).round(), path: f.path));
        } else {
          break;
        }
      }
      if (existing.isNotEmpty) {
        _filmstripFrames[videoPath] = existing;
        _filmstripDurations[videoPath] = safeDurMs;
        return true;
      }

      final fpsStr = (1.0 / stepSec).toStringAsFixed(4);
      final res = await _withFfmpegSlot(() => Process.run(ffmpeg, [
        '-y',
        '-i', videoPath,
        '-vf', 'fps=$fpsStr,scale=160:-1',
        '-q:v', '4',
        '-frames:v', '$targetFrames',
        pattern,
      ]));

      if (res.exitCode == 0) {
        final extracted = <({int ms, String path})>[];
        for (int idx = 1; idx <= targetFrames + 2; idx++) {
          final padded = idx.toString().padLeft(3, '0');
          final f = File('${thumbsDir.path}\\fs2_${safeName}_${hash}_${durTag}_$padded.jpg');
          if (f.existsSync() && f.lengthSync() > 0) {
            extracted.add((ms: ((idx - 0.5) * stepSec * 1000).round(), path: f.path));
          } else {
            break;
          }
        }
        if (extracted.isNotEmpty) {
          _filmstripFrames[videoPath] = extracted;
          _filmstripDurations[videoPath] = safeDurMs;
          return true;
        }
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      if (!completer.isCompleted) completer.complete();
      _pendingFilmstrips.remove(videoPath);
    }
  }

  /// Extracts or returns cached audio stream (m4a/aac) for a video file.
  static Future<String?> getAudioTrackPath(String videoPath) async {
    if (_audioTrackCache.containsKey(videoPath)) {
      final cached = _audioTrackCache[videoPath]!;
      if (File(cached).existsSync()) return cached;
    }

    if (_pendingAudioTracks.contains(videoPath)) return null;
    _pendingAudioTracks.add(videoPath);

    try {
      final ffmpeg = await FFmpegService.findFFmpeg();
      if (ffmpeg == null) return null;

      final tempDir = await getTemporaryDirectory();
      final audioDir = Directory('${tempDir.path}\\frameflow_audio');
      if (!audioDir.existsSync()) audioDir.createSync(recursive: true);

      final safeName = p.basenameWithoutExtension(videoPath).replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final audioPath = '${audioDir.path}\\audio_${safeName}_${videoPath.hashCode.abs()}.m4a';
      final audioFile = File(audioPath);

      if (audioFile.existsSync() && audioFile.lengthSync() > 100) {
        _audioTrackCache[videoPath] = audioPath;
        return audioPath;
      }

      // Fast lossless stream copy of the audio channel (takes ~100ms)
      final res = await Process.run(ffmpeg, [
        '-y',
        '-i', videoPath,
        '-vn',
        '-c:a', 'copy',
        audioPath,
      ]);

      if (res.exitCode == 0 && audioFile.existsSync() && audioFile.lengthSync() > 100) {
        _audioTrackCache[videoPath] = audioPath;
        return audioPath;
      }

      // Fallback: re-encode audio to AAC if direct copy failed (e.g. PCM or AC3 input)
      final resFallback = await Process.run(ffmpeg, [
        '-y',
        '-i', videoPath,
        '-vn',
        '-c:a', 'aac',
        '-b:a', '192k',
        audioPath,
      ]);

      if (resFallback.exitCode == 0 && audioFile.existsSync() && audioFile.lengthSync() > 100) {
        _audioTrackCache[videoPath] = audioPath;
        return audioPath;
      }
    } catch (_) {
    } finally {
      _pendingAudioTracks.remove(videoPath);
    }
    return null;
  }

  /// Resolves video duration (in milliseconds) using bundled ffprobe.
  static Future<int> resolveDuration(String videoPath) async {
    if (_durationCache.containsKey(videoPath)) return _durationCache[videoPath]!;
    final dur = await AudioProbeService.getAudioDurationMs(videoPath);
    if (dur > 0) {
      _durationCache[videoPath] = dur;
      return dur;
    }
    return 5000;
  }

  /// Extracts or returns cached thumbnail image for video.
  static Future<String?> getThumbnailPath(String videoPath) async {
    if (_thumbnailCache.containsKey(videoPath)) {
      final cached = _thumbnailCache[videoPath]!;
      if (File(cached).existsSync()) return cached;
    }

    if (_pendingThumbnails.contains(videoPath)) return null;
    _pendingThumbnails.add(videoPath);

    try {
      final ffmpeg = await FFmpegService.findFFmpeg();
      if (ffmpeg == null) return null;

      final tempDir = await getTemporaryDirectory();
      final thumbsDir = Directory('${tempDir.path}\\frameflow_thumbs');
      if (!thumbsDir.existsSync()) thumbsDir.createSync(recursive: true);

      final safeName = p.basenameWithoutExtension(videoPath).replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final thumbPath = '${thumbsDir.path}\\thumb_${safeName}_${videoPath.hashCode.abs()}.jpg';
      final thumbFile = File(thumbPath);

      if (thumbFile.existsSync() && thumbFile.lengthSync() > 0) {
        _thumbnailCache[videoPath] = thumbPath;
        return thumbPath;
      }

      final res = await _withFfmpegSlot(() => Process.run(ffmpeg, [
        '-y',
        '-ss', '00:00:00.25',
        '-i', videoPath,
        '-vframes', '1',
        '-vf', 'scale=640:-1',
        '-q:v', '3',
        thumbPath,
      ]));

      if (res.exitCode == 0 && thumbFile.existsSync()) {
        _thumbnailCache[videoPath] = thumbPath;
        return thumbPath;
      }
    } catch (_) {
    } finally {
      _pendingThumbnails.remove(videoPath);
    }
    return null;
  }

  /// Extracts a full-resolution PNG frame from [videoPath] at exact [timestampMs]
  /// into the user's documents directory so it persists as a normal project image.
  static Future<String?> extractFrameAtMs(String videoPath, int timestampMs) async {
    try {
      final ffmpeg = await FFmpegService.findFFmpeg();
      if (ffmpeg == null) return null;

      final docsDir = await getApplicationDocumentsDirectory();
      final snapDir = Directory('${docsDir.path}${Platform.pathSeparator}frameflow_snapshots');
      if (!snapDir.existsSync()) {
        snapDir.createSync(recursive: true);
      }

      final safeName = p.basenameWithoutExtension(videoPath).replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final outPath = '${snapDir.path}${Platform.pathSeparator}snap_${safeName}_${timestampMs}_$stamp.png';
      final secStr = (timestampMs < 0 ? 0 : timestampMs / 1000.0).toStringAsFixed(3);

      final res = await Process.run(ffmpeg, [
        '-y',
        '-ss', secStr,
        '-i', videoPath,
        '-frames:v', '1',
        outPath,
      ]);

      final outFile = File(outPath);
      if (res.exitCode == 0 && outFile.existsSync() && outFile.lengthSync() > 0) {
        return outPath;
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
