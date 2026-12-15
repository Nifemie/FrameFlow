import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/gradient_spec.dart';
import '../models/text_overlay_item.dart';
import 'caption_timing_helper.dart';
import 'emoji_text_helper.dart';

class RenderedCaptionSlice {
  final String pngPath;
  final int startMs;
  final int endMs;
  final int x;
  final int y;
  final int width;
  final int height;
  final TextAnimationType animationType;
  final int animInMs;
  final int animOutMs;
  // v23: the caption's own window, so the exporter can run the style's
  // entrance/exit across the whole caption (time-stretched to its length)
  // instead of re-triggering the animation on every word slice.
  final int animAnchorStartMs;
  final int animAnchorEndMs;

  const RenderedCaptionSlice({
    required this.pngPath,
    required this.startMs,
    required this.endMs,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.animationType,
    required this.animInMs,
    required this.animOutMs,
    required this.animAnchorStartMs,
    required this.animAnchorEndMs,
  });
}

/// Renders [TextOverlayItem] captions into cropped transparent PNGs using
/// Flutter's [TextPainter] & [Canvas] so FFmpeg exports match the studio
/// preview (fonts, Captions.ai/CapCut effects, single-word/double-line layout,
/// action-word styling, spanStyles, backgrounds, glow, stroke, shadow).
class CaptionPngRenderer {
  static FontWeight _weightFromInt(int v) {
    switch (v) {
      case 100: return FontWeight.w100;
      case 200: return FontWeight.w200;
      case 300: return FontWeight.w300;
      case 400: return FontWeight.w400;
      case 500: return FontWeight.w500;
      case 600: return FontWeight.w600;
      case 700: return FontWeight.w700;
      case 800: return FontWeight.w800;
      case 900: return FontWeight.w900;
      default: return FontWeight.w700;
    }
  }

  static Future<List<RenderedCaptionSlice>> renderAll({
    required List<TextOverlayItem> overlays,
    required int videoWidth,
    required int videoHeight,
    required Directory tempDir,
  }) async {
    final slices = <RenderedCaptionSlice>[];
    final scale = videoHeight / 360.0;
    int fileCounter = 0;
    // v24: per-caption sentence-animation envelopes - the pop in starts
    // before the first word and the pop out runs past the last one, paced by
    // the gaps around each block (resolveAnimEnvelopes). One entrance and one
    // exit per block.
    final envelopes = CaptionTimingHelper.resolveAnimEnvelopes(overlays);

    for (final item in overlays) {
      final raw = item.isUppercase
          ? item.text.toUpperCase()
          : (item.isLowercase ? item.text.toLowerCase() : item.text);
      if (raw.trim().isEmpty) continue;
      if (item.opacity <= 0.001) continue;
      final env = envelopes[item.id];
      final envInStart = env?.inStartMs ?? item.startMs;
      final envInEnd = env?.inEndMs ?? item.startMs;
      final envOutStart = env?.outStartMs ?? item.endMs;
      final envOutEnd = env?.outEndMs ?? item.endMs;
      // v22: the exported video obeys the same silencer rule as the preview -
      // captions show only during spoken spans, never in wordless pauses.
      // v24: the anim windows before the first word and after the last word
      // ARE the sentence animation, so they show even outside the spans.
      final visSpans = <(int, int)>[
        if (envInStart < item.startMs) (envInStart, item.startMs),
        ...CaptionTimingHelper.speechVisibilitySpans(item),
        if (envOutEnd > item.endMs) (item.endMs, envOutEnd),
      ];

      final matches = RegExp(r'\S+').allMatches(raw).toList();
      final isWordByWord = item.layoutMode == CaptionLayoutMode.singleWord ||
          item.effectMode == CaptionEffectMode.activeWordColor ||
          item.effectMode == CaptionEffectMode.activeWordBox ||
          item.effectMode == CaptionEffectMode.wordChips ||
          item.effectMode == CaptionEffectMode.underlineSweep ||
          item.effectMode == CaptionEffectMode.progressBar;
      // v23: display cues give every visible word its own strictly-increasing
      // slot, so the exported active word can never skip (equal/clustered
      // onsets starved earlier words; count mismatches clamped trailing ones).
      final displayCues = item.wordTimings.isNotEmpty
          ? CaptionTimingHelper.buildDisplayWordCues(item, matches.length)
          : item.wordTimings;

      if (isWordByWord && displayCues.isNotEmpty && matches.isNotEmpty) {
        // v21: the full text is on screen from the box start (the pre-v20
        // look), and only the action-word accent changes - exactly at each
        // cue onset. Slices tile at onsets and cue ends so every accent flip
        // lands on its exact cue time in the exported video too.
        final timedWordCount = min(matches.length, displayCues.length);
        final bounds = <int>{envInStart, envOutEnd, item.startMs, item.endMs};
        for (int i = 0; i < timedWordCount; i++) {
          bounds.add(displayCues[i].startMs.clamp(item.startMs, item.endMs));
          bounds.add(displayCues[i].endMs.clamp(item.startMs, item.endMs));
        }
        final pts = bounds.toList()..sort();
        for (int k = 0; k + 1 < pts.length; k++) {
          final ws = pts[k];
          final we = pts[k + 1];
          if (we <= ws) continue;
          // v24: before the first cue onset no word is active yet - the pop
          // in runs first, then "the action word instantly picks up the first
          // said word".
          int activeIdx = -1;
          for (int i = 0; i < timedWordCount; i++) {
            if (displayCues[i].startMs <= ws) {
              activeIdx = i;
            } else {
              break;
            }
          }
          for (final (segStart, segEnd) in _clipToSpeech(visSpans, ws, we)) {
            final slice = await _renderState(
              item: item,
              rawText: raw,
              matches: matches,
              activeIdx: activeIdx < 0 ? -1 : activeIdx.clamp(0, matches.length - 1),
              progress: (max(0, activeIdx) + 0.5) / max(1, matches.length),
              startMs: segStart,
              endMs: segEnd,
              animInStartMs: envInStart,
              animInEndMs: envInEnd,
              animOutStartMs: envOutStart,
              animOutEndMs: envOutEnd,
              videoWidth: videoWidth,
              videoHeight: videoHeight,
              scale: scale,
              outPath: '${tempDir.path}\\cap_${fileCounter++}.png',
            );
            if (slice != null) slices.add(slice);
          }
        }
      } else if (isWordByWord && matches.isNotEmpty) {
        final words = matches.map((m) => m.group(0)!).toList();
        // v24: the sentence animation covers the whole block - lead-in pop in
        // before the first word (no active word yet) and pop out after the
        // last one (the last word keeps its accent until the box leaves).
        if (envInStart < item.startMs) {
          for (final (segStart, segEnd) in _clipToSpeech(visSpans, envInStart, item.startMs)) {
            final slice = await _renderState(
              item: item,
              rawText: raw,
              matches: matches,
              activeIdx: -1,
              progress: 0,
              startMs: segStart,
              endMs: segEnd,
              animInStartMs: envInStart,
              animInEndMs: envInEnd,
              animOutStartMs: envOutStart,
              animOutEndMs: envOutEnd,
              videoWidth: videoWidth,
              videoHeight: videoHeight,
              scale: scale,
              outPath: '${tempDir.path}\\cap_${fileCounter++}.png',
            );
            if (slice != null) slices.add(slice);
          }
        }
        for (int i = 0; i < words.length; i++) {
          int ws;
          int we;
          if (displayCues.isNotEmpty) {
            // Keep the exported active word in sync with the preview: a word
            // remains active through its cue end, and the next state begins
            // there. Using cue starts here can overlap captions when ASR cues
            // overlap or leave a gap at the beginning of the overlay.
            final timedWordCount = min(words.length, displayCues.length);
            if (i >= timedWordCount) break;
            ws = i == 0
                ? item.startMs
                : displayCues[i - 1].endMs.clamp(item.startMs, item.endMs);
            we = i == timedWordCount - 1
                ? item.endMs
                : displayCues[i].endMs.clamp(ws, item.endMs);
          } else {
            final seg = item.durationMs / words.length;
            ws = item.startMs + (i * seg).round();
            we = i == words.length - 1
                ? item.endMs
                : item.startMs + ((i + 1) * seg).round();
          }
          if (we <= ws) continue;

          for (final (segStart, segEnd) in _clipToSpeech(visSpans, ws, we)) {
            final slice = await _renderState(
              item: item,
              rawText: raw,
              matches: matches,
              activeIdx: i,
              progress: (i + 0.5) / words.length,
              startMs: segStart,
              endMs: segEnd,
              animInStartMs: envInStart,
              animInEndMs: envInEnd,
              animOutStartMs: envOutStart,
              animOutEndMs: envOutEnd,
              videoWidth: videoWidth,
              videoHeight: videoHeight,
              scale: scale,
              outPath: '${tempDir.path}\\cap_${fileCounter++}.png',
            );
            if (slice != null) slices.add(slice);
          }
        }
        if (envOutEnd > item.endMs) {
          for (final (segStart, segEnd) in _clipToSpeech(visSpans, item.endMs, envOutEnd)) {
            final slice = await _renderState(
              item: item,
              rawText: raw,
              matches: matches,
              activeIdx: max(0, words.length - 1),
              progress: 1,
              startMs: segStart,
              endMs: segEnd,
              animInStartMs: envInStart,
              animInEndMs: envInEnd,
              animOutStartMs: envOutStart,
              animOutEndMs: envOutEnd,
              videoWidth: videoWidth,
              videoHeight: videoHeight,
              scale: scale,
              outPath: '${tempDir.path}\\cap_${fileCounter++}.png',
            );
            if (slice != null) slices.add(slice);
          }
        }
      } else {
        for (final (segStart, segEnd) in _clipToSpeech(visSpans, envInStart, envOutEnd)) {
          final slice = await _renderState(
            item: item,
            rawText: raw,
            matches: matches,
            activeIdx: 0,
            progress: 0.5,
            startMs: segStart,
            endMs: segEnd,
            animInStartMs: envInStart,
            animInEndMs: envInEnd,
            animOutStartMs: envOutStart,
            animOutEndMs: envOutEnd,
            videoWidth: videoWidth,
            videoHeight: videoHeight,
            scale: scale,
            outPath: '${tempDir.path}\\cap_${fileCounter++}.png',
          );
          if (slice != null) slices.add(slice);
        }
      }
    }
    return slices;
  }

  /// v22: intersects a candidate slice window with the item's spoken spans,
  /// so a caption PNG is only ever shown while words are actually being said.
  /// Windows in wordless pauses disappear entirely.
  static List<(int, int)> _clipToSpeech(
    List<(int startMs, int endMs)> visSpans,
    int ws,
    int we,
  ) {
    final out = <(int, int)>[];
    for (final (s, e) in visSpans) {
      final a = max(ws, s);
      final b = min(we, e);
      if (b > a) out.add((a, b));
    }
    // v25: touching pieces are ONE continuous appearance - the sentence-
    // animation windows abut the spoken spans, and a caption that is visible
    // without interruption must render as a single slice ("the whole block
    // ... will pop in and pop out", one piece). Real pauses (>= the 100 ms
    // rule inside speechVisibilitySpans) still split and stay blank.
    final merged = <(int, int)>[];
    for (final seg in out) {
      if (merged.isNotEmpty && seg.$1 <= merged.last.$2) {
        merged[merged.length - 1] = (merged.last.$1, max(merged.last.$2, seg.$2));
      } else {
        merged.add(seg);
      }
    }
    return merged;
  }

  static Future<RenderedCaptionSlice?> _renderState({
    required TextOverlayItem item,
    required String rawText,
    required List<RegExpMatch> matches,
    required int activeIdx,
    required double progress,
    required int startMs,
    required int endMs,
    required int animInStartMs,
    required int animInEndMs,
    required int animOutStartMs,
    required int animOutEndMs,
    required int videoWidth,
    required int videoHeight,
    required double scale,
    required String outPath,
  }) async {
    final s = scale * item.scale;
    final baseFontSize = (item.fontSize * s).clamp(8.0, 420.0);
    final wordSpacing = item.wordSpacing * s;
    final lineGap = item.lineGap * s;

    // Build styled word painters
    final words = matches.map((m) => m.group(0)!).toList();
    final isSingleWord = item.layoutMode == CaptionLayoutMode.singleWord && words.isNotEmpty;
    final indices = isSingleWord
        // v24: during the pop-in (activeIdx == -1) the first word shows
        // unaccented; "the action word instantly picks up the first said
        // word" at its onset.
        ? [activeIdx < 0 ? 0 : activeIdx.clamp(0, words.length - 1)]
        : List.generate(words.length, (i) => i);

    if (indices.isEmpty) return null;

    // Split into 1 or 2 lines
    final List<List<int>> lines;
    if (!isSingleWord && item.layoutMode == CaptionLayoutMode.doubleLine && indices.length >= 2) {
      final mid = (indices.length / 2).ceil();
      lines = [indices.sublist(0, mid), indices.sublist(mid)];
    } else {
      lines = [indices];
    }

    // Measure each word
    final wordBoxes = <int, _MeasuredWord>{};
    for (final i in indices) {
      final isAct = i == activeIdx;
      final isAccentMode = item.effectMode == CaptionEffectMode.activeWordColor ||
          item.effectMode == CaptionEffectMode.activeWordBox ||
          item.effectMode == CaptionEffectMode.wordChips ||
          isSingleWord;
      final wordOp = ((isAct && isAccentMode ? item.accentOpacity : item.textOpacity) * item.opacity).clamp(0.0, 1.0);
      final wordScale = isAct ? item.accentScale.clamp(0.6, 2.0) : 1.0;
      final fSize = baseFontSize * wordScale;
      final fFamily = (isAct && item.accentFontFamily != null) ? item.accentFontFamily! : item.fontFamily;
      final fWeight = _weightFromInt(
        (isAct && item.accentFontWeightValue != null) ? item.accentFontWeightValue! : item.fontWeightValue,
      );
      final fStyle = ((isAct && item.accentIsItalic != null) ? item.accentIsItalic! : item.isItalic)
          ? FontStyle.italic
          : FontStyle.normal;
      final fillColor = ((item.effectMode == CaptionEffectMode.activeWordColor && isAct)
              ? item.accentColor
              : ((item.effectMode == CaptionEffectMode.activeWordBox && isAct)
                  ? (item.accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white)
                  : item.textColor))
          .withValues(alpha: wordOp);

      final shadows = <Shadow>[
        if (item.hasGlow && wordOp > 0.001) ...[
          Shadow(color: item.glowColor.withValues(alpha: 0.9 * wordOp), blurRadius: item.glowBlur * s),
          Shadow(color: item.glowColor.withValues(alpha: 0.55 * wordOp), blurRadius: item.glowBlur * 1.8 * s),
        ],
        if ((isAct && item.accentOverrideShadow ? item.accentHasShadow : item.hasShadow) && wordOp > 0.001)
          Shadow(
            color: (isAct && item.accentOverrideShadow ? item.accentShadowColor : item.shadowColor)
                .withValues(alpha: ((isAct && item.accentOverrideShadow ? item.accentShadowColor : item.shadowColor).a * wordOp).clamp(0.0, 1.0)),
            blurRadius: (isAct && item.accentOverrideShadow ? item.accentShadowBlur : item.shadowBlur) * s,
            offset: Offset(
              (isAct && item.accentOverrideShadow ? item.accentShadowOffsetX : item.shadowOffsetX) * s,
              (isAct && item.accentOverrideShadow ? item.accentShadowOffsetY : item.shadowOffsetY) * s,
            ),
          ),
      ];

      final baseStyle = TextStyle(
        fontFamily: fFamily,
        fontSize: fSize,
        fontWeight: fWeight,
        fontStyle: fStyle,
        letterSpacing: item.letterSpacing * s,
        height: item.lineHeight,
        color: isAct && item.accentGradient != null ? null : fillColor,
        foreground: isAct && item.accentGradient != null
            ? (Paint()..shader = item.accentGradient!.withOpacity(wordOp).createShader(
                Rect.fromLTWH(0, 0, max(1.0, words[i].length * fSize * 0.7), fSize * item.lineHeight),
              ))
            : null,
        shadows: shadows.isEmpty ? null : shadows,
      );

      final useOutline = (isAct && item.accentOverrideOutline ? item.accentHasOutline : item.hasOutline) && wordOp > 0.001;
      final outColor = (isAct && item.accentOverrideOutline ? item.accentOutlineColor : item.outlineColor)
          .withValues(alpha: ((isAct && item.accentOverrideOutline ? item.accentOutlineColor : item.outlineColor).a * wordOp).clamp(0.0, 1.0));
      final outWidth = (isAct && item.accentOverrideOutline ? item.accentOutlineWidth : item.outlineWidth) * s;

      final fillSpan = _buildSpan(
        item,
        words[i],
        baseStyle,
        matches[i].start,
        s,
        false,
        useAccentGradient: isAct && item.accentGradient != null,
      );
      final fillPainter = TextPainter(text: fillSpan, textDirection: TextDirection.ltr)..layout();

      TextPainter? strokePainter;
      if (useOutline) {
        final strokeStyle = baseStyle.copyWith(
          color: null,
          shadows: null,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = outWidth
            ..strokeJoin = StrokeJoin.round
            ..color = outColor,
        );
        strokePainter = TextPainter(
          text: _buildSpan(item, words[i], strokeStyle, matches[i].start, s, true),
          textDirection: TextDirection.ltr,
        )..layout();
      }

      final hasChipBg = (item.accentHasBackground && isAct) ||
          item.effectMode == CaptionEffectMode.wordChips ||
          (item.effectMode == CaptionEffectMode.activeWordBox && isAct);
      final chipPadX = (item.accentHasBackground && isAct) ? item.accentBackgroundPaddingX * s : (hasChipBg ? 6 * s : 0.0);
      final chipPadY = (item.accentHasBackground && isAct) ? item.accentBackgroundPaddingY * s : (hasChipBg ? 2 * s : 0.0);
      final chipGradient = item.accentHasBackground && isAct
          ? item.accentBackgroundGradient?.withOpacity((item.accentBackgroundOpacity * item.opacity).clamp(0.0, 1.0))
          : null;
      final chipColor = (item.accentHasBackground && isAct)
          ? (chipGradient == null ? item.accentBackgroundColor.withValues(alpha: (item.accentBackgroundOpacity * item.opacity).clamp(0.0, 1.0)) : null)
          : (item.effectMode == CaptionEffectMode.wordChips
              ? (isAct ? item.accentColor : item.backgroundColor).withValues(alpha: 0.85 * item.opacity)
              : (item.effectMode == CaptionEffectMode.activeWordBox && isAct
                  ? item.accentColor.withValues(alpha: item.opacity)
                  : null));
      final chipRadius = (item.accentHasBackground && isAct) ? item.accentBackgroundRadius * s : 5 * s;

      wordBoxes[i] = _MeasuredWord(
        fillPainter: fillPainter,
        strokePainter: strokePainter,
        width: fillPainter.width + chipPadX * 2,
        height: fillPainter.height + chipPadY * 2,
        padX: chipPadX,
        padY: chipPadY,
        chipColor: chipColor,
        chipGradient: chipGradient,
        chipRadius: chipRadius,
        wordOp: wordOp,
        text: words[i],
        baseStyle: baseStyle,
        usesBaseFill: !(item.effectMode == CaptionEffectMode.activeWordColor && isAct) &&
            !(item.effectMode == CaptionEffectMode.activeWordBox && isAct),
        charStart: matches[i].start,
      );
    }

    // Measure lines
    final lineWidths = <double>[];
    final lineHeights = <double>[];
    for (final line in lines) {
      double w = 0;
      double h = 0;
      for (int k = 0; k < line.length; k++) {
        final wb = wordBoxes[line[k]]!;
        w += wb.width;
        if (k < line.length - 1) w += wordSpacing;
        h = max(h, wb.height);
      }
      lineWidths.add(w);
      lineHeights.add(h);
    }

    final contentW = lineWidths.reduce(max);
    final contentH = lineHeights.reduce((a, b) => a + b) + (lines.length > 1 ? lineGap * (lines.length - 1) : 0);

    final bgPadX = item.hasBackground ? item.backgroundPaddingX * s : 0.0;
    final bgPadY = item.hasBackground ? item.backgroundPaddingY * s : 0.0;
    final railW = item.effectMode == CaptionEffectMode.sideRail ? 8 * s : 0.0;
    final extraBottom = (item.effectMode == CaptionEffectMode.underlineSweep || item.effectMode == CaptionEffectMode.progressBar) ? 8 * s : 0.0;
    final margin = (24 * s).clamp(16.0, 64.0);

    final totalW = (contentW + bgPadX * 2 + railW + margin * 2).ceil().clamp(8, videoWidth);
    final totalH = (contentH + bgPadY * 2 + extraBottom + margin * 2).ceil().clamp(8, videoHeight);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, totalW.toDouble(), totalH.toDouble()));

    final boxRect = Rect.fromLTWH(
      margin,
      margin,
      contentW + bgPadX * 2 + railW,
      contentH + bgPadY * 2 + extraBottom,
    );

    if (item.hasBackground) {
      final bgAlpha = (item.backgroundOpacity * item.opacity).clamp(0.0, 1.0);
      final bgGradient = item.backgroundGradient;
      final bgPaint = bgGradient != null
          ? (Paint()..shader = bgGradient.withOpacity(bgAlpha).createShader(boxRect))
          : (Paint()..color = item.backgroundColor.withValues(alpha: bgAlpha));
      final rrect = RRect.fromRectAndRadius(boxRect, Radius.circular(item.backgroundRadius * s));
      canvas.drawRRect(rrect, bgPaint);
      if (item.hasBackgroundBorder) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = item.backgroundBorderWidth * s
            ..color = item.backgroundBorderColor.withValues(alpha: item.opacity),
        );
      }
    }

    if (item.effectMode == CaptionEffectMode.sideRail) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(margin + bgPadX, margin + bgPadY, 4 * s, contentH),
          Radius.circular(2 * s),
        ),
        Paint()..color = item.accentColor.withValues(alpha: item.opacity),
      );
    }

    // One shader over the whole text block so a text gradient flows across
    // every word instead of restarting per word.
    final textRect = Rect.fromLTWH(margin + bgPadX + railW, margin + bgPadY, contentW, contentH);
    final textGradient = item.effectMode == CaptionEffectMode.gradientText ? null : item.textGradient;

    double curY = margin + bgPadY;
    for (int li = 0; li < lines.length; li++) {
      final line = lines[li];
      final lw = lineWidths[li];
      final lh = lineHeights[li];
      final alignOffset = item.textAlign == TextAlign.left
          ? 0.0
          : (item.textAlign == TextAlign.right ? (contentW - lw) : (contentW - lw) / 2.0);
      double curX = margin + bgPadX + railW + alignOffset;

      for (final wi in line) {
        final wb = wordBoxes[wi]!;
        final wy = curY + (lh - wb.height) / 2.0;
        if (wb.chipColor != null && wb.wordOp > 0.001) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(curX, wy, wb.width, wb.height),
              Radius.circular(wb.chipRadius),
            ),
            wb.chipGradient != null
                ? (Paint()..shader = wb.chipGradient!.createShader(Rect.fromLTWH(curX, wy, wb.width, wb.height)))
                : (Paint()..color = wb.chipColor!),
          );
        }
        if (wb.wordOp > 0.001) {
          final textOffset = Offset(curX + wb.padX, wy + wb.padY);
          if (item.effectMode == CaptionEffectMode.extrude3d) {
            final extPainter = TextPainter(
              text: TextSpan(text: wb.text, style: wb.baseStyle.copyWith(color: item.accentColor, shadows: null)),
              textDirection: TextDirection.ltr,
            )..layout();
            extPainter.paint(canvas, textOffset + Offset(3 * s, 3 * s));
          } else if (item.effectMode == CaptionEffectMode.rgbGlitch) {
            final rPainter = TextPainter(
              text: TextSpan(text: wb.text, style: wb.baseStyle.copyWith(color: Colors.redAccent.withValues(alpha: 0.75), shadows: null)),
              textDirection: TextDirection.ltr,
            )..layout();
            final cPainter = TextPainter(
              text: TextSpan(text: wb.text, style: wb.baseStyle.copyWith(color: Colors.cyanAccent.withValues(alpha: 0.75), shadows: null)),
              textDirection: TextDirection.ltr,
            )..layout();
            rPainter.paint(canvas, textOffset + Offset(-2 * s, 0));
            cPainter.paint(canvas, textOffset + Offset(2 * s, 0));
          } else if (item.effectMode == CaptionEffectMode.gradientText &&
              !(wi == activeIdx && item.accentGradient != null)) {
            final gradPaint = Paint()
              ..shader = ui.Gradient.linear(
                Offset(textOffset.dx, textOffset.dy),
                Offset(textOffset.dx + wb.fillPainter.width, textOffset.dy),
                [item.textColor.withValues(alpha: wb.wordOp), item.accentColor.withValues(alpha: wb.wordOp)],
              );
            final gPainter = TextPainter(
              text: TextSpan(text: wb.text, style: wb.baseStyle.copyWith(color: null, foreground: gradPaint)),
              textDirection: TextDirection.ltr,
            )..layout();
            wb.strokePainter?.paint(canvas, textOffset);
            gPainter.paint(canvas, textOffset);
            curX += wb.width + wordSpacing;
            continue;
          }

          wb.strokePainter?.paint(canvas, textOffset);
          // Words that carry a per-span colour override keep that colour.
          final hasSpanColour = item.spanStyles.any(
            (sp) => (sp.textColor != null || sp.textGradient != null) && sp.start < wb.charStart + wb.text.length && sp.end > wb.charStart,
          );
          if (textGradient != null && wb.usesBaseFill && !hasSpanColour) {
            final gradStyle = TextStyle(
              fontFamily: wb.baseStyle.fontFamily,
              fontSize: wb.baseStyle.fontSize,
              fontWeight: wb.baseStyle.fontWeight,
              fontStyle: wb.baseStyle.fontStyle,
              letterSpacing: wb.baseStyle.letterSpacing,
              height: wb.baseStyle.height,
              shadows: wb.baseStyle.shadows,
              foreground: Paint()..shader = textGradient.withOpacity(wb.wordOp).createShader(textRect),
            );
            final gPainter = TextPainter(
              text: _buildSpan(item, wb.text, gradStyle, wb.charStart, s, false),
              textDirection: TextDirection.ltr,
            )..layout();
            gPainter.paint(canvas, textOffset);
          } else {
            wb.fillPainter.paint(canvas, textOffset);
          }
        }
        curX += wb.width + wordSpacing;
      }
      curY += lh + lineGap;
    }

    if (item.effectMode == CaptionEffectMode.underlineSweep || item.effectMode == CaptionEffectMode.progressBar) {
      final barY = margin + bgPadY + contentH + 3 * s;
      if (item.effectMode == CaptionEffectMode.progressBar) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(margin + bgPadX, barY, contentW, 3.5 * s), Radius.circular(2 * s)),
          Paint()..color = Colors.white24,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(margin + bgPadX, barY, contentW * progress.clamp(0.08, 1.0), 3.5 * s),
          Radius.circular(2 * s),
        ),
        Paint()..color = item.accentColor.withValues(alpha: item.opacity),
      );
    }

    final picture = recorder.endRecording();
    final ui.Image img = picture.toImageSync(totalW, totalH);
    final ByteData? bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (bd == null) return null;
    await File(outPath).writeAsBytes(bd.buffer.asUint8List());

    final centerX = (videoWidth / 2.0) + (item.positionX * videoWidth / 2.0);
    final centerY = (videoHeight / 2.0) + (item.positionY * videoHeight / 2.0);
    // Keep the caption's normalized centre exactly where it is in the viewport.
    // Clamping the cropped PNG inside the frame shifted captions at the edges,
    // and was especially visible for large captions with a background box.
    final posX = (centerX - totalW / 2.0).round();
    final posY = (centerY - totalH / 2.0).round();

    // v24: the slice carries the sentence-animation envelope (the pop in
    // starts before the first word and the pop out runs past the last one),
    // so the exporter plays ONE entrance and ONE exit across the whole block
    // instead of re-triggering them on every word slice. The timings are the
    // envelope's own windows: entrance [animInStartMs, animInEndMs], exit
    // [animOutStartMs, animOutEndMs].
    return RenderedCaptionSlice(
      pngPath: outPath,
      startMs: startMs,
      endMs: endMs,
      x: posX,
      y: posY,
      width: totalW,
      height: totalH,
      animationType: item.animationType,
      animInMs: max(1, animInEndMs - animInStartMs),
      animOutMs: max(1, animOutEndMs - animOutStartMs),
      animAnchorStartMs: animInStartMs,
      animAnchorEndMs: animOutEndMs,
    );
  }

  static TextSpan _buildSpan(
    TextOverlayItem item,
    String text,
    TextStyle baseStyle,
    int charOffset,
    double s,
    bool isStroke, {
    bool useAccentGradient = false,
  }) {
    if (item.spanStyles.isEmpty || text.isEmpty) {
      if (EmojiTextHelper.containsEmoji(text)) {
        final emojiFontSize = EmojiTextHelper.resolveEmojiFontSize(
          sentenceFontSize: item.fontSize * s,
          mode: item.emojiScaleMode,
          accentScale: item.accentScale,
          customEmojiScale: item.emojiScale,
        );
        return EmojiTextHelper.buildScaledTextSpan(
          text: text,
          baseStyle: baseStyle,
          emojiFontSize: emojiFontSize,
          isStroke: isStroke,
        );
      }
      return TextSpan(text: text, style: baseStyle);
    }
    final endOffset = charOffset + text.length;
    final cuts = <int>{0, text.length};
    for (final sp in item.spanStyles) {
      final ls = (sp.start - charOffset).clamp(0, text.length);
      final le = (sp.end - charOffset).clamp(0, text.length);
      if (ls < le) {
        cuts.add(ls);
        cuts.add(le);
      }
    }
    if (cuts.length <= 2 && !item.spanStyles.any((sp) => sp.start <= charOffset && sp.end >= endOffset)) {
      return TextSpan(text: text, style: baseStyle);
    }
    final sorted = cuts.toList()..sort();
    final children = <TextSpan>[];
    for (int i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i], b = sorted[i + 1];
      if (a >= b) continue;
      final mid = charOffset + a;
      var seg = baseStyle;
      for (final sp in item.spanStyles) {
        if (sp.start <= mid && sp.end > mid) {
          seg = seg.copyWith(
            fontFamily: sp.fontFamily ?? seg.fontFamily,
            fontSize: sp.fontSize != null ? sp.fontSize! * s : seg.fontSize,
            fontWeight: sp.fontWeightValue != null ? _weightFromInt(sp.fontWeightValue!) : seg.fontWeight,
            fontStyle: sp.isItalic != null ? (sp.isItalic! ? FontStyle.italic : FontStyle.normal) : seg.fontStyle,
            color: isStroke || useAccentGradient || sp.textGradient != null
                ? null
                : (sp.textColor ?? seg.color),
            foreground: !isStroke && !useAccentGradient && sp.textGradient != null
                ? (Paint()..shader = sp.textGradient!.withOpacity(seg.color?.a ?? 1.0).createShader(
                    Rect.fromLTWH(0, 0, max(1.0, text.length * (seg.fontSize ?? 20) * 0.7), seg.fontSize ?? 20),
                  ))
                : seg.foreground,
            backgroundColor: isStroke ? null : (sp.backgroundColor ?? seg.backgroundColor),
          );
        }
      }
      children.add(TextSpan(text: text.substring(a, b), style: seg));
    }
    return TextSpan(children: children);
  }
}

class _MeasuredWord {
  final TextPainter fillPainter;
  final TextPainter? strokePainter;
  final double width;
  final double height;
  final double padX;
  final double padY;
  final Color? chipColor;
  final GradientSpec? chipGradient;
  final double chipRadius;
  final double wordOp;
  final String text;
  final TextStyle baseStyle;

  /// True when the word is drawn in the regular text colour, so a text
  /// gradient (if any) replaces its fill.
  final bool usesBaseFill;
  final int charStart;

  const _MeasuredWord({
    required this.fillPainter,
    required this.strokePainter,
    required this.width,
    required this.height,
    required this.padX,
    required this.padY,
    required this.chipColor,
    required this.chipGradient,
    required this.chipRadius,
    required this.wordOp,
    required this.text,
    required this.baseStyle,
    this.usesBaseFill = false,
    this.charStart = 0,
  });
}
