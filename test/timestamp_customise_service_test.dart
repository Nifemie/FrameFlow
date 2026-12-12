import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/caption_presets_library.dart';
import 'package:frameflow/services/offline_stt_service.dart';
import 'package:frameflow/services/offline_timestamp_service.dart';
import 'package:frameflow/services/timestamp_customise_service.dart';

void main() {
  group('TimestampCustomiseService Tests', () {
    final sentence5 = [
      const AudioWordCue(text: 'This', startMs: 0, endMs: 400),
      const AudioWordCue(text: 'is', startMs: 420, endMs: 700),
      const AudioWordCue(text: 'a', startMs: 720, endMs: 900),
      const AudioWordCue(text: 'great', startMs: 920, endMs: 1300),
      const AudioWordCue(text: 'day.', startMs: 1320, endMs: 1800),
    ];

    test('Splits 5-word sentence at 3 words and creates remaining 2 words line underneath', () {
      final initial = [CustomTimestampLine(words: sentence5)];
      final split = TimestampCustomiseService.splitLineAfterWord(initial, 0, 2);

      expect(split.length, equals(2));
      expect(split[0].text, equals('This is a'));
      expect(split[0].startMs, equals(0));
      expect(split[0].endMs, equals(900));
      expect(split[0].formatTimestamp(TimestampFormatMode.endingOnly), equals('00:00.900'));
      expect(split[0].formatTimestamp(TimestampFormatMode.both), equals('00:00.000 - 00:00.900'));

      expect(split[1].text, equals('great day.'));
      expect(split[1].startMs, equals(920));
      expect(split[1].endMs, equals(1800));
    });

    test('Regroups words line by line (3 words and 4 words)', () {
      final initial = [CustomTimestampLine(words: sentence5)];
      final by3 = TimestampCustomiseService.regroupByWordCount(initial, 3);
      expect(by3.length, equals(2));
      expect(by3[0].text, equals('This is a'));
      expect(by3[1].text, equals('great day.'));

      final by4 = TimestampCustomiseService.regroupByWordCount(initial, 4);
      expect(by4.length, equals(2));
      expect(by4[0].text, equals('This is a great'));
      expect(by4[1].text, equals('day.'));
    });

    test('Dragging word blocks forward/backward preserves chronological order', () {
      final lines = [
        const CustomTimestampLine(words: [
          AudioWordCue(text: 'I', startMs: 0, endMs: 200),
          AudioWordCue(text: 'love', startMs: 220, endMs: 500),
          AudioWordCue(text: 'dogs.', startMs: 520, endMs: 900),
        ]),
        const CustomTimestampLine(words: [
          AudioWordCue(text: 'I', startMs: 1000, endMs: 1200),
          AudioWordCue(text: 'also', startMs: 1220, endMs: 1500),
          AudioWordCue(text: 'love', startMs: 1520, endMs: 1800),
          AudioWordCue(text: 'cats', startMs: 1820, endMs: 2200),
        ]),
      ];

      // Drag "dogs." from line 0 to line 1
      final movedDogs = TimestampCustomiseService.moveWordToLine(
        lines,
        fromLineIdx: 0,
        wordIdx: 2,
        toLineIdx: 1,
      );
      expect(movedDogs[0].text, equals('I love'));
      expect(movedDogs[1].text, equals('dogs. I also love cats'));
      expect(movedDogs[0].endMs, equals(500));
      expect(movedDogs[1].startMs, equals(520));

      // Drag "love" from line 0 to line 1 -> brings "love dogs."
      final movedLove = TimestampCustomiseService.moveWordToLine(
        lines,
        fromLineIdx: 0,
        wordIdx: 1,
        toLineIdx: 1,
      );
      expect(movedLove[0].text, equals('I'));
      expect(movedLove[1].text, equals('love dogs. I also love cats'));

      // Drag "I" from line 1 back up to line 0
      final movedBack = TimestampCustomiseService.moveWordToLine(
        lines,
        fromLineIdx: 1,
        wordIdx: 0,
        toLineIdx: 0,
      );
      expect(movedBack[0].text, equals('I love dogs. I'));
      expect(movedBack[1].text, equals('also love cats'));
    });

    test('filterWordCuesForDisplay filters waves by silence into beginning, ending, or both', () {
      const cues = [
        // Wave 1
        AudioWordCue(text: 'Hello', startMs: 0, endMs: 300),
        AudioWordCue(text: 'my', startMs: 320, endMs: 500),
        AudioWordCue(text: 'friend', startMs: 520, endMs: 900),
        // Silence gap = 500ms (>= 250ms)
        // Wave 2
        AudioWordCue(text: 'Welcome', startMs: 1400, endMs: 1800),
        AudioWordCue(text: 'to', startMs: 1820, endMs: 1950),
        AudioWordCue(text: 'FrameFlow', startMs: 1970, endMs: 2500),
      ];

      expect(
        OfflineTimestampService.filterWordCuesForDisplay(cues, AudioWordCueDisplayMode.allWords).length,
        equals(6),
      );
      expect(
        OfflineTimestampService.filterWordCuesForDisplay(cues, AudioWordCueDisplayMode.beginningOnly)
            .map((w) => w.text)
            .toList(),
        equals(['Hello', 'Welcome']),
      );
      expect(
        OfflineTimestampService.filterWordCuesForDisplay(cues, AudioWordCueDisplayMode.endingOnly)
            .map((w) => w.text)
            .toList(),
        equals(['friend', 'FrameFlow']),
      );
      expect(
        OfflineTimestampService.filterWordCuesForDisplay(cues, AudioWordCueDisplayMode.beginningAndEnding)
            .map((w) => w.text)
            .toList(),
        equals(['Hello', 'friend', 'Welcome', 'FrameFlow']),
      );
    });

    test('regroupByPattern applies custom per-line word counts like [5, 3]', () {
      final words = [
        for (int i = 0; i < 10; i++)
          AudioWordCue(text: 'w$i', startMs: i * 100, endMs: (i + 1) * 100),
      ];
      final grouped = TimestampCustomiseService.regroupByPattern(
        [CustomTimestampLine(words: words)],
        [5, 3],
      );
      expect(grouped.length, equals(3));
      expect(grouped[0].words.length, equals(5));
      expect(grouped[1].words.length, equals(3));
      expect(grouped[2].words.length, equals(2));
    });

    test('insertWordAsNewLine creates a new line between existing lines', () {
      final line1 = CustomTimestampLine(words: [
        for (final (i, w) in ['I', 'am', 'very', 'happy', 'to'].indexed)
          AudioWordCue(text: w, startMs: i * 200, endMs: (i + 1) * 200),
      ]);
      final line2 = CustomTimestampLine(words: [
        for (final (i, w) in ['I', 'would', 'love', 'to', 'eat', 'rice'].indexed)
          AudioWordCue(text: w, startMs: 1200 + i * 200, endMs: 1400 + i * 200),
      ]);

      final updated = TimestampCustomiseService.insertWordAsNewLine(
        [line1, line2],
        fromLineIdx: 1,
        wordIdx: 1, // "would"
        insertBeforeLineIdx: 1, // between line 1 and line 2
      );

      expect(updated.length, equals(3));
      expect(updated[0].text, equals('I am very happy to'));
      expect(updated[1].text, equals('I would'));
      expect(updated[2].text, equals('love to eat rice'));
    });

    test('filterWordCuesForDisplay uses waveform silence peaks to determine waves', () {
      // 20 bins/sec => 50ms per bin.
      // Wave 1: 0..400ms (bins 0..7 active), Silence: 400..650ms (bins 8..12 quiet),
      // Wave 2: 650..1050ms (bins 13..20 active).
      final peaks = <double>[
        0.5, 0.7, 0.6, 0.8, 0.5, 0.6, 0.7, 0.4, // 0..400ms
        0.01, 0.01, 0.01, 0.01, 0.01, // 400..650ms silence
        0.6, 0.8, 0.7, 0.5, 0.6, 0.7, 0.5, 0.4, // 650..1050ms
      ];
      // Even though word timestamps have tiny 20ms gaps (< 250ms fallback),
      // the silence in the waveform peaks separates Wave 1 and Wave 2.
      final cues = [
        const AudioWordCue(text: 'Hello', startMs: 0, endMs: 180),
        const AudioWordCue(text: 'world', startMs: 200, endMs: 420),
        const AudioWordCue(text: 'Frame', startMs: 630, endMs: 820),
        const AudioWordCue(text: 'Flow', startMs: 840, endMs: 1020),
      ];

      expect(
        OfflineTimestampService.filterWordCuesForDisplay(
          cues,
          AudioWordCueDisplayMode.beginningOnly,
          waveformPeaks: peaks,
        ).map((w) => w.text).toList(),
        equals(['Hello', 'Frame']),
      );
      expect(
        OfflineTimestampService.filterWordCuesForDisplay(
          cues,
          AudioWordCueDisplayMode.endingOnly,
          waveformPeaks: peaks,
        ).map((w) => w.text).toList(),
        equals(['world', 'Flow']),
      );
      expect(
        OfflineTimestampService.filterWordCuesForDisplay(
          cues,
          AudioWordCueDisplayMode.beginningAndEnding,
          waveformPeaks: peaks,
        ).map((w) => w.text).toList(),
        equals(['Hello', 'world', 'Frame', 'Flow']),
      );
    });

    test('OfflineSttService.buildResultFromWordCues builds segments and captions from saved words', () {
      final cues = [
        const AudioWordCue(text: 'Hello', startMs: 0, endMs: 200),
        const AudioWordCue(text: 'world.', startMs: 220, endMs: 500),
        const AudioWordCue(text: 'Next', startMs: 1100, endMs: 1300),
        const AudioWordCue(text: 'line', startMs: 1320, endMs: 1600),
      ];
      final res = OfflineSttService.buildResultFromWordCues(
        sourcePath: 'C:/audio/voice.mp3',
        wordCues: cues,
      );
      expect(res.segments.length, equals(2));
      expect(res.segments[0].text, equals('Hello world.'));
      expect(res.segments[1].text, equals('Next line'));

      final captions = OfflineSttService.buildCaptionsFromWords(
        words: res.wordCues,
        preset: CaptionPresetsLibrary.presets.first,
        timelineOffsetMs: 0,
        sourceStartOffsetMs: 0,
        customWordsPerCaption: 2,
      );
      expect(captions.length, equals(2));
      expect(captions[0].text, equals('HELLO WORLD.'));
      expect(captions[1].text, equals('NEXT LINE'));
    });
  });
}
