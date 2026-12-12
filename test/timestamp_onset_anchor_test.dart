import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/offline_timestamp_service.dart';
import 'package:frameflow/services/silence_boundary_aligner.dart';

void main() {
  group('Drift-aware onset anchoring for image timestamps', () {
    test('lands every sentence start exactly on the wave onset despite progressive drift',
        () {
      const rowCount = 12;
      final onsets = [for (var i = 0; i < rowCount; i++) 2000 + 4000 * i];
      final silences = [
        for (final o in onsets) (startMs: o - 350, endMs: o),
      ];
      // Upstream estimates drift 45 ms later per row (0 .. 495 ms total),
      // which outgrows the old fixed 400 ms snap window.
      final rows = [
        for (var i = 0; i < rowCount; i++)
          GeneratedTimestampRow(
            index: i + 1,
            startMs: onsets[i] + i * 45,
            endMs: onsets[i] + 3600,
            text: 'Line ${i + 1}.',
          ),
      ];

      final anchored =
          SilenceBoundaryAligner.anchorRowStartsToOnsets(rows, silences);

      for (var i = 0; i < rowCount; i++) {
        expect(anchored[i].startMs, onsets[i],
            reason: 'Row ${i + 1} must start on its waveform onset.');
        // The 1 ms rule stays exact on top of the anchored onset.
        expect(
          OfflineTimestampService.rangeStartOneMillisecondBefore(anchored[i]),
          onsets[i] - 1,
        );
        if (i + 1 < rowCount) {
          expect(
            OfflineTimestampService.endBeforeNextRowStart(anchored, i),
            onsets[i + 1] - 1,
          );
        }
      }
    });

    test('keeps transcript order when only one onset serves two rows', () {
      final rows = [
        GeneratedTimestampRow(index: 1, startMs: 2010, endMs: 3900, text: 'One.'),
        GeneratedTimestampRow(index: 2, startMs: 2050, endMs: 3950, text: 'Two.'),
      ];
      final silences = [(startMs: 1650, endMs: 2000)];

      final anchored =
          SilenceBoundaryAligner.anchorRowStartsToOnsets(rows, silences);

      expect(anchored[0].startMs, 2000);
      expect(anchored[1].startMs, 2047, reason: 'Drift-corrected fallback.');
      expect(anchored[0].startMs, lessThan(anchored[1].startMs));
    });

    test('holds the estimate when no onset is nearby', () {
      final rows = [
        GeneratedTimestampRow(index: 1, startMs: 50000, endMs: 53000, text: 'Far.'),
      ];
      final silences = [(startMs: 0, endMs: 100)];

      final anchored =
          SilenceBoundaryAligner.anchorRowStartsToOnsets(rows, silences);
      expect(anchored[0].startMs, 50000);
    });

    test('stays onset-exact across a full 147-image project with 875 ms of drift',
        () {
      const rowCount = 147;
      final onsets = [for (var i = 0; i < rowCount; i++) 2000 + 4200 * i];
      final silences = [
        for (final o in onsets) (startMs: o - 300, endMs: o),
      ];
      // Drift grows to ~875 ms by the last image - far beyond the old fixed
      // 400 ms snap window that failed near the end of the project.
      final rows = [
        for (var i = 0; i < rowCount; i++)
          GeneratedTimestampRow(
            index: i + 1,
            startMs: onsets[i] + i * 6,
            endMs: onsets[i] + 3900,
            text: 'Line ${i + 1}.',
          ),
      ];

      final anchored =
          SilenceBoundaryAligner.anchorRowStartsToOnsets(rows, silences);

      for (var i = 0; i < rowCount; i++) {
        expect(anchored[i].startMs, onsets[i],
            reason: 'Image ${i + 1} must start on its waveform onset.');
      }
    });

    test('rejects ambiguous far onsets but accepts an unambiguous one', () {
      final ambiguous = SilenceBoundaryAligner.anchorRowStartsToOnsets([
        GeneratedTimestampRow(index: 1, startMs: 10000, endMs: 12000, text: 'Hmm.'),
      ], [
        (startMs: 8450, endMs: 8800),
        (startMs: 8650, endMs: 9000),
      ]);
      expect(ambiguous[0].startMs, 10000);

      final clear = SilenceBoundaryAligner.anchorRowStartsToOnsets([
        GeneratedTimestampRow(index: 1, startMs: 10000, endMs: 12000, text: 'Ah.'),
      ], [
        (startMs: 8450, endMs: 8800),
      ]);
      expect(clear[0].startMs, 8800);
    });

    test('nudges word starts onto nearby onsets without moving mid-speech words',
        () {
      final rows = [
        GeneratedTimestampRow(index: 1, startMs: 985, endMs: 1250, text: 'First'),
        GeneratedTimestampRow(index: 2, startMs: 1600, endMs: 2100, text: 'second'),
      ];
      final silences = [
        (startMs: 600, endMs: 1000),
        (startMs: 2150, endMs: 2400),
      ];

      final anchored = SilenceBoundaryAligner.anchorRowStartsToOnsets(
        rows,
        silences,
        snapWindowMs: 80,
        maxWindowMs: 80,
      );

      expect(anchored[0].startMs, 1000, reason: '15 ms nudge onto the onset.');
      expect(anchored[1].startMs, 1605,
          reason: 'Mid-speech word keeps only the tracked drift.');
    });
  });

  group('DTW token timing', () {
    test('re-anchors drifted heuristic offsets onto the DTW moment', () {
      final tokens = OfflineTimestampService.parseWhisperJsonTokens({
        'transcription': [
          {
            'tokens': [
              {
                'text': ' Hello',
                'offsets': {'from': 10000, 'to': 10400},
                't_dtw': 950,
              },
              {
                'text': ' world',
                'offsets': {'from': 10500, 'to': 10900},
                't_dtw': 1010,
              },
            ],
          },
        ],
      });

      expect(tokens.length, 2);
      expect(tokens[0].text, 'Hello');
      expect(tokens[0].startMs, 9500,
          reason: '950 * 10 ms; the offsets were 500 ms late.');
      expect(tokens[0].endMs, 9900,
          reason: 'The original 400 ms span is preserved.');
      expect(tokens[1].startMs, 10100);
      expect(tokens[1].endMs, 10500);
    });

    test('keeps heuristic offsets when no DTW moment is available', () {
      final tokens = OfflineTimestampService.parseWhisperJsonTokens({
        'transcription': [
          {
            'tokens': [
              {
                'text': ' Hi',
                'offsets': {'from': 1000, 'to': 1300},
              },
            ],
          },
        ],
      });

      expect(tokens.length, 1);
      expect(tokens[0].startMs, 1000);
      expect(tokens[0].endMs, 1300);
    });

    test('expands the token span when DTW sits inside the heuristic range', () {
      final tokens = OfflineTimestampService.parseWhisperJsonTokens({
        'transcription': [
          {
            'tokens': [
              {
                'text': ' Hi',
                'offsets': {'from': 1000, 'to': 1300},
                't_dtw': 115,
              },
            ],
          },
        ],
      });

      expect(tokens[0].startMs, 1000);
      expect(tokens[0].endMs, 1300);
    });
  });

  group('Sentence rows rebuilt from anchored cues', () {
    test('keep sentence starts on the waveform onsets', () {
      final wordRows = [
        GeneratedTimestampRow(index: 1, startMs: 990, endMs: 1250, text: 'One'),
        GeneratedTimestampRow(index: 2, startMs: 1300, endMs: 1800, text: 'two.'),
        GeneratedTimestampRow(index: 3, startMs: 5040, endMs: 5400, text: 'Three'),
        GeneratedTimestampRow(index: 4, startMs: 5450, endMs: 5900, text: 'four.'),
      ];
      final silences = [
        (startMs: 650, endMs: 1000),
        (startMs: 4700, endMs: 5000),
      ];

      final anchored = SilenceBoundaryAligner.anchorRowStartsToOnsets(
        wordRows,
        silences,
        snapWindowMs: 80,
        maxWindowMs: 80,
      );
      final cues = [
        for (final r in anchored)
          AudioWordCue(text: r.text, startMs: r.startMs, endMs: r.endMs),
      ];
      final sentenceRows = OfflineTimestampService.sentenceRowsFromWordCues(
        scriptText: 'One two. Three four.',
        wordCues: cues,
      );

      expect(sentenceRows.length, 2);
      expect(sentenceRows[0].startMs, 1000);
      expect(sentenceRows[1].startMs, 5000);
    });
  });
}
