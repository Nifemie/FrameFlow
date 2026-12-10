import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/text_overlay_item.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/text_editing_service.dart';
import 'asset_context_menus.dart';
import 'text_timeline_item.dart';

class TextTimelineStrip extends ConsumerWidget {
  final double pxPerSec;
  final double contentWidth;
  final String trackId;
  const TextTimelineStrip({
    super.key,
    required this.pxPerSec,
    required this.contentWidth,
    required this.trackId,
  });

  void _addTextClamped(
    WidgetRef ref,
    List<TextOverlayItem> overlays,
    int startMs, {
    int? exactEndMs,
    required String trackId,
  }) {
    final safeStart = max(0, startMs);
    int durationMs;
    if (exactEndMs != null && exactEndMs > safeStart) {
      durationMs = max(50, exactEndMs - safeStart);
    } else {
      final nextStarts = overlays.where((o) => o.startMs > safeStart).map((o) => o.startMs);
      final nextStart = nextStarts.isEmpty ? null : nextStarts.reduce(min);
      if (nextStart != null) {
        durationMs = max(50, min(3000, nextStart - safeStart));
      } else {
        durationMs = 3000;
      }
    }
    final newOverlay = TextEditingService.createDefaultOverlay(
      startMs: safeStart,
      durationMs: durationMs,
      trackId: trackId,
    );
    ref.read(projectProvider.notifier).addTextOverlay(newOverlay);
    SelectionHelper.selectTextOverlay(ref, newOverlay.id);
  }

  (int, int) _emptyRangeAt(List<TextOverlayItem> overlays, int totalDurationMs, int clickMs) {
    int prevEnd = 0;
    int? nextStart;
    for (final item in overlays) {
      if (item.endMs <= clickMs && item.endMs > prevEnd) {
        prevEnd = item.endMs;
      }
      if (item.startMs > clickMs && (nextStart == null || item.startMs < nextStart)) {
        nextStart = item.startMs;
      }
    }
    final end = nextStart ?? max(clickMs + 3000, totalDurationMs);
    return (prevEnd, max(prevEnd, end));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider);
    final allOverlays = project.textOverlays;
    final firstTextTrackId = project.effectiveTracks.where((t) => t.type == TrackType.text).firstOrNull?.id;
    final overlays = allOverlays.where((o) => o.trackId == trackId || (o.trackId == null && trackId == firstTextTrackId)).toList();
    final selectedId = ref.watch(selectedTextOverlayIdProvider);
    final selectedIds = ref.watch(selectedTextOverlayIdsProvider);
    final textTrack = project.effectiveTracks.where((t) => t.id == trackId && t.type == TrackType.text).firstOrNull;
    final theme = ref.watch(themeProvider);
    final textAccent = theme.textTrackColor;

    final sharedBoundaries = <int>{
      0,
      for (final m in project.markers) m.timestampMs,
      for (final img in project.images) ...[img.startMs, img.endMs],
      for (final ac in project.effectiveAudioClips) ...[ac.startTimelineMs, ac.endTimelineMs],
    };

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: textTrack == null
          ? null
          : (details) {
              final clickMs = ((details.localPosition.dx.clamp(0.0, contentWidth) / pxPerSec) * 1000).round();
              final (emptyStart, emptyEnd) = _emptyRangeAt(overlays, project.totalDurationMs, clickMs);
              AssetContextMenus.showTimelineMenu(
                context: context,
                ref: ref,
                globalPosition: details.globalPosition,
                track: textTrack,
                clickMs: clickMs,
                emptyStartMs: emptyStart,
                emptyEndMs: emptyEnd,
                onAddText: () => _addTextClamped(ref, overlays, clickMs, trackId: trackId),
                onFillEmptyWithText: () => _addTextClamped(ref, overlays, emptyStart, exactEndMs: emptyEnd, trackId: trackId),
              );
            },
      child: SizedBox(
        width: contentWidth,
        height: 32,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final item in overlays) ...[
              TextTimelineItem(
                key: ValueKey(item.id),
                item: item,
                pxPerSec: pxPerSec,
                isSelected: item.id == selectedId || selectedIds.contains(item.id),
                nextItemStartMs: overlays
                    .where((other) => other.id != item.id && other.startMs >= item.startMs)
                    .map((other) => other.startMs)
                    .fold<int?>(null, (best, s) => best == null || s < best ? s : best),
                boundaries: [
                  ...sharedBoundaries,
                  for (final other in overlays)
                    if (other.id != item.id) ...[other.startMs, other.endMs],
                ],
              ),
            ],
            Consumer(
              builder: (context, ref, _) {
                if (ref.watch(isPlayingProvider)) return const SizedBox.shrink();
                final playheadMs = ref.watch(playheadPositionProvider);
                return Positioned(
                  left: (playheadMs / 1000) * pxPerSec + 2,
                  top: 5,
                  child: Tooltip(
                    message: 'Add Text at Playhead',
                    child: InkWell(
                      onTap: () => _addTextClamped(ref, overlays, playheadMs, trackId: trackId),
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: theme.cardSurfaceColor,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: textAccent, width: 1),
                        ),
                        child: Icon(Icons.add, size: 15, color: textAccent),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
