import 'package:flutter/material.dart';
import 'package:unicode_emojis/unicode_emojis.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

final Map<String, bool> _emojiSupportCache = {};

/// Filters out newer Unicode (>13.0) emojis and split ZWJ sequences that
/// render as empty tofu boxes (`▯`) or broken multi-glyphs on Windows.
bool _isEmojiSupported(Emoji e) {
  return _emojiSupportCache.putIfAbsent(e.emoji, () {
    final ver = double.tryParse(e.addedIn) ?? 99.0;
    if (ver > 13.0) return false;
    if (e.emoji.contains('\u200D')) {
      final tp = TextPainter(
        text: TextSpan(text: e.emoji, style: const TextStyle(fontSize: 22)),
        textDirection: TextDirection.ltr,
      )..layout();
      if (tp.width > 34.0) return false;
    }
    return true;
  });
}

/// Shows a searchable dark-themed picker across supported Unicode emojis.
Future<String?> showEmojiPickerDialog(BuildContext context) async {
  String selectedCategory = 'All';
  String query = '';
  final supportedAll = UnicodeEmojis.allEmojis.where(_isEmojiSupported).toList();

  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final primary = Theme.of(ctx).colorScheme.primary;
        final List<Emoji> baseList = query.trim().isNotEmpty
            ? UnicodeEmojis.search(query.trim()).where(_isEmojiSupported).toList()
            : supportedAll;
        final filtered = selectedCategory == 'All'
            ? baseList
            : baseList.where((e) => e.category.description == selectedCategory).toList();

        return AlertDialog(
          backgroundColor: Theme.of(ctx).cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          title: Row(
            children: [
              Icon(Icons.emoji_emotions_outlined, size: 18, color: primary),
              const SizedBox(width: 8),
              Expanded(
                child: ThemeGradientMask(role: 'text', child: Text(
                  'Emoji Library (${supportedAll.length} Emojis)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                )),
              ),
            ],
          ),
          content: SizedBox(
            width: 540,
            height: 470,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  autofocus: true,
                  onChanged: (v) => setDialogState(() => query = v),
                  style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                  decoration: const InputDecoration(
                    hintText: 'Search emojis (e.g. fire, laugh, money, rocket)...',
                    prefixIcon: ThemeGradientMask(role: 'text', child: Icon(Icons.search, size: 16)),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final cat in ['All', ...Category.values.map((c) => c.description)])
                      ChoiceChip(
                        label: ThemeGradientMask(role: 'secondaryText', child: Text(
                          cat,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: selectedCategory == cat ? AppColors.textPrimary : AppColors.textSecondary,
                          ),
                        )),
                        selected: selectedCategory == cat,
                        selectedColor: primary,
                        backgroundColor: Theme.of(ctx).scaffoldBackgroundColor,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => setDialogState(() => selectedCategory = cat),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: ThemeGradientMask(role: 'mutedText', child: Text(
                            'No matching emojis found',
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          )),
                        )
                      : GridView.builder(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 10,
                            crossAxisSpacing: 4,
                            mainAxisSpacing: 4,
                          ),
                          itemCount: filtered.length,
                          itemBuilder: (_, idx) {
                            final emoji = filtered[idx];
                            return Tooltip(
                              message: emoji.name,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () => Navigator.pop(ctx, emoji.emoji),
                                child: Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Theme.of(ctx).scaffoldBackgroundColor,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: ThemeGradientMask(role: 'text', child: Text(
                                    emoji.emoji,
                                    style: const TextStyle(fontSize: 22),
                                  )),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: ThemeGradientMask(role: 'text', child: const Text('Close')),
            ),
          ],
        );
      },
    ),
  );
}
