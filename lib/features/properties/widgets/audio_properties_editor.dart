import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/audio_clip_item.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import 'audio_range_dialog.dart';
import '../../../services/playback_controller.dart';
import '../../../services/video_playback_engine.dart';
import '../../timestamps/widgets/bulk_timestamp_dialog.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class AudioPropertiesEditor extends ConsumerWidget {
  final AudioClipItem clip;

  const AudioPropertiesEditor({super.key, required this.clip});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider);
    final isClipMuted = clip.volume == 0.0 || project.isAudioMuted;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  ThemeGradientMask(role: 'button', child: Icon(Icons.music_note, size: 16, color: Theme.of(context).colorScheme.primary)),
                  SizedBox(width: 6),
                  ThemeGradientMask(role: 'text', child: Text(
                    'Audio Clip',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                  )),
                ],
              ),
              IconButton(
                icon: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.close, size: 14, color: AppColors.textSecondary)),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => ref.read(selectedAudioClipIdProvider.notifier).state = null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          ThemeGradientMask(role: 'mutedText', child: Text(
            clip.fileName,
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          )),
          const SizedBox(height: 14),
          ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
          const SizedBox(height: 14),

          // Timing & Timestamp Section
          ThemeGradientMask(role: 'secondaryText', child: Text('TIMING & TIMESTAMPS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textSecondary, letterSpacing: 0.8))),
          const SizedBox(height: 8),
          _AudioTimestampEditor(clip: clip),
          const SizedBox(height: 10),

          // Bulk Timestamps Dialog Button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.primary,
                side: BorderSide(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6)),
                padding: const EdgeInsets.symmetric(vertical: 7),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              ),
              icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.playlist_add_check, size: 15, color: Theme.of(context).colorScheme.primary)),
              label: ThemeGradientMask(role: 'buttonText', child: const Text(
                'Bulk Timestamps / CSV...',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              )),
              onPressed: () => showDialog(
                context: context,
                builder: (_) => const BulkTimestampDialog(
                  trackName: 'Audio Track',
                  isAudio: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Quick Alignment buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    side: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                  onPressed: () {
                    ref.read(projectProvider.notifier).moveAudioClipStart(clip.id, 0);
                  },
                  child: ThemeGradientMask(role: 'text', child: Text('Start at 00:00', style: TextStyle(fontSize: 10, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    side: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                  onPressed: () {
                    final playheadMs = ref.read(playheadPositionProvider);
                    ref.read(projectProvider.notifier).moveAudioClipStart(clip.id, playheadMs);
                  },
                  child: ThemeGradientMask(role: 'text', child: Text('Snap to Playhead', style: TextStyle(fontSize: 10, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                ),
              ),
            ],
          ),
          if (project.images.isNotEmpty) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 30,
              child: PopupMenuButton<int>(
                tooltip: 'Snap this audio to start at a specific image',
                color: Theme.of(context).cardColor,
                offset: const Offset(0, 32),
                onSelected: (targetMs) {
                  ref.read(projectProvider.notifier).moveAudioClipStart(clip.id, targetMs);
                },
                itemBuilder: (ctx) => [
                  for (final img in project.images)
                    PopupMenuItem<int>(
                      value: img.startMs,
                      child: Row(
                        children: [
                          ThemeGradientMask(role: 'button', child: Icon(img.isVideo ? Icons.movie : Icons.image, size: 13, color: Theme.of(context).colorScheme.primary)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ThemeGradientMask(role: 'text', child: Text(
                              'Clip #${img.orderIndex + 1}: ${img.displayName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: AppColors.textPrimary),
                            )),
                          ),
                          const SizedBox(width: 8),
                          ThemeGradientMask(role: 'button', child: Text(
                            TimeParser.formatStandard(img.startMs),
                            style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
                          )),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6), width: 0.8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ThemeGradientMask(role: 'button', child: Icon(Icons.photo_library_outlined, size: 12, color: Theme.of(context).colorScheme.primary)),
                      SizedBox(width: 6),
                      ThemeGradientMask(role: 'button', child: Text(
                        'Align to Image in Timeline...',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
                      )),
                      Spacer(),
                      ThemeGradientMask(role: 'button', child: Icon(Icons.arrow_drop_down, size: 16, color: Theme.of(context).colorScheme.primary)),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          // Nudge buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    side: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                  onPressed: () {
                    final target = max(0, clip.startTimelineMs - 1000);
                    ref.read(projectProvider.notifier).moveAudioClipStart(clip.id, target);
                  },
                  child: ThemeGradientMask(role: 'text', child: Text('◀ -1s', style: TextStyle(fontSize: 10, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    side: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                  onPressed: () {
                    final target = clip.startTimelineMs + 1000;
                    ref.read(projectProvider.notifier).moveAudioClipStart(clip.id, target);
                  },
                  child: ThemeGradientMask(role: 'text', child: Text('+1s ▶', style: TextStyle(fontSize: 10, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
          const SizedBox(height: 14),

          // Volume & Mute Controls
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ThemeGradientMask(role: 'secondaryText', child: Text('AUDIO PLAYBACK & VOLUME', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textSecondary, letterSpacing: 0.8))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isClipMuted ? AppColors.errorRed.withValues(alpha: 0.15) : Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: isClipMuted ? AppColors.errorRed.withValues(alpha: 0.5) : Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
                    width: 0.8,
                  ),
                ),
                child: ThemeGradientMask(role: 'error', child: Text(
                  isClipMuted ? 'MUTED' : '${(clip.volume * 100).round()}%',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: isClipMuted ? AppColors.errorRed : Theme.of(context).colorScheme.primary,
                  ),
                )),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Primary Mute Button
          SizedBox(
            width: double.infinity,
            height: 38,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isClipMuted
                    ? AppColors.errorRed.withValues(alpha: 0.2)
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                foregroundColor: AppColors.on(isClipMuted
                    ? AppColors.errorRed.withValues(alpha: 0.2)
                    : Theme.of(context).colorScheme.surfaceContainerHighest),
                side: BorderSide(
                  color: isClipMuted ? AppColors.errorRed : Theme.of(context).colorScheme.primary,
                  width: 1.2,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                elevation: 0,
              ),
              icon: ThemeGradientMask(role: 'buttonText', child: Icon(isClipMuted ? Icons.volume_off : Icons.volume_up, size: 16)),
              label: ThemeGradientMask(role: 'buttonText', child: Text(
                isClipMuted ? 'Muted (Click to Unmute)' : 'Mute Audio',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              )),
              onPressed: () {
                if (isClipMuted) {
                  // Restore volume and unmute track
                  ref.read(projectProvider.notifier).setAudioClipVolume(clip.id, 1.0);
                  if (project.isAudioMuted) {
                    final audioTracks = project.effectiveTracks.where((t) => t.type == TrackType.audio);
                    for (final tr in audioTracks) {
                      if (tr.isMuted) ref.read(projectProvider.notifier).toggleTrackMute(tr.id);
                    }
                  }
                  ref.read(playbackControllerProvider).setLiveVolume(1.0);
                  VideoPlaybackEngine.setVolume(100.0);
                } else {
                  // Mute clip volume and track
                  ref.read(projectProvider.notifier).setAudioClipVolume(clip.id, 0.0);
                  ref.read(playbackControllerProvider).setLiveVolume(0.0);
                  VideoPlaybackEngine.setVolume(0.0);
                }
              },
            ),
          ),
          const SizedBox(height: 10),

          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: isClipMuted ? AppColors.textMuted : Theme.of(context).colorScheme.primary,
              inactiveTrackColor: Theme.of(context).dividerColor,
              thumbColor: isClipMuted ? AppColors.textMuted : Theme.of(context).colorScheme.primary,
              overlayColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
              trackHeight: 3,
            ),
            child: ArrowStepSlider(
              value: clip.volume.clamp(0.0, 2.0),
              min: 0.0,
              max: 2.0,
              divisions: 40,
              onChanged: (val) {
                ref.read(projectProvider.notifier).setAudioClipVolume(clip.id, val);
                ref.read(playbackControllerProvider).setLiveVolume(val);
              },
            ),
          ),
          const SizedBox(height: 4),
          // Quick Volume Presets (Reduce / Boost)
          Row(
            children: [
              _buildVolPreset(ref, 'Mute', 0.0),
              const SizedBox(width: 4),
              _buildVolPreset(ref, '25%', 0.25),
              const SizedBox(width: 4),
              _buildVolPreset(ref, '50%', 0.5),
              const SizedBox(width: 4),
              _buildVolPreset(ref, '100%', 1.0),
              const SizedBox(width: 4),
              _buildVolPreset(ref, '150%', 1.5),
            ],
          ),
          const SizedBox(height: 14),
          ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
          const SizedBox(height: 14),

          // Audio Source Range (In - Out)
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ThemeGradientMask(role: 'button', child: Text('Audio Source Range', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary))),
                    if (clip.sourceDurationMs != null && clip.sourceDurationMs! > 0)
                      ThemeGradientMask(role: 'mutedText', child: Text(
                        'Total: ${TimeParser.formatStandard(clip.sourceDurationMs!)}',
                        style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                      )),
                  ],
                ),
                const SizedBox(height: 4),
                ThemeGradientMask(role: 'text', child: Text(
                  '${TimeParser.formatStandard(clip.fileStartOffsetMs)} → ${TimeParser.formatStandard(clip.fileStartOffsetMs + clip.durationMs)}',
                  style: TextStyle(fontFamily: 'Consolas', fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                )),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  height: 28,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      side: BorderSide(color: Theme.of(context).colorScheme.primary),
                    ),
                    icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.graphic_eq, size: 13, color: Theme.of(context).colorScheme.primary)),
                    label: ThemeGradientMask(role: 'buttonText', child: Text('Cut / Set Range (In - Out)', style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold))),
                    onPressed: () => showDialog(context: context, builder: (_) => AudioRangeDialog(clip: clip)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
          const SizedBox(height: 14),

          // Split & Cut Operations
          ThemeGradientMask(role: 'secondaryText', child: Text('SPLIT & EDIT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textSecondary, letterSpacing: 0.8))),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Consumer(
                  builder: (context, ref, _) {
                    final isPlaying = ref.watch(isPlayingProvider);
                    final playheadMs = isPlaying ? -1 : ref.watch(playheadPositionProvider);
                    final canSplit = !isPlaying &&
                        playheadMs > clip.startTimelineMs + 100 &&
                        playheadMs < clip.endTimelineMs - 100;
                    return OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        backgroundColor: canSplit ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.15) : null,
                        side: BorderSide(color: canSplit ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor),
                      ),
                      icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.content_cut, size: 13, color: Theme.of(context).colorScheme.primary)),
                      label: ThemeGradientMask(role: 'buttonText', child: Text(
                        canSplit ? 'Split at Playhead (S)' : 'Move Playhead & Split',
                        style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                      )),
                      onPressed: () {
                        final curMs = ref.read(playheadPositionProvider);
                        final splitNow = curMs > clip.startTimelineMs + 100 && curMs < clip.endTimelineMs - 100;
                        if (splitNow) {
                          ref.read(projectProvider.notifier).splitAudioAtPlayhead(curMs);
                        } else {
                          final mid = clip.startTimelineMs + (clip.durationMs ~/ 2);
                          ref.read(projectProvider.notifier).splitSpecificAudioClip(clip.id, atTimelineMs: mid);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    side: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                  icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.call_split, size: 13, color: AppColors.textSecondary)),
                  label: ThemeGradientMask(role: 'buttonText', child: Text('Split in Half (50/50)', style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                  onPressed: () {
                    ref.read(projectProvider.notifier).splitSpecificAudioClip(clip.id);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
          const SizedBox(height: 14),

          // Delete Action
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 8),
                side: BorderSide(color: AppColors.errorRed.withValues(alpha: 0.6)),
              ),
              icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.delete_outline, size: 14, color: AppColors.errorRed)),
              label: ThemeGradientMask(role: 'buttonText', child: Text('Delete Audio Clip (Del)', style: TextStyle(fontSize: 11, color: AppColors.errorRed, fontWeight: FontWeight.bold))),
              onPressed: () {
                ref.read(projectProvider.notifier).deleteAudioClip(clip.id);
                ref.read(selectedAudioClipIdProvider.notifier).state = null;
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVolPreset(WidgetRef ref, String label, double vol) {
    final isCurrent = (clip.volume - vol).abs() < 0.04;
    return Expanded(
      child: InkWell(
        onTap: () => ref.read(projectProvider.notifier).setAudioClipVolume(clip.id, vol),
        borderRadius: BorderRadius.circular(3),
        child: Builder(
          builder: (context) => Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isCurrent ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.3) : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(
                color: isCurrent ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor,
                width: isCurrent ? 1.0 : 0.5,
              ),
            ),
            child: ThemeGradientMask(role: 'button', child: Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                color: isCurrent ? Theme.of(context).colorScheme.primary : AppColors.textPrimary.withValues(alpha: 0.7),
              ),
            )),
          ),
        ),
      ),
    );
  }
}

class _AudioTimestampEditor extends ConsumerStatefulWidget {
  final AudioClipItem clip;

  const _AudioTimestampEditor({required this.clip});

  @override
  ConsumerState<_AudioTimestampEditor> createState() => _AudioTimestampEditorState();
}

class _AudioTimestampEditorState extends ConsumerState<_AudioTimestampEditor> {
  late TextEditingController _startCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startCtrl = TextEditingController(text: TimeParser.formatStandard(widget.clip.startTimelineMs));
  }

  @override
  void didUpdateWidget(covariant _AudioTimestampEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clip.id != widget.clip.id ||
        oldWidget.clip.startTimelineMs != widget.clip.startTimelineMs) {
      _startCtrl.text = TimeParser.formatStandard(widget.clip.startTimelineMs);
      _error = null;
    }
  }

  @override
  void dispose() {
    _startCtrl.dispose();
    super.dispose();
  }

  void _submitStart(String val) {
    final parsedMs = TimeParser.parseToMs(val.trim());
    if (parsedMs == null) {
      setState(() => _error = 'Invalid timestamp format (e.g. 00:15 or 1:20)');
      return;
    }
    setState(() => _error = null);
    ref.read(projectProvider.notifier).moveAudioClipStart(widget.clip.id, parsedMs);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: ThemeGradientMask(role: 'text', child: Text('Start Timestamp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
              ),
              ThemeGradientMask(role: 'mutedText', child: Text(
                'End: ${TimeParser.formatStandard(widget.clip.endTimelineMs)}',
                style: TextStyle(fontSize: 10, fontFamily: 'monospace', color: AppColors.textMuted),
              )),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 32,
                  child: TextField(
                    controller: _startCtrl,
                    style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Theme.of(context).scaffoldBackgroundColor,
                      hintText: '00:00.000',
                      hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: Theme.of(context).dividerColor)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: Theme.of(context).dividerColor)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.2)),
                    ),
                    onSubmitted: _submitStart,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                height: 32,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: AppColors.on(Theme.of(context).colorScheme.primary),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  onPressed: () => _submitStart(_startCtrl.text),
                  child: ThemeGradientMask(role: 'text', child: const Text('Set', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 4),
            ThemeGradientMask(role: 'error', child: Text(_error!, style: TextStyle(fontSize: 10, color: AppColors.errorRed))),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ThemeGradientMask(role: 'secondaryText', child: Text('Duration', style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary))),
              ThemeGradientMask(role: 'text', child: Text(TimeParser.formatDetailed(widget.clip.durationMs), style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
            ],
          ),
          if (widget.clip.fileStartOffsetMs > 0) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ThemeGradientMask(role: 'secondaryText', child: Text('Source Offset', style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary))),
                ThemeGradientMask(role: 'text', child: Text(TimeParser.formatDetailed(widget.clip.fileStartOffsetMs), style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
