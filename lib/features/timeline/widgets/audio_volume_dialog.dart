import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/audio_clip_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../services/playback_controller.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class AudioVolumeDialog extends ConsumerStatefulWidget {
  final AudioClipItem clip;

  const AudioVolumeDialog({super.key, required this.clip});

  @override
  ConsumerState<AudioVolumeDialog> createState() => _AudioVolumeDialogState();
}

class _AudioVolumeDialogState extends ConsumerState<AudioVolumeDialog> {
  late double _volume;
  late int _durationMs;

  @override
  void initState() {
    super.initState();
    _volume = widget.clip.volume;
    _durationMs = widget.clip.durationMs;
  }

  void _adjustTrim(int deltaMs) {
    final newDur = (_durationMs + deltaMs).clamp(500, 3600000);
    setState(() => _durationMs = newDur);
    ref.read(projectProvider.notifier).trimAudioClip(widget.clip.id, newDur);
  }

  @override
  Widget build(BuildContext context) {
    final playheadMs = ref.watch(playheadPositionProvider);
    final canSplit = playheadMs > widget.clip.startTimelineMs + 100 &&
        playheadMs < widget.clip.startTimelineMs + _durationMs - 100;

    return AlertDialog(
      backgroundColor: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Row(
        children: [
          ThemeGradientMask(role: 'button', child: Icon(Icons.audiotrack, color: Theme.of(context).colorScheme.primary, size: 20)),
          const SizedBox(width: 8),
          Expanded(
            child: ThemeGradientMask(role: 'text', child: Text(
              widget.clip.fileName,
              style: TextStyle(fontSize: 14, color: AppColors.textPrimary, fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            )),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ThemeGradientMask(role: 'secondaryText', child: Text('Volume Level', style: TextStyle(fontSize: 12, color: AppColors.textSecondary))),
                ThemeGradientMask(role: 'button', child: Text('${(_volume * 100).round()}%',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary))),
              ],
            ),
            ArrowStepSlider(
              value: _volume,
              min: 0.0,
              max: 1.5,
              divisions: 30,
              activeColor: Theme.of(context).colorScheme.primary,
              inactiveColor: Theme.of(context).dividerColor,
              onChanged: (val) {
                setState(() => _volume = val);
                ref.read(projectProvider.notifier).setAudioClipVolume(widget.clip.id, val);
                ref.read(playbackControllerProvider).setLiveVolume(val);
              },
            ),
            ThemeGradientMask(role: 'border', child: Divider(color: Theme.of(context).dividerColor, height: 16)),
            ThemeGradientMask(role: 'secondaryText', child: Text('Trim Duration', style: TextStyle(fontSize: 12, color: AppColors.textSecondary))),
            const SizedBox(height: 6),
            Row(
              children: [
                ThemeGradientMask(role: 'text', child: Text(
                  '${TimeParser.formatStandard(_durationMs)} (${(_durationMs / 1000).toStringAsFixed(1)}s)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary.withValues(alpha: 0.7)),
                )),
                const Spacer(),
                _trimBtn('-1s', () => _adjustTrim(-1000)),
                const SizedBox(width: 4),
                _trimBtn('-0.5s', () => _adjustTrim(-500)),
                const SizedBox(width: 4),
                _trimBtn('+0.5s', () => _adjustTrim(500)),
                const SizedBox(width: 4),
                _trimBtn('+1s', () => _adjustTrim(1000)),
              ],
            ),
            if (canSplit) ...[
              ThemeGradientMask(role: 'border', child: Divider(color: Theme.of(context).dividerColor, height: 16)),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.primary,
                    side: BorderSide(color: Theme.of(context).colorScheme.primary),
                  ),
                  icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.call_split, size: 16)),
                  label: ThemeGradientMask(role: 'buttonText', child: Text('Split at Playhead (${TimeParser.formatStandard(playheadMs)})')),
                  onPressed: () {
                    ref.read(projectProvider.notifier).splitAudioAtPlayhead(playheadMs);
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ],
            ThemeGradientMask(role: 'border', child: Divider(color: Theme.of(context).dividerColor, height: 16)),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: AppColors.errorRed),
                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.delete_outline, size: 16)),
                label: ThemeGradientMask(role: 'buttonText', child: const Text('Delete Audio Track')),
                onPressed: () {
                  ref.read(playbackControllerProvider).stopAudioIfActive(widget.clip.id);
                  ref.read(projectProvider.notifier).deleteAudioClip(widget.clip.id);
                  Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ThemeGradientMask(role: 'text', child: Text('Done', style: TextStyle(color: AppColors.textPrimary))),
        ),
      ],
    );
  }

  Widget _trimBtn(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: ThemeGradientMask(role: 'text', child: Text(label, style: TextStyle(fontSize: 10, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
      ),
    );
  }
}
