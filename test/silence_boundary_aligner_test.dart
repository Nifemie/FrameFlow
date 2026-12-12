import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/offline_timestamp_service.dart';
import 'package:frameflow/services/silence_boundary_aligner.dart';

Uint8List _buildTestWav({
  required int totalMs,
  required List<({int startMs, int endMs, int amplitude})> speechBursts,
  int noiseAmp = 20,
}) {
  const sampleRate = 16000;
  final totalSamples = (totalMs * sampleRate) ~/ 1000;
  final dataBytes = totalSamples * 2;
  final bytes = ByteData(44 + dataBytes);

  // Minimal valid 44-byte RIFF/WAVE header
  bytes.setUint32(0, 0x52494646, Endian.big); // RIFF
  bytes.setUint32(4, 36 + dataBytes, Endian.little);
  bytes.setUint32(8, 0x57415645, Endian.big); // WAVE
  bytes.setUint32(40, dataBytes, Endian.little);

  for (int i = 0; i < totalSamples; i++) {
    final ms = (i * 1000) ~/ sampleRate;
    int amp = noiseAmp;
    for (final b in speechBursts) {
      if (ms >= b.startMs && ms < b.endMs) {
        amp = b.amplitude;
        break;
      }
    }
    final sample = (sin(i * 0.25) * amp).round().clamp(-32767, 32767);
    bytes.setInt16(44 + i * 2, sample, Endian.little);
  }
  return bytes.buffer.asUint8List();
}

void main() {
  group('SilenceBoundaryAligner Tests', () {
    test('Detects silence intervals at 10ms precision from PCM WAV bytes', () {
      final wav = _buildTestWav(
        totalMs: 2500,
        speechBursts: [
          (startMs: 200, endMs: 900, amplitude: 6000),
          (startMs: 1400, endMs: 2200, amplitude: 6000),
        ],
      );

      final silences = SilenceBoundaryAligner.detectSilencesFromPcmBytes(wav, minSilenceMs: 100);
      expect(silences.length, equals(3));
      // Leading silence: 0..200ms
      expect(silences[0].startMs, equals(0));
      expect(silences[0].endMs, equals(200));
      // Middle silence: ~900..1400ms (with 20ms hangover tail -> 920..1400ms)
      expect(silences[1].startMs, inInclusiveRange(900, 930));
      expect(silences[1].endMs, equals(1400));
      // Trailing silence: ~2200..2500ms
      expect(silences[2].startMs, inInclusiveRange(2200, 2230));
      expect(silences[2].endMs, equals(2500));
    });

    test('Snaps trailing sentence endings back to exact speech offset before silence', () {
      final silences = <SilenceInterval>[
        (startMs: 0, endMs: 200),
        (startMs: 900, endMs: 1400),
        (startMs: 2200, endMs: 2500),
      ];

      final rows = [
        GeneratedTimestampRow(index: 1, startMs: 120, endMs: 1180, text: 'First sentence.'),
        GeneratedTimestampRow(index: 2, startMs: 1350, endMs: 2380, text: 'Second sentence.'),
      ];

      final snapped = SilenceBoundaryAligner.snapRowsToSilences(rows, silences);
      expect(snapped[0].startMs, equals(200));
      expect(snapped[0].endMs, equals(900));
      expect(snapped[1].startMs, equals(1400));
      expect(snapped[1].endMs, equals(2200));
    });

    test('Refines a recognized word start to a nearby PCM voice onset', () {
      final wav = _buildTestWav(
        totalMs: 700,
        speechBursts: [
          (startMs: 80, endMs: 170, amplitude: 6000),
          (startMs: 220, endMs: 620, amplitude: 6000),
        ],
      );
      const words = [
        AudioWordCue(text: 'First', startMs: 80, endMs: 170),
        AudioWordCue(text: 'second', startMs: 245, endMs: 600),
      ];

      final refined = SilenceBoundaryAligner.refineWordStartsFromPcmBytes(words, wav);
      expect(refined.first.startMs, equals(80));
      expect(refined[1].startMs, inInclusiveRange(220, 240));
      expect(refined[1].endMs, equals(600));
    });

    test('Aligns word cues out of silence for accurate captions', () {
      final silences = <SilenceInterval>[
        (startMs: 900, endMs: 1400),
      ];
      const words = [
        AudioWordCue(text: 'Hello', startMs: 200, endMs: 550),
        AudioWordCue(text: 'world.', startMs: 560, endMs: 1200), // drifted 300ms into silence
      ];

      final aligned = SilenceBoundaryAligner.alignWordCues(words, silences);
      expect(aligned[1].endMs, equals(900));
    });
  });
}
