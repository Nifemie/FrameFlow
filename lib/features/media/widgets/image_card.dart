import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../models/image_item.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/video_metadata_service.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class ImageCard extends ConsumerWidget {
  final ImageItem item;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const ImageCard({super.key, required this.item, required this.isSelected, required this.onTap, required this.onRemove});

  Widget _buildVideoThumbnail(BuildContext context) {
    final thumb = VideoMetadataService.getCachedThumbnail(item.filePath);
    if (thumb != null && File(thumb).existsSync()) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.file(File(thumb), cacheWidth: 100, fit: BoxFit.cover),
          Container(color: Colors.black38),
          Center(child: ThemeGradientMask(role: 'button', child: Icon(Icons.play_circle_fill_rounded, size: 16, color: Theme.of(context).colorScheme.primary))),
        ],
      );
    }
    // Lazy extract thumbnail in background
    VideoMetadataService.getThumbnailPath(item.filePath);
    return Container(
      color: Colors.black87,
      child: Center(
        child: ThemeGradientMask(role: 'button', child: Icon(Icons.videocam_rounded, size: 20, color: Theme.of(context).colorScheme.primary)),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeProvider);
    final trackBadgeColor = item.trackId == 'track_bg'
        ? theme.iconColor('clipTrackBadge', theme.underlayColor)
        : theme.iconColor('clipTrackBadge', theme.clipColor);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: isSelected ? Theme.of(context).colorScheme.surfaceContainerHighest : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isSelected ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor,
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            children: [
              Container(
                width: 22, height: 22, alignment: Alignment.center,
                decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: BorderRadius.circular(4)),
                child: ThemeGradientMask(role: 'secondaryText', child: Text('${item.orderIndex + 1}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textSecondary))),
              ),
              const SizedBox(width: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  width: 48, height: 36,
                  child: item.isColorBackground
                      ? Container(decoration: BoxDecoration(color: item.backgroundColor ?? Colors.black, gradient: item.backgroundGradient?.toGradient()), child: ThemeGradientMask(role: 'text', child: const Icon(Icons.palette_outlined, size: 18, color: Colors.white70)))
                      : (item.isVideo
                          ? _buildVideoThumbnail(context)
                          : Image.file(File(item.filePath), cacheWidth: 100, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: Theme.of(context).scaffoldBackgroundColor, child: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.broken_image, size: 18, color: AppColors.textMuted))))),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (item.isVideo)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(2),
                              border: Border.all(color: Theme.of(context).colorScheme.primary, width: 0.5),
                            ),
                            child: ThemeGradientMask(role: 'button', child: Text('VIDEO', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary))),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: trackBadgeColor.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(2),
                              border: Border.all(color: trackBadgeColor, width: 0.5),
                            ),
                            child: Text(item.trackId == 'track_bg' ? 'BG' : 'V1', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: trackBadgeColor)),
                          ),
                        Expanded(child: ThemeGradientMask(role: 'text', child: Text(item.isColorBackground ? 'Color Background' : item.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.textColor)))),
                      ],
                    ),
                    const SizedBox(height: 2),
                    ThemeGradientMask(role: 'secondaryText', child: Text('${TimeParser.formatStandard(item.startMs)} - ${TimeParser.formatStandard(item.endMs)} (${(item.durationMs / 1000).toStringAsFixed(1)}s)', style: TextStyle(fontSize: 9.5, color: theme.secondaryTextColor, fontFamily: 'Consolas'))),
                  ],
                ),
              ),
              IconButton(icon: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.close, size: 14, color: theme.secondaryTextColor)), splashRadius: 14, onPressed: onRemove),
            ],
          ),
        ),
      ),
    );
  }
}
