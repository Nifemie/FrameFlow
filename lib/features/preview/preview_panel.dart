import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/image_item.dart';
import '../../models/timeline_track_item.dart';
import '../../providers/asset_bin_provider.dart';
import '../../providers/project_provider.dart';
import '../../providers/selection_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/timing_engine.dart';
import 'widgets/asset_bin_preview.dart';
import 'widgets/preview_canvas.dart';
import 'widgets/transport_controls.dart';

class PreviewPanel extends ConsumerWidget {
  const PreviewPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider);
    final playheadMs = ref.watch(playheadPositionProvider);

    // Bottom-to-top track order: tracks lower in the timeline render at the back,
    // tracks higher in the timeline render on top.
    final bottomToTopTracks = project.effectiveTracks.reversed.toList();
    final bottomToTopTrackIds = bottomToTopTracks.map((t) => t.id).toList();
    final textTrack = bottomToTopTracks.where((t) => t.type == TrackType.text).firstOrNull;
    final textTrackId = textTrack?.id ?? 'track_t1';
    final textTrackIds = project.effectiveTracks.where((t) => t.type == TrackType.text).map((t) => t.id).toList();
    final legacyTextTrackId = project.effectiveTracks.where((t) => t.type == TrackType.text).firstOrNull?.id ?? textTrackId;
    final visibleTextTrackIds = project.effectiveTracks.where((t) => t.type == TrackType.text && t.isVisible).map((t) => t.id).toList();

    final activeLayers = <({ImageItem image, bool isVisible})>[];
    for (final tr in bottomToTopTracks) {
      if (!tr.isVideoOrBg) continue;
      final trImages = project.imagesForTrack(tr.id);
      if (trImages.isNotEmpty) {
        final idx = TimingEngine.findActiveImageIndex(trImages, playheadMs);
        if (idx >= 0 && idx < trImages.length) {
          activeLayers.add((image: trImages[idx], isVisible: tr.isVisible));
        }
      }
    }

    final isTextVisible = project.isTrackVisible(textTrackId);
    final theme = ref.watch(themeProvider);
    final previewedBinId = ref.watch(previewedAssetBinIdProvider);
    final binAssets = ref.watch(assetBinProvider);
    final previewedAsset = previewedBinId == null
        ? null
        : binAssets.where((a) => a.id == previewedBinId).firstOrNull;

    return Container(
      decoration: BoxDecoration(
        color: theme.gradientFor('viewport') == null ? theme.viewportColor : null,
        gradient: theme.gradientFor('viewport')?.toGradient(),
      ),
      child: Column(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => SelectionHelper.clearAll(ref),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: previewedAsset != null
                    ? AssetBinPreview(
                        item: previewedAsset,
                        aspectRatio: project.aspectRatio,
                      )
                    : PreviewCanvas(
                        activeLayers: activeLayers,
                        aspectRatio: project.aspectRatio,
                        hasMedia: project.images.isNotEmpty || project.voiceOver != null,
                        textOverlays: project.textOverlays,
                        playheadMs: playheadMs,
                        isTextTrackVisible: isTextVisible,
                        bottomToTopTrackIds: bottomToTopTrackIds,
                        textTrackId: textTrackId,
                        textTrackIds: textTrackIds,
                        visibleTextTrackIds: visibleTextTrackIds,
                        legacyTextTrackId: legacyTextTrackId,
                      ),
              ),
            ),
          ),
          const TransportControls(),
        ],
      ),
    );
  }
}
