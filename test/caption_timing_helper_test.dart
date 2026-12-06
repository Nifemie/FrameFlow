import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_timing_helper.dart';

void main() {
  group('CaptionTimingHelper Tests', () {
    test('scales oversized 5000ms animation proportionally to fit 1000ms word', () {
      final res = CaptionTimingHelper.resolveRelativeAnimDurations(
        animInMs: 5000,
        animOutMs: 2500,
        actualDurationMs: 1000,
        maxBudgetRatio: 0.75,
      );
      expect(res.inMs + res.outMs, lessThanOrEqualTo(750));
      // 2:1 ratio preserved (500ms in, 250ms out)
      expect(res.inMs, equals(500));
      expect(res.outMs, equals(250));
    });

    test('preserves animation durations when they already fit within budget', () {
      final res = CaptionTimingHelper.resolveRelativeAnimDurations(
        animInMs: 200,
        animOutMs: 150,
        actualDurationMs: 1000,
        maxBudgetRatio: 0.80,
      );
      expect(res.inMs, equals(200));
      expect(res.outMs, equals(150));
    });

    test('resolveActiveWordTiming locks onto exact spoken wordTimings', () {
      final item = TextOverlayItem(
        id: 'cap1',
        text: 'Nobody was parked in the',
        startMs: 1000,
        durationMs: 2000,
        wordTimings: const [
          AudioWordCue(text: 'Nobody', startMs: 1000, endMs: 1250),
          AudioWordCue(text: 'was', startMs: 1250, endMs: 1400),
          AudioWordCue(text: 'parked', startMs: 1400, endMs: 2200), // 800ms long word
          AudioWordCue(text: 'in', startMs: 2200, endMs: 2500),
          AudioWordCue(text: 'the', startMs: 2500, endMs: 3000),
        ],
      );

      // At elapsedMs = 500 (abs 1500ms), 'parked' (index 2, 1400..2200ms) is active.
      final midParked = CaptionTimingHelper.resolveActiveWordTiming(
        item: item,
        wordCount: 5,
        elapsedMs: 500,
      );
      expect(midParked.activeIdx, equals(2));
      expect(midParked.wordDurationMs, equals(800));
      expect(midParked.wordElapsedMs, equals(100));

      // At elapsedMs = 1300 (abs 2300ms), 'in' (index 3, 2200..2500ms) is active.
      final midIn = CaptionTimingHelper.resolveActiveWordTiming(
        item: item,
        wordCount: 5,
        elapsedMs: 1300,
      );
      expect(midIn.activeIdx, equals(3));
      expect(midIn.wordDurationMs, equals(300));
      expect(midIn.wordElapsedMs, equals(100));
    });

    test('resolveActiveWordTiming falls back uniformly when wordTimings is empty', () {
      const item = TextOverlayItem(
        id: 'cap2',
        text: 'One two three four',
        startMs: 0,
        durationMs: 2000,
      );
      final w2 = CaptionTimingHelper.resolveActiveWordTiming(
        item: item,
        wordCount: 4,
        elapsedMs: 1100,
      );
      expect(w2.activeIdx, equals(2));
      expect(w2.wordDurationMs, equals(500));
      expect(w2.wordElapsedMs, equals(100));
    });
  });
}
