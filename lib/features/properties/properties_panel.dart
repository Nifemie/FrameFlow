import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/time_parser.dart';
import '../../models/image_item.dart';
import '../../providers/project_provider.dart';
import '../../providers/property_copy_provider.dart';
import '../../providers/selection_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/video_playback_engine.dart';
import '../../services/image_property_copy_service.dart';
import 'widgets/alignment_toolbar.dart';
import 'widgets/asset_animation_editor.dart';
import 'widgets/audio_properties_editor.dart';
import 'widgets/fit_mode_selector.dart';
import 'widgets/inline_color_picker.dart';
import 'widgets/text_properties_editor.dart';
import 'widgets/timestamp_editor.dart';
import 'widgets/video_range_dialog.dart';
import 'widgets/property_copy_paste_actions.dart';
import '../../core/widgets/theme_gradient_mask.dart';

class PropertiesPanel extends ConsumerWidget {
  const PropertiesPanel({super.key});

  Widget _imageCopyPasteActions(BuildContext context, WidgetRef ref, ImageItem item, String section) {
    final changed = ImagePropertyCopyService.changedFields(item, section);
    final kind = 'image:$section';
    return PropertyCopyPasteActions(
      kind: kind,
      section: section,
      hasChangedValues: changed.isNotEmpty,
      onCopy: () {
        ref.read(propertyCopyProvider.notifier).state = PropertyCopyPayload(kind: kind, section: section, values: changed);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Copied ${changed.length} changed setting${changed.length == 1 ? '' : 's'}')),
        );
      },
      onPaste: () {
        final payload = ref.read(propertyCopyProvider);
        if (payload == null || payload.kind != kind || payload.section != section) return;
        final selectedIds = ref.read(selectedClipIdsProvider);
        final targets = ref.read(projectProvider).images.where((target) {
          final selected = selectedIds.isEmpty ? target.id == item.id : selectedIds.contains(target.id);
          return selected && (section != 'Background' || target.isColorBackground);
        });
        final updates = <String, ImageItem>{
          for (final target in targets) target.id: ImagePropertyCopyService.applyFields(target, payload.values),
        };
        ref.read(projectProvider.notifier).updateImagesById(updates);
        if (updates.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Pasted settings to ${updates.length} clip${updates.length == 1 ? '' : 's'}')),
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedId = ref.watch(selectedImageIdProvider);
    final selectedTextId = ref.watch(selectedTextOverlayIdProvider);
    final selectedAudioId = ref.watch(selectedAudioClipIdProvider);
    final project = ref.watch(projectProvider);
    final theme = ref.watch(themeProvider);

    if (selectedAudioId != null && project.effectiveAudioClips.isNotEmpty) {
      final audioClip = project.effectiveAudioClips.where((c) => c.id == selectedAudioId).firstOrNull ??
          project.effectiveAudioClips.firstOrNull;
      if (audioClip != null) {
        return Container(
          width: 280,
          decoration: BoxDecoration(color: theme.gradientFor('rightPanel') == null ? theme.rightPanelColor : null, gradient: theme.gradientFor('rightPanel')?.toGradient(), border: Border(left: BorderSide(color: Theme.of(context).dividerColor, width: 1))),
          child: AudioPropertiesEditor(clip: audioClip),
        );
      }
    }

    if (selectedTextId != null && project.textOverlays.isNotEmpty) {
      final textItem = project.textOverlays.where((t) => t.id == selectedTextId).firstOrNull;
      if (textItem != null) {
        return Container(
          width: 280,
          decoration: BoxDecoration(color: theme.gradientFor('rightPanel') == null ? theme.rightPanelColor : null, gradient: theme.gradientFor('rightPanel')?.toGradient(), border: Border(left: BorderSide(color: Theme.of(context).dividerColor, width: 1))),
          child: TextPropertiesEditor(item: textItem),
        );
      }
    }

    ImageItem? selectedItem;
    bool isLast = false;
    if (selectedId != null && project.images.isNotEmpty) {
      final index = project.images.indexWhere((img) => img.id == selectedId);
      if (index != -1) {
        selectedItem = project.images[index];
        isLast = (index == project.images.length - 1);
      }
    }

    return Container(
      width: 280,
      decoration: BoxDecoration(color: theme.gradientFor('rightPanel') == null ? theme.rightPanelColor : null, gradient: theme.gradientFor('rightPanel')?.toGradient(), border: Border(left: BorderSide(color: Theme.of(context).dividerColor, width: 1))),
      child: selectedItem == null
          ? Center(child: Padding(padding: EdgeInsets.all(16), child: ThemeGradientMask(role: 'mutedText', child: Text('Select an image, background, or text overlay', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textMuted)))))
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ThemeGradientMask(role: 'button', child: Text(
                        selectedItem.isColorBackground
                            ? 'Color Background #${selectedItem.orderIndex + 1}'
                            : 'Clip #${selectedItem.orderIndex + 1}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      )),
                      const SizedBox(height: 2),
                      ThemeGradientMask(role: 'text', child: Text(
                        selectedItem.isColorBackground ? 'Solid Color Background' : selectedItem.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      )),
                    ],
                  ),
                ),

                _buildSection(
                  context,
                  title: 'Timing & Duration',
                  icon: Icons.schedule,
                  children: [
                    Row(
                      children: [
                        _buildStatChip('Start', TimeParser.formatStandard(selectedItem.startMs)),
                        const SizedBox(width: 8),
                        _buildStatChip('End', TimeParser.formatStandard(selectedItem.endMs)),
                        const SizedBox(width: 8),
                        _buildStatChip('Duration', '${(selectedItem.durationMs / 1000).toStringAsFixed(1)}s'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TimestampEditor(item: selectedItem, isLastImage: isLast, hasVoiceOver: project.voiceOver != null),
                  ],
                ),

                _buildSection(
                  context,
                  title: selectedItem.isColorBackground ? 'Background' : 'Framing & Alignment',
                  icon: selectedItem.isColorBackground ? Icons.palette_outlined : Icons.crop_free,
                  trailing: _imageCopyPasteActions(
                    context,
                    ref,
                    selectedItem,
                    selectedItem.isColorBackground ? 'Background' : 'Framing & Alignment',
                  ),
                  children: [
                    if (selectedItem.isColorBackground) ...[
                      ThemeGradientMask(role: 'text', child: Text('Background Color', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                      const SizedBox(height: 6),
                      InlineColorPicker(
                        title: 'Background Color',
                        currentColor: selectedItem.backgroundColor ?? const Color(0xFF1E293B),
                        currentGradient: selectedItem.backgroundGradient,
                        onColorChanged: (c) => ref.read(projectProvider.notifier).updateImageColor(selectedItem!.id, c, recordUndo: false),
                        onGradientChanged: (g) => ref.read(projectProvider.notifier).updateImageGradient(selectedItem!.id, g, recordUndo: false),
                      ),
                    ] else ...[
                      FitModeSelector(currentMode: selectedItem.fitMode, onModeChanged: (mode) => ref.read(projectProvider.notifier).updateFitMode(selectedItem!.id, mode)),
                      const SizedBox(height: 12),
                      const AlignmentToolbar(),
                    ],
                  ],
                ),

                _buildSection(
                  context,
                  title: 'Motion & Effects',
                  icon: Icons.animation,
                  trailing: _imageCopyPasteActions(context, ref, selectedItem, 'Motion & Effects'),
                  children: [
                    AssetAnimationEditor(item: selectedItem),
                  ],
                ),

                if (selectedItem.isVideo) ...[
                  _buildSection(
                    context,
                    title: 'Video Source & Audio',
                    icon: Icons.movie_filter_outlined,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ThemeGradientMask(role: 'button', child: Text('Source Range', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary))),
                          if (selectedItem.sourceDurationMs != null && selectedItem.sourceDurationMs! > 0)
                            ThemeGradientMask(role: 'mutedText', child: Text(
                              'Total: ${TimeParser.formatStandard(selectedItem.sourceDurationMs!)}',
                              style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                            )),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ThemeGradientMask(role: 'text', child: Text(
                        '${TimeParser.formatStandard(selectedItem.sourceStartOffsetMs)} → ${TimeParser.formatStandard(selectedItem.sourceStartOffsetMs + selectedItem.durationMs)}',
                        style: TextStyle(fontFamily: 'Consolas', fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      )),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 30,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            side: BorderSide(color: Theme.of(context).colorScheme.primary),
                          ),
                          icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.movie_filter_outlined, size: 13, color: Theme.of(context).colorScheme.primary)),
                          label: ThemeGradientMask(role: 'buttonText', child: Text('Cut / Set Range (In - Out)', style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold))),
                          onPressed: () => showDialog(context: context, builder: (_) => VideoRangeDialog(item: selectedItem!)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Builder(
                        builder: (context) {
                          final isMuted = selectedItem!.isMuted || project.isTrackMuted(selectedItem.trackId);
                          return SizedBox(
                            width: double.infinity,
                            height: 34,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: isMuted
                                    ? AppColors.errorRed.withValues(alpha: 0.15)
                                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                                foregroundColor: AppColors.on(isMuted
                                    ? AppColors.errorRed.withValues(alpha: 0.15)
                                    : Theme.of(context).colorScheme.surfaceContainerHighest),
                                side: BorderSide(
                                  color: isMuted ? AppColors.errorRed : Theme.of(context).colorScheme.primary,
                                  width: 1.2,
                                ),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                elevation: 0,
                              ),
                              icon: ThemeGradientMask(role: 'buttonText', child: Icon(isMuted ? Icons.volume_off : Icons.volume_up, size: 16)),
                              label: ThemeGradientMask(role: 'buttonText', child: Text(
                                isMuted ? 'Unmute Video Audio' : 'Mute Video Audio',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                              )),
                              onPressed: () {
                                if (isMuted) {
                                  if (project.isTrackMuted(selectedItem!.trackId)) {
                                    ref.read(projectProvider.notifier).toggleTrackMute(selectedItem.trackId);
                                  }
                                  if (selectedItem.isMuted) {
                                    ref.read(projectProvider.notifier).toggleImageMute(selectedItem.id);
                                  }
                                  VideoPlaybackEngine.setVolume(100.0);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('🔊 Video audio unmuted')), duration: Duration(seconds: 1)),
                                  );
                                } else {
                                  ref.read(projectProvider.notifier).toggleImageMute(selectedItem!.id);
                                  VideoPlaybackEngine.setVolume(0.0);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('🔇 Video audio muted')), duration: Duration(seconds: 1)),
                                  );
                                }
                              },
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],

                _buildSection(
                  context,
                  title: 'Clip Actions',
                  icon: Icons.tune,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 7), side: BorderSide(color: Theme.of(context).colorScheme.primary)),
                            icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.content_cut, size: 12, color: Theme.of(context).colorScheme.primary)),
                            label: ThemeGradientMask(role: 'buttonText', child: Text('Split (S)', style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary))),
                            onPressed: () {
                              final playhead = ref.read(playheadPositionProvider);
                              final ok = ref.read(projectProvider.notifier).splitAtPlayhead(playhead);
                              if (!ok) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Position playhead inside clip (>100ms from edges) to split'))));
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 7), side: BorderSide(color: Theme.of(context).dividerColor)),
                            icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.copy, size: 12, color: AppColors.textSecondary)),
                            label: ThemeGradientMask(role: 'buttonText', child: Text('Copy (D)', style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary))),
                            onPressed: () => ref.read(projectProvider.notifier).duplicateImage(selectedItem!.id),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 7), side: BorderSide(color: AppColors.errorRed.withValues(alpha: 0.5))),
                        icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.delete_outline, size: 13, color: AppColors.errorRed)),
                        label: ThemeGradientMask(role: 'buttonText', child: Text('Delete Clip (Del)', style: TextStyle(fontSize: 10.5, color: AppColors.errorRed))),
                        onPressed: () {
                          ref.read(projectProvider.notifier).removeImage(selectedItem!.id);
                          ref.read(selectedImageIdProvider.notifier).state = null;
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
    Widget? trailing,
  }) {
    return _CollapsibleInspectorSection(
      title: title,
      icon: icon,
      trailing: trailing,
      children: children,
    );
  }

  Widget _buildStatChip(String label, String value) {
    return Expanded(
      child: Builder(
        builder: (context) => Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: BorderRadius.circular(4), border: Border.all(color: Theme.of(context).dividerColor)),
          child: Column(
            children: [
              ThemeGradientMask(role: 'mutedText', child: Text(label, style: TextStyle(fontSize: 9, color: AppColors.textMuted))),
              const SizedBox(height: 2),
              ThemeGradientMask(role: 'text', child: Text(value, style: TextStyle(fontFamily: 'Consolas', fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
            ],
          ),
        ),
      ),
    );
  }
}

class _CollapsibleInspectorSection extends StatefulWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  final Widget? trailing;

  const _CollapsibleInspectorSection({
    required this.title,
    required this.icon,
    required this.children,
    this.trailing,
  });

  @override
  State<_CollapsibleInspectorSection> createState() => _CollapsibleInspectorSectionState();
}

class _CollapsibleInspectorSectionState extends State<_CollapsibleInspectorSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: _expanded ? 10 : 8),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _expanded
              ? accent.withValues(alpha: 0.45)
              : Theme.of(context).dividerColor.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _expanded = !_expanded),
                    borderRadius: BorderRadius.circular(5),
                    child: Row(
                      children: [
                        Icon(widget.icon, size: 13, color: accent),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ThemeGradientMask(role: 'secondaryText', child: Text(
                            widget.title.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: _expanded ? AppColors.textPrimary : AppColors.textSecondary,
                            ),
                          )),
                        ),
                        ThemeGradientMask(role: 'secondaryText', child: Icon(
                          _expanded ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right,
                          size: 16,
                          color: _expanded ? accent : AppColors.textSecondary,
                        )),
                      ],
                    ),
                  ),
                ),
                if (widget.trailing != null) widget.trailing!,
              ],
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 10),
            ...widget.children,
          ],
        ],
      ),
    );
  }
}
