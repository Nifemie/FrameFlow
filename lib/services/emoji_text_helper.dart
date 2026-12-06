import 'package:flutter/material.dart';
import 'package:unicode_emojis/unicode_emojis.dart';

import '../models/text_overlay_item.dart';

/// A segment of caption text classified as either plain text or an emoji cluster.
typedef EmojiTextSegment = ({String text, bool isEmoji});

/// Utilities for detecting, scaling, searching, and auto-suggesting emojis
/// across all 3,000+ Unicode emojis from `unicode_emojis`.
class EmojiTextHelper {
  static final RegExp _emojiClusterRegex = RegExp(
    r'(?:[\u{1F1E6}-\u{1F1FF}]{2})'
    r'|(?:[0-9#*]\uFE0F?\u20E3)'
    r'|(?:[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{231A}-\u{23FF}\u{2B05}-\u{2B55}\u{3030}\u{303D}\u{3297}\u{3299}](?:\uFE0F|[\u{1F3FB}-\u{1F3FF}])?(?:\u200D[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{200D}\uFE0F\u2640\u2642\u{1F3FB}-\u{1F3FF}]+)*)',
    unicode: true,
  );

  static final Map<String, Emoji> _exactShortNameMap = _buildShortNameMap();

  static Map<String, Emoji> _buildShortNameMap() {
    final map = <String, Emoji>{};
    for (final e in UnicodeEmojis.allEmojis) {
      final ver = double.tryParse(e.addedIn) ?? 99.0;
      if (ver > 13.0) continue;
      map.putIfAbsent(e.shortName.toLowerCase(), () => e);
      for (final s in e.shortNames) {
        map.putIfAbsent(s.toLowerCase(), () => e);
      }
    }
    return map;
  }

  static const Set<String> _stopWords = {
    'the', 'and', 'for', 'with', 'that', 'this', 'from', 'your', 'you', 'are',
    'was', 'were', 'have', 'has', 'had', 'not', 'but', 'all', 'can', 'will',
    'just', 'about', 'into', 'over', 'after', 'before', 'what', 'when', 'where',
    'why', 'how', 'who', 'which', 'their', 'there', 'here', 'then', 'than',
    'they', 'them', 'she', 'her', 'his', 'him', 'its', 'our', 'out', 'very',
    'some', 'more', 'most', 'only', 'also', 'been', 'being', 'could', 'would',
    'should', 'does', 'did', 'done', 'make', 'made', 'like', 'know', 'want',
  };

  /// Splits [text] into alternating plain-text and emoji segments.
  static List<EmojiTextSegment> splitTextSegments(String text) {
    if (text.isEmpty) return const [];
    final segments = <EmojiTextSegment>[];
    int cursor = 0;
    for (final match in _emojiClusterRegex.allMatches(text)) {
      if (match.start > cursor) {
        segments.add((text: text.substring(cursor, match.start), isEmoji: false));
      }
      segments.add((text: match.group(0)!, isEmoji: true));
      cursor = match.end;
    }
    if (cursor < text.length) {
      segments.add((text: text.substring(cursor), isEmoji: false));
    }
    return segments;
  }

  /// Returns `true` if [text] contains at least one emoji cluster.
  static bool containsEmoji(String text) => _emojiClusterRegex.hasMatch(text);

  /// Resolves the rendered font size for an emoji cluster based on [mode].
  static double resolveEmojiFontSize({
    required double sentenceFontSize,
    required EmojiScaleMode mode,
    required double accentScale,
    required double customEmojiScale,
  }) {
    switch (mode) {
      case EmojiScaleMode.withSentence:
        return sentenceFontSize;
      case EmojiScaleMode.withActionWord:
        return sentenceFontSize * accentScale.clamp(0.6, 2.0);
      case EmojiScaleMode.custom:
        return sentenceFontSize * customEmojiScale.clamp(0.4, 3.0);
    }
  }

  /// Builds a [TextSpan] where emoji clusters scale according to [emojiFontSize]
  /// while keeping system color-emoji font fallback (`fontFamily: null`).
  static TextSpan buildScaledTextSpan({
    required String text,
    required TextStyle baseStyle,
    required double emojiFontSize,
    bool isStroke = false,
  }) {
    final segments = splitTextSegments(text);
    if (segments.isEmpty) {
      return TextSpan(text: text, style: baseStyle);
    }
    if (segments.length == 1 && !segments.first.isEmoji) {
      return TextSpan(text: text, style: baseStyle);
    }
    return TextSpan(
      children: [
        for (final seg in segments)
          TextSpan(
            text: seg.text,
            style: seg.isEmoji
                ? (isStroke
                    ? baseStyle.copyWith(
                        fontSize: emojiFontSize,
                        fontFamily: null,
                        letterSpacing: 0,
                        foreground: null,
                        shadows: null,
                        color: Colors.transparent,
                      )
                    : baseStyle.copyWith(
                        fontSize: emojiFontSize,
                        fontFamily: null,
                        letterSpacing: 0,
                      ))
                : baseStyle,
          ),
      ],
    );
  }

  /// Finds the best matching emoji for a single spoken/caption [word], or `null`.
  static String? suggestEmojiForWord(String word) {
    final clean = word.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '');
    if (clean.length < 3 || _stopWords.contains(clean)) return null;

    final exact = _exactShortNameMap[clean];
    if (exact != null) return exact.emoji;

    if (clean.endsWith('s') && clean.length > 3) {
      final singular = _exactShortNameMap[clean.substring(0, clean.length - 1)];
      if (singular != null) return singular.emoji;
    }

    final results = UnicodeEmojis.search(clean);
    if (results.isEmpty) return null;
    for (final e in results) {
      if (e.name.toLowerCase().split(RegExp(r'\s+')).contains(clean)) {
        return e.emoji;
      }
    }
    return results.first.emoji;
  }

  /// Appends up to [maxEmojis] contextual emojis to [text] if not already present.
  static String autoAddEmojisToText(String text, {int maxEmojis = 1}) {
    if (text.trim().isEmpty || containsEmoji(text)) return text;
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final picked = <String>[];
    for (final w in words) {
      final emoji = suggestEmojiForWord(w);
      if (emoji != null && !picked.contains(emoji)) {
        picked.add(emoji);
        if (picked.length >= maxEmojis) break;
      }
    }
    if (picked.isEmpty) return text;
    return '${text.trimRight()} ${picked.join(' ')}';
  }
}
