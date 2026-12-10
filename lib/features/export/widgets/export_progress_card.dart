import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class ExportProgressCard extends StatelessWidget {
  final double progress;
  final String statusText;
  final bool isCompleted;
  final String? outputPath;
  final VoidCallback onCancel;
  final VoidCallback onClose;

  const ExportProgressCard({
    super.key,
    required this.progress,
    required this.statusText,
    required this.isCompleted,
    this.outputPath,
    required this.onCancel,
    required this.onClose,
  });

  void _openVideo() {
    if (outputPath != null && File(outputPath!).existsSync()) {
      Process.run('explorer.exe', [outputPath!]);
    }
  }

  void _openFolder() {
    if (outputPath != null && File(outputPath!).existsSync()) {
      Process.run('explorer.exe', ['/select,${outputPath!}']);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = (progress * 100).toStringAsFixed(1);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ThemeGradientMask(role: 'clip', child: Icon(
              isCompleted ? Icons.check_circle : Icons.hourglass_top_rounded,
              color: isCompleted ? AppColors.exportGreen : AppColors.clipBlue,
              size: 20,
            )),
            const SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text(
              isCompleted ? 'Video Export Complete!' : 'Exporting Video ($pct%)',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            )),
          ],
        ),
        const SizedBox(height: 16),

        // Progress indicator
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: ThemeGradientMask(
            role: isCompleted ? 'success' : 'clip',
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              valueColor: AlwaysStoppedAnimation(
                isCompleted ? AppColors.exportGreen : AppColors.clipBlue,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        ThemeGradientMask(role: 'mutedText', child: Text(
          statusText,
          style: TextStyle(fontSize: 11, color: AppColors.textMuted),
        )),
        const SizedBox(height: 20),

        // Action Buttons
        if (isCompleted)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  side: BorderSide(color: Theme.of(context).dividerColor),
                ),
                onPressed: _openFolder,
                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.folder_open, size: 16)),
                label: ThemeGradientMask(role: 'buttonText', child: const Text('Show in Folder')),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: AppTheme.withRoleGradient(
                  ElevatedButton.styleFrom(
                    backgroundColor: AppColors.current.gradientFor('success') == null ? AppColors.exportGreen : Colors.transparent,
                    foregroundColor: AppColors.current.gradientFor('success') == null
                        ? AppColors.on(AppColors.exportGreen)
                        : AppColors.current.foregroundForGradient(AppColors.current.gradientFor('success')!),
                  ),
                  AppColors.current,
                  'success',
                ),
                onPressed: _openVideo,
                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.play_arrow, size: 16)),
                label: ThemeGradientMask(role: 'buttonText', child: const Text('Play Video')),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: onClose, child: ThemeGradientMask(role: 'text', child: const Text('Close'))),
            ],
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onCancel,
                child: ThemeGradientMask(role: 'error', child: Text('Cancel Export', style: TextStyle(color: AppColors.errorRed))),
              ),
            ],
          ),
      ],
    );
  }
}
