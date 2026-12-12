// Wave-confirmation pass tests (v6): confirmRowStartsToWaveOnsets must land
// row starts on the exact point where the wave picks up after a silence, so
// the 1 ms chain (row ends at the next onset minus 1 ms; assets apply 1 ms
// before their onset) aligns perfectly with the audio wave.
//
// Run: flutter test test/timestamp_wave_confirmation_test.dart

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/services/offline_timestamp_service.dart';
import 'package:frameflow/services/silence_boundary_aligner.dart';

/// Builds a 44-byte-header WAV (16-bit LE mono, 16 kHz) with constant-amplitude
/// speech bursts and zero silence between them, so onsets are sample-exact.
Uint8List _synthWav(List<(int, int)> speechSegments, int totalMs) {
  const sampleRate = 16000;
  final totalSamples = sampleRate * totalMs ~/ 1000;
  final header = <int>[
    82, 73, 70, 70, 0, 0, 0, 0, 87, 65, 86, 69, //
    102, 109, 116, 32, 16, 0, 0, 0, 1, 0, 1, 0, //
    64, 31, 0, 0, 128, 62, 0, 0, 2, 0, 16, 0, //
    100, 97, 116, 97, 0, 0, 0, 0,
  ];
  final pcm = ByteData(totalSamples * 2);
  for (final seg in speechSegments) {
    final s = sampleRate * seg.$1 ~/ 1000;
    final e = sampleRate * seg.$2 ~/ 1000;
    for (var i = s; i < e && i < totalSamples; i++) {
      pcm.setInt16(i * 2, 3000, Endian.little);
    }
  }
  return Uint8List.fromList([...header, ...pcm.buffer.asUint8List()]);
}

GeneratedTimestampRow _row(int i, int startMs, int endMs) =>
    GeneratedTimestampRow(index: i, startMs: startMs, endMs: endMs, text: 'r$i');

void main() {
  group('confirmRowStartsToWaveOnsets', () {
    test('snaps row starts onto the wave rise after each silence', () {
      final wav = _synthWav([(500, 1200), (1500, 2200), (2500, 3200)], 3600);
      final rows = [_row(0, 512, 1190), _row(1, 1487, 2190), _row(2, 2523, 3190)];
      final out = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, wav);
      // Onsets are sample-exact in the synth: 500/1500/2500 ms.
      expect(out[0].startMs, 500);
      expect(out[1].startMs, 1500);
      expect(out[2].startMs, 2500);
    });

    test('the 1 ms chain derives from the confirmed onsets', () {
      final wav = _synthWav([(500, 1200), (1500, 2200), (2500, 3200)], 3600);
      final rows = [_row(0, 512, 1190), _row(1, 1487, 2190), _row(2, 2523, 3190)];
      final out = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, wav);
      // The current sentence ends exactly 1 ms before the wave picks up again.
      expect(OfflineTimestampService.endBeforeNextRowStart(out, 0), 1499);
      expect(OfflineTimestampService.endBeforeNextRowStart(out, 1), 2499);
      // The next sentence picks up at the onset; assets apply 1 ms before it.
      expect(OfflineTimestampService.rangeStartOneMillisecondBefore(out[1]), 1499);
      expect(OfflineTimestampService.rangeStartOneMillisecondBefore(out[2]), 2499);
    });

    test('mid-burst words (no quiet before them) keep their start', () {
      final wav = _synthWav([(500, 1200)], 1600);
      // Second row starts mid-speech: no rise after silence near 800 ms.
      final rows = [_row(0, 505, 790), _row(1, 800, 1190)];
      final out = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, wav);
      expect(out[0].startMs, 500);
      expect(out[1].startMs, 800);
    });

    test('colliding estimates cannot steal an onset or reorder rows', () {
      final wav = _synthWav([(500, 1200), (1500, 2200)], 2600);
      final rows = [_row(0, 512, 520), _row(1, 530, 1490), _row(2, 1520, 2190)];
      final out = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, wav);
      expect(out[0].startMs, 500);
      // No confirmed rise inside the bounded window of this row.
      expect(out[1].startMs, 530);
      expect(out[2].startMs, 1500);
      for (var i = 1; i < out.length; i++) {
        expect(out[i].startMs, greaterThan(out[i - 1].startMs));
      }
    });

    test('rows are unchanged when the wave shows no clear rise', () {
      final wav = _synthWav([], 1200); // Silence only.
      final rows = [_row(0, 120, 600), _row(1, 620, 1190)];
      final out = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, wav);
      expect(out[0].startMs, 120);
      expect(out[1].startMs, 620);
    });

    test('a missing or truncated wav leaves rows unchanged', () {
      final rows = [_row(0, 100, 600), _row(1, 620, 1190)];
      final out =
          SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(rows, Uint8List(0));
      expect(out[0].startMs, 100);
      expect(out[1].startMs, 620);
    });
  });
}
