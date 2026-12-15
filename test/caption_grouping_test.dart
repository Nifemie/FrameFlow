import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/caption_presets_library.dart';
import 'package:frameflow/services/caption_timing_helper.dart';
import 'package:frameflow/services/offline_stt_service.dart';

AudioWordCue cue(String text, int startMs, int endMs) =>
    AudioWordCue(text: text, startMs: startMs, endMs: endMs);

void main() {
  // These tests pin GROUPING and TIMING, and they assert the words exactly
  // as they were spoken (mixed case). A styled library preset may transform
  // the text (e.g. ALL CAPS), so use a case-neutral preset here - the app
  // applies the user's chosen style on top of this grouping at runtime.
  const preset = CaptionPreset(
    id: 'grouping-test',
    name: 'Grouping Test',
    category: 'Test',
  );

  group('caption boxes follow visible pauses and hold until the next (v16/v20)', () {
    test('a pause longer than half a second breaks the box', () {
      // "One two" then a 600 ms pause (visible on the audiowave) then
      // "three four". The preset limit is high, so only the pause can split.
      final caps = OfflineSttService.buildCaptionsFromWords(
        words: [
          cue('One', 0, 180),
          cue('two', 200, 400),
          cue('three', 1000, 1180),
          cue('four', 1200, 1400),
        ],
        preset: preset,
        timelineOffsetMs: 0,
        sourceStartOffsetMs: 0,
        customWordsPerCaption: 10,
      );
      expect(caps.length, 2);
      expect(caps[0].text, 'One two');
      expect(caps[1].text, 'three four');
    });

    test('a caption ends where its own words end - silence shows no caption (v22)', () {
      final caps = OfflineSttService.buildCaptionsFromWords(
        words: [
          cue('One', 0, 180),
          cue('two', 200, 400),
          cue('three', 1000, 1180),
          cue('four', 1200, 1400),
        ],
        preset: preset,
        timelineOffsetMs: 0,
        sourceStartOffsetMs: 0,
        customWordsPerCaption: 10,
      );
      // v22: each box ends where its own words end - the pause shows no caption.
      expect(caps[0].endMs, 400);
      expect(caps[1].startMs, 1000);
      // The last box also ends at its own detected end.
      expect(caps[1].endMs, 1400);
    });

    test('the word-count limit still applies inside a sentence', () {
      final caps = OfflineSttService.buildCaptionsFromWords(
        words: [
          cue('one', 0, 100),
          cue('two', 120, 220),
          cue('three', 240, 340),
          cue('four', 360, 460),
          cue('five', 480, 580),
          cue('six', 600, 700),
        ],
        preset: preset,
        timelineOffsetMs: 0,
        sourceStartOffsetMs: 0,
        customWordsPerCaption: 3,
      );
      expect(caps.length, 2);
      expect(caps[0].text, 'one two three');
      expect(caps[1].text, 'four five six');
    });

    test('balanced boxes never end on a one-word leftover (v20)', () {
      // 7 words in one breath, 3 per caption: 3 + 2 + 2, never 3 + 3 + 1.
      final caps = OfflineSttService.buildCaptionsFromWords(
        words: [
          cue('one', 0, 100),
          cue('two', 120, 220),
          cue('three', 240, 340),
          cue('four', 360, 460),
          cue('five', 480, 580),
          cue('six', 600, 700),
          cue('seven', 720, 820),
        ],
        preset: preset,
        timelineOffsetMs: 0,
        sourceStartOffsetMs: 0,
        customWordsPerCaption: 3,
      );
      expect(caps.length, 3);
      expect(caps[0].text, 'one two three');
      expect(caps[1].text, 'four five');
      expect(caps[2].text, 'six seven');
    });

    test('a flash-short box glues onto the one before it (v20)', () {
      // "month's" holds through a 790 ms pause, then "rent." lasts only
      // 79 ms. The blink-and-miss box merges back into one readable caption.
      final caps = OfflineSttService.buildCaptionsFromWords(
        words: [
          cue("month's", 13540, 13790),
          cue('rent.', 14580, 14659),
        ],
        preset: preset,
        timelineOffsetMs: 0,
        sourceStartOffsetMs: 0,
        customWordsPerCaption: 3,
      );
      expect(caps.length, 1);
      expect(caps[0].text, "month's rent.");
      expect(caps[0].startMs, 13540);
      // Ends where the speech ends, not at the padded box length.
      expect(caps[0].endMs, 14659);
    });

    test('action words land exactly at their cue onset, finer than milliseconds (v21)', () {
      final caps = OfflineSttService.buildCaptionsFromWords(
        words: [
          cue('Imagine', 20, 490),
          cue('two', 650, 869),
          cue('people.', 870, 1739),
        ],
        preset: preset,
        timelineOffsetMs: 0,
        sourceStartOffsetMs: 0,
        customWordsPerCaption: 3,
      );
      final item = caps.single;
      // "two" starts at 650 ms: "Imagine" still holds at 649.999 ms,
      // "two" takes over at exactly 650.000 ms.
      expect(
        CaptionTimingHelper.resolveActiveWordTiming(
          item: item, wordCount: 3, elapsedMs: 650, playheadUs: 649999,
        ).activeIdx,
        0,
      );
      expect(
        CaptionTimingHelper.resolveActiveWordTiming(
          item: item, wordCount: 3, elapsedMs: 650, playheadUs: 650000,
        ).activeIdx,
        1,
      );
      // "people." starts at 870 ms.
      expect(
        CaptionTimingHelper.resolveActiveWordTiming(
          item: item, wordCount: 3, elapsedMs: 870, playheadUs: 869999,
        ).activeIdx,
        1,
      );
      expect(
        CaptionTimingHelper.resolveActiveWordTiming(
          item: item, wordCount: 3, elapsedMs: 870, playheadUs: 870000,
        ).activeIdx,
        2,
      );
    });
  });
}
