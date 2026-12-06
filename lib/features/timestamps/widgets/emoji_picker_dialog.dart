import 'package:flutter/material.dart';
import 'package:unicode_emojis/unicode_emojis.dart';

import '../../../core/theme/app_theme.dart';

/// Shows a searchable dark-themed picker across all 3,000+ Unicode 17.0 emojis.
Future<String?> showEmojiPickerDialog(BuildContext context) async {
  String selectedCategory = 'All';
  String query = '';

  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final primary = Theme.of(ctx).colorScheme.primary;
        final List<Emoji> baseList = query.trim().isNotEmpty
            ? UnicodeEmojis.search(query.trim())
            : UnicodeEmojis.allEmojis;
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
                child: Text(
                  'Emoji Library (${UnicodeEmojis.allEmojis.length} Emojis)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 520,
            height: 440,
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  onChanged: (v) => setDialogState(() => query = v),
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                  decoration: const InputDecoration(
                    hintText: 'Search emojis (e.g. fire, laugh, money, rocket)...',
                    prefixIcon: Icon(Icons.search, size: 16),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final cat in ['All', ...Category.values.map((c) => c.description)])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              cat,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: selectedCategory == cat ? Colors.white : AppColors.textSecondary,
                              ),
                            ),
                            selected: selectedCategory == cat,
                            selectedColor: primary,
                            backgroundColor: Theme.of(ctx).scaffoldBackgroundColor,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setDialogState(() => selectedCategory = cat),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'No matching emojis found',
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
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
                                  child: Text(
                                    emoji.emoji,
                                    style: const TextStyle(fontSize: 22),
                                  ),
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
              child: const Text('Close'),
            ),
          ],
        );
      },
    ),
  );
}
