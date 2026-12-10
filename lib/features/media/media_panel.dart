import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/natural_sort.dart';
import '../../providers/asset_bin_provider.dart';
import '../../providers/project_provider.dart';
import '../../providers/selection_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/audio_probe_service.dart';
import 'widgets/assets_bin_view.dart';
import 'widgets/audio_drop_card.dart';
import 'widgets/image_list_view.dart';
import 'widgets/media_drop_target.dart';
import '../../core/widgets/theme_gradient_mask.dart';

class MediaPanel extends ConsumerWidget {
  const MediaPanel({super.key});

  void _handleDroppedFiles(BuildContext context, List<String> paths, WidgetRef ref) {
    final mediaPaths = <String>[];
    final audioPaths = <String>[];
    final unsupportedFiles = <String>[];

    for (final path in paths) {
      final type = FileSystemEntity.typeSync(path);
      if (type == FileSystemEntityType.directory) {
        try {
          final dir = Directory(path);
          final folderMedia = <String>[];
          for (final entity in dir.listSync(recursive: true, followLinks: false)) {
            if (entity is File) {
              final ext = p.extension(entity.path).toLowerCase().replaceAll('.', '');
              if (AppConstants.supportedVideoExtensions.contains(ext) || AppConstants.supportedImageExtensions.contains(ext)) {
                folderMedia.add(entity.path);
              } else if (AppConstants.supportedAudioExtensions.contains(ext)) {
                audioPaths.add(entity.path);
              }
            }
          }
          folderMedia.sort((a, b) => NaturalSort.compare(p.basename(a), p.basename(b)));
          mediaPaths.addAll(folderMedia);
        } catch (_) {}
      } else {
        final ext = p.extension(path).toLowerCase().replaceAll('.', '');
        if (AppConstants.supportedVideoExtensions.contains(ext) || AppConstants.supportedImageExtensions.contains(ext)) {
          mediaPaths.add(path);
        } else if (AppConstants.supportedAudioExtensions.contains(ext)) {
          audioPaths.add(path);
        } else {
          unsupportedFiles.add(p.basename(path));
        }
      }
    }

    if (mediaPaths.isNotEmpty) {
      final activeTab = ref.read(leftPanelTabIndexProvider);
      if (activeTab == 1) {
        ref.read(assetBinProvider.notifier).addFiles(mediaPaths);
      } else {
        final playheadMs = ref.read(playheadPositionProvider);
        ref.read(projectProvider.notifier).addImages(mediaPaths, insertAtMs: playheadMs);
      }
    }
    for (final a in audioPaths) {
      AudioProbeService.getAudioDurationMs(a).then((durationMs) {
        ref.read(projectProvider.notifier).addAudioClip(a, p.basename(a), durationMs);
      });
    }

    if (unsupportedFiles.isNotEmpty && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.errorRed,
          content: ThemeGradientMask(role: 'text', child: Text(
            '⚠️ ${unsupportedFiles.length} unsupported file(s) skipped: ${unsupportedFiles.take(3).join(", ")}${unsupportedFiles.length > 3 ? "..." : ""}',
            style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
          )),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final activeTab = ref.watch(leftPanelTabIndexProvider);

    return Container(
      decoration: BoxDecoration(
        color: theme.gradientFor('leftPanel') == null ? theme.leftPanelColor : null,
        gradient: theme.gradientFor('leftPanel')?.toGradient(),
        border: Border(
          right: BorderSide(color: Theme.of(context).dividerColor, width: 1),
        ),
      ),
      child: MediaDropTarget(
        onFilesDropped: (paths) => _handleDroppedFiles(context, paths, ref),
        child: Column(
          children: [
            // Collapsible Panel Header with Clips | Assets Tabs
            Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor, width: 0.8)),
              ),
              child: Row(
                children: [
                  _buildTabButton(ref, 0, 'Clips', Icons.view_list_rounded, activeTab == 0, theme.buttonColor),
                  const SizedBox(width: 4),
                  _buildTabButton(ref, 1, 'Assets', Icons.inventory_2_outlined, activeTab == 1, theme.buttonColor),
                  const Spacer(),
                  Tooltip(
                    message: 'Collapse Clips & Assets Panel',
                    child: IconButton(
                      icon: theme.iconWithGradient('collapseLeftPanel', ThemeGradientMask(iconId: 'collapseLeftPanel', child: Icon(Icons.chevron_left, size: 17, color: theme.iconColor('collapseLeftPanel', AppColors.textSecondary)))),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                      splashRadius: 14,
                      onPressed: () => ref.read(isLeftPanelCollapsedProvider.notifier).state = true,
                    ),
                  ),
                ],
              ),
            ),
            if (activeTab == 0) ...[
              const AudioDropCard(),
              ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
              const Expanded(child: ImageListView()),
            ] else
              const Expanded(child: AssetsBinView()),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton(WidgetRef ref, int index, String label, IconData icon, bool selected, Color accent) {
    final theme = ref.read(themeProvider);
    return Tooltip(
      message: index == 0 ? 'Timeline Clips' : 'Project Assets Window (Stage, Trim, Number & Drag)',
      child: InkWell(
        onTap: () => ref.read(leftPanelTabIndexProvider.notifier).state = index,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.18) : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: selected ? accent.withValues(alpha: 0.7) : Colors.transparent,
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ThemeGradientMask(role: 'secondaryText', child: Icon(icon, size: 13, color: selected ? accent : theme.secondaryTextColor)),
              const SizedBox(width: 4),
              ThemeGradientMask(role: 'secondaryText', child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  color: selected ? theme.textColor : theme.secondaryTextColor,
                ),
              )),
            ],
          ),
        ),
      ),
    );
  }
}
