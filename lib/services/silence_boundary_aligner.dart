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

  /// Refines Whisper word starts using the PCM energy envelope while keeping
  /// Whisper's token timing as the linguistic prior. A candidate onset is only
  /// accepted close to the recognized start and inside the gap between adjacent
  /// recognized word starts, so a nearby syllable cannot pull a word across its
  /// neighbor.
  static List<AudioWordCue> refineWordStartsFromPcmBytes(
    List<AudioWordCue> words,
    Uint8List wavBytes, {
    int offsetMs = 0,
    int searchBeforeMs = 90,
    int searchAfterMs = 55,
  }) {
    if (words.isEmpty || wavBytes.length <= 44 + 320) return words;
    final pcm = ByteData.sublistView(wavBytes, 44);
    const samplesPerFrame = 160; // 10 ms at 16 kHz.
    final frameCount = pcm.lengthInBytes ~/ (samplesPerFrame * 2);
    if (frameCount < 3) return words;

    final energy = List<double>.filled(frameCount, 0);
    for (var frame = 0; frame < frameCount; frame++) {
      var sum = 0.0;
      final base = frame * samplesPerFrame;
      for (var i = 0; i < samplesPerFrame; i++) {
        final sample = pcm.getInt16((base + i) * 2, Endian.little).toDouble();
        sum += sample * sample;
      }
      energy[frame] = sqrt(sum / samplesPerFrame);
    }
    final sorted = List<double>.from(energy)..sort();
    final noise = sorted[(frameCount * 0.15).floor().clamp(0, frameCount - 1)];
    final loud = sorted[(frameCount * 0.95).floor().clamp(0, frameCount - 1)];
    if (loud < 80) return words;
    final threshold = max(70.0, max(noise * 1.8, loud * 0.025));
    final output = <AudioWordCue>[];

    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final expected = word.startMs - offsetMs;
      var low = max(0, expected - searchBeforeMs).toInt();
      var high = min(frameCount * 10 - 10, expected + searchAfterMs).toInt();
      if (i > 0) {
        low = max(low, (words[i - 1].startMs - offsetMs) + 40).toInt();
      }
      if (i + 1 < words.length) {
        high = min(high, (words[i + 1].startMs - offsetMs) - 20).toInt();
      }
      var best = -1;
      var bestScore = double.infinity;
      final firstFrame = max(1, low ~/ 10).toInt();
      final lastFrame = min(frameCount - 1, high ~/ 10).toInt();
      for (var frame = firstFrame; frame <= lastFrame; frame++) {
        final before = energy[frame - 1];
        final now = energy[frame];
        if (now < threshold || now < before * 1.12) continue;
        // Favor recognized timing, but reward a clear acoustic onset.
        final distance = (frame * 10 - expected).abs().toDouble();
        final rise = (now - before) / max(1.0, now);
        final score = distance - rise * 22;
        if (score < bestScore) {
          bestScore = score;
          best = frame;
        }
      }
      final refinedStart = best < 0 ? word.startMs : offsetMs + best * 10;
      output.add(AudioWordCue(
        text: word.text,
        startMs: min(refinedStart, word.endMs - 40).toInt(),
        endMs: word.endMs,
      ));
    }
    return output;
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

  /// Drift-aware onset anchoring for generated rows: snaps each row's start
  /// onto the real acoustic speech onset (the end of the silence that precedes
  /// it) so generated timestamps stay aligned with the audio waveform even
  /// when upstream estimates drift progressively over long recordings.
  ///
  /// Whisper-style token times accumulate error toward the end of long files,
  /// so a fixed snap window fails exactly when it is needed most. This pass
  /// tracks the running drift (the smoothed difference between accepted
  /// onsets and the original estimates) and searches for each row's onset near
  /// the drift-corrected position, always preserving transcript order:
  ///
  /// - [snapWindowMs] is the primary search radius around the corrected
  ///   position; the nearest onset inside it wins.
  /// - When nothing falls inside it, a second pass out to [maxWindowMs]
  ///   accepts the nearest onset only if it is unambiguous (at least
  ///   [ambiguityMarginMs] closer than the next candidate), so a mid-sentence
  ///   pause cannot steal a row whose true onset just moved out of range.
  /// - Rows without a confident onset keep their drift-corrected position.
  static List<GeneratedTimestampRow> anchorRowStartsToOnsets(
    List<GeneratedTimestampRow> rows,
    List<SilenceInterval> silences, {
    int snapWindowMs = 500,
    int maxWindowMs = 1600,
    int ambiguityMarginMs = 450,
  }) {
    if (rows.isEmpty || silences.isEmpty) return rows;
    final onsets = <int>[for (final s in silences) s.endMs]..sort();
    final out = <GeneratedTimestampRow>[];
    double drift = 0;
    var prevStart = -1;

    for (final row in rows) {
      final prior = row.startMs;
      final expected = (prior + drift).round();
      final upperBound = max(expected + 1, (row.endMs + drift).round());

      final candidates = <({int onset, int dist})>[];
      for (final o in onsets) {
        if (o <= prevStart) continue;
        if (o > upperBound) break;
        final d = (o - expected).abs();
        if (d <= maxWindowMs) candidates.add((onset: o, dist: d));
      }
      candidates.sort((a, b) {
        final byDist = a.dist.compareTo(b.dist);
        return byDist != 0 ? byDist : a.onset.compareTo(b.onset);
      });

      int? chosen;
      for (final c in candidates) {
        if (c.dist <= snapWindowMs) {
          chosen = c.onset;
          break;
        }
      }
      if (chosen == null && maxWindowMs > snapWindowMs && candidates.isNotEmpty) {
        final best = candidates.first;
        final second = candidates.length > 1 ? candidates[1] : null;
        if (second == null || second.dist - best.dist >= ambiguityMarginMs) {
          chosen = best.onset;
        }
      }

      int start;
      if (chosen != null) {
        start = chosen;
        drift += ((chosen - prior) - drift) * 0.35;
      } else {
        start = max(prevStart + 1, expected);
      }
      if (start <= prevStart) start = prevStart + 1;
      prevStart = start;
      out.add(GeneratedTimestampRow(
        index: row.index,
        startMs: start,
        endMs: row.endMs,
        text: row.text,
      ));
    }
    return out;
  }

  /// Wave-confirmation pass: snaps each row's start onto the exact point where
  /// the waveform leaves the noise floor and speech begins, confirming the
  /// placement against the audio itself after the drift-aware anchoring.
  ///
  /// The silence detector reports boundaries at 10 ms frame granularity using
  /// threshold logic, leaving a small residual against the visible wave. This
  /// pass removes it: for each row it scans a small window around the estimate
  /// for an acoustic rise preceded by quiet, then refines down to the first
  /// sample where the signal lifts off the floor - the point where the wave
  /// visibly "picks up" after the silence. Rows whose window shows no clear
  /// rise keep their estimate, and transcript order is always preserved.
  ///
  /// The 1 ms rule then derives from these confirmed onsets: a row ends
  /// exactly 1 ms before the next confirmed onset (endBeforeNextRowStart) and
  /// is applied 1 ms before its own onset (rangeStartOneMillisecondBefore),
  /// so assets that inherit the timestamps align perfectly with the wave.
  static List<GeneratedTimestampRow> confirmRowStartsToWaveOnsets(
    List<GeneratedTimestampRow> rows,
    Uint8List wavBytes, {
    int searchBeforeMs = 150,
    int searchAfterMs = 80,
  }) {
    if (rows.isEmpty || wavBytes.length <= 44 + 320) return rows;
    final pcm = ByteData.sublistView(wavBytes, 44);
    const samplesPerFrame = 160; // 10 ms at 16 kHz.
    final frameCount = pcm.lengthInBytes ~/ (samplesPerFrame * 2);
    if (frameCount < 3) return rows;

    final energy = List<double>.filled(frameCount, 0);
    for (var frame = 0; frame < frameCount; frame++) {
      var sum = 0.0;
      final base = frame * samplesPerFrame;
      for (var i = 0; i < samplesPerFrame; i++) {
        final sample = pcm.getInt16((base + i) * 2, Endian.little).toDouble();
        sum += sample * sample;
      }
      energy[frame] = sqrt(sum / samplesPerFrame);
    }
    final sorted = List<double>.from(energy)..sort();
    final noise = sorted[(frameCount * 0.15).floor().clamp(0, frameCount - 1)];
    final loud = sorted[(frameCount * 0.95).floor().clamp(0, frameCount - 1)];
    if (loud < 80) return rows;
    final riseThresh = max(70.0, max(noise * 1.8, loud * 0.025));
    final quietThresh = riseThresh * 0.55;
    final edgeAmp = max(50.0, noise * 1.15);

    final out = <GeneratedTimestampRow>[];
    var prevStart = -1;
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final est = row.startMs;
      final low = max(max(prevStart + 25, est - searchBeforeMs), 0);
      final high = min(
        i + 1 < rows.length ? rows[i + 1].startMs - 15 : 1 << 30,
        est + searchAfterMs,
      );
      int? onsetMs;
      if (high > low) {
        final firstFrame = max(1, low ~/ 10);
        final lastFrame = min(frameCount - 1, high ~/ 10);
        var bestFrame = -1;
        var bestDist = 1 << 30;
        for (var f = firstFrame; f <= lastFrame; f++) {
          if (energy[f] < riseThresh) continue;
          final quietBefore = (energy[f - 1] <= quietThresh) ||
              (f >= 2 && energy[f - 2] <= quietThresh);
          if (!quietBefore) continue;
          final dist = (f * 10 - est).abs();
          if (dist < bestDist) {
            bestDist = dist;
            bestFrame = f;
          }
        }
        if (bestFrame >= 0) {
          // Refine to the first sample where the signal lifts off the floor.
          final frameStart = bestFrame * samplesPerFrame;
          final scanFrom = max(0, (bestFrame - 1) * samplesPerFrame);
          final scanTo = min(pcm.lengthInBytes ~/ 2, frameStart + 80);
          var onsetSample = frameStart;
          for (var s = scanFrom; s < scanTo; s++) {
            if (pcm.getInt16(s * 2, Endian.little).abs() >= edgeAmp) {
              onsetSample = s;
              break;
            }
          }
          onsetMs = ((onsetSample * 1000) / 16000).round();
        }
      }
      int start;
      if (onsetMs != null && onsetMs >= low && onsetMs <= high) {
        start = onsetMs;
      } else {
        start = est;
      }
      if (start <= prevStart) start = prevStart + 1;
      prevStart = start;
      out.add(GeneratedTimestampRow(
        index: row.index,
        startMs: start,
        endMs: row.endMs,
        text: row.text,
      ));
    }
    return out;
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
