import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/offline_timestamp_service.dart';
import 'package:frameflow/services/sentence_segmentation_service.dart';
import 'package:frameflow/services/timestamp_customise_service.dart';

void main() {
  group('SentenceSegmentationService', () {
    test(
      'splits on sentence punctuation, including lowercase starts and quotes',
      () {
        expect(
          SentenceSegmentationService.splitSentences(
            'First sentence. second sentence! “Third?”',
          ),
          ['First sentence.', 'second sentence!', '“Third?”'],
        );
      },
    );

    test(
      'does not split decimals, titles, initials, or e.g./i.e. abbreviations',
      () {
        expect(
          SentenceSegmentationService.splitSentences(
            'Dr. J. R. R. Smith paid 3.14 dollars, e.g. for a book. It worked.',
          ),
          [
            'Dr. J. R. R. Smith paid 3.14 dollars, e.g. for a book.',
            'It worked.',
          ],
        );
      },
    );

    test('splits after Washington D C. before the next capitalized sentence', () {
      expect(
        SentenceSegmentationService.splitSentences(
          'So let us look at a different group, in Washington D C. Researchers interviewed one hundred and eighty-six independent dealers.',
        ),
        [
          'So let us look at a different group, in Washington D C.',
          'Researchers interviewed one hundred and eighty-six independent dealers.',
        ],
      );
    });

    test('splits after dotted Washington D.C. before a capitalized sentence', () {
      expect(
        SentenceSegmentationService.splitSentences(
          'The files were sent to Washington D.C. Researchers interviewed one hundred and eighty-six independent dealers.',
        ),
        [
          'The files were sent to Washington D.C.',
          'Researchers interviewed one hundred and eighty-six independent dealers.',
        ],
      );
    });

    test(
      'v31: a dotted abbreviation splits only before a capital-letter word',
      () {
        // Rule 1: capital after the abbreviation -> new sentence at People.
        expect(
          SentenceSegmentationService.splitSentences(
            'They live in the U.S. People eat fish there.',
          ),
          ['They live in the U.S.', 'People eat fish there.'],
        );
        // Rule 2: small letter after the abbreviation -> one sentence.
        expect(
          SentenceSegmentationService.splitSentences(
            'They live in the U.S. people eat fish there.',
          ),
          ['They live in the U.S. people eat fish there.'],
        );
        // Rule 3: the sentence after the abbreviation's full stop always
        // starts with a capital-letter word - U.S.A. behaves the same way.
        expect(
          SentenceSegmentationService.splitSentences(
            'The team left the U.S.A. They agreed on it.',
          ),
          ['The team left the U.S.A.', 'They agreed on it.'],
        );
        expect(
          SentenceSegmentationService.splitSentences(
            'The team left the U.S.A. they agreed on it.',
          ),
          ['The team left the U.S.A. they agreed on it.'],
        );
      },
    );

    test(
      'treats explicit line breaks as author-provided sentence boundaries',
      () {
        expect(
          SentenceSegmentationService.splitSentences('First line\nSecond line'),
          ['First line', 'Second line'],
        );
      },
    );

    test(
      'customise starts with one exact line for every generated sentence row',
      () {
        final script = List.generate(
          50,
          (i) => 'This is sentence ${i + 1}.',
        ).join(' ');
        final tokens = script.split(RegExp(r'\s+'));
        final cues = [
          for (var i = 0; i < tokens.length; i++)
            AudioWordCue(
              text: tokens[i],
              startMs: i * 100,
              endMs: (i + 1) * 100,
            ),
        ];
        final sentenceRows = OfflineTimestampService.sentenceRowsFromWordCues(
          scriptText: script,
          wordCues: cues,
        );
        final lines = TimestampCustomiseService.buildInitialLines(
          cues,
          existingRows: sentenceRows,
        );

        expect(sentenceRows, hasLength(50));
        expect(lines, hasLength(50));
        expect(
          lines.map((line) => line.text).toList(),
          sentenceRows.map((row) => row.text).toList(),
        );
      },
    );

    test('sentence timestamp alignment uses the exact shared boundaries', () {
      const script = 'Dr. Smith paid 3.14 dollars. next sentence!';
      final tokens = SentenceSegmentationService.spokenTokens(script);
      final recognized = [
        for (var i = 0; i < tokens.length; i++)
          RecognizedWordToken(
            text: tokens[i],
            startMs: i * 200,
            endMs: i * 200 + 150,
          ),
      ];
      final rows = OfflineTimestampService.alignScriptToTokens(
        scriptText: script,
        recognizedTokens: recognized,
        granularity: TimestampGranularity.sentence,
        totalAudioMs: tokens.length * 200,
      );

      expect(rows.map((row) => row.text).toList(), [
        'Dr. Smith paid 3.14 dollars.',
        'next sentence!',
      ]);
      expect(rows, hasLength(2));
      expect(rows[0].endMs, lessThan(rows[1].startMs));
    });
  });
}
