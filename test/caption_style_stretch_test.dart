import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_timing_helper.dart';

void main() {
  group('v23 caption style time-stretch (all styles)', () {
    test('a 10 s design in a 5 s caption plays twice as fast, in 20 s twice as slow', () {
      final fast = CaptionTimingHelper.stretchStyleAnim(
        animInMs: 5000,
        animOutMs: 5000,
        durationMs: 5000,
      );
      expect(fast.scale, closeTo(0.5, 1e-9));
      expect(fast.inMs, equals(2500));
      expect(fast.outMs, equals(2500));

      final slow = CaptionTimingHelper.stretchStyleAnim(
        animInMs: 5000,
        animOutMs: 5000,
        durationMs: 20000,
      );
      expect(slow.scale, closeTo(2.0, 1e-9));
      expect(slow.inMs, equals(10000));
      expect(slow.outMs, equals(10000));
    });

    test('the designed in:out ratio is preserved at any length', () {
      final res = CaptionTimingHelper.stretchStyleAnim(
        animInMs: 300,
        animOutMs: 100,
        durationMs: 2000,
      );
      expect(res.scale, closeTo(5.0, 1e-9));
      expect(res.inMs, equals(1500));
      expect(res.outMs, equals(500));
    });

    test('matching timing stays put; no anims means no stretch', () {
      final same = CaptionTimingHelper.stretchStyleAnim(
        animInMs: 250,
        animOutMs: 250,
        durationMs: 500,
      );
      expect(same.inMs, equals(250));
      expect(same.outMs, equals(250));
      final none = CaptionTimingHelper.stretchStyleAnim(
        animInMs: 0,
        animOutMs: 0,
        durationMs: 3000,
      );
      expect(none.scale, equals(1.0));
    });
  });

  group('v23 display cues - every word gets its accent moment', () {
    TextOverlayItem item(List<AudioWordCue> cues) => TextOverlayItem(
          id: 'cap',
          text: 'words',
          startMs: 1000,
          durationMs: 2500,
          wordTimings: cues,
        );

    test('clustered onsets spread so no word is skipped ("it is a beautiful day")', () {
      final d = CaptionTimingHelper.buildDisplayWordCues(
        item(const [
          AudioWordCue(text: 'it', startMs: 1000, endMs: 1010),
          AudioWordCue(text: 'is', startMs: 1001, endMs: 1012),
          AudioWordCue(text: 'a', startMs: 1002, endMs: 1013),
          AudioWordCue(text: 'beautiful', startMs: 1380, endMs: 1620),
          AudioWordCue(text: 'day', startMs: 1382, endMs: 1630),
        ]),
        5,
      );
      expect(d.length, equals(5));
      for (int i = 1; i < d.length; i++) {
        expect(d[i].startMs, greaterThan(d[i - 1].startMs));
      }
      expect(d.first.startMs, equals(1000));
      // Onsets never precede the real cue times (accents never fire early).
      expect(d[3].startMs, greaterThanOrEqualTo(1380));
      expect(d[4].startMs, greaterThanOrEqualTo(1382));
    });

    test('a text/cue count mismatch gives every word a slot', () {
      final d = CaptionTimingHelper.buildDisplayWordCues(
        item(const [
          AudioWordCue(text: 'One', startMs: 1000, endMs: 1200),
          AudioWordCue(text: 'two', startMs: 1400, endMs: 1600),
          AudioWordCue(text: 'three', startMs: 1800, endMs: 2000),
        ]),
        5,
      );
      expect(d.length, equals(5));
      for (int i = 1; i < d.length; i++) {
        expect(d[i].startMs, greaterThan(d[i - 1].startMs));
      }
    });

    test('healthy cues pass through untouched', () {
      final d = CaptionTimingHelper.buildDisplayWordCues(
        item(const [
          AudioWordCue(text: 'a', startMs: 1000, endMs: 1200),
          AudioWordCue(text: 'b', startMs: 1500, endMs: 1700),
          AudioWordCue(text: 'c', startMs: 2000, endMs: 2200),
        ]),
        3,
      );
      expect(d.map((c) => c.startMs).toList(), equals([1000, 1500, 2000]));
    });
  });

  group('v23 - nearby captions never linger', () {
    test('cue ends clip to the next start minus 1 ms', () {
      final out = CaptionTimingHelper.nonOverlappingWordCues(const [
        AudioWordCue(text: 'a', startMs: 100, endMs: 400),
        AudioWordCue(text: 'b', startMs: 380, endMs: 700),
        AudioWordCue(text: 'c', startMs: 900, endMs: 1100),
      ]);
      expect(out[0].endMs, equals(379));
      expect(out[1].endMs, equals(700));
      expect(out[2].endMs, equals(1100));
    });

    test('repaired tails never display through a pause (100 ms slack max)', () {
      final out = CaptionTimingHelper.trimCueEndsAtSilence(
        const [
          AudioWordCue(text: 'hello', startMs: 1000, endMs: 1400),
          AudioWordCue(text: 'world', startMs: 1900, endMs: 2100),
        ],
        const [
          (startMs: 1250, endMs: 1900),
        ],
      );
      expect(out[0].endMs, equals(1350));
      expect(out[1].endMs, equals(2100));
    });
  });
}
