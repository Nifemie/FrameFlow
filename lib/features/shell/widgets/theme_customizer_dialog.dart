import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../providers/theme_provider.dart';
import '../../../models/gradient_spec.dart';
import 'advanced_color_picker_dialog.dart';
import 'global_theme_wheel_dialog.dart';
import 'icon_colors_dialog.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class ThemeCustomizerDialog extends ConsumerWidget {
  const ThemeCustomizerDialog({super.key});

  Future<void> _promptSaveTheme(BuildContext context, WidgetRef ref, StudioThemeColors current) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: ThemeGradientMask(role: 'text', child: Text('Save Custom Theme', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
          decoration: const InputDecoration(
            labelText: 'Theme Name',
            hintText: 'e.g. Midnight Blue, Neon Studio',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: ThemeGradientMask(role: 'text', child: const Text('Save')),
          ),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      final saved = ref.read(savedThemesProvider.notifier).saveTheme(name, current);
      ref.read(themeProvider.notifier).applySavedTheme(saved);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final notifier = ref.read(themeProvider.notifier);
    final savedThemes = ref.watch(savedThemesProvider);
    final savedNotifier = ref.read(savedThemesProvider.notifier);

    final items = <({String key, String label, Color color})>[
      (key: 'topPanel', label: 'Top Panel', color: theme.topPanelColor),
      (key: 'leftPanel', label: 'Left Panel', color: theme.leftPanelColor),
      (key: 'rightPanel', label: 'Right Panel', color: theme.rightPanelColor),
      (key: 'viewport', label: 'Viewport', color: theme.viewportColor),
      (key: 'viewportControls', label: 'Viewport Controls', color: theme.viewportControlsColor),
      (key: 'timeline', label: 'Timeline & Background', color: theme.timelineColor),
      (key: 'text', label: 'Text Colour', color: theme.textColor),
      (key: 'button', label: 'Button Colour', color: theme.buttonColor),
      (key: 'playhead', label: 'Playhead Colour', color: theme.playheadColor),
      (key: 'export', label: 'Export Colour', color: theme.exportColor),
      (key: 'range', label: 'Range Colour', color: theme.rangeColor),
      (key: 'waveform', label: 'Audio Waveform Colour', color: theme.waveformColor),
      (key: 'clip', label: 'Timeline Clip Colour', color: theme.clipColor),
      (key: 'textTrack', label: 'Text Track Colour', color: theme.textTrackColor),
      (key: 'cardSurface', label: 'Parent Background', color: theme.cardSurfaceColor),
      (key: 'border', label: 'Border & Divider Colour', color: theme.borderColor),
      (key: 'secondaryText', label: 'Secondary Text Colour', color: theme.secondaryTextColor),
      (key: 'selectionBorder', label: 'Selection / Transform Box', color: theme.selectionBorderColor),
      (key: 'buttonText', label: 'Button Text & Icons', color: theme.buttonTextColor),
      (key: 'captionStyleShare', label: 'Caption Style — Share Button', color: theme.actionButtonColorFor('captionStyleShare', theme.buttonColor)),
      (key: 'captionStyleImport', label: 'Caption Style — Import Button', color: theme.actionButtonColorFor('captionStyleImport', theme.buttonColor)),
      (key: 'voiceOverImport', label: 'Import Voice-Over Button', color: theme.actionButtonColorFor('voiceOverImport', theme.textColor)),
      (key: 'timelineAddMedia', label: 'Timeline — Add Media Button', color: theme.actionButtonColorFor('timelineAddMedia', theme.buttonColor)),
      (key: 'timelineImportFolder', label: 'Timeline — Import Folder Button', color: theme.actionButtonColorFor('timelineImportFolder', theme.buttonColor)),
      (key: 'error', label: 'Error & Delete Colour', color: theme.errorColor),
      (key: 'underlay', label: 'Underlay / Matte Colour', color: theme.underlayColor),
      (key: 'accent', label: 'Accent / Highlight Colour', color: theme.accentColor),
      (key: 'mutedText', label: 'Muted / Hint Text Colour', color: theme.mutedTextColor),
      (key: 'dialog', label: 'Dialogs & Popup Windows', color: theme.dialogColor),
      (key: 'hover', label: 'Hover / Raised Surface', color: theme.hoverColor),
      (key: 'success', label: 'Success Colour', color: theme.successColor),
      (key: 'warning', label: 'Warning / Lock Colour', color: theme.warningColor),
    ];

    return AlertDialog(
      backgroundColor: Theme.of(context).cardColor,
      title: Row(
        children: [
          ThemeGradientMask(role: 'button', child: Icon(Icons.palette_outlined, size: 18, color: theme.buttonColor)),
          const SizedBox(width: 8),
          ThemeGradientMask(role: 'text', child: Text('Customize Appearance', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: theme.textColor))),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ThemeGradientMask(role: 'secondaryText', child: Text('Theme Presets', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.secondaryTextColor))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Default',
                      subtitle: 'Studio Charcoal & Orange',
                      bgPreview: StudioThemeColors.defaultTheme.viewportColor,
                      surfacePreview: StudioThemeColors.defaultTheme.topPanelColor,
                      accentPreview: StudioThemeColors.defaultTheme.buttonColor,
                      isSelected: theme.presetName == 'default',
                      onTap: notifier.applyDefaultTheme,
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Black Theme',
                      subtitle: 'Pure AMOLED Black',
                      bgPreview: StudioThemeColors.blackTheme.viewportColor,
                      surfacePreview: StudioThemeColors.blackTheme.topPanelColor,
                      accentPreview: StudioThemeColors.blackTheme.buttonColor,
                      isSelected: theme.presetName == 'black',
                      onTap: notifier.applyBlackTheme,
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Midnight Indigo',
                      subtitle: 'Deep Navy & Electric Indigo',
                      bgPreview: StudioThemeColors.indigoTheme.viewportColor,
                      surfacePreview: StudioThemeColors.indigoTheme.topPanelColor,
                      accentPreview: StudioThemeColors.indigoTheme.buttonColor,
                      isSelected: theme.presetName == 'indigo',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.indigoTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Emerald Studio',
                      subtitle: 'Forest Charcoal & Mint',
                      bgPreview: StudioThemeColors.emeraldTheme.viewportColor,
                      surfacePreview: StudioThemeColors.emeraldTheme.topPanelColor,
                      accentPreview: StudioThemeColors.emeraldTheme.buttonColor,
                      isSelected: theme.presetName == 'emerald',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.emeraldTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Crimson Pro',
                      subtitle: 'Obsidian & Ruby Red',
                      bgPreview: StudioThemeColors.crimsonTheme.viewportColor,
                      surfacePreview: StudioThemeColors.crimsonTheme.topPanelColor,
                      accentPreview: StudioThemeColors.crimsonTheme.buttonColor,
                      isSelected: theme.presetName == 'crimson',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.crimsonTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Mocha Gold',
                      subtitle: 'Warm Espresso & Amber',
                      bgPreview: StudioThemeColors.mochaTheme.viewportColor,
                      surfacePreview: StudioThemeColors.mochaTheme.topPanelColor,
                      accentPreview: StudioThemeColors.mochaTheme.buttonColor,
                      isSelected: theme.presetName == 'mocha',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.mochaTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Cyber Neon',
                      subtitle: 'Deep Void & Electric Pink',
                      bgPreview: StudioThemeColors.cyberpunkTheme.viewportColor,
                      surfacePreview: StudioThemeColors.cyberpunkTheme.topPanelColor,
                      accentPreview: StudioThemeColors.cyberpunkTheme.buttonColor,
                      isSelected: theme.presetName == 'cyberpunk',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.cyberpunkTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Arctic Frost',
                      subtitle: 'Glacier Slate & Ice Blue',
                      bgPreview: StudioThemeColors.arcticTheme.viewportColor,
                      surfacePreview: StudioThemeColors.arcticTheme.topPanelColor,
                      accentPreview: StudioThemeColors.arcticTheme.buttonColor,
                      isSelected: theme.presetName == 'arctic',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.arcticTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Royal Amethyst',
                      subtitle: 'Velvet Plum & Gold',
                      bgPreview: StudioThemeColors.royalTheme.viewportColor,
                      surfacePreview: StudioThemeColors.royalTheme.topPanelColor,
                      accentPreview: StudioThemeColors.royalTheme.buttonColor,
                      isSelected: theme.presetName == 'royal',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.royalTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Sunset Coral',
                      subtitle: 'Dusk Rose & Peach',
                      bgPreview: StudioThemeColors.sunsetTheme.viewportColor,
                      surfacePreview: StudioThemeColors.sunsetTheme.topPanelColor,
                      accentPreview: StudioThemeColors.sunsetTheme.buttonColor,
                      isSelected: theme.presetName == 'sunset',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.sunsetTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Olive Tactical',
                      subtitle: 'Matte Olive & Lime',
                      bgPreview: StudioThemeColors.oliveTheme.viewportColor,
                      surfacePreview: StudioThemeColors.oliveTheme.topPanelColor,
                      accentPreview: StudioThemeColors.oliveTheme.buttonColor,
                      isSelected: theme.presetName == 'olive',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.oliveTheme),
                    ),
                  ),
                  SizedBox(
                    width: 222,
                    child: _PresetCard(
                      title: 'Graphite Cobalt',
                      subtitle: 'Neutral Ash & Cobalt',
                      bgPreview: StudioThemeColors.graphiteTheme.viewportColor,
                      surfacePreview: StudioThemeColors.graphiteTheme.topPanelColor,
                      accentPreview: StudioThemeColors.graphiteTheme.buttonColor,
                      isSelected: theme.presetName == 'graphite',
                      onTap: () => notifier.applyPresetTheme(StudioThemeColors.graphiteTheme),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ThemeGradientMask(role: 'secondaryText', child: Text('Saved Custom Themes', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.secondaryTextColor))),
                  TextButton.icon(
                    onPressed: () => _promptSaveTheme(context, ref, theme),
                    icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.bookmark_add_outlined, size: 13, color: theme.buttonColor)),
                    label: ThemeGradientMask(role: 'buttonText', child: Text('Save Current Theme', style: TextStyle(fontSize: 11, color: theme.buttonColor))),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
              if (savedThemes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: ThemeGradientMask(role: 'secondaryText', child: Text('No saved custom themes yet. Customize colors below and click "Save Current Theme".', style: TextStyle(fontSize: 11, color: theme.secondaryTextColor))),
                )
              else ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: savedThemes.map((saved) {
                    final isSelected = theme.presetName == 'saved:${saved.id}';
                    return InkWell(
                      onTap: () => notifier.applySavedTheme(saved),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isSelected ? saved.colors.buttonColor : Theme.of(context).dividerColor,
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(color: saved.colors.viewportColor, shape: BoxShape.circle, border: Border.all(color: theme.borderColor)),
                            ),
                            const SizedBox(width: 3),
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(color: saved.colors.buttonColor, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 6),
                            ThemeGradientMask(role: 'text', child: Text(saved.name, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.textColor))),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => savedNotifier.deleteTheme(saved.id),
                              child: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.close, size: 12, color: theme.secondaryTextColor)),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],

              const SizedBox(height: 14),
              ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
              const SizedBox(height: 12),
              InkWell(
                onTap: () => showDialog<void>(
                  context: context,
                  barrierDismissible: false,
                  barrierColor: Colors.black26,
                  builder: (_) => const GlobalThemeWheelDialog(),
                ),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: theme.buttonColor.withValues(alpha: 0.75), width: 1.1),
                  ),
                  child: Row(
                    children: [
                      ThemeGradientMask(role: 'button', child: Icon(Icons.color_lens_outlined, size: 17, color: theme.buttonColor)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ThemeGradientMask(role: 'text', child: Text('Global Color Wheel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: theme.textColor))),
                            ThemeGradientMask(role: 'secondaryText', child: Text('Auto-generate full theme, text & icons live from one wheel', style: TextStyle(fontSize: 10, color: theme.secondaryTextColor))),
                          ],
                        ),
                      ),
                      ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.chevron_right, size: 18, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => const IconColorsDialog(),
                ),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: theme.buttonColor.withValues(alpha: 0.6), width: 1),
                  ),
                  child: Row(
                    children: [
                      ThemeGradientMask(role: 'button', child: Icon(Icons.apps, size: 17, color: theme.buttonColor)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ThemeGradientMask(role: 'text', child: Text('Icons', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: theme.textColor))),
                            ThemeGradientMask(role: 'secondaryText', child: Text('Customize individual colors for all software icons', style: TextStyle(fontSize: 10, color: theme.secondaryTextColor))),
                          ],
                        ),
                      ),
                      ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.chevron_right, size: 18, color: theme.secondaryTextColor)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ThemeGradientMask(role: 'secondaryText', child: Text('Custom Colors (Wheel, HSL, RGB & Recommended)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.secondaryTextColor))),
              const SizedBox(height: 4),
              ThemeGradientMask(role: 'secondaryText', child: Text(
                'Button Text & Icons styles the shared button role. Caption Share/Import, Voice-Over Import, and timeline Add Media/Import Folder use dedicated bars below. Individual icons are still editable in Icons.',
                style: TextStyle(fontSize: 9.5, color: theme.secondaryTextColor),
              )),
              const SizedBox(height: 8),
              ...items.map((item) => _ColorSettingRow(
                    label: item.label,
                    color: item.color,
                    gradient: theme.gradientFor(item.key),
                    textColor: theme.textColor,
                    secondaryTextColor: theme.secondaryTextColor,
                    onColorPicked: (c) => notifier.updateColor(item.key, c),
                    onGradientPicked: (g) => notifier.updateGradient(item.key, g),
                  )),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: ElevatedButton.icon(
                  onPressed: () {},
                  icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.check_circle_outline, size: 15)),
                  label: ThemeGradientMask(role: 'buttonText', child: const Text('Live button preview')),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: notifier.applyDefaultTheme,
          child: ThemeGradientMask(role: 'secondaryText', child: Text('Reset to Default', style: TextStyle(color: theme.secondaryTextColor))),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.buttonColor,
            foregroundColor: theme.buttonForegroundColor,
          ),
          onPressed: () => Navigator.pop(context),
          child: ThemeGradientMask(role: 'text', child: const Text('Done')),
        ),
      ],
    );
  }
}

class _PresetCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color bgPreview;
  final Color surfacePreview;
  final Color accentPreview;
  final bool isSelected;
  final VoidCallback onTap;

  const _PresetCard({
    required this.title,
    required this.subtitle,
    required this.bgPreview,
    required this.surfacePreview,
    required this.accentPreview,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? accentPreview : Theme.of(context).dividerColor, width: isSelected ? 1.6 : 1),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 26,
              decoration: BoxDecoration(
                color: bgPreview,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Column(
                children: [
                  Container(height: 6, color: surfacePreview),
                  const Spacer(),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      width: 10,
                      height: 4,
                      margin: const EdgeInsets.all(3),
                      decoration: BoxDecoration(color: accentPreview, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Theme.of(context).textTheme.bodyMedium?.color)),
                  ThemeGradientMask(role: 'secondaryText', child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: Theme.of(context).textTheme.bodySmall?.color))),
                ],
              ),
            ),
            if (isSelected) Icon(Icons.check_circle, size: 15, color: accentPreview),
          ],
        ),
      ),
    );
  }
}

class _ColorSettingRow extends StatelessWidget {
  final String label;
  final Color color;
  final GradientSpec? gradient;
  final Color textColor;
  final Color secondaryTextColor;
  final ValueChanged<Color> onColorPicked;
  final ValueChanged<GradientSpec?> onGradientPicked;

  const _ColorSettingRow({
    required this.label,
    required this.color,
    required this.gradient,
    required this.textColor,
    required this.secondaryTextColor,
    required this.onColorPicked,
    required this.onGradientPicked,
  });

  String _hex(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: InkWell(
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => AdvancedColorPickerDialog(
            title: label,
            initialColor: color,
            initialGradient: gradient,
            onColorChanged: onColorPicked,
            onGradientChanged: onGradientPicked,
          ),
        ),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Theme.of(context).dividerColor, width: 0.7),
          ),
          child: Row(
            children: [
              Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: textColor))),
              Text(
                _hex(gradient == null ? color : gradient!.stops.first.color),
                style: TextStyle(fontFamily: 'Consolas', fontSize: 11, color: secondaryTextColor),
              ),
              const SizedBox(width: 10),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: gradient == null ? color : null,
                  gradient: gradient?.toGradient(),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
