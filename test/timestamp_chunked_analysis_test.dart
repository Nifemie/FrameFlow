// Chunked wave-accurate generation tests (v8): buildAnalysisChunks cuts the
// audio into contiguous chunks only at silence midpoints (or at the hard cap
// for speech with no silence), and confirmRowStartsToWaveOnsets snaps starts
// onto wave rises including phrase onsets inside continuous speech.
//
// Run: flutter test test/timestamp_chunked_analysis_test.dart

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/offline_timestamp_service.dart';
import 'package:frameflow/services/silence_boundary_aligner.dart';

/// Builds a 44-byte-header WAV (16-bit LE mono, 16 kHz) with constant
/// amplitude segments and zero silence between them.
Uint8List _synthWav(List<({int startMs, int endMs, int amplitude})> segments, int totalMs) {
  const sampleRate = 16000;
  final totalSamples = sampleRate * totalMs ~/ 1000;
  final header = <int>[
    82, 73, 70, 70, 0, 0, 0, 0, 87, 65, 86, 69, //
    102, 109, 116, 32, 16, 0, 0, 0, 1, 0, 1, 0, //
    64, 31, 0, 0, 128, 62, 0, 0, 2, 0, 16, 0, //
    100, 97, 116, 97, 0, 0, 0, 0,
  ];
  final pcm = ByteData(totalSamples * 2);
  for (final seg in segments) {
    final s = sampleRate * seg.startMs ~/ 1000;
    final e = sampleRate * seg.endMs ~/ 1000;
    for (var i = s; i < e && i < totalSamples; i++) {
      pcm.setInt16(i * 2, seg.amplitude, Endian.little);
    }
  }
  return Uint8List.fromList([...header, ...pcm.buffer.asUint8List()]);
}

GeneratedTimestampRow _row(int i, int startMs, int endMs) =>
    GeneratedTimestampRow(index: i, startMs: startMs, endMs: endMs, text: 'r$i');

void main() {
  group('buildAnalysisChunks', () {
    test('covers the timeline contiguously and cuts inside silences', () {
      final silences = [
        (startMs: 3000, endMs: 3600),
        (startMs: 7000, endMs: 7600),
        (startMs: 11000, endMs: 11600),
        (startMs: 15000, endMs: 15600),
        (startMs: 19000, endMs: 19600),
        (startMs: 23000, endMs: 23600),
        (startMs: 27000, endMs: 27600),
      ];
      final chunks = SilenceBoundaryAligner.buildAnalysisChunks(
        silences,
        30000,
        targetSpeechMs: 5000,
      );
      expect(chunks.first.startMs, 0);
      expect(chunks.last.endMs, 30000);
      expect(chunks.length, greaterThan(1));
      for (var i = 1; i < chunks.length; i++) {
        expect(chunks[i].startMs, chunks[i - 1].endMs); // contiguous
      }
      for (final cut in chunks.skip(1)) {
        final insideSilence =
            silences.any((s) => cut.startMs > s.startMs && cut.startMs < s.endMs);
        expect(insideSilence, isTrue, reason: 'cut at ${cut.startMs}');
      }
    });

    test('speech with no silence is hard-cut at the chunk cap', () {
      final chunks = SilenceBoundaryAligner.buildAnalysisChunks(
        const [],
        60000,
        targetSpeechMs: 10000,
        maxChunkMs: 45000,
      );
      expect(chunks, [
        (startMs: 0, endMs: 45000),
        (startMs: 45000, endMs: 60000),
      ]);
    });

    test('a tiny tail chunk folds into its neighbour', () {
      final chunks = SilenceBoundaryAligner.buildAnalysisChunks(
        const [
          (startMs: 3000, endMs: 3600),
          (startMs: 11000, endMs: 11600),
        ],
        12700,
        targetSpeechMs: 5000,
      );
      expect(chunks, [(startMs: 0, endMs: 12700)]);
    });

    test('short audio becomes a single chunk', () {
      final chunks = SilenceBoundaryAligner.buildAnalysisChunks(
        const [(startMs: 1000, endMs: 1500)],
        4000,
      );
      expect(chunks, [(startMs: 0, endMs: 4000)]);
    });
  });

  group('confirmRowStartsToWaveOnsets phrase onsets', () {
    test('snaps to the wave lift after a local dip inside continuous speech', () {
      // Speech 300-900, shallow dip (amp 200) 900-1020, speech 1020-1800.
      final wav = _synthWav([
        (startMs: 300, endMs: 900, amplitude: 3000),
        (startMs: 900, endMs: 1020, amplitude: 200),
        (startMs: 1020, endMs: 1800, amplitude: 3000),
      ], 2100);
      final rows = [_row(0, 1010, 1790)];
      final out = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, wav);
      expect(out[0].startMs, 1020);
    });

    test('vowel-like modulation is not a dip and keeps internal estimates', () {
      final segments = <({int startMs, int endMs, int amplitude})>[];
      for (var t = 300; t < 1800; t += 100) {
        segments.add((
          startMs: t,
          endMs: t + 100,
          amplitude: (t ~/ 100).isEven ? 3000 : 2200,
        ));
      }
      final wav = _synthWav(segments, 2100);
      final rows = [_row(0, 600, 1000), _row(1, 1010, 1790)];
      final out = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, wav);
      expect(out[0].startMs, 300); // the wave onset is the sentence start
      expect(out[1].startMs, 1010); // modulation is not a dip: estimate kept
    });
  });

  group('alignScriptToTokens wave placement (v13)', () {
    test('trailing unmatched words fill the remaining speech, not the rest of the file', () {
      // Speech bursts [500,900) and [3000,3600); the last three script words
      // are not recognized. They must fill the remaining SPEECH (3000-3600),
      // not smear evenly across 900-4200.
      final silences = [
        (startMs: 0, endMs: 500),
        (startMs: 900, endMs: 3000),
        (startMs: 3600, endMs: 4200),
      ];
      final tokens = [
        RecognizedWordToken(text: 'First', startMs: 500, endMs: 700),
        RecognizedWordToken(text: 'bit', startMs: 700, endMs: 900),
      ];
      final rows = OfflineTimestampService.alignScriptToTokens(
        scriptText: 'First bit tail words here.',
        recognizedTokens: tokens,
        granularity: TimestampGranularity.word,
        totalAudioMs: 4200,
        silences: silences,
      );
      expect(rows.map((r) => r.startMs).toList(), [500, 700, 3100, 3300, 3500]);
    });

    test('unmatched words between anchors skip the pause', () {
      // Anchors at 500 and 3000 with a 1000 ms pause at 1200-2200 in
      // between. The three unmatched words must land inside the speech
      // bursts, never inside the pause.
      final silences = [
        (startMs: 0, endMs: 500),
        (startMs: 1200, endMs: 2200),
      ];
      final tokens = [
        RecognizedWordToken(text: 'First', startMs: 500, endMs: 700),
        RecognizedWordToken(text: 'last', startMs: 3000, endMs: 3200),
      ];
      final rows = OfflineTimestampService.alignScriptToTokens(
        scriptText: 'First mid one two last.',
        recognizedTokens: tokens,
        granularity: TimestampGranularity.word,
        totalAudioMs: 3200,
        silences: silences,
      );
      expect(rows.map((r) => r.startMs).toList(), [500, 917, 2350, 2783, 3000]);
      for (final r in rows) {
        final inPause = r.startMs >= 1200 && r.startMs < 2200;
        expect(inPause, isFalse, reason: 'word ${r.text} landed in the pause');
      }
    });

    test('trailing words pack at a natural rate instead of stretching', () {
      // Speech bursts [500,900) and [3000,8000). The three trailing words
      // must pack right after the last anchor at a spoken-word rate (~400 ms
      // of speech each), not stretch across the whole 5-second tail — that
      // stretch is what made the last sentences drift late.
      final silences = [
        (startMs: 0, endMs: 500),
        (startMs: 900, endMs: 3000),
      ];
      final tokens = [
        RecognizedWordToken(text: 'First', startMs: 500, endMs: 700),
        RecognizedWordToken(text: 'bit', startMs: 700, endMs: 900),
      ];
      final rows = OfflineTimestampService.alignScriptToTokens(
        scriptText: 'First bit tail words here.',
        recognizedTokens: tokens,
        granularity: TimestampGranularity.word,
        totalAudioMs: 8000,
        silences: silences,
      );
      expect(rows.map((r) => r.startMs).toList(), [500, 700, 3200, 3600, 4000]);
      // The last word's end stays near its own speech, not at the file end.
      expect(rows[4].endMs, 4200);
    });

    test('a breath before the final word never cuts the sentence', () {
      // From the debug report: "The illness does not announce itself on their
      // payslip." — the speaker paused before "payslip." and the row used to
      // end at the breath, handing the tail word's time to the next row.
      final rows = OfflineTimestampService.sentenceRowsFromWordCues(
        scriptText: 'One two three four. Five six.',
        wordCues: [
          AudioWordCue(text: 'One', startMs: 0, endMs: 180),
          AudioWordCue(text: 'two', startMs: 200, endMs: 380),
          AudioWordCue(text: 'three', startMs: 400, endMs: 560),
          // 540 ms breath, then the sentence's last word:
          AudioWordCue(text: 'four.', startMs: 1100, endMs: 1250),
          AudioWordCue(text: 'Five', startMs: 1251, endMs: 1400),
          AudioWordCue(text: 'six.', startMs: 1420, endMs: 1560),
        ],
      );
      expect(rows.length, 2);
      // The sentence keeps its tail word: it ends at "four.", not at the breath.
      expect(rows[0].startMs, 0);
      expect(rows[0].endMs, 1250);
      // The next row starts at its own first word, never at "four.".
      expect(rows[1].startMs, 1251);
      expect(rows[1].endMs, 1560);
    });

    test('a short sentence keeps its real span instead of collapsing', () {
      // From the debug report: "Same moment." became a 4 ms row. Rows must
      // span their own words.
      final rows = OfflineTimestampService.sentenceRowsFromWordCues(
        scriptText: 'Same moment. Next words here now.',
        wordCues: [
          AudioWordCue(text: 'Same', startMs: 259067, endMs: 259380),
          AudioWordCue(text: 'moment.', startMs: 259462, endMs: 259500),
          AudioWordCue(text: 'Next', startMs: 260804, endMs: 261143),
          AudioWordCue(text: 'words', startMs: 261200, endMs: 261430),
          AudioWordCue(text: 'here', startMs: 261500, endMs: 261700),
          AudioWordCue(text: 'now.', startMs: 261800, endMs: 262100),
        ],
      );
      expect(rows.length, 2);
      expect(rows[0].startMs, 259067);
      expect(rows[0].endMs, 259500);
      expect(rows[1].startMs, 260804);
      expect(rows[1].endMs, 262100);
    });

    test('without the wave map the wall-spread interpolation is unchanged', () {
      final rows = OfflineTimestampService.alignScriptToTokens(
        scriptText: 'One two.',
        recognizedTokens: const [],
        granularity: TimestampGranularity.word,
        totalAudioMs: 4000,
      );
      expect(rows.map((r) => r.startMs).toList(), [0, 2000]);
    });
  });

  group('buildChunkWav', () {
    test('rewrites RIFF and data sizes for the slice', () {
      final wav = _synthWav([
        (startMs: 400, endMs: 1600, amplitude: 3000),
      ], 2000);
      // 1000 ms slice of 16 kHz s16le mono = 32,000 PCM bytes.
      final chunk = OfflineTimestampService.buildChunkWav(wav, 500, 1500);
      expect(chunk.length, 44 + 32000);
      int u32(int off) =>
          chunk[off] |
          (chunk[off + 1] << 8) |
          (chunk[off + 2] << 16) |
          (chunk[off + 3] << 24);
      expect(u32(4), 36 + 32000); // RIFF size
      expect(u32(40), 32000); // data size
      // Payload equals the original PCM slice.
      expect(
        chunk.sublist(44),
        wav.sublist(44 + 500 * 32, 44 + 1500 * 32),
      );
    });

    test('returns empty for slices with no usable audio', () {
      final wav = _synthWav(const [], 2000);
      expect(
        OfflineTimestampService.buildChunkWav(wav, 0, 5),
        isEmpty,
      ); // 5 ms < 10 ms
      expect(
        OfflineTimestampService.buildChunkWav(const [0], 0, 1000),
        isEmpty,
      );
    });

    test('clamps the slice to the available PCM', () {
      final wav = _synthWav(const [], 1000); // 32,000 PCM bytes
      final chunk = OfflineTimestampService.buildChunkWav(wav, 500, 99999);
      expect(chunk.length, 44 + 16000); // clamped to 500..1000 ms
    });
  });

  group('chunkPrompt', () {
    test('takes the slice of script near the chunk position', () {
      const snippet = 'abcdefghij';
      expect(
        OfflineTimestampService.chunkPrompt(snippet, 0, 5000, 10000),
        'abcde',
      );
      expect(
        OfflineTimestampService.chunkPrompt(snippet, 5000, 10000, 10000),
        'fghij',
      );
    });

    test('caps the prompt at 220 characters and trims', () {
      final snippet = 'word ' * 100; // 500 chars
      final prompt =
          OfflineTimestampService.chunkPrompt(snippet, 0, 10000, 10000);
      expect(prompt.length, lessThanOrEqualTo(220));
      expect(prompt.startsWith('word'), isTrue);
    });

    test('handles a zero-length timeline safely', () {
      expect(
        OfflineTimestampService.chunkPrompt('hello there', 0, 0, 0),
        'hello there',
      );
    });
  });

  group('matchRowsToSpeechSegments (v10 wave cross-check)', () {
    test('snaps the first row of each burst to the wave onset', () {
      final silences = [
        (startMs: 0, endMs: 500),
        (startMs: 1200, endMs: 1500),
        (startMs: 2200, endMs: 2600),
      ];
      final rows = [_row(0, 700, 1100), _row(1, 2100, 2500)];
      final out = SilenceBoundaryAligner.matchRowsToSpeechSegments(
        rows,
        silences,
        2600,
      );
      expect(out[0].startMs, 500); // burst [500, 1200]
      expect(out[1].startMs, 1500); // burst [1500, 2200]
    });

    test('keeps internal split estimates inside one burst', () {
      final silences = [
        (startMs: 0, endMs: 500),
        (startMs: 2200, endMs: 2600),
      ];
      final rows = [_row(0, 600, 1400), _row(1, 1500, 2100)];
      final out = SilenceBoundaryAligner.matchRowsToSpeechSegments(
        rows,
        silences,
        2600,
      );
      expect(out[0].startMs, 500);
      expect(out[1].startMs, 1500);
    });

    test('moves a silence estimate to the next burst onset', () {
      final silences = [
        (startMs: 0, endMs: 500),
        (startMs: 1200, endMs: 1500),
        (startMs: 2200, endMs: 2600),
      ];
      final rows = [_row(0, 700, 1100), _row(1, 1300, 2100)];
      final out = SilenceBoundaryAligner.matchRowsToSpeechSegments(
        rows,
        silences,
        2600,
      );
      expect(out[1].startMs, 1500);
    });

    test('snaps a lone far-inside estimate to the burst onset (v12: wave wins)', () {
      final silences = [
        (startMs: 0, endMs: 500),
        (startMs: 2200, endMs: 2600),
      ];
      final rows = [_row(0, 1500, 2100)];
      final out = SilenceBoundaryAligner.matchRowsToSpeechSegments(
        rows,
        silences,
        2600,
      );
      // A lone row sitting far inside a burst is a late estimate, not a
      // missing neighbour: the wave onset is the true sentence start.
      expect(out[0].startMs, 500);
    });

    test('a 2-second-late estimate snaps back to the wave onset (v12)', () {
      final silences = [
        (startMs: 0, endMs: 500),
        (startMs: 1200, endMs: 2200),
        (startMs: 3100, endMs: 3600),
      ];
      final rows = [_row(0, 600, 1100), _row(1, 2900, 3050)];
      final out = SilenceBoundaryAligner.matchRowsToSpeechSegments(
        rows,
        silences,
        3600,
      );
      expect(out[0].startMs, 500);
      expect(out[1].startMs, 2200);
    });
  });

  group('confirmRowStartsToWaveOnsets late estimates (v12)', () {
    test('a late sentence start snaps back to the wave onset', () {
      final wav = _synthWav([
        (startMs: 500, endMs: 1200, amplitude: 3000),
        (startMs: 2200, endMs: 3100, amplitude: 3000),
      ], 3600);
      final rows = [_row(0, 600, 1100), _row(1, 2850, 3050)];
      final out = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, wav);
      expect(out[0].startMs, 500);
      expect(out[1].startMs, 2200);
    });
  });

  group('confirmRowEndsToWaveOffsets (v10 wave ends)', () {
    test('end stops where the wave goes quiet', () {
      final wav = _synthWav([
        (startMs: 500, endMs: 1200, amplitude: 3000),
        (startMs: 1500, endMs: 2200, amplitude: 3000),
      ], 2600);
      final rows = [_row(0, 500, 1700), _row(1, 1500, 2300)];
      final out = SilenceBoundaryAligner.confirmRowEndsToWaveOffsets(rows, wav);
      expect(out[0].endMs, 1200);
      expect(out[1].endMs, 2200);
    });

    test('split rows end at the dip, not glued to the next start', () {
      final wav = _synthWav([
        (startMs: 500, endMs: 1020, amplitude: 3000),
        (startMs: 1100, endMs: 1800, amplitude: 3000),
      ], 2100);
      final rows = [_row(0, 500, 1090), _row(1, 1105, 1900)];
      final out = SilenceBoundaryAligner.confirmRowEndsToWaveOffsets(rows, wav);
      expect(out[0].endMs, 1020);
      expect(out[1].endMs, 1800);
    });
  });

  group('normalizeTimestampRows keeps wave ends (v10 clamp, not glue)', () {
    test('a detected end survives when the next row is far away', () {
      final rows = [
        _row(0, 1000, 1400),
        _row(1, 3400, 3900),
      ];
      final out = OfflineTimestampService.normalizeTimestampRows(rows);
      expect(out[0].endMs, 1400);
      expect(out[1].endMs, 3900);
    });

    test('overlapping ends are clamped 1 ms before the next start', () {
      final rows = [
        _row(0, 1000, 2300),
        _row(1, 2100, 2500),
      ];
      final out = OfflineTimestampService.normalizeTimestampRows(rows);
      expect(out[0].endMs, 2099);
      expect(out[1].endMs, 2500);
    });
  });
}
