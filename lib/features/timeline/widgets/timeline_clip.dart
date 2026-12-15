import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/image_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/video_metadata_service.dart';
import '../services/timeline_zoom_controller.dart';
import 'asset_context_menus.dart';
import 'clip_insert_button.dart';
import 'clip_trim_handle.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class TimelineClip extends ConsumerStatefulWidget {
  final ImageItem item;
  final bool isSelected;
  final double zoomScale;
  final VoidCallback onTap;

  const TimelineClip({super.key, required this.item, required this.isSelected, required this.zoomScale, required this.onTap});

  @override
  ConsumerState<TimelineClip> createState() => _TimelineClipState();
}

class _TimelineClipState extends ConsumerState<TimelineClip> {
  bool _isHovered = false;
  int _dropSide = 0; // 0: none, 1: before, 2: swap, 3: after
  Timer? _filmstripDebounce;
  List<int> _pendingVisibleTimestamps = const [];

  @override
  void dispose() {
    _filmstripDebounce?.cancel();
    super.dispose();
  }

  void _scheduleViewportFilmstrip(String filePath, List<int> timestamps) {
    if (timestamps.isEmpty) return;
    _pendingVisibleTimestamps = timestamps;
    _filmstripDebounce?.cancel();
    _filmstripDebounce = Timer(const Duration(milliseconds: 50), () async {
      if (!mounted) return;
      final updated = await VideoMetadataService.ensureViewportFrames(
        filePath,
        _pendingVisibleTimestamps,
      );
      if (updated && mounted) setState(() {});
    });
  }

  void _swapWith(int targetOrder) {
    final allImages = ref.read(projectProvider).imagesForTrack(widget.item.trackId);
    if (targetOrder < 0 || targetOrder >= allImages.length) return;
    ref.read(projectProvider.notifier).swapClipContent(widget.item.id, allImages[targetOrder].id);
  }

  Widget _buildMediaThumbnail(ImageItem item, {double clipWidth = 75.0}) {
    if (item.isVideo) {
      final tileCount = (clipWidth / 56.0).ceil().clamp(1, 500);
      final baseThumb = VideoMetadataService.getCachedThumbnail(item.filePath);
      if (baseThumb == null) {
        VideoMetadataService.getThumbnailPath(item.filePath).then((p) {
          if (p != null && mounted) setState(() {});
        });
      }
      if (item.sourceDurationMs != null && item.sourceDurationMs! > 0) {
        VideoMetadataService.prewarmBaselineFilmstrip(
          item.filePath,
          item.sourceDurationMs!,
        ).then((updated) {
          if (updated && mounted) setState(() {});
        });
      }

      final scrollPos = Scrollable.maybeOf(context)?.position;
      final pxPerSec = TimelineZoomController.pxPerSec(widget.zoomScale);
      final clipLeftPx = (item.startMs / 1000.0) * pxPerSec;
      final tileW = clipWidth / tileCount;

      Widget buildTiles() {
        final hasViewport = scrollPos != null && scrollPos.hasPixels && scrollPos.hasViewportDimension;
        final viewLeft = hasViewport ? scrollPos.pixels - 160.0 : double.negativeInfinity;
        final viewRight = hasViewport ? scrollPos.pixels + scrollPos.viewportDimension + 160.0 : double.infinity;

        final missingVisibleTimestamps = <int>[];
        final children = List.generate(tileCount, (t) {
          final tileLeft = clipLeftPx + t * tileW;
          final tileRight = tileLeft + tileW;
          final isVisible = !hasViewport || (tileRight >= viewLeft && tileLeft <= viewRight);
          final tileSourceMs = item.sourceStartOffsetMs +
              (((t + 0.5) / tileCount) * item.durationMs).round();
          final memFrame = VideoMetadataService.getCachedFrameImageAt(item.filePath, tileSourceMs);
          if (isVisible && !VideoMetadataService.hasExactCachedFrame(item.filePath, tileSourceMs)) {
            missingVisibleTimestamps.add(tileSourceMs);
          }
          if (memFrame != null) {
            return Expanded(
              child: Image(
                image: memFrame,
                gaplessPlayback: true,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _buildVideoFallback(),
              ),
            );
          }
          return Expanded(
            child: baseThumb != null
                ? Image.file(
                    File(baseThumb),
                    cacheWidth: 144,
                    gaplessPlayback: true,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _buildVideoFallback(),
                  )
                : _buildVideoFallback(),
          );
        });

        if (missingVisibleTimestamps.isNotEmpty) {
          _scheduleViewportFilmstrip(item.filePath, missingVisibleTimestamps);
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
      }

      if (scrollPos != null) {
        return ListenableBuilder(
          listenable: scrollPos,
          builder: (_, _) => buildTiles(),
        );
      }
      return buildTiles();
    }
    final tileCount = (clipWidth / 64.0).ceil().clamp(1, 150);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List.generate(
        tileCount,
        (_) => Expanded(
          child: Image.file(
            File(item.filePath),
            cacheWidth: 160,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              color: Theme.of(context).dividerColor,
              child: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.image, size: 20, color: AppColors.textMuted)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoFallback() {
    return Container(
      color: Colors.black54,
      child: Center(
        child: ThemeGradientMask(role: 'button', child: Icon(Icons.videocam_rounded, size: 20, color: Theme.of(context).colorScheme.primary)),
      ),
    );
  }

  Widget _buildContent(double width, {bool isGhost = false}) {
    final item = widget.item;
    final isHoveredOrSelected = _isHovered || widget.isSelected;
    final isSwap = _dropSide == 2;
    final theme = ref.watch(themeProvider);
    final borderRole = isSwap ? 'export' : (widget.isSelected ? 'button' : (item.isColorBackground ? 'underlay' : 'border'));
    final borderWidth = (widget.isSelected || isSwap) ? 2.0 : 1.0;

    return ThemeGradientBorder(
      role: borderRole,
      borderRadius: BorderRadius.circular(3),
      width: borderWidth,
      child: Container(
      width: width, height: 64, margin: const EdgeInsets.only(right: 1),
      decoration: BoxDecoration(
        color: item.isColorBackground ? (item.backgroundColor ?? Theme.of(context).colorScheme.surfaceContainerHighest) : Theme.of(context).colorScheme.surfaceContainerHighest,
        gradient: item.isColorBackground ? item.backgroundGradient?.toGradient() : null,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: theme.gradientFor(borderRole) == null
              ? (isSwap ? theme.exportColor : (widget.isSelected ? theme.buttonColor : (item.isColorBackground ? AppColors.matte : theme.borderColor)))
              : Colors.transparent,
          width: borderWidth,
        ),
        boxShadow: [if (widget.isSelected || isSwap) BoxShadow(color: (isSwap ? theme.exportColor : theme.buttonColor).withValues(alpha: 0.5), blurRadius: 6)],
      ),
      clipBehavior: Clip.none,
      child: Opacity(
        opacity: isGhost ? 0.35 : 1.0,
        child: Stack(
          clipBehavior: Clip.none, fit: StackFit.expand,
          children: [
            if (!item.isColorBackground && width >= 16)
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Opacity(
                  opacity: item.isVideo ? 0.88 : 0.82,
                  child: _buildMediaThumbnail(item, clipWidth: width),
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Container(decoration: BoxDecoration(color: item.backgroundColor?.withValues(alpha: 0.85) ?? Colors.black, gradient: item.backgroundGradient?.withOpacity(0.85).toGradient()), child: const Center(child: Icon(Icons.palette_outlined, size: 18, color: Colors.white54))),
              ),
            if (width >= 34)
              Padding(
                padding: const EdgeInsets.all(3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          fit: FlexFit.loose,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                              decoration: BoxDecoration(
                                color: item.isVideo
                                    ? theme.buttonColor
                                    : (item.isColorBackground ? AppColors.matte : theme.clipColor),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: ThemeGradientMask(role: 'text', child: Text('#${item.orderIndex + 1}', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
                            ),
                          ),
                        ),
                        if (isHoveredOrSelected && width >= 75) ...[
                          const SizedBox(width: 2),
                          InkWell(onTap: () => _swapWith(item.orderIndex - 1), child: ThemeGradientMask(role: 'text', child: Icon(Icons.chevron_left, size: 14, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                          InkWell(onTap: () => _swapWith(item.orderIndex + 1), child: ThemeGradientMask(role: 'text', child: Icon(Icons.chevron_right, size: 14, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                        ],
                        if (width >= 85) ...[
                          const SizedBox(width: 4),
                          Expanded(child: ThemeGradientMask(role: 'text', child: Text(item.isColorBackground ? 'Color BG' : item.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary)))),
                        ],
                      ],
                    ),
                    if (width >= 55)
                      Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (item.isMarked)
                                Padding(
                                  padding: EdgeInsets.only(right: 4),
                                  child: ThemeGradientMask(role: 'warning', child: Icon(Icons.bookmark, size: 12, color: AppColors.warningYellow)),
                                ),
                              Container(
                                constraints: const BoxConstraints(maxWidth: 36),
                                padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 1),
                                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(2)),
                                child: FittedBox(fit: BoxFit.scaleDown, child: Text('${(item.durationMs / 1000).toStringAsFixed(1)}s', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Colors.white))),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (!isGhost) ...[
              Positioned(left: 0, top: 0, bottom: 0, child: ClipTrimHandle(item: item, zoomScale: widget.zoomScale, isClipHoveredOrSelected: isHoveredOrSelected, isLeftEdge: true)),
              Positioned(right: 0, top: 0, bottom: 0, child: ClipTrimHandle(item: item, zoomScale: widget.zoomScale, isClipHoveredOrSelected: isHoveredOrSelected)),
              if (isHoveredOrSelected) Positioned(right: -9, top: 23, child: ClipInsertButton(afterClip: item)),
            ],
            if (_dropSide == 2)
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.exportColor.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ThemeGradientMask(role: 'text', child: Icon(Icons.swap_horiz, size: 12, color: AppColors.textPrimary)),
                      SizedBox(width: 3),
                      ThemeGradientMask(role: 'text', child: Text('Swap Content', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
                    ],
                  ),
                ),
              ),
            if (_dropSide == 1)
              Positioned(left: 0, top: 0, bottom: 0, width: 4, child: Container(decoration: BoxDecoration(color: AppColors.clipBlueLight, borderRadius: BorderRadius.circular(2), boxShadow: const [BoxShadow(color: Colors.cyanAccent, blurRadius: 6)]))),
            if (_dropSide == 3)
              Positioned(right: 0, top: 0, bottom: 0, width: 4, child: Container(decoration: BoxDecoration(color: AppColors.clipBlueLight, borderRadius: BorderRadius.circular(2), boxShadow: const [BoxShadow(color: Colors.cyanAccent, blurRadius: 6)]))),
          ],
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pxPerSec = TimelineZoomController.pxPerSec(widget.zoomScale);
    final width = ((widget.item.durationMs / 1000) * pxPerSec).clamp(2.0, 50000.0);
    final item = widget.item;

    final selectedIds = ref.watch(selectedClipIdsProvider);
    final List<ImageItem> dragClips;
    if (selectedIds.contains(item.id) && selectedIds.length > 1) {
      dragClips = ref.read(projectProvider).images.where((c) => selectedIds.contains(c.id)).toList()
        ..sort((a, b) => a.startMs.compareTo(b.startMs));
    } else {
      dragClips = [item];
    }
    final payload = TimelineClipDragPayload(primary: item, clips: dragClips);

    return DragTarget<TimelineClipDragPayload>(
      onWillAcceptWithDetails: (details) =>
          details.data.clips.isNotEmpty &&
          details.data.clips.every((clip) => clip.id != item.id),
      onMove: (details) {
        final box = context.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize && box.size.width > 0) {
          final local = box.globalToLocal(details.offset);
          final relX = local.dx / box.size.width;
          final side = relX < 0.15 ? 1 : (relX > 0.85 ? 3 : 2);
          if (side != _dropSide) setState(() => _dropSide = side);
        }
      },
      onLeave: (_) { if (_dropSide != 0) setState(() => _dropSide = 0); },
      onAcceptWithDetails: (details) {
        final side = _dropSide;
        setState(() => _dropSide = 0);
        final dragged = details.data.primary;
        final notifier = ref.read(projectProvider.notifier);
        final duplicate = HardwareKeyboard.instance.isShiftPressed;
        if (details.data.clips.length > 1) {
          // Insert the selected clips as one compact block at the target clip.
          final insertionMs = side == 3 ? item.endMs : item.startMs;
          notifier.placeClipGroupOnTrack(
            clips: details.data.clips,
            primaryClip: dragged,
            targetTrackId: item.trackId,
            startMs: insertionMs,
            groupStartMs: insertionMs,
            compact: true,
            duplicate: duplicate,
          );
        } else if (side == 1) {
          final dur = dragged.durationMs > 0 ? dragged.durationMs : 5000;
          final targetStart = (item.startMs - dur).clamp(0, 36000000);
          notifier.placeClipOnTrack(
            clip: dragged,
            targetTrackId: item.trackId,
            startMs: targetStart,
            duplicate: HardwareKeyboard.instance.isShiftPressed,
          );
        } else if (side == 3) {
          notifier.placeClipOnTrack(
            clip: dragged,
            targetTrackId: item.trackId,
            startMs: item.endMs,
            duplicate: HardwareKeyboard.instance.isShiftPressed,
          );
        } else {
          notifier.swapClipContent(dragged.id, item.id);
        }
      },
      builder: (context, candidateData, _) {
        return MouseRegion(
          cursor: SystemMouseCursors.grab,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: Draggable<TimelineClipDragPayload>(
            data: payload,
            dragAnchorStrategy: (draggable, dragContext, globalPosition) {
              final box = dragContext.findRenderObject()! as RenderBox;
              final localPosition = box.globalToLocal(globalPosition);
              payload.pointerOffsetMs =
                  ((localPosition.dx / pxPerSec) * 1000)
                      .round()
                      .clamp(0, item.durationMs);
              return localPosition;
            },
            feedback: Material(
              elevation: 8, borderRadius: BorderRadius.circular(4), color: Colors.transparent,
              child: SizedBox(
                width: dragClips.length > 1 ? 125 : 75, height: 60,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: item.isColorBackground
                          ? Container(decoration: BoxDecoration(color: item.backgroundColor ?? Colors.purpleAccent, gradient: item.backgroundGradient?.toGradient()), child: ThemeGradientMask(role: 'text', child: const Icon(Icons.palette_outlined, size: 24, color: Colors.white70)))
                          : _buildMediaThumbnail(item),
                    ),
                    if (dragClips.length > 1)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.82),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Theme.of(context).colorScheme.primary),
                          ),
                          child: Text(
                            'Moving ${dragClips.length} clips',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            childWhenDragging: _buildContent(width, isGhost: true),
            child: GestureDetector(
              onTap: widget.onTap,
              onSecondaryTapUp: (details) => AssetContextMenus.showMediaClipMenu(
                context: context,
                ref: ref,
                globalPosition: details.globalPosition,
                item: item,
              ),
              child: _buildContent(width),
            ),
          ),
        );
      },
    );
  }
}
