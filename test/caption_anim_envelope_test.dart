// v27: sentence-animation envelopes - ONE pop in and ONE pop out per block
// ("the sentence animation should affect that block of text as a whole"),
// laid out as bookends around the words per the rule "One block of text
// carries the whole sentence animation, action words affects individual words
// in that block. the words ends, the animation ends, move to the next. no
// duplicates":
//   pop in  ends exactly at the first word's onset ("the pop in animation
//           should happen before the first word ... the action word instantly
//           picks up the first said word, so that it doesnt get ommited"),
//   the words' span is a steady hold (action words light up individually),
//   pop out starts exactly at the last word's end ("the words ends, the
//   animation ends, move to the next").
// The gap between two blocks is shared by the pop out and the pop in in the
// style's own in:out ratio - "the begining animation can start a few mili
// seconds before the actual texts come in" - so both gestures always happen
// and the previous text never lingers into the new block's slot.
import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_timing_helper.dart';

TextOverlayItem _item(
  String id,
  int s,
  int e, {
  int animIn = 400,
  int animOut = 600,
  TextAnimationType type = TextAnimationType.fadeBoth,
}) {
  return TextOverlayItem(
    id: id,
    text: 'hello world',
    startMs: s,
    durationMs: e - s,
    animationDurationMs: animIn,
    animationOutDurationMs: animOut,
    animationType: type,
    wordTimings: [
      AudioWordCue(text: 'hello', startMs: s, endMs: (s + e) ~/ 2),
      AudioWordCue(text: 'world', startMs: (s + e) ~/ 2, endMs: e),
    ],
  );
}

void main() {
  test('single block: pop in before the words, hold, pop out after', () {
    // Block 1000-3000 with a 400/600 style: the rate scale is 2x, so the
    // gestures are 800 ms in / 1200 ms out, placed at the block's edges.
    final env = CaptionTimingHelper.resolveAnimEnvelopes([
      _item('a', 1000, 3000),
    ]);
    final e = env['a']!;
    // The pop-in ends EXACTLY at the first word's onset - "the action word
    // instantly picks up the first said word, so that it doesnt get ommited".
    expect(e.inEndMs, 1000);
    // It starts before the first word ("the pop in animation should happen
    // before the first word").
    expect(e.inStartMs, 200);
    // The words' span is the hold - steady box, per-word action words.
    expect(e.inEndMs, lessThanOrEqualTo(e.outStartMs));
    expect(e.outStartMs, 3000);
    // "the words ends, the animation ends" - the pop-out starts at the last
    // word's end and wraps up after it.
    expect(e.outEndMs, 4200);
    // ONE gesture per side - nothing re-triggers inside the block.
    expect(e.inStartMs, lessThan(e.inEndMs));
    expect(e.outStartMs, lessThan(e.outEndMs));
  });

  test('gap share: close next caption splits the gap - BOTH gestures happen', () {
    // Block A ends at 3000, block B starts at 3400 (400 ms gap). The gap hosts
    // A's pop out AND B's pop in, shared in the style's own 600:400 (out:in)
    // ratio: 240 ms out / 160 ms in. "the begining animation can start a few
    // mili seconds before the actual texts come in" - the entrance is never
    // squeezed away, and A's text stops before B's slot begins.
    final env = CaptionTimingHelper.resolveAnimEnvelopes([
      _item('a', 1000, 3000),
      _item('b', 3400, 5400),
    ]);
    final a = env['a']!;
    final b = env['b']!;
    expect(a.outEndMs, 3240); // 3000 + 240: the exit stops inside the gap
    expect(b.inStartMs, 3240); // the entrance gets the remaining 160 ms
    expect(b.inEndMs, 3400); // and still ends exactly at the first word
    expect(b.inStartMs, lessThan(b.inEndMs),
        reason: 'the beginning animation must actually happen');
    expect(a.outEndMs, lessThanOrEqualTo(b.inStartMs),
        reason: 'the previous text never bleeds into the new block');
  });

  test('gap share: distant next caption = full gesture paces', () {
    final env = CaptionTimingHelper.resolveAnimEnvelopes([
      _item('a', 1000, 3000),
      _item('b', 6000, 8000),
    ]);
    final a = env['a']!;
    final b = env['b']!;
    // A keeps its full (2x-stretched) pop out: 1200 ms after its last word.
    expect(a.outStartMs, 3000);
    expect(a.outEndMs, 4200);
    // B keeps its full 800 ms pop in, ending exactly at its first word.
    expect(b.inStartMs, 5200);
    expect(b.inEndMs, 6000);
  });

  test('envelopes never overlap between neighbouring blocks', () {
    final items = [
      _item('a', 1000, 3000),
      _item('b', 3100, 4600),
      _item('c', 4602, 7000),
    ];
    final env = CaptionTimingHelper.resolveAnimEnvelopes(items);
    final sorted = [...items]..sort((x, y) => x.startMs.compareTo(y.startMs));
    for (int i = 1; i < sorted.length; i++) {
      final prev = env[sorted[i - 1].id]!;
      final cur = env[sorted[i].id]!;
      expect(cur.inStartMs, greaterThanOrEqualTo(prev.outEndMs),
          reason: '${sorted[i].id} must not appear before the previous one is gone');
    }
  });

  test('first block cannot cross the timeline start; tight gap is shared', () {
    final env = CaptionTimingHelper.resolveAnimEnvelopes([
      _item('a', 200, 2200),
      _item('b', 2500, 4500),
    ]);
    final a = env['a']!;
    final b = env['b']!;
    expect(a.inStartMs, greaterThanOrEqualTo(0));
    expect(a.inEndMs, 200); // the pop-in ends at the first word
    // 300 ms of gap between 2200 and 2500 shared 1200:800 - the exit takes
    // 180 ms, the entrance the remaining 120 ms and still ends at 2500.
    expect(a.outEndMs, 2380);
    expect(b.inStartMs, 2380);
    expect(b.inEndMs, 2500);
    expect(b.inStartMs, lessThan(b.inEndMs),
        reason: 'the beginning animation must actually happen');
  });

  test('a 2 ms gap still gives both gestures a sliver', () {
    // Symmetric 400/400 style: the tiny gap splits 1 ms / 1 ms - neither
    // gesture is ever fully squeezed away while the other plays.
    final env = CaptionTimingHelper.resolveAnimEnvelopes([
      _item('a', 1000, 3000, animIn: 400, animOut: 400),
      _item('b', 3002, 5002, animIn: 400, animOut: 400),
    ]);
    final a = env['a']!;
    final b = env['b']!;
    expect(a.outEndMs, 3001);
    expect(b.inStartMs, 3001);
    expect(b.inEndMs, 3002);
  });

  test('styles with no animation keep the plain block window', () {
    final env = CaptionTimingHelper.resolveAnimEnvelopes([
      _item('a', 1000, 3000, animIn: 0, animOut: 0, type: TextAnimationType.none),
    ]);
    final e = env['a']!;
    expect(e.inStartMs, 1000);
    expect(e.inEndMs, 1000);
    expect(e.outStartMs, 3000);
    expect(e.outEndMs, 3000);
  });

  test('the action-word clock stays pinned to the words (never to the envelope)', () {
    // "the action word instantly picks up the first said word" at its onset -
    // the pop-in ends there and the accent fires on the real cue time.
    final item = _item('a', 1000, 3000);
    final env = CaptionTimingHelper.resolveAnimEnvelopes([item]);
    final e = env['a']!;
    expect(e.inStartMs, lessThan(1000));
    expect(e.inEndMs, 1000);
    // The first display cue starts exactly at the first onset.
    final cues = CaptionTimingHelper.buildDisplayWordCues(item, 2);
    expect(cues.first.startMs, greaterThanOrEqualTo(1000));
  });
}
