import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:fireredvad/fireredvad.dart';
import 'package:flutter/foundation.dart';

import 'silence_boundary_aligner.dart';

/// Understands the audiowave with an ML voice-activity detector (FireRed's
/// DFSMN VAD, pure Dart) and reports where speech is — so timestamps can be
/// placed from what the wave actually says, not just from energy thresholds.
///
/// Everything is optional: when the model files are missing or the VAD cannot
/// run, [detectSilenceIntervals] returns null and the caller keeps its
/// existing detectors. The app never fails because of this service.
class WaveVadService {
  static const _modelCandidates = [
    'assets/bin/fireredvad_weights.bin',
    'assets/bin/fireredvad_cmvn.json',
  ];

  /// Returns ML-detected silence intervals for the 16 kHz mono WAV [wavBytes]
  /// (44-byte header + s16le PCM), or null when the VAD is unavailable.
  static Future<List<SilenceInterval>?> detectSilenceIntervals(
    Uint8List wavBytes,
  ) async {
    try {
      if (wavBytes.length <= 44 + 3200) return null;
      final weights = await _loadWeights();
      final cmvn = await _loadCmvn();
      if (weights == null || cmvn == null) return null;

      final vad = FireRedVad.load(weights, cmvn);
      final stream = vad.createStream();

      final pcmSource = wavBytes.sublist(44);
      final pcm = Int16List.view(
        Uint8List.fromList(pcmSource).buffer,
        0,
        pcmSource.length ~/ 2,
      );

      final speechRuns = <({int startMs, int endMs})>[];
      int? openStartMs;
      const chunkSamples = 16000; // one second at a time
      for (var i = 0; i < pcm.length; i += chunkSamples) {
        final end = min(i + chunkSamples, pcm.length);
        final events = stream.processChunk(pcm.sublist(i, end));
        for (final e in events) {
          if (e.type == 'speech_start') {
            openStartMs ??= (e.startSeconds * 1000).round();
          } else if (e.type == 'speech_end') {
            final s = openStartMs ?? (e.startSeconds * 1000).round();
            final t = (e.endSeconds * 1000).round();
            if (t > s) speechRuns.add((startMs: s, endMs: t));
            openStartMs = null;
          }
        }
      }
      try {
        stream.flush();
      } catch (_) {}
      final totalMs = (pcm.length / 16).floor();
      if (openStartMs != null && totalMs > openStartMs) {
        speechRuns.add((startMs: openStartMs, endMs: totalMs));
      }
      if (speechRuns.isEmpty) return null;

      // The silence map is the complement of the speech runs: every quiet gap
      // between (and around) them.
      final silences = <SilenceInterval>[];
      var cursor = 0;
      for (final run in speechRuns) {
        if (run.startMs > cursor) {
          silences.add((startMs: cursor, endMs: run.startMs));
        }
        cursor = max(cursor, run.endMs);
      }
      if (cursor < totalMs) silences.add((startMs: cursor, endMs: totalMs));
      return silences;
    } catch (e) {
      debugPrint('FrameFlow: wave VAD unavailable ($e); keeping existing detectors.');
      return null;
    }
  }

  static Future<ByteData?> _loadWeights() =>
      _loadBytes(_modelCandidates[0], 'fireredvad_weights.bin');
  static Future<String?> _loadCmvn() async {
    final bytes = await _loadBytes(_modelCandidates[1], 'fireredvad_cmvn.json');
    if (bytes == null) return null;
    return String.fromCharCodes(bytes.buffer.asUint8List());
  }

  /// Looks for a model file next to the project, next to the executable, and
  /// inside the packaged flutter assets. Returns null when absent.
  static Future<ByteData?> _loadBytes(String assetPath, String name) async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = [
      assetPath,
      name,
      'assets\\bin\\$name',
      '$exeDir\\data\\flutter_assets\\$assetPath',
      '$exeDir\\$name',
    ];
    for (final p in candidates) {
      try {
        final f = File(p);
        if (f.existsSync()) {
          final b = await f.readAsBytes();
          return ByteData.view(b.buffer, b.offsetInBytes, b.length);
        }
      } catch (_) {}
    }
    return null;
  }
}
