import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/image_item.dart';
import '../../../providers/project_provider.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

/// Dialog for cutting and selecting an exact source time range [In..Out] from a video.
/// Example: selecting 05:00 to 08:00 from a 10:00 video results in a 03:00 timeline clip.
class VideoRangeDialog extends ConsumerStatefulWidget {
  final ImageItem item;

  const VideoRangeDialog({super.key, required this.item});

  @override
  ConsumerState<VideoRangeDialog> createState() => _VideoRangeDialogState();
}

class _VideoRangeDialogState extends ConsumerState<VideoRangeDialog> {
  late TextEditingController _startCtrl;
  late TextEditingController _endCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final startMs = widget.item.sourceStartOffsetMs;
    final endMs = startMs + widget.item.durationMs;
    _startCtrl = TextEditingController(text: TimeParser.formatStandard(startMs));
    _endCtrl = TextEditingController(text: TimeParser.formatStandard(endMs));
  }

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  int? get _parsedStart => TimeParser.parseToMs(_startCtrl.text);
  int? get _parsedEnd => TimeParser.parseToMs(_endCtrl.text);

  void _apply() {
    final start = _parsedStart;
    final end = _parsedEnd;
    if (start == null || end == null) {
      setState(() => _error = 'Enter valid timestamps (e.g. 05:00 or 05:00.500)');
      return;
    }
    if (end <= start + 200) {
      setState(() => _error = 'End time must be at least 0.2s after Start time');
      return;
    }
    final maxDur = widget.item.sourceDurationMs;
    if (maxDur != null && maxDur > 0 && end > maxDur) {
      setState(() => _error = 'End time exceeds video length (${TimeParser.formatStandard(maxDur)})');
      return;
    }
    ref.read(projectProvider.notifier).updateVideoSourceRange(widget.item.id, start, end);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final totalSource = widget.item.sourceDurationMs;
    final s = _parsedStart;
    final e = _parsedEnd;
    final previewDurMs = (s != null && e != null && e > s) ? (e - s) : null;

    return AlertDialog(
      backgroundColor: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Row(
        children: [
          ThemeGradientMask(role: 'button', child: Icon(Icons.movie_filter_outlined, size: 18, color: Theme.of(context).colorScheme.primary)),
          const SizedBox(width: 8),
          ThemeGradientMask(role: 'text', child: Text('Set Video Source Range', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ThemeGradientMask(role: 'text', child: Text(
              widget.item.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            )),
            if (totalSource != null && totalSource > 0) ...[
              const SizedBox(height: 4),
              ThemeGradientMask(role: 'secondaryText', child: Text(
                'Total video length: ${TimeParser.formatStandard(totalSource)}',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              )),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ArrowStepWrapper(
                    controller: _startCtrl,
                    isTimestamp: true,
                    onStepApplied: (_) => setState(() => _error = null),
                    child: TextField(
                      controller: _startCtrl,
                      onChanged: (_) => setState(() => _error = null),
                      style: TextStyle(fontFamily: 'Consolas', fontSize: 13, color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Start (In)',
                        labelStyle: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                        hintText: '05:00',
                        filled: true,
                        fillColor: Theme.of(context).scaffoldBackgroundColor,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.arrow_forward, size: 16, color: AppColors.textMuted)),
                ),
                Expanded(
                  child: ArrowStepWrapper(
                    controller: _endCtrl,
                    isTimestamp: true,
                    onStepApplied: (_) => setState(() => _error = null),
                    child: TextField(
                      controller: _endCtrl,
                      onChanged: (_) => setState(() => _error = null),
                      style: TextStyle(fontFamily: 'Consolas', fontSize: 13, color: AppColors.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'End (Out)',
                        labelStyle: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                        hintText: '08:00',
                        filled: true,
                        fillColor: Theme.of(context).scaffoldBackgroundColor,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (previewDurMs != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    ThemeGradientMask(role: 'button', child: Icon(Icons.timer_outlined, size: 14, color: Theme.of(context).colorScheme.primary)),
                    const SizedBox(width: 6),
                    ThemeGradientMask(role: 'button', child: Text(
                      'Output Clip Duration: ${TimeParser.formatStandard(previewDurMs)} (${(previewDurMs / 1000).toStringAsFixed(1)}s)',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
                    )),
                  ],
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              ThemeGradientMask(role: 'error', child: Text(_error!, style: TextStyle(fontSize: 11, color: AppColors.errorRed))),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: AppColors.on(Theme.of(context).colorScheme.primary)),
          onPressed: _apply,
          child: ThemeGradientMask(role: 'text', child: const Text('Apply Range')),
        ),
      ],
    );
  }
}
