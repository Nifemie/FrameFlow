import 'dart:math';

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
  }) {
    if (wordCount <= 0) {
      return (activeIdx: 0, wordElapsedMs: 0, wordDurationMs: max(40, item.durationMs));
    }

    if (item.wordTimings.isNotEmpty) {
      final absMs = item.startMs + elapsedMs;
      int idx = min(wordCount - 1, item.wordTimings.length - 1);
      for (int i = 0; i < item.wordTimings.length && i < wordCount; i++) {
        if (absMs <= item.wordTimings[i].endMs) {
          idx = i;
          break;
        }
      }
      final wt = item.wordTimings[idx];
      final wDur = max(40, wt.endMs - wt.startMs);
      final wElapsed = (absMs - wt.startMs).clamp(0, wDur);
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
}
