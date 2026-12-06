import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../models/audio_clip_item.dart';
import 'offline_timestamp_service.dart';

typedef SilenceInterval = ({int startMs, int endMs});

/// 10ms-resolution adaptive PCM speech/silence boundary detector and aligner.
///
/// Computes an adaptive noise floor from the audio's quietest frames and a
/// dual-threshold (onset + hangover) RMS energy envelope so sentence endings
/// and caption boundaries snap tightly to real acoustic speech offsets before
/// silence, without clipping soft trailing consonants or lingering into silence.
class SilenceBoundaryAligner {
  static const int _sampleRate = 16000;
  static const int _windowMs = 10;
  static const int _samplesPerWin = (_sampleRate * _windowMs) ~/ 1000; // 160

  /// Analyzes a 16kHz 16-bit mono PCM WAV file and returns detected silence
  /// intervals in milliseconds (offset by [offsetMs]).
  static Future<List<SilenceInterval>> detectSilencesFromWav(
    String wavPath, {
    int minSilenceMs = 100,
    int offsetMs = 0,
  }) async {
    try {
      final bytes = await File(wavPath).readAsBytes();
      return detectSilencesFromPcmBytes(
        bytes,
        minSilenceMs: minSilenceMs,
        offsetMs: offsetMs,
      );
    } catch (_) {
      return const [];
    }
  }

  /// Pure synchronous detector operating on raw WAV bytes (44-byte header +
  /// 16-bit little-endian mono PCM at 16kHz).
  static List<SilenceInterval> detectSilencesFromPcmBytes(
    Uint8List wavBytes, {
    int minSilenceMs = 100,
    int offsetMs = 0,
  }) {
    if (wavBytes.length <= 44 + _samplesPerWin * 2) return const [];
    final pcm = ByteData.sublistView(wavBytes, 44);
    final totalSamples = pcm.lengthInBytes ~/ 2;
    final winCount = totalSamples ~/ _samplesPerWin;
    if (winCount < 4) return const [];

    final rms = List<double>.filled(winCount, 0.0);
    for (int w = 0; w < winCount; w++) {
      double sumSq = 0.0;
      final base = w * _samplesPerWin;
      for (int s = 0; s < _samplesPerWin; s++) {
        final v = pcm.getInt16((base + s) * 2, Endian.little).toDouble();
        sumSq += v * v;
      }
      rms[w] = sqrt(sumSq / _samplesPerWin);
    }

    final sorted = List<double>.from(rms)..sort();
    final noiseFloor = sorted[(winCount * 0.15).floor().clamp(0, winCount - 1)];
    final speech95 = sorted[(winCount * 0.95).floor().clamp(0, winCount - 1)];
    if (speech95 < 80.0) return const [];

    // Onset threshold to enter speech, lower hangover threshold to preserve
    // soft trailing consonants before silence.
    final onsetThresh = max(noiseFloor * 2.5, max(100.0, speech95 * 0.045));
    final hangoverThresh = max(noiseFloor * 1.8, onsetThresh * 0.65);

    final isSpeech = List<bool>.filled(winCount, false);
    bool inSpeech = false;
    int hangoverLeft = 0;
    const int maxHangoverWindows = 2; // 20ms soft-consonant tail

    for (int w = 0; w < winCount; w++) {
      final e = rms[w];
      if (!inSpeech) {
        if (e >= onsetThresh) {
          inSpeech = true;
          hangoverLeft = maxHangoverWindows;
          isSpeech[w] = true;
        }
      } else {
        if (e >= hangoverThresh) {
          hangoverLeft = maxHangoverWindows;
          isSpeech[w] = true;
        } else if (hangoverLeft > 0) {
          hangoverLeft--;
          isSpeech[w] = true;
        } else {
          inSpeech = false;
        }
      }
    }

    final minQuietWins = max(1, (minSilenceMs / _windowMs).ceil());
    final silences = <SilenceInterval>[];
    int? quietStartWin;

    for (int w = 0; w < winCount; w++) {
      if (!isSpeech[w]) {
        quietStartWin ??= w;
      } else if (quietStartWin != null) {
        if (w - quietStartWin >= minQuietWins) {
          silences.add((
            startMs: offsetMs + quietStartWin * _windowMs,
            endMs: offsetMs + w * _windowMs,
          ));
        }
        quietStartWin = null;
      }
    }
    if (quietStartWin != null && winCount - quietStartWin >= minQuietWins) {
      silences.add((
        startMs: offsetMs + quietStartWin * _windowMs,
        endMs: offsetMs + winCount * _windowMs,
      ));
    }

    return silences;
  }

  /// Merges two silence interval lists (e.g. 10ms PCM + FFmpeg silencedetect)
  /// into sorted, non-overlapping intervals.
  static List<SilenceInterval> mergeSilences(
    List<SilenceInterval> a,
    List<SilenceInterval> b,
  ) {
    final all = <SilenceInterval>[...a, ...b]
      ..sort((x, y) => x.startMs.compareTo(y.startMs));
    if (all.isEmpty) return const [];

    final merged = <SilenceInterval>[all.first];
    for (int i = 1; i < all.length; i++) {
      final cur = all[i];
      final last = merged.last;
      if (cur.startMs <= last.endMs + 20) {
        merged[merged.length - 1] = (
          startMs: last.startMs,
          endMs: max(last.endMs, cur.endMs),
        );
      } else {
        merged.add(cur);
      }
    }
    return merged;
  }

  /// Snaps word cues to real acoustic speech boundaries in [silences],
  /// ensuring words never sit inside silence and phrase-ending words align
  /// accurately to the silence start.
  static List<AudioWordCue> alignWordCues(
    List<AudioWordCue> words,
    List<SilenceInterval> silences,
  ) {
    if (words.isEmpty || silences.isEmpty) return words;

    final asRows = [
      for (int i = 0; i < words.length; i++)
        GeneratedTimestampRow(
          index: i + 1,
          startMs: words[i].startMs,
          endMs: words[i].endMs,
          text: words[i].text,
        ),
    ];

    final snapped = snapRowsToSilences(
      asRows,
      silences,
      endSnapWindowMs: 320,
      startSnapWindowMs: 220,
    );

    return [
      for (int i = 0; i < words.length; i++)
        AudioWordCue(
          text: words[i].text,
          startMs: snapped[i].startMs,
          endMs: snapped[i].endMs,
        ),
    ];
  }

  /// Snaps [rows] (sentences or words) to acoustic [silences] so:
  /// - No row starts or ends inside a silent region.
  /// - Sentence/word endings snap to the exact silence start (`s.startMs`)
  ///   within [endSnapWindowMs] (pulling back trailing silence AND extending
  ///   slightly clipped soft consonants up to where silence begins).
  static List<GeneratedTimestampRow> snapRowsToSilences(
    List<GeneratedTimestampRow> rows,
    List<SilenceInterval> silences, {
    int endSnapWindowMs = 650,
    int startSnapWindowMs = 400,
  }) {
    if (rows.isEmpty || silences.isEmpty) return rows;

    SilenceInterval? containingSilence(int ms) {
      for (final s in silences) {
        if (ms >= s.startMs && ms < s.endMs) return s;
      }
      return null;
    }

    for (int i = 0; i < rows.length; i++) {
      final r = rows[i];

      // 1. If the entire row sits inside a silence, push it to the nearest speech edge
      for (final s in silences) {
        if (r.startMs >= s.startMs && r.endMs <= s.endMs) {
          final distToEnd = s.endMs - r.startMs;
          final distToStart = r.endMs - s.startMs;
          final dur = max(80, r.endMs - r.startMs);
          if (distToEnd <= distToStart || (i > 0 && rows[i - 1].endMs >= s.startMs)) {
            r.startMs = s.endMs;
            r.endMs = s.endMs + dur;
          } else {
            r.endMs = s.startMs;
            r.startMs = max(0, s.startMs - dur);
          }
          break;
        }
      }

      // 2. Snap startMs out of silence or to nearby silence end
      final startSil = containingSilence(r.startMs);
      if (startSil != null && startSil.endMs < r.endMs - 40) {
        r.startMs = startSil.endMs;
      } else {
        int? bestStart;
        int bestDist = startSnapWindowMs + 1;
        final minStart = i > 0 ? rows[i - 1].endMs : 0;
        for (final s in silences) {
          final d = (r.startMs - s.endMs).abs();
          if (d <= startSnapWindowMs &&
              d < bestDist &&
              s.endMs >= minStart &&
              s.endMs < r.endMs - 50) {
            bestDist = d;
            bestStart = s.endMs;
          }
        }
        if (bestStart != null) {
          r.startMs = bestStart;
        }
      }

      // 3. Snap endMs out of silence or to the nearest silence start (speech offset)
      final endSil = containingSilence(r.endMs);
      if (endSil != null && endSil.startMs > r.startMs + 50) {
        r.endMs = endSil.startMs;
      } else {
        final nextStart = (i + 1 < rows.length) ? rows[i + 1].startMs : null;
        int? bestEnd;
        int bestDist = endSnapWindowMs + 1;
        for (final s in silences) {
          if (s.startMs <= r.startMs + 50) continue;
          if (nextStart != null && s.startMs > nextStart + 180) continue;
          final d = (r.endMs - s.startMs).abs();
          // Only pull forward up to 220ms into speech-to-silence gap,
          // or pull back up to endSnapWindowMs out of silence.
          final allowed = s.startMs >= r.endMs ? (s.startMs - r.endMs <= 220) : (r.endMs - s.startMs <= endSnapWindowMs);
          if (allowed && d < bestDist) {
            bestDist = d;
            bestEnd = s.startMs;
          }
        }
        if (bestEnd != null) {
          r.endMs = bestEnd;
        }
      }

      // 4. Preserve monotonicity without landing inside a silence
      if (i > 0 && r.startMs < rows[i - 1].endMs) {
        r.startMs = rows[i - 1].endMs;
        final curSil = containingSilence(r.startMs);
        if (curSil != null) {
          r.startMs = curSil.endMs;
        }
      }
      if (r.endMs <= r.startMs) {
        r.endMs = r.startMs + 80;
      }
    }

    return rows;
  }
}
