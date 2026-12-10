import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/asset_bin_item.dart';
import '../../../models/image_item.dart';
import '../../../providers/asset_bin_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../services/video_metadata_service.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class ClipInsertButton extends ConsumerWidget {
  final ImageItem afterClip;

  const ClipInsertButton({super.key, required this.afterClip});

  Future<void> _insertAsset(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(projectProvider.notifier);
    final mediaAssets = ref.read(assetBinProvider).where((a) => !a.isAudio).toList();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final cardColor = Theme.of(context).cardColor;
    final primary = Theme.of(context).colorScheme.primary;
    final dividerColor = Theme.of(context).dividerColor;

    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: ThemeGradientMask(role: 'text', child: Text(
          'Insert Asset',
          style: TextStyle(fontSize: 13.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        )),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              dense: true,
              leading: Icon(Icons.folder_open, color: primary, size: 18),
              title: ThemeGradientMask(role: 'text', child: Text('Pick from PC', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
              subtitle: ThemeGradientMask(role: 'secondaryText', child: Text('Select image(s) or video(s) from your computer', style: TextStyle(fontSize: 10, color: AppColors.textSecondary))),
              onTap: () => Navigator.pop(ctx, 'pc'),
            ),
            ListTile(
              dense: true,
              leading: ThemeGradientMask(role: 'clip', child: Icon(Icons.inventory_2_outlined, color: AppColors.clipBlueLight, size: 18)),
              title: ThemeGradientMask(role: 'text', child: Text('Pick from Assets Window', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
              subtitle: ThemeGradientMask(role: 'secondaryText', child: Text(
                mediaAssets.isEmpty
                    ? 'No media items in Assets Window yet'
                    : '${mediaAssets.length} media asset(s) available',
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
              )),
              onTap: () => Navigator.pop(ctx, 'assets'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: ThemeGradientMask(role: 'text', child: const Text('Cancel')),
          ),
        ],
      ),
    );
    if (source == null) return;

    if (source == 'pc') {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          ...AppConstants.supportedImageExtensions,
          ...AppConstants.supportedVideoExtensions,
        ],
        allowMultiple: true,
        dialogTitle: 'Select Image(s) or Video(s)',
      );
      if (result != null && result.paths.isNotEmpty) {
        for (final p in result.paths.whereType<String>()) {
          if (AppConstants.isVideoFile(p)) {
            await VideoMetadataService.resolveDuration(p);
          }
          notifier.insertAssetAfterClip(
            afterClip: afterClip,
            isColorBg: false,
            imagePath: p,
          );
        }
      }
      return;
    }

    if (source == 'assets') {
      if (mediaAssets.isEmpty) {
        messenger?.showSnackBar(
          const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('No media assets in Assets Window yet.'))),
        );
        return;
      }
      if (!context.mounted) return;
      final picked = await showDialog<AssetBinItem>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          title: ThemeGradientMask(role: 'text', child: Text(
            'Pick Asset from Assets Window',
            style: TextStyle(fontSize: 13.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold),
          )),
          content: SizedBox(
            width: 360,
            height: 280,
            child: ListView.separated(
              itemCount: mediaAssets.length,
              separatorBuilder: (_, _) => ThemeGradientMask(role: 'border', child: Divider(height: 1, color: dividerColor)),
              itemBuilder: (_, idx) {
                final asset = mediaAssets[idx];
                return ListTile(
                  dense: true,
                  leading: Icon(
                    asset.isVideo ? Icons.videocam_rounded : Icons.image_outlined,
                    size: 16,
                    color: primary,
                  ),
                  title: ThemeGradientMask(role: 'text', child: Text(
                    asset.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                  )),
                  subtitle: ThemeGradientMask(role: 'secondaryText', child: Text(
                    asset.isVideo ? 'Video' : 'Image',
                    style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                  )),
                  trailing: Icon(Icons.add_circle_outline, size: 16, color: primary),
                  onTap: () => Navigator.of(ctx).pop(asset),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: ThemeGradientMask(role: 'text', child: const Text('Cancel')),
            ),
          ],
        ),
      );
      if (picked != null) {
        if (picked.isVideo) {
          await VideoMetadataService.resolveDuration(picked.filePath);
        }
        notifier.insertAssetAfterClip(
          afterClip: afterClip,
          isColorBg: false,
          imagePath: picked.filePath,
        );
      }
    }
  }

  void _addColorBg(WidgetRef ref) {
    ref.read(projectProvider.notifier).insertAssetAfterClip(
          afterClip: afterClip,
          isColorBg: true,
          color: const Color(0xFF4F46E5),
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'Insert Asset / Background',
      padding: EdgeInsets.zero,
      color: Theme.of(context).cardColor,
      offset: const Offset(0, 24),
      onSelected: (val) {
        if (val == 'asset') _insertAsset(context, ref);
        if (val == 'color') _addColorBg(ref);
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'asset',
          child: Row(
            children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.perm_media_outlined, size: 14, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('+ Insert Asset', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'color',
          child: Row(
            children: [
              ThemeGradientMask(role: 'underlay', child: Icon(Icons.palette_outlined, size: 14, color: AppColors.matte)),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('+ Color Background / Matte', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
            ],
          ),
        ),
      ],
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.textPrimary, width: 1.5),
          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1))],
        ),
        child: Center(child: ThemeGradientMask(role: 'text', child: Icon(Icons.add, size: 13, color: AppColors.textPrimary))),
      ),
    );
  }
}
