import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/core/utils/time_parser.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/offline_timestamp_service.dart';

void main() {
  group('Timestamp end boundary', () {
    test('extends through silence to one millisecond before the next row', () {
      final rows = [
        GeneratedTimestampRow(index: 1, startMs: 1000, endMs: 1400, text: 'First.'),
        GeneratedTimestampRow(index: 2, startMs: 3400, endMs: 3900, text: 'Second.'),
      ];

      final endMs = OfflineTimestampService.endBeforeNextRowStart(rows, 0);
      expect(endMs, 3399);
      expect(TimeParser.formatMilliseconds(endMs), '00:03.399');
      expect(rows[0].endMs, 1400, reason: 'Keep the detected speech end unchanged.');
    });

    test('clamps an overlapping row to one millisecond before the next start', () {
      final rows = [
        GeneratedTimestampRow(index: 1, startMs: 1000, endMs: 2600, text: 'First.'),
        GeneratedTimestampRow(index: 2, startMs: 2200, endMs: 2800, text: 'Second.'),
      ];

      expect(OfflineTimestampService.endBeforeNextRowStart(rows, 0), 2199);
    });

    test('starts each range one millisecond before speech, clamped at zero', () {
      expect(
        OfflineTimestampService.rangeStartOneMillisecondBefore(
          GeneratedTimestampRow(index: 1, startMs: 1000, endMs: 1500, text: 'First.'),
        ),
        999,
      );
      expect(
        OfflineTimestampService.rangeStartOneMillisecondBefore(
          GeneratedTimestampRow(index: 1, startMs: 0, endMs: 500, text: 'First.'),
        ),
        0,
      );
    });

    test('normalizes late out-of-order rows to strict transcript order', () {
      final rawRows = [
        GeneratedTimestampRow(index: 1, startMs: 1000, endMs: 2300, text: 'Earlier.'),
        GeneratedTimestampRow(index: 2, startMs: 2100, endMs: 2500, text: 'Later.'),
        GeneratedTimestampRow(index: 3, startMs: 2050, endMs: 2700, text: 'Tail one.'),
        GeneratedTimestampRow(index: 4, startMs: 2040, endMs: 2800, text: 'Tail two.'),
      ];

      final rows = OfflineTimestampService.normalizeTimestampRows(rawRows);

      expect(rows.map((row) => row.startMs).toList(), [1000, 2100, 2101, 2102]);
      for (var i = 0; i < rows.length - 1; i++) {
        expect(rows[i].endMs, rows[i + 1].startMs - 1);
        expect(rows[i].endMs, lessThan(rows[i + 1].startMs));
      }
      expect(
        OfflineTimestampService.rangeStartOneMillisecondBefore(rows[2]),
        2100,
      );
    });

    test('formats beginning and range boundaries at full millisecond precision', () {
      final row = GeneratedTimestampRow(
        index: 1,
        startMs: 1000,
        endMs: 2199,
        text: 'Line.',
      );

      expect(row.formatTimestamp(TimestampFormatMode.beginningOnly), '00:00.999');
      expect(row.formatTimestamp(TimestampFormatMode.endingOnly), '00:02.199');
      expect(row.formatTimestamp(TimestampFormatMode.both), '00:00.999 - 00:02.199');
    });

    test('normalizes late word-cue overlaps without removing natural pauses', () {
      final cues = OfflineTimestampService.normalizeAudioWordCues([
        AudioWordCue(text: 'One', startMs: 1000, endMs: 1500),
        AudioWordCue(text: 'two', startMs: 1400, endMs: 1700),
        AudioWordCue(text: 'three', startMs: 1350, endMs: 1900),
        AudioWordCue(text: 'pause', startMs: 2500, endMs: 2600),
      ]);

      expect(cues.map((cue) => cue.startMs).toList(), [1000, 1400, 1401, 2500]);
      expect(cues[0].endMs, 1399, reason: 'Clip overlapping word tails before the next start.');
      expect(cues[1].endMs, 1400);
      expect(cues[2].endMs, 1900);
      expect(cues[3].startMs - cues[2].endMs, 600, reason: 'Keep the natural pause.');
    });

    test('ends the final row exactly at the selected audio clip end when applying', () {
      final rows = [
        GeneratedTimestampRow(index: 1, startMs: 1000, endMs: 1657, text: 'Only row.'),
      ];

      expect(
        OfflineTimestampService.endBeforeNextRowStart(rows, 0, audioDurationMs: 1123000),
        1123000,
      );
      expect(OfflineTimestampService.endBeforeNextRowStart(rows, 0), 1657);
    });
  });
}
