import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/timeline_track_item.dart';
import '../../../models/gradient_spec.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/offline_timestamp_service.dart';
import '../../../services/playback_controller.dart';
import '../../../services/video_playback_engine.dart';
import '../../timestamps/widgets/bulk_timestamp_dialog.dart';
import 'animation_randomisation_dialog.dart';
import 'asset_context_menus.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

const double timelineVerticalScrollFooterExtent = 84.0;

class TrackHeaderColumn extends ConsumerWidget {
  final ScrollController? scrollController;

  const TrackHeaderColumn({super.key, this.scrollController});

  Future<void> _pickMedia(WidgetRef ref, String trackId) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [...AppConstants.supportedImageExtensions, ...AppConstants.supportedVideoExtensions],
      allowMultiple: true,
    );
    if (result != null) {
      final playheadMs = ref.read(playheadPositionProvider);
      ref.read(projectProvider.notifier).addImages(result.paths.whereType<String>().toList(), trackId: trackId, insertAtMs: playheadMs);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider);
    final notifier = ref.read(projectProvider.notifier);
    final tracks = project.effectiveTracks;
    final theme = ref.watch(themeProvider);
    final headerBg = Color.lerp(theme.timelineColor, AppColors.textPrimary, 0.03) ?? theme.timelineColor;

    return Container(
      width: 148,
      decoration: BoxDecoration(color: headerBg, border: Border(right: BorderSide(color: theme.borderColor, width: 1))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 32, padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: theme.borderColor))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ThemeGradientMask(role: 'secondaryText', child: Text('TRACKS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: theme.secondaryTextColor, letterSpacing: 0.5))),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Randomise Animations',
                      icon: theme.iconWithGradient('randomiseAnim', ThemeGradientMask(iconId: 'randomiseAnim', child: Icon(Icons.auto_awesome, size: 14, color: theme.iconColor('randomiseAnim', theme.buttonColor)))),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => showDialog(context: context, builder: (_) => const AnimationRandomisationDialog()),
                    ),
                    const SizedBox(width: 6),
                    PopupMenuButton<String>(
                      tooltip: 'Add Track Layer',
                      icon: theme.iconWithGradient('addTrack', ThemeGradientMask(iconId: 'addTrack', child: Icon(Icons.add, size: 16, color: theme.iconColor('addTrack', theme.buttonColor)))),
                      padding: EdgeInsets.zero,
                      color: Theme.of(context).cardColor,
                      onSelected: (val) {
                        final audioCount = tracks.where((t) => t.type == TrackType.audio).length + 1;
                        final assetCount = tracks
                                .where((t) => t.type == TrackType.mainVideo || t.type == TrackType.overlayVideo)
                                .length +
                            1;
                        if (val == 'assets') {
                          // One user-facing Assets layer accepts both images and videos.
                          // Keep the internal overlay type for additional visual layers.
                          notifier.addTrack(name: 'Assets $assetCount', type: TrackType.overlayVideo);
                        }
                        if (val == 'audio') notifier.addTrack(name: 'Audio Track $audioCount', type: TrackType.audio);
                        if (val == 'text') {
                          final count = tracks.where((t) => t.type == TrackType.text).length + 1;
                          notifier.addTrack(name: 'Text / Titles $count', type: TrackType.text);
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'assets', child: ThemeGradientMask(role: 'text', child: Text('+ Assets', style: TextStyle(fontSize: 11, color: AppColors.textPrimary)))),
                        PopupMenuItem(value: 'text', child: ThemeGradientMask(role: 'text', child: Text('+ Text / Titles Track', style: TextStyle(fontSize: 11, color: AppColors.textPrimary)))),
                        PopupMenuItem(value: 'audio', child: ThemeGradientMask(role: 'text', child: Text('+ Audio / Music Track', style: TextStyle(fontSize: 11, color: AppColors.textPrimary)))),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => SelectionHelper.clearAll(ref),
              child: ReorderableListView.builder(
              scrollController: scrollController,
              buildDefaultDragHandles: false,
              // Match the right timeline's 22 px top drop zone and fixed 84 px footer:
              // the header scroll viewport starts 8 px lower because its title bar is taller
              // than the ruler, so 14 px + 8 px = 22 px at the track row.
              padding: const EdgeInsets.only(top: 14.0, bottom: timelineVerticalScrollFooterExtent),
              itemCount: tracks.length,
              onReorder: notifier.reorderTracks,
              proxyDecorator: (child, index, animation) => Material(
                color: Colors.transparent,
                elevation: 6,
                child: child,
              ),
              itemBuilder: (context, idx) {
                final tr = tracks[idx];
                final isVideo = tr.isVideoOrBg;
                final hasAudioCues = tr.type == TrackType.audio && project.effectiveAudioClips.any((c) => c.wordCues.isNotEmpty);
                final showAudioCues = ref.watch(showAudioWordCuesProvider) && hasAudioCues;
                final defaultBadgeColor = tr.type == TrackType.overlayVideo ? Theme.of(context).colorScheme.primary : (tr.type == TrackType.backgroundUnderlay ? theme.underlayColor : (tr.type == TrackType.text ? theme.textTrackColor : (tr.type == TrackType.audio ? Theme.of(context).colorScheme.primary : theme.clipColor)));
                final badgeColor = tr.customColor ?? defaultBadgeColor;

                return ReorderableDragStartListener(
                  key: ValueKey('track_hdr_${tr.id}'),
                  index: idx,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _buildRow(
                      context: context, label: tr.name, height: isVideo ? 64 : (tr.type == TrackType.text ? 32 : (showAudioCues ? 60 : 38)),
                      isVisible: tr.isVisible, isMuted: tr.isMuted, badgeColor: badgeColor, customColor: tr.customColor, customGradient: tr.colorGradient,
                      hasWordCues: hasAudioCues,
                      showWordCues: showAudioCues,
                      onToggleWordCues: hasAudioCues
                          ? () => ref.read(showAudioWordCuesProvider.notifier).state = !ref.read(showAudioWordCuesProvider)
                          : null,
                      onRename: () => AssetContextMenus.showRenameTrackDialog(context, ref, tr),
                      onTap: () {
                        if (tr.type == TrackType.audio) {
                          final clips = ref.read(projectProvider).effectiveAudioClips;
                          if (clips.isNotEmpty) {
                            SelectionHelper.selectAudioClip(ref, clips.first.id);
                          }
                        }
                      },
                      onToggleVis: () => notifier.toggleTrackVisibility(tr.id),
                      onToggleMute: tr.canMute
                          ? () {
                              notifier.toggleTrackMute(tr.id);
                              final willBeMuted = !tr.isMuted;
                              if (tr.type == TrackType.audio) {
                                ref.read(playbackControllerProvider).setLiveVolume(willBeMuted ? 0.0 : 1.0);
                              } else {
                                VideoPlaybackEngine.setVolume(willBeMuted ? 0.0 : 100.0);
                              }
                            }
                          : null,
                      onAddMedia: isVideo ? () => _pickMedia(ref, tr.id) : null,
                      onAddBg: isVideo ? () => notifier.addColorBackground(trackId: tr.id, insertAtMs: ref.read(playheadPositionProvider)) : null,
                      onAutoArrange: (isVideo || tr.type == TrackType.text) ? () => notifier.autoArrangeFromLeft(trackId: tr.id) : null,
                      onSecondaryTapUp: (details) => AssetContextMenus.showTimelineMenu(
                        context: context,
                        ref: ref,
                        globalPosition: details.globalPosition,
                        track: tr,
                        onAddMedia: isVideo ? () => _pickMedia(ref, tr.id) : null,
                        onAddBg: isVideo ? () => notifier.addColorBackground(trackId: tr.id, insertAtMs: ref.read(playheadPositionProvider)) : null,
                      ),
                      onTimestamp: (isVideo || tr.type == TrackType.audio)
                          ? () => showDialog(
                                context: context,
                                builder: (_) => BulkTimestampDialog(
                                  trackId: tr.id,
                                  trackName: tr.name,
                                  isAudio: tr.type == TrackType.audio,
                                ),
                              )
                          : null,
                      onDelete: () => notifier.removeTrack(tr.id),
                    ),
                  ),
                );
              },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow({
    required BuildContext context, required String label, required double height, required bool isVisible,
    required bool isMuted, required Color badgeColor, Color? customColor, GradientSpec? customGradient, required VoidCallback onToggleVis, VoidCallback? onToggleMute,
    VoidCallback? onAddMedia, VoidCallback? onAddBg, VoidCallback? onAutoArrange, VoidCallback? onTimestamp, VoidCallback? onDelete,
    VoidCallback? onTap, VoidCallback? onRename, void Function(TapUpDetails)? onSecondaryTapUp,
    bool hasWordCues = false, bool showWordCues = false, VoidCallback? onToggleWordCues,
  }) {
    return Consumer(
      builder: (context, ref, _) {
        final theme = ref.watch(themeProvider);
        final cardBg = customColor != null
            ? (Color.lerp(theme.cardSurfaceColor, customColor, 0.35) ?? theme.cardSurfaceColor)
            : theme.cardSurfaceColor;
        final cardBorder = customColor != null
            ? customColor.withValues(alpha: 0.75)
            : theme.borderColor;
        return GestureDetector(
      onSecondaryTapUp: onSecondaryTapUp,
      child: Opacity(
        opacity: isVisible ? 1.0 : 0.48,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
      child: Container(
        height: height, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: customGradient == null ? cardBg : null, gradient: customGradient?.withOpacity(0.35).toGradient(), borderRadius: BorderRadius.circular(4), border: Border.all(color: cardBorder, width: customColor != null || customGradient != null ? 1.0 : 0.5)),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.drag_indicator, size: 12, color: theme.secondaryTextColor.withValues(alpha: 0.7))),
              ),
              const SizedBox(width: 2),
              Container(width: 3, height: 12, decoration: BoxDecoration(color: customGradient == null ? badgeColor : null, gradient: customGradient?.toGradient(), borderRadius: BorderRadius.circular(1.5))),
              const SizedBox(width: 4),
              Expanded(
                child: GestureDetector(
                  onDoubleTap: onRename,
                  child: Tooltip(
                    message: '$label (Double-click to rename)',
                    child: ThemeGradientMask(role: 'text', child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: theme.textColor))),
                  ),
                ),
              ),
              IconButton(icon: theme.iconWithGradient('trackVisibility', ThemeGradientMask(iconId: 'trackVisibility', child: Icon(isVisible ? Icons.visibility : Icons.visibility_off, size: 13, color: isVisible ? theme.iconColor('trackVisibility', theme.textColor) : AppColors.textMuted))), padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: onToggleVis),
              if (height <= 40 && onToggleWordCues != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: showWordCues ? 'Hide Spoken Words' : 'Show Spoken Words',
                  icon: theme.iconWithGradient('audioWordCues', ThemeGradientMask(iconId: 'audioWordCues', child: Icon(showWordCues ? Icons.subtitles : Icons.subtitles_outlined, size: 13, color: showWordCues ? theme.iconColor('audioWordCues', theme.waveformColor) : AppColors.textMuted))),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onToggleWordCues,
                ),
              ],
              if (height <= 40 && onTimestamp != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Set / Import Timestamps',
                  icon: theme.iconWithGradient('trackTimestamp', ThemeGradientMask(iconId: 'trackTimestamp', child: Icon(Icons.access_time, size: 13, color: theme.iconColor('trackTimestamp', theme.buttonColor)))),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onTimestamp,
                ),
              ],
              if (height <= 40 && onAutoArrange != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Auto-Rearrange from Left (Pack)',
                  icon: theme.iconWithGradient('packLeft', ThemeGradientMask(iconId: 'packLeft', child: Icon(Icons.format_align_left, size: 13, color: theme.iconColor('packLeft', AppColors.accentBlue)))),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onAutoArrange,
                ),
              ],
              if (onToggleMute != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: isMuted ? 'Unmute Track' : 'Mute Track',
                  icon: theme.iconWithGradient('trackMute', ThemeGradientMask(iconId: 'trackMute', child: Icon(isMuted ? Icons.volume_off : Icons.volume_up, size: 13, color: isMuted ? theme.errorColor : theme.iconColor('trackMute', theme.textColor)))),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onToggleMute,
                ),
              ],
              if (onDelete != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Delete / Clear Track',
                  icon: theme.iconWithGradient('trackDelete', ThemeGradientMask(iconId: 'trackDelete', child: Icon(Icons.delete_outline, size: 12, color: theme.iconColor('trackDelete', theme.errorColor)))),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: onDelete,
                ),
              ],
            ],
          ),
          if (height > 40) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                if (onTimestamp != null) IconButton(tooltip: 'Import Timestamps', icon: theme.iconWithGradient('trackTimestamp', ThemeGradientMask(iconId: 'trackTimestamp', child: Icon(Icons.access_time, size: 13, color: theme.iconColor('trackTimestamp', theme.buttonColor)))), padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: onTimestamp),
                if (onAddBg != null) ...[
                  const SizedBox(width: 6),
                  IconButton(tooltip: 'Add Solid Color Background', icon: theme.iconWithGradient('trackAddBg', ThemeGradientMask(iconId: 'trackAddBg', child: Icon(Icons.palette_outlined, size: 13, color: theme.iconColor('trackAddBg', theme.underlayColor)))), padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: onAddBg),
                ],
                if (onAddMedia != null) ...[
                  const SizedBox(width: 6),
                  IconButton(tooltip: 'Add Media / Images', icon: theme.iconWithGradient('trackAddMedia', ThemeGradientMask(iconId: 'trackAddMedia', child: Icon(Icons.add_photo_alternate_outlined, size: 13, color: theme.iconColor('trackAddMedia', theme.clipColor)))), padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: onAddMedia),
                ],
                if (onAutoArrange != null) ...[
                  const SizedBox(width: 6),
                  IconButton(tooltip: 'Auto-Rearrange from Left (Pack)', icon: theme.iconWithGradient('packLeft', ThemeGradientMask(iconId: 'packLeft', child: Icon(Icons.format_align_left, size: 13, color: theme.iconColor('packLeft', AppColors.accentBlue)))), padding: EdgeInsets.zero, constraints: const BoxConstraints(), onPressed: onAutoArrange),
                ],
                if (hasWordCues && onToggleWordCues != null) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: showWordCues ? 'Hide Spoken Words Above Audio' : 'Show Spoken Words Above Audio',
                    icon: theme.iconWithGradient('audioWordCues', ThemeGradientMask(iconId: 'audioWordCues', child: Icon(showWordCues ? Icons.subtitles : Icons.subtitles_outlined, size: 13, color: showWordCues ? theme.iconColor('audioWordCues', theme.waveformColor) : AppColors.textMuted))),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: onToggleWordCues,
                  ),
                  if (showWordCues) ...[
                    const SizedBox(width: 4),
                    Consumer(
                      builder: (context, ref, _) {
                        final mode = ref.watch(audioWordCueDisplayModeProvider);
                        return PopupMenuButton<AudioWordCueDisplayMode>(
                          tooltip: 'Wave Words Filter (${mode.label})',
                          padding: EdgeInsets.zero,
                          color: Theme.of(context).cardColor,
                          onSelected: (val) => ref.read(audioWordCueDisplayModeProvider.notifier).state = val,
                          itemBuilder: (_) => AudioWordCueDisplayMode.values
                              .map((m) => PopupMenuItem(
                                    value: m,
                                    child: Row(
                                      children: [
                                        ThemeGradientMask(role: 'secondaryText', child: Icon(
                                          mode == m ? Icons.check : Icons.filter_alt_outlined,
                                          size: 13,
                                          color: mode == m ? theme.waveformColor : theme.secondaryTextColor,
                                        )),
                                        const SizedBox(width: 8),
                                        ThemeGradientMask(role: 'text', child: Text(m.label, style: TextStyle(fontSize: 11.5, color: theme.textColor))),
                                      ],
                                    ),
                                  ))
                              .toList(),
                          child: ThemeGradientMask(role: 'secondaryText', child: Icon(
                            Icons.filter_alt_outlined,
                            size: 13,
                            color: mode == AudioWordCueDisplayMode.allWords
                                ? theme.secondaryTextColor
                                : theme.waveformColor,
                          )),
                        );
                      },
                    ),
                  ],
                ],
              ],
            ),
          ],
        ],
      ),
    ),
    ),
    ),
  );
      },
    );
}
}
