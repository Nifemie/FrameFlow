import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/animation_preset.dart';
import '../../../models/keyframe_item.dart';
import '../../../services/animation_library.dart';
import '../../../services/animation_randomisation_engine.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class RandomisationPreviewTable extends StatelessWidget {
  final List<ProposedAssignment> assignments;
  final ValueChanged<List<ProposedAssignment>> onAssignmentsChanged;

  const RandomisationPreviewTable({
    super.key,
    required this.assignments,
    required this.onAssignmentsChanged,
  });

  void _updateRow(int index, {AnimationPreset? newPreset, KeyframeEasing? newEasing, bool? isLocked, bool clearPreset = false}) {
    final updated = List<ProposedAssignment>.from(assignments);
    updated[index] = updated[index].copyWith(
      preset: newPreset,
      easing: newEasing,
      isLocked: isLocked,
      clearPreset: clearPreset,
    );
    onAssignmentsChanged(updated);
  }

  @override
  Widget build(BuildContext context) {
    if (assignments.isEmpty) {
      return Center(child: ThemeGradientMask(role: 'mutedText', child: Text('No matching assets found in target scope', style: TextStyle(color: AppColors.textMuted))));
    }

    return Container(
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: BorderRadius.circular(6), border: Border.all(color: Theme.of(context).dividerColor)),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
            child: Row(
              children: [
                SizedBox(width: 28, child: ThemeGradientMask(role: 'mutedText', child: Text('#', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textMuted)))),
                Expanded(flex: 3, child: ThemeGradientMask(role: 'mutedText', child: Text('Asset', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textMuted)))),
                Expanded(flex: 3, child: ThemeGradientMask(role: 'mutedText', child: Text('Animation', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textMuted)))),
                Expanded(flex: 3, child: ThemeGradientMask(role: 'mutedText', child: Text('Interpolation', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textMuted)))),
                SizedBox(width: 34, child: ThemeGradientMask(role: 'mutedText', child: Text('Lock', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textMuted)))),
              ],
            ),
          ),
          ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
          Expanded(
            child: ListView.separated(
              itemCount: assignments.length,
              separatorBuilder: (_, _) => ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
              itemBuilder: (context, idx) {
                final row = assignments[idx];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(width: 28, child: ThemeGradientMask(role: 'mutedText', child: Text('${idx + 1}', style: TextStyle(fontSize: 11, color: AppColors.textMuted)))),
                      Expanded(
                        flex: 3,
                        child: ThemeGradientMask(role: 'text', child: Text(
                          row.asset.displayName,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: AppColors.textPrimary, fontWeight: FontWeight.w500),
                        )),
                      ),
                      Expanded(
                        flex: 3,
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            value: row.preset?.id,
                            isDense: true,
                            isExpanded: true,
                            dropdownColor: AppColors.cardSurface,
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: ThemeGradientMask(role: 'mutedText', child: Text('(Unchanged)', style: TextStyle(fontSize: 11, color: AppColors.textMuted, fontStyle: FontStyle.italic))),
                              ),
                              ...AnimationLibrary.presets.map((p) => DropdownMenuItem<String?>(
                                value: p.id,
                                child: Row(
                                  children: [
                                    Icon(p.icon, size: 13, color: AppColors.accentBlue),
                                    const SizedBox(width: 5),
                                    Expanded(child: ThemeGradientMask(role: 'text', child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: AppColors.textPrimary)))),
                                  ],
                                ),
                              )),
                            ],
                            onChanged: (newId) {
                              if (newId == null) {
                                _updateRow(idx, clearPreset: true);
                              } else {
                                final p = AnimationLibrary.findById(newId);
                                if (p != null) _updateRow(idx, newPreset: p);
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        flex: 3,
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<KeyframeEasing>(
                            value: row.easing,
                            isDense: true,
                            isExpanded: true,
                            dropdownColor: AppColors.cardSurface,
                            items: KeyframeEasing.values
                                .map((e) => DropdownMenuItem(
                                      value: e,
                                      child: ThemeGradientMask(role: 'text', child: Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
                                    ))
                                .toList(),
                            onChanged: row.preset == null
                                ? null
                                : (newE) {
                                    if (newE != null) _updateRow(idx, newEasing: newE);
                                  },
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 34,
                        child: IconButton(
                          iconSize: 16,
                          padding: EdgeInsets.zero,
                          icon: ThemeGradientMask(role: 'mutedText', child: Icon(row.isLocked ? Icons.lock : Icons.lock_open, color: row.isLocked ? AppColors.warningYellow : AppColors.textMuted)),
                          onPressed: () => _updateRow(idx, isLocked: !row.isLocked),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
