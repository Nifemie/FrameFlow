import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'audio_probe_service.dart';
import 'ffmpeg_service.dart';

class VideoMetadataService {
  static final Map<String, Size> _dimensionsCache = {};
  static final Map<String, int> _durationCache = {};
  static final Map<String, String> _thumbnailCache = {};
  static final Map<String, MemoryImage> _filmstripMemoryCache = {};
  static final Map<String, List<({int ms, MemoryImage image})>> _videoTimelineFrames = {};
  static final Map<String, String> _audioTrackCache = {};
  static final Set<String> _pendingThumbnails = {};
  static final Set<String> _pendingFilmstripKeys = {};
  static final Set<String> _prewarmedVideos = {};
  static final Set<String> _pendingAudioTracks = {};
  static int _activeFfmpegJobs = 0;
  static const int _maxConcurrentFfmpegJobs = 4;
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

  static int bucketTimestampMs(int timestampMs, {int bucketSizeMs = 300}) {
    if (timestampMs <= 0) return 0;
    return (timestampMs ~/ bucketSizeMs) * bucketSizeMs;
  }

  static bool hasExactCachedFrame(String videoPath, int timestampMs) {
    final bucket = bucketTimestampMs(timestampMs);
    return _filmstripMemoryCache.containsKey('$videoPath#$bucket');
  }

  /// Returns an exact-bucket [MemoryImage] if cached, or the nearest
  /// already-extracted [MemoryImage] for [videoPath] near [timestampMs] so
  /// zooming and scrolling never flash blank frames.
  static MemoryImage? getCachedFrameImageAt(String videoPath, int timestampMs) {
    final bucket = bucketTimestampMs(timestampMs);
    final exact = _filmstripMemoryCache['$videoPath#$bucket'];
    if (exact != null) return exact;

    final list = _videoTimelineFrames[videoPath];
    if (list == null || list.isEmpty) return null;
    MemoryImage best = list.first.image;
    int bestDiff = (list.first.ms - timestampMs).abs();
    for (int i = 1; i < list.length; i++) {
      final diff = (list[i].ms - timestampMs).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = list[i].image;
      }
    }
    return best;
  }

  static void _storeMemoryFrame(String videoPath, int bucketMs, Uint8List jpegBytes) {
    final img = MemoryImage(jpegBytes);
    _filmstripMemoryCache['$videoPath#$bucketMs'] = img;
    final list = _videoTimelineFrames.putIfAbsent(videoPath, () => []);
    final existingIdx = list.indexWhere((e) => e.ms == bucketMs);
    if (existingIdx >= 0) {
      list[existingIdx] = (ms: bucketMs, image: img);
    } else {
      list.add((ms: bucketMs, image: img));
      list.sort((a, b) => a.ms.compareTo(b.ms));
    }
  }

  /// Splits concatenated MJPEG bytes from FFmpeg `image2pipe` into individual
  /// JPEG frames (`0xFFD8` .. `0xFFD9`) completely in memory (zero disk I/O).
  static List<Uint8List> _splitMjpegFrames(Uint8List bytes) {
    final frames = <Uint8List>[];
    int start = -1;
    for (int i = 0; i < bytes.length - 1; i++) {
      if (bytes[i] == 0xFF && bytes[i + 1] == 0xD8) {
        start = i;
      } else if (start >= 0 && bytes[i] == 0xFF && bytes[i + 1] == 0xD9) {
        frames.add(Uint8List.sublistView(bytes, start, i + 2));
        start = -1;
        i++;
      }
    }
    return frames;
  }

  /// Prewarms a coarse baseline of 10 frames across [durationMs] on first load
  /// so every part of the clip immediately has real scene previews.
  static Future<bool> prewarmBaselineFilmstrip(String videoPath, int durationMs) async {
    if (durationMs <= 0 || !_prewarmedVideos.add(videoPath)) return false;
    final targets = List<int>.generate(
      10,
      (i) => ((i + 0.5) * durationMs / 10).round(),
    );
    return ensureViewportFrames(videoPath, targets);
  }

  /// Extracts a single still frame at [timestampMs] into memory via `image2pipe`.
  static Future<MemoryImage?> getFrameAt(String videoPath, int timestampMs) async {
    final bucket = bucketTimestampMs(timestampMs);
    final key = '$videoPath#$bucket';

    if (_filmstripMemoryCache.containsKey(key)) {
      return _filmstripMemoryCache[key];
    }
    if (_pendingFilmstripKeys.contains(key)) return null;
    _pendingFilmstripKeys.add(key);

    try {
      final ffmpeg = await FFmpegService.findFFmpeg();
      if (ffmpeg == null) return null;

      final seekSec = (bucket / 1000.0).toStringAsFixed(3);
      final res = await _withFfmpegSlot(() => Process.run(
        ffmpeg,
        [
          '-y',
          '-noaccurate_seek',
          '-ss', seekSec,
          '-i', videoPath,
          '-vframes', '1',
          '-vf', 'scale=144:-1',
          '-f', 'image2pipe',
          '-vcodec', 'mjpeg',
          '-q:v', '4',
          'pipe:1',
        ],
        stdoutEncoding: null,
      ));

      if (res.exitCode == 0 && res.stdout is List<int>) {
        final raw = res.stdout is Uint8List
            ? res.stdout as Uint8List
            : Uint8List.fromList(res.stdout as List<int>);
        final frames = _splitMjpegFrames(raw);
        if (frames.isNotEmpty) {
          _storeMemoryFrame(videoPath, bucket, frames.first);
          return _filmstripMemoryCache[key];
        }
      }
    } catch (_) {
    } finally {
      _pendingFilmstripKeys.remove(key);
    }
    return null;
  }

  /// Extracts all missing visible filmstrip frames for [timestampsMs] in a
  /// single fast in-memory FFmpeg `image2pipe` pass when zoomed in (<= 15s span)
  /// or via parallel keyframe-fast seeks when zoomed out.
  static Future<bool> ensureViewportFrames(
    String videoPath,
    List<int> timestampsMs,
  ) async {
    if (timestampsMs.isEmpty) return false;
    final missingBuckets = <int>[];
    final seenBuckets = <int>{};
    for (final ms in timestampsMs) {
      final b = bucketTimestampMs(ms);
      if (!seenBuckets.add(b)) continue;
      final key = '$videoPath#$b';
      if (_filmstripMemoryCache.containsKey(key)) continue;
      if (_pendingFilmstripKeys.contains(key)) continue;
      missingBuckets.add(b);
    }
    if (missingBuckets.isEmpty) return false;

    missingBuckets.sort();
    final minMs = missingBuckets.first;
    final maxMs = missingBuckets.last;
    final spanMs = maxMs - minMs;

    // Fast single-process in-memory MJPEG pipe when zoomed in (<= 15s visible span)
    if (spanMs > 0 && spanMs <= 15000 && missingBuckets.length >= 3) {
      final batchKeys = missingBuckets.map((b) => '$videoPath#$b').toList();
      _pendingFilmstripKeys.addAll(batchKeys);
      try {
        final ffmpeg = await FFmpegService.findFFmpeg();
        if (ffmpeg == null) return false;

        final bSpanSec = ((maxMs - minMs) + 300) / 1000.0;
        final count = missingBuckets.length;
        final fps = (count / bSpanSec).clamp(0.5, 15.0);
        final startSec = (minMs / 1000.0).toStringAsFixed(3);
        final durSec = bSpanSec.toStringAsFixed(3);

        final res = await _withFfmpegSlot(() => Process.run(
          ffmpeg,
          [
            '-y',
            '-ss', startSec,
            '-t', durSec,
            '-i', videoPath,
            '-vf', 'fps=${fps.toStringAsFixed(3)},scale=144:-1',
            '-f', 'image2pipe',
            '-vcodec', 'mjpeg',
            '-q:v', '4',
            '-frames:v', '$count',
            'pipe:1',
          ],
          stdoutEncoding: null,
        ));

        if (res.exitCode == 0 && res.stdout is List<int>) {
          final raw = res.stdout is Uint8List
              ? res.stdout as Uint8List
              : Uint8List.fromList(res.stdout as List<int>);
          final frames = _splitMjpegFrames(raw);
          bool anyLoaded = false;
          for (int i = 0; i < frames.length && i < missingBuckets.length; i++) {
            _storeMemoryFrame(videoPath, missingBuckets[i], frames[i]);
            anyLoaded = true;
          }
          return anyLoaded;
        }
        return false;
      } catch (_) {
        return false;
      } finally {
        for (final k in batchKeys) {
          _pendingFilmstripKeys.remove(k);
        }
      }
    }

    // Zoomed-out fallback: parallel keyframe-fast memory seeks, single rebuild at end
    final results = await Future.wait(
      missingBuckets.map((b) => getFrameAt(videoPath, b)),
    );
    return results.any((p) => p != null);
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

      final res = await Process.run(ffmpeg, [
        '-y',
        '-ss', '00:00:00.25',
        '-i', videoPath,
        '-vframes', '1',
        '-vf', 'scale=640:-1',
        '-q:v', '3',
        thumbPath,
      ]);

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
