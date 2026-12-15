import 'package:flutter_test/flutter_test.dart';

import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_presets_library.dart';
import 'package:frameflow/services/caption_timing_helper.dart';
import 'package:frameflow/services/offline_stt_service.dart';

void main() {
  group('v22 - captions show only where words are said', () {
    test('builder rows end at their own words - silence shows no caption', () {
      final caps = OfflineSttService.buildCaptionsFromWords(
        words: const [
          AudioWordCue(text: 'hello', startMs: 100, endMs: 400),
          AudioWordCue(text: 'world', startMs: 1000, endMs: 1400),
        ],
        preset: const CaptionPreset(
            id: 'blank-test', name: 'Blank Test', category: 'Test'),
        timelineOffsetMs: 0,
        sourceStartOffsetMs: 0,
      );
      expect(caps.length, 2,
          reason: 'the 600 ms pause splits the rows');
      expect(caps[0].startMs, 100);
      expect(caps[0].endMs, 400,
          reason: 'Row0 ends where its own words end - never into the pause');
      expect(caps[1].startMs, 1000);
      expect(caps[1].endMs, 1400,
          reason: 'Row1 ends where its own words end');
    });

    test('captions without cues show for their whole box (manual captions)', () {
      final item = TextOverlayItem(
        id: 't4',
        text: 'manual',
        startMs: 100,
        durationMs: 900,
      );
      expect(CaptionTimingHelper.speechVisibilitySpans(item), [
        (100, 1000),
      ]);
      expect(CaptionTimingHelper.isSpeechActive(item, 500), isTrue);
    });
  });

  group('v28 - one continuous piece per block, edges never blink', () {
    test('interior breaths do not split the block - no flash then re-appear', () {
      // "One block of text carries the whole sentence animation ... the words
      // ends, the animation ends, move to the next. no duplicates" - the text
      // must never disappear mid-block and come back ("the whole block of
      // texts appears again before the end of that single block of text.
      // that should not happen").
      final item = TextOverlayItem(
        id: 't1',
        text: 'hello world',
        startMs: 100,
        durationMs: 1300,
        wordTimings: const [
          AudioWordCue(text: 'hello', startMs: 100, endMs: 400),
          AudioWordCue(text: 'world', startMs: 1000, endMs: 1400),
        ],
      );
      expect(CaptionTimingHelper.speechVisibilitySpans(item), [
        (100, 1400),
      ]);
      expect(CaptionTimingHelper.isSpeechActive(item, 250), isTrue);
      expect(CaptionTimingHelper.isSpeechActive(item, 700), isTrue,
          reason: 'the block holds through its own pause - one piece');
      expect(CaptionTimingHelper.isSpeechActive(item, 1200), isTrue);
    });

    test('a 100 ms gap inside the block stays up too', () {
      final item = TextOverlayItem(
        id: 't3',
        text: 'one two',
        startMs: 100,
        durationMs: 300,
        wordTimings: const [
          AudioWordCue(text: 'one', startMs: 100, endMs: 200),
          AudioWordCue(text: 'two', startMs: 300, endMs: 400),
        ],
      );
      expect(CaptionTimingHelper.speechVisibilitySpans(item), [
        (100, 400),
      ]);
    });

    test('a cue nudged late still covers the box start - no early flash then re-appear', () {
      final item = TextOverlayItem(
        id: 'e1',
        text: 'hello world',
        startMs: 1000,
        durationMs: 2000,
        wordTimings: const [
          AudioWordCue(text: 'hello', startMs: 1080, endMs: 1900),
          AudioWordCue(text: 'world', startMs: 1950, endMs: 3000),
        ],
      );
      expect(CaptionTimingHelper.speechVisibilitySpans(item), [
        (1000, 3000),
      ]);
      expect(CaptionTimingHelper.isSpeechActive(item, 1010), isTrue,
          reason: 'the block shows from its first moment - one piece');
    });

    test('a cue nudged past the box end is clamped - no bleed into the next block', () {
      final item = TextOverlayItem(
        id: 'e2',
        text: 'hello world',
        startMs: 1000,
        durationMs: 2000,
        wordTimings: const [
          AudioWordCue(text: 'hello', startMs: 1000, endMs: 1900),
          AudioWordCue(text: 'world', startMs: 1950, endMs: 3150),
        ],
      );
      expect(CaptionTimingHelper.speechVisibilitySpans(item), [
        (1000, 3000),
      ]);
      expect(CaptionTimingHelper.isSpeechActive(item, 3100), isFalse,
          reason: 'visibility never reaches past the caption box');
    });
  });
}
