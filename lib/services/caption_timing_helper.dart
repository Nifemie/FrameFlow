import 'dart:math';

import '../models/audio_clip_item.dart';
import '../models/text_overlay_item.dart';

/// Resolves relative (percentage-scaled) animation durations and exact
/// word-level timing so caption animations always stay synchronized with
/// spoken words regardless of clip/word length.
class CaptionTimingHelper {
  /// Scales [animInMs] and [animOutMs] proportionally so they fit within
  /// [actualDurationMs] * [maxBudgetRatio] without cutting off or hiding words.
  static ({int inMs, int outMs}) resolveRelativeAnimDurations({
    required int animInMs,
    required int animOutMs,
    required int actualDurationMs,
    double maxBudgetRatio = 0.80,
  }) {
    final safeDur = max(1, actualDurationMs);
    final reqIn = max(0, animInMs);
    final reqOut = max(0, animOutMs);
    final totalReq = reqIn + reqOut;
    final budgetMs = max(1, (safeDur * maxBudgetRatio.clamp(0.1, 1.0)).round());

    if (totalReq <= 0) {
      return (inMs: 0, outMs: 0);
    }
    if (totalReq <= budgetMs) {
      return (inMs: reqIn, outMs: reqOut);
    }

    final ratio = budgetMs / totalReq;
    final scaledIn = reqIn > 0 ? max(1, (reqIn * ratio).round()) : 0;
    final scaledOut = reqOut > 0
        ? max(0, min(budgetMs - scaledIn, (reqOut * ratio).round()))
        : 0;
    return (inMs: scaledIn, outMs: scaledOut);
  }

  /// Resolves the active word index, elapsed ms within that word, and total
  /// duration ms of that word using [item.wordTimings] when available.
  static ({int activeIdx, int wordElapsedMs, int wordDurationMs})
      resolveActiveWordTiming({
    required TextOverlayItem item,
    required int wordCount,
    required int elapsedMs,
    int? playheadUs,
  }) {
    if (wordCount <= 0) {
      return (activeIdx: 0, wordElapsedMs: 0, wordDurationMs: max(40, item.durationMs));
    }

    if (item.wordTimings.isNotEmpty) {
      // The action word is the last word whose onset has passed: it "comes"
      // exactly when it is said and holds until the next one starts, even
      // when whisper left a gap between two cues. With [playheadUs] the flip
      // lands on the exact microsecond of the cue onset.
      final absUs = playheadUs ?? (item.startMs + elapsedMs) * 1000;
      int idx = 0;
      for (int i = 0; i < item.wordTimings.length && i < wordCount; i++) {
        if (item.wordTimings[i].startMs * 1000 <= absUs) {
          idx = i;
        } else {
          break;
        }
      }
      idx = min(idx, min(wordCount - 1, item.wordTimings.length - 1));
      final wt = item.wordTimings[idx];
      final wDur = max(40, wt.endMs - wt.startMs);
      final wElapsed = ((absUs - wt.startMs * 1000) / 1000).clamp(0.0, wDur.toDouble()).round();
      return (activeIdx: idx, wordElapsedMs: wElapsed, wordDurationMs: wDur);
    }

    final safeDur = max(40, item.durationMs);
    final progress = (elapsedMs / safeDur).clamp(0.0, 1.0);
    final idx = (progress * wordCount).floor().clamp(0, wordCount - 1);
    final wDur = max(40, (safeDur / wordCount).round());
    final wStart = (idx * (safeDur / wordCount)).round();
    final wElapsed = (elapsedMs - wStart).clamp(0, wDur);
    return (activeIdx: idx, wordElapsedMs: wElapsed, wordDurationMs: wDur);
  }

  /// v22 - "places with no words should not show captions" (the silencer rule
  /// for caption display). Returns the spans (ms) during which the caption
  /// must be showing: its words' own spans, stitched across gaps shorter than
  /// [gapThresholdMs] so continuous speech never flickers, while every pause
  /// of 100 ms or more (the silencer's floor) blanks the caption until the
  /// next spoken word. A caption without word cues keeps its full box span.
  static List<(int startMs, int endMs)> speechVisibilitySpans(
    TextOverlayItem item, {
    int gapThresholdMs = 100,
  }) {
    // v28: "One block of text carries the whole sentence animation ... the
    // words ends, the animation ends, move to the next. no duplicates". The
    // block shows as ONE continuous piece across its words' span - interior
    // breaths must NOT blank it ("the whole block of texts appears again ...
    // that should not happen"; "the texts appears early briefly ... and
    // appears again"). Silences BETWEEN blocks still show nothing (no item
    // covers them), and cue drift can never stretch visibility outside the
    // caption's own window ("text blocks should alway only contain their
    // own text/caption").
    final boxStart = item.startMs;
    final boxEnd = max(item.endMs, boxStart);
    return [(boxStart, boxEnd)];
  }

  /// True while the caption should be visible at [playheadMs] - its whole
  /// words' span (v28: one continuous piece per block, no mid-block
  /// blinking; nothing shows between blocks).
  static bool isSpeechActive(TextOverlayItem item, int playheadMs) {
    if (item.wordTimings.isEmpty) return true;
    for (final (s, e) in speechVisibilitySpans(item)) {
      if (playheadMs >= s && playheadMs <= e) return true;
    }
    return false;
  }

  /// v23: time-stretch a caption style's animation to the caption it is used
  /// in ("if the animation is 10 s and the use is 5 s it plays twice as fast
  /// ... 20 s it plays twice as slow"). The entrance+exit choreography always
  /// spans the whole caption, keeping the style's designed in:out ratio, so
  /// the feel is preserved at any caption length. [scale] is the rate to
  /// apply to the style's other timings (action-word anims).
  static ({int inMs, int outMs, double scale}) stretchStyleAnim({
    required int animInMs,
    required int animOutMs,
    required int durationMs,
  }) {
    final designTotal = animInMs + animOutMs;
    final d = max(1, durationMs);
    if (designTotal <= 0) {
      return (inMs: 1, outMs: max(1, d - 1), scale: 1.0);
    }
    final scale = d / designTotal;
    final inMs = (animInMs * scale).round().clamp(1, d);
    final outMs = max(1, d - inMs);
    return (inMs: inMs, outMs: outMs, scale: scale);
  }

  /// v26: the sentence animation covers the whole block of text as ONE unit -
  /// one pop in and one pop out per block ("the sentence animation should
  /// affect that block of text as a whole"). The bookends layout follows the
  /// rule "One block of text carries the whole sentence animation, action
  /// words affects individual words in that block. the words ends, the
  /// animation ends, move to the next. no duplicates":
  ///   pop in   = [inStartMs, inEndMs]   - ends EXACTLY at the first word's
  ///            onset ("the pop in animation should happen before the first
  ///            word ... the action word instantly picks up the first said
  ///            word, so that it doesnt get ommited");
  ///   hold     = the words' own span - the box is steady while the action
  ///            words light up individually;
  ///   pop out  = [outStartMs, outEndMs] - starts EXACTLY at the last word's
  ///            end ("the words ends, the animation ends, move to the next").
  /// The gestures keep the style's rate-stretched feel (10 s design in a 5 s
  /// use = twice as fast, in 20 s twice as slow) and flex with the gaps
  /// ("animate in fast and animate out slower depending on when the next
  /// caption starts and when the previous one ended"): the gap between two
  /// blocks is shared by the pop out and the pop in in the style's own in:out
  /// ratio, each capped at its designed size, so the entrance always happens
  /// ("the begining animation can start a few mili seconds before the actual
  /// texts come in") and no text ever lingers into the next block's slot.
  /// Neighbouring envelopes never overlap, so no block ever re-appears inside
  /// another one's turn.
  static Map<String, ({int inStartMs, int inEndMs, int outStartMs, int outEndMs})>
      resolveAnimEnvelopes(List<TextOverlayItem> items) {
    final sorted = [...items]..sort((a, b) => a.startMs.compareTo(b.startMs));
    final n = sorted.length;
    // Pass 1: each block's own window and its rate-stretched gesture sizes.
    final bs = <int>[];
    final be = <int>[];
    final inEff = <int>[];
    final outEff = <int>[];
    for (final it in sorted) {
      final st = it.startMs;
      final en = max(st, it.endMs);
      final d = max(1, en - st);
      final design = it.animationDurationMs + it.animationOutDurationMs;
      // No choreography (style has no anim / animationType none) = the box
      // shows exactly for its words, nothing more.
      final hasAnim = design > 0 && it.animationType != TextAnimationType.none;
      if (hasAnim) {
        final scale = d / design;
        bs.add(st);
        be.add(en);
        inEff.add(max(1, (it.animationDurationMs * scale).round()));
        outEff.add(max(1, (it.animationOutDurationMs * scale).round()));
      } else {
        bs.add(st);
        be.add(en);
        inEff.add(0);
        outEff.add(0);
      }
    }
    // Pass 2: v27 - the gap between two blocks carries BOTH gestures. The pop
    // out and the next pop in share it in the style's own in:out ratio, each
    // capped at its designed size: the entrance always gets its room ("the
    // begining animation can start a few mili seconds before the actual texts
    // come in") and the previous text never lingers into the new block's slot.
    final tail = List<int>.filled(n, 0);
    final lead = List<int>.filled(n, 0);
    for (int i = 0; i < n; i++) {
      if (outEff[i] == 0) continue;
      if (i + 1 >= n) {
        tail[i] = outEff[i];
        continue;
      }
      final g = max(0, bs[i + 1] - be[i]);
      final otherIn = inEff[i + 1];
      if (otherIn == 0) {
        tail[i] = min(outEff[i], g);
      } else if (g >= outEff[i] + otherIn) {
        tail[i] = outEff[i];
      } else {
        tail[i] = min(outEff[i], (g * outEff[i]) ~/ (outEff[i] + otherIn));
      }
    }
    for (int i = 0; i < n; i++) {
      if (inEff[i] == 0) continue;
      final before = i == 0 ? bs[i] : max(0, bs[i] - (be[i - 1] + tail[i - 1]));
      lead[i] = min(inEff[i], before);
    }
    final out = <String, ({int inStartMs, int inEndMs, int outStartMs, int outEndMs})>{};
    for (int i = 0; i < n; i++) {
      out[sorted[i].id] = (
        inStartMs: bs[i] - lead[i],
        inEndMs: bs[i],
        outStartMs: be[i],
        outEndMs: be[i] + tail[i],
      );
    }
    return out;
  }

  /// v23: display cues for action-word highlighting. Equal or clustered cue
  /// onsets starved earlier words of their accent moment ("it is a beautiful
  /// day" - "day"/"it" never turned yellow), and a text/cue count mismatch
  /// clamped the highlight onto the last words so trailing ones never
  /// activated. This builds one strictly-increasing display cue per visible
  /// word: onsets stay at (never before) their real cue times and only nudge
  /// late within the caption, so every word gets its own accent window while
  /// "words show when they are being said" holds. Display-only - the spoken
  /// cues that drive caption timing stay untouched.
  static List<AudioWordCue> buildDisplayWordCues(
    TextOverlayItem item,
    int wordCount,
  ) {
    final cues = item.wordTimings;
    if (wordCount <= 0 || cues.isEmpty) return cues;
    final n = wordCount;
    final boxStart = item.startMs;
    final boxEnd = max(item.endMs, boxStart + 1);
    // One onset per visible word: ratio-map when counts differ so every word
    // claims a real cue time instead of clamping onto the last one.
    final raw = <int>[
      for (int i = 0; i < n; i++) cues[(i * cues.length) ~/ n].startMs,
    ];
    final share = (boxEnd - boxStart) ~/ n;
    // v29: "the action words ... appear exactly when the word was spoken" -
    // keep the collision spread as tight as possible so the later word of a
    // clustered pair is never more than a frame late (was up to 80 ms).
    final minGap = max(1, min(30, max(1, share - 1)));
    final out = <int>[];
    var prev = raw[0].clamp(boxStart, boxEnd - 1);
    out.add(prev);
    for (int i = 1; i < n; i++) {
      final minNext = prev + minGap;
      final maxNext = boxEnd - 1 - (n - 1 - i) * minGap;
      var next = max(raw[i], minNext);
      if (next > maxNext) next = max(minNext, maxNext);
      out.add(next);
      prev = next;
    }
    return [
      for (int i = 0; i < n; i++)
        AudioWordCue(
          text: cues[(i * cues.length) ~/ n].text,
          startMs: out[i],
          endMs: i + 1 < n ? out[i + 1] : boxEnd,
        ),
    ];
  }

  /// v23: keep word cues strictly separated. Repair passes may extend a cue
  /// end across the next word's start, which let one caption's box linger
  /// into the next ("the previous sentence shows briefly"). Ends clip to the
  /// next start - 1 ms (the same 1 ms rule caption rows use).
  static List<AudioWordCue> nonOverlappingWordCues(List<AudioWordCue> cues) {
    if (cues.length < 2) return cues;
    return [
      for (int i = 0; i < cues.length; i++)
        AudioWordCue(
          text: cues[i].text,
          startMs: max(0, cues[i].startMs),
          endMs: max(
            max(0, cues[i].startMs),
            min(
              cues[i].endMs,
              i + 1 < cues.length
                  ? max(0, cues[i + 1].startMs) - 1
                  : cues[i].endMs,
            ),
          ),
        ),
    ];
  }

  /// v23: "places with no words should not show captions". A repaired cue
  /// tail can stretch into the pause that follows the word, so the caption
  /// box kept showing through the silence until the next sentence. Trim each
  /// cue end to at most [slackMs] inside a following detected silence -
  /// speech-backed tails keep their full length.
  static List<AudioWordCue> trimCueEndsAtSilence(
    List<AudioWordCue> cues,
    List<({int startMs, int endMs})> silences, {
    int slackMs = 100,
  }) {
    if (cues.isEmpty || silences.isEmpty) return cues;
    final sorted = [...silences]..sort((a, b) => a.startMs.compareTo(b.startMs));
    return [
      for (final c in cues)
        () {
          var end = c.endMs;
          for (final s in sorted) {
            final ss = s.startMs;
            final se = s.endMs;
            if (ss >= end) break;
            if (ss > c.startMs && end > ss + slackMs) {
              end = ss + slackMs;
              break;
            }
            if (ss <= c.startMs && se > c.startMs && end > se + slackMs) {
              // The cue started inside a detected silence: keep at most slack
              // past the silence end so it never displays through the pause.
              end = se + slackMs;
              break;
            }
          }
          return AudioWordCue(
            text: c.text,
            startMs: c.startMs,
            endMs: max(c.startMs, end),
          );
        }(),
    ];
  }
}
