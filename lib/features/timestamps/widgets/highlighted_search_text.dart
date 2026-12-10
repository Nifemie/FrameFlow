import 'package:flutter/material.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

/// Returns true if [query] matches [text] or [timestampText] (case-insensitive).
/// Supports multi-word queries where every token must appear in either field.
bool matchesTimestampSearch(String text, String timestampText, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final combined = '${text.toLowerCase()} ${timestampText.toLowerCase()}';
  final terms = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
  return terms.every(combined.contains);
}

/// Renders [text] with all occurrences of terms in [query] highlighted.
class HighlightedSearchText extends StatelessWidget {
  final String text;
  final String query;
  final TextStyle style;
  final Color highlightBackground;
  final Color highlightForeground;

  const HighlightedSearchText({
    super.key,
    required this.text,
    required this.query,
    required this.style,
    required this.highlightBackground,
    required this.highlightForeground,
  });

  @override
  Widget build(BuildContext context) {
    final terms = query
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .map(RegExp.escape)
        .toList();
    if (terms.isEmpty || text.isEmpty) {
      return ThemeGradientMask(role: 'text', child: Text(text, style: style));
    }

    final pattern = RegExp(terms.join('|'), caseSensitive: false);
    final spans = <InlineSpan>[];
    int lastEnd = 0;

    for (final match in pattern.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, match.start), style: style));
      }
      spans.add(
        TextSpan(
          text: text.substring(match.start, match.end),
          style: style.copyWith(
            color: highlightForeground,
            backgroundColor: highlightBackground,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
      lastEnd = match.end;
    }
    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd), style: style));
    }

    return Text.rich(TextSpan(children: spans));
  }
}
