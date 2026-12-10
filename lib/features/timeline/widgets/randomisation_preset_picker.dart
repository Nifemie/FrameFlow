import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/asset_animation.dart';
import '../../../models/keyframe_item.dart';
import '../../../services/animation_library.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class RandomisationPresetPicker extends StatefulWidget {
  final Set<String> selectedIds;
  final ValueChanged<Set<String>> onChanged;
  final Set<KeyframeEasing> selectedEasings;
  final ValueChanged<Set<KeyframeEasing>> onEasingsChanged;

  const RandomisationPresetPicker({
    super.key,
    required this.selectedIds,
    required this.onChanged,
    required this.selectedEasings,
    required this.onEasingsChanged,
  });

  @override
  State<RandomisationPresetPicker> createState() => _RandomisationPresetPickerState();
}

class _RandomisationPresetPickerState extends State<RandomisationPresetPicker> {
  int _tabIndex = 0; // 0 = Animations, 1 = Interpolations
  AnimationCategory? _currentCat; // null = All Animations

  void _toggleAllInCurrent(bool select) {
    final targetPresets = _currentCat == null
        ? AnimationLibrary.presets
        : AnimationLibrary.byCategory(_currentCat!);
    final updated = Set<String>.from(widget.selectedIds);
    for (final p in targetPresets) {
      if (select) {
        updated.add(p.id);
      } else {
        updated.remove(p.id);
      }
    }
    widget.onChanged(updated);
  }

  void _toggleAllEasings(bool select) {
    widget.onEasingsChanged(select ? Set<KeyframeEasing>.from(KeyframeEasing.values) : {});
  }

  @override
  Widget build(BuildContext context) {
    final visiblePresets = _currentCat == null
        ? AnimationLibrary.presets
        : AnimationLibrary.byCategory(_currentCat!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Top Tab Switcher: Animations vs Interpolations
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                label: ThemeGradientMask(role: 'mutedText', child: Text(
                  'Animations (${widget.selectedIds.length}/${AnimationLibrary.presets.length})',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _tabIndex == 0 ? AppColors.textPrimary : AppColors.textMuted),
                )),
                selected: _tabIndex == 0,
                selectedColor: AppColors.accentBlue,
                backgroundColor: Theme.of(context).dividerColor,
                onSelected: (_) => setState(() => _tabIndex = 0),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                label: ThemeGradientMask(role: 'mutedText', child: Text(
                  'Interpolations (${widget.selectedEasings.length}/${KeyframeEasing.values.length})',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _tabIndex == 1 ? AppColors.textPrimary : AppColors.textMuted),
                )),
                selected: _tabIndex == 1,
                selectedColor: AppColors.accentPurple,
                backgroundColor: Theme.of(context).dividerColor,
                onSelected: (_) => setState(() => _tabIndex = 1),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (_tabIndex == 0) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: ThemeGradientMask(role: 'mutedText', child: Text('All (${AnimationLibrary.presets.length})', style: TextStyle(fontSize: 11, color: _currentCat == null ? AppColors.textPrimary : AppColors.textMuted))),
                    selected: _currentCat == null,
                    selectedColor: AppColors.accentBlue,
                    backgroundColor: Theme.of(context).dividerColor,
                    onSelected: (_) => setState(() => _currentCat = null),
                  ),
                ),
                ...AnimationCategory.values.map((cat) {
                  final isSel = cat == _currentCat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: ThemeGradientMask(role: 'mutedText', child: Text(cat.label, style: TextStyle(fontSize: 11, color: isSel ? AppColors.textPrimary : AppColors.textMuted))),
                      selected: isSel,
                      selectedColor: AppColors.accentBlue,
                      backgroundColor: Theme.of(context).dividerColor,
                      onSelected: (_) => setState(() => _currentCat = cat),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${widget.selectedIds.length} Selected', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accentBlue)),
              Row(
                children: [
                  TextButton(onPressed: () => _toggleAllInCurrent(true), child: ThemeGradientMask(role: 'text', child: Text(_currentCat == null ? 'Select All' : 'Select Category', style: const TextStyle(fontSize: 11)))),
                  TextButton(onPressed: () => _toggleAllInCurrent(false), child: ThemeGradientMask(role: 'mutedText', child: Text('Deselect', style: TextStyle(fontSize: 11, color: AppColors.textMuted)))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: BorderRadius.circular(6), border: Border.all(color: Theme.of(context).dividerColor)),
              child: ListView.separated(
                itemCount: visiblePresets.length,
                separatorBuilder: (_, _) => ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
                itemBuilder: (context, index) {
                  final preset = visiblePresets[index];
                  final isChecked = widget.selectedIds.contains(preset.id);
                  return CheckboxListTile(
                    dense: true,
                    value: isChecked,
                    activeColor: AppColors.accentBlue,
                    title: Row(
                      children: [
                        ThemeGradientMask(role: 'mutedText', child: Icon(preset.icon, size: 16, color: isChecked ? AppColors.accentBlue : AppColors.textMuted)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ThemeGradientMask(role: 'text', child: Text(
                            preset.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: isChecked ? FontWeight.bold : FontWeight.normal, color: AppColors.textPrimary),
                          )),
                        ),
                      ],
                    ),
                    subtitle: ThemeGradientMask(role: 'mutedText', child: Text(preset.description, style: TextStyle(fontSize: 10, color: AppColors.textMuted))),
                    onChanged: (val) {
                      final updated = Set<String>.from(widget.selectedIds);
                      if (val == true) {
                        updated.add(preset.id);
                      } else {
                        updated.remove(preset.id);
                      }
                      widget.onChanged(updated);
                    },
                  );
                },
              ),
            ),
          ),
        ] else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ThemeGradientMask(role: 'range', child: Text('${widget.selectedEasings.length} Interpolations Selected', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accentPurple))),
              Row(
                children: [
                  TextButton(onPressed: () => _toggleAllEasings(true), child: ThemeGradientMask(role: 'text', child: const Text('Select All', style: TextStyle(fontSize: 11)))),
                  TextButton(onPressed: () => _toggleAllEasings(false), child: ThemeGradientMask(role: 'mutedText', child: Text('Deselect', style: TextStyle(fontSize: 11, color: AppColors.textMuted)))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: BorderRadius.circular(6), border: Border.all(color: Theme.of(context).dividerColor)),
              child: ListView.separated(
                itemCount: KeyframeEasing.values.length,
                separatorBuilder: (_, _) => ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
                itemBuilder: (context, index) {
                  final easing = KeyframeEasing.values[index];
                  final isChecked = widget.selectedEasings.contains(easing);
                  return CheckboxListTile(
                    dense: true,
                    value: isChecked,
                    activeColor: AppColors.accentPurple,
                    title: ThemeGradientMask(role: 'text', child: Text(
                      easing.label,
                      style: TextStyle(fontSize: 12, fontWeight: isChecked ? FontWeight.bold : FontWeight.normal, color: AppColors.textPrimary),
                    )),
                    onChanged: (val) {
                      final updated = Set<KeyframeEasing>.from(widget.selectedEasings);
                      if (val == true) {
                        updated.add(easing);
                      } else {
                        updated.remove(easing);
                      }
                      widget.onEasingsChanged(updated);
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}
