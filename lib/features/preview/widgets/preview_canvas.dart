import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/asset_transform.dart';
import '../../../models/image_item.dart';
import '../../../models/project.dart';
import '../../../models/text_overlay_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../services/animation_transform_evaluator.dart';
import '../../../services/image_dimension_service.dart';
import '../../../services/video_metadata_service.dart';
import '../../../services/video_playback_engine.dart';
import 'animated_text_overlay.dart';
import 'transform_gizmo.dart';

class PreviewCanvas extends ConsumerStatefulWidget {
  final List<({ImageItem image, bool isVisible})> activeLayers;
  final VideoAspectRatio aspectRatio;
  final bool hasMedia;
  final List<TextOverlayItem> textOverlays;
  final int playheadMs;
  final bool isTextTrackVisible;
  final List<String> bottomToTopTrackIds;
  final String textTrackId;

  const PreviewCanvas({
    super.key,
    required this.activeLayers,
    required this.aspectRatio,
    this.hasMedia = false,
    this.textOverlays = const [],
    this.playheadMs = 0,
    this.isTextTrackVisible = true,
    this.bottomToTopTrackIds = const [],
    this.textTrackId = 'track_t1',
  });

  @override
  ConsumerState<PreviewCanvas> createState() => _PreviewCanvasState();
}

class _PreviewCanvasState extends ConsumerState<PreviewCanvas> {
  final GlobalKey _canvasKey = GlobalKey();
  final Map<String, GlobalKey> _textKeys = {};
  AssetTransform? _ephemeralTransform;
  String? _ephemeralId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _prefetch();
    });
  }

  @override
  void didUpdateWidget(covariant PreviewCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPaths = oldWidget.activeLayers.map((l) => l.image.filePath).join(',');
    final newPaths = widget.activeLayers.map((l) => l.image.filePath).join(',');
    if (oldPaths != newPaths) {
      _prefetch();
    }
  }

  void _prefetch() {
    final quality = ref.read(previewQualityProvider);
    final cacheW = quality.cacheWidth;

    for (final l in widget.activeLayers) {
      if (l.image.isVideo) {
        if (VideoMetadataService.getCachedThumbnail(l.image.filePath) == null) {
          VideoMetadataService.getThumbnailPath(l.image.filePath).then((t) {
            if (t != null && mounted) setState(() {});
          });
        }
        final offset = (widget.playheadMs - l.image.startMs).clamp(0, l.image.durationMs);
        VideoPlaybackEngine.prepareVideo(l.image, offset);
      } else if (!l.image.isColorBackground) {
        if (ImageDimensionService.getSize(l.image.filePath) == null) {
          ImageDimensionService.resolve(l.image.filePath).then((size) {
            if (size != null && mounted) setState(() {});
          });
        }
        final f = File(l.image.filePath);
        if (f.existsSync()) {
          precacheImage(ResizeImage.resizeIfNeeded(cacheW, null, FileImage(f)), context);
        }
      }
    }

    // Pre-cache upcoming 3 images ahead of the playhead so transitions never blink
    final allImages = ref.read(projectProvider).images;
    final upcoming = allImages
        .where((i) => !i.isVideo && !i.isColorBackground && i.startMs >= widget.playheadMs)
        .take(4);
    for (final img in upcoming) {
      final f = File(img.filePath);
      if (f.existsSync()) {
        precacheImage(ResizeImage.resizeIfNeeded(cacheW, null, FileImage(f)), context);
      }
    }
  }

  Widget _buildImageContent(ImageItem item) {
    if (item.isColorBackground) {
      return Container(width: double.infinity, height: double.infinity, color: item.backgroundColor ?? Colors.black);
    }
    if (item.isVideo) {
      return _buildVideoContent(item);
    }

    final quality = ref.watch(previewQualityProvider);
    final cacheW = quality.cacheWidth;
    final fq = quality.filterQuality;
    final imageFile = File(item.filePath);
    switch (item.fitMode) {
      case ImageFitMode.fit:
        return Image.file(
          imageFile,
          cacheWidth: cacheW,
          filterQuality: fq,
          gaplessPlayback: true,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, _) => _buildError(err),
        );
      case ImageFitMode.fill:
        return Image.file(
          imageFile,
          cacheWidth: cacheW,
          filterQuality: fq,
          gaplessPlayback: true,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, err, _) => _buildError(err),
        );
      case ImageFitMode.blurredBackground:
        return Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Image.file(imageFile, cacheWidth: 200, filterQuality: FilterQuality.low, gaplessPlayback: true, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
            ),
            Container(color: Colors.black.withValues(alpha: 0.3)),
            Image.file(
              imageFile,
              cacheWidth: cacheW,
              filterQuality: fq,
              gaplessPlayback: true,
              fit: BoxFit.contain,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, err, _) => _buildError(err),
            ),
          ],
        );
      case ImageFitMode.center:
        return Center(
          child: Image.file(
            imageFile,
            cacheWidth: null,
            filterQuality: fq,
            gaplessPlayback: true,
            fit: BoxFit.none,
            errorBuilder: (_, err, _) => _buildError(err),
          ),
        );
    }
  }

  Widget _buildVideoContent(ImageItem item) {
    if (VideoPlaybackEngine.isTestEnvironment) {
      return Container(color: Colors.black);
    }

    BoxFit boxFit;
    switch (item.fitMode) {
      case ImageFitMode.fit:
        boxFit = BoxFit.contain;
        break;
      case ImageFitMode.fill:
        boxFit = BoxFit.cover;
        break;
      case ImageFitMode.blurredBackground:
        boxFit = BoxFit.contain;
        break;
      case ImageFitMode.center:
        boxFit = BoxFit.none;
        break;
    }

    final cacheW = ref.watch(previewQualityProvider).cacheWidth;
    final thumbPath = VideoMetadataService.getCachedThumbnail(item.filePath);
    final fallbackWidget = (thumbPath != null && File(thumbPath).existsSync())
        ? Image.file(File(thumbPath), cacheWidth: cacheW, gaplessPlayback: true, fit: boxFit)
        : Container(
            color: Colors.black,
            child: Center(
              child: Icon(Icons.movie_creation_rounded, size: 40, color: Theme.of(context).colorScheme.primary),
            ),
          );

    if (VideoPlaybackEngine.isTestEnvironment || !VideoPlaybackEngine.isAvailable) {
      return fallbackWidget;
    }

    return ValueListenableBuilder<int?>(
      valueListenable: VideoPlaybackEngine.controller.id,
      builder: (context, textureId, _) {
        if (textureId == null || VideoPlaybackEngine.currentFilePath != item.filePath) {
          return fallbackWidget;
        }
        return RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              fallbackWidget,
              Video(
                key: ValueKey('active_video_${item.id}'),
                controller: VideoPlaybackEngine.controller,
                fit: boxFit,
                fill: Colors.transparent,
                controls: NoVideoControls,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildError(dynamic err) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.broken_image, size: 48, color: AppColors.errorRed),
          const SizedBox(height: 8),
          const Text('Image file not found', style: TextStyle(color: AppColors.textMuted)),
          if (err != null)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('$err', style: const TextStyle(fontSize: 10, color: Colors.amber), maxLines: 2, textAlign: TextAlign.center)),
        ],
      ),
    );
  }

  AssetTransform _evaluatedTransform(ImageItem item, String? selectedId) {
    final isSelected = selectedId == item.id;
    final baseT = (isSelected && _ephemeralId == item.id && _ephemeralTransform != null)
        ? _ephemeralTransform!
        : item.transform;
    return item.animations.isEmpty
        ? baseT
        : AnimationTransformEvaluator.evaluate(
            baseTransform: baseT,
            animations: item.animations,
            clipElapsedMs: widget.playheadMs - item.startMs,
            clipDurationMs: item.durationMs,
          );
  }

  void _selectTopLayerAtGlobal(
    Offset globalPos,
    Size canvasSize,
    List<({ImageItem image, bool isVisible})> visibleLayers,
    String? selectedId,
  ) {
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    final localPos = (box != null && box.hasSize) ? box.globalToLocal(globalPos) : null;

    bool hitTestText() {
      if (!widget.isTextTrackVisible) return false;
      for (int i = widget.textOverlays.length - 1; i >= 0; i--) {
        final t = widget.textOverlays[i];
        if (widget.playheadMs < t.startMs || widget.playheadMs > t.endMs) continue;
        final tBox = _textKeys[t.id]?.currentContext?.findRenderObject() as RenderBox?;
        if (tBox != null && tBox.hasSize) {
          final tLocal = tBox.globalToLocal(globalPos);
          if (tBox.size.contains(tLocal)) {
            SelectionHelper.selectTextOverlay(ref, t.id);
            return true;
          }
        }
      }
      return false;
    }

    bool hitTestTrackLayer(String trackId) {
      if (localPos == null) return false;
      for (int i = visibleLayers.length - 1; i >= 0; i--) {
        final item = visibleLayers[i].image;
        if (item.trackId != trackId) continue;
        final evalT = _evaluatedTransform(item, selectedId);
        final hit = TransformGizmo.hitTestLayer(
          canvasLocalPos: localPos,
          canvasSize: canvasSize,
          transform: evalT,
          naturalImageSize: ImageDimensionService.getSize(item.filePath),
          fitMode: item.fitMode,
        );
        if (hit) {
          SelectionHelper.selectImage(ref, item.id);
          return true;
        }
      }
      return false;
    }

    if (widget.bottomToTopTrackIds.isNotEmpty) {
      for (int i = widget.bottomToTopTrackIds.length - 1; i >= 0; i--) {
        final tid = widget.bottomToTopTrackIds[i];
        if (tid == widget.textTrackId) {
          if (hitTestText()) return;
        } else {
          if (hitTestTrackLayer(tid)) return;
        }
      }
      SelectionHelper.clearAll(ref);
      return;
    }

    if (hitTestText()) return;
    if (localPos == null) return;
    for (int i = visibleLayers.length - 1; i >= 0; i--) {
      final item = visibleLayers[i].image;
      final evalT = _evaluatedTransform(item, selectedId);
      final hit = TransformGizmo.hitTestLayer(
        canvasLocalPos: localPos,
        canvasSize: canvasSize,
        transform: evalT,
        naturalImageSize: ImageDimensionService.getSize(item.filePath),
        fitMode: item.fitMode,
      );
      if (hit) {
        SelectionHelper.selectImage(ref, item.id);
        return;
      }
    }
    SelectionHelper.clearAll(ref);
  }

  Widget _buildTransformedLayer(ImageItem item, BoxConstraints constraints, String? selectedId) {
    final isSelected = selectedId == item.id;
    final baseT = (isSelected && _ephemeralId == item.id && _ephemeralTransform != null)
        ? _ephemeralTransform!
        : item.transform;
    final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);

    if (item.animations.isNotEmpty &&
        AnimationTransformEvaluator.hasInPlaceZoom(item.animations)) {
      final outerAnims = item.animations
          .where((a) => !AnimationTransformEvaluator.inPlaceZoomPresets.contains(a.presetId))
          .toList();
      final innerAnims = item.animations
          .where((a) => AnimationTransformEvaluator.inPlaceZoomPresets.contains(a.presetId))
          .toList();

      final elapsed = widget.playheadMs - item.startMs;
      final outerT = outerAnims.isEmpty
          ? baseT
          : AnimationTransformEvaluator.evaluate(
              baseTransform: baseT,
              animations: outerAnims,
              clipElapsedMs: elapsed,
              clipDurationMs: item.durationMs,
            );
      final innerT = AnimationTransformEvaluator.evaluate(
        baseTransform: AssetTransform.identity,
        animations: innerAnims,
        clipElapsedMs: elapsed,
        clipDurationMs: item.durationMs,
      );

      final outerOffsetX = outerT.positionX * canvasSize.width * 0.5;
      final outerOffsetY = outerT.positionY * canvasSize.height * 0.5;
      final innerOffsetX = innerT.positionX * canvasSize.width * 0.5;
      final innerOffsetY = innerT.positionY * canvasSize.height * 0.5;
      final baseSize = TransformGizmo.computeBaseSize(
        canvasSize,
        ImageDimensionService.getSize(item.filePath),
        item.fitMode,
      );

      return Transform.translate(
        offset: Offset(outerOffsetX, outerOffsetY),
        child: Transform.rotate(
          angle: outerT.rotation,
          child: Transform.scale(
            scaleX: outerT.scaleX,
            scaleY: outerT.scaleY,
            child: Center(
              child: SizedBox(
                width: baseSize.width,
                height: baseSize.height,
                child: ClipRect(
                  child: Transform.translate(
                    offset: Offset(innerOffsetX, innerOffsetY),
                    child: Transform.scale(
                      scaleX: innerT.scaleX,
                      scaleY: innerT.scaleY,
                      child: Opacity(
                        opacity: (outerT.opacity * innerT.opacity).clamp(0.0, 1.0),
                        child: _buildImageContent(item),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final evalT = _evaluatedTransform(item, selectedId);
    final offsetX = evalT.positionX * canvasSize.width * 0.5;
    final offsetY = evalT.positionY * canvasSize.height * 0.5;

    return Transform.translate(
      offset: Offset(offsetX, offsetY),
      child: Transform.rotate(
        angle: evalT.rotation,
        child: Transform.scale(
          scaleX: evalT.scaleX,
          scaleY: evalT.scaleY,
          child: Opacity(opacity: evalT.opacity.clamp(0.0, 1.0), child: _buildImageContent(item)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedImageId = ref.watch(selectedImageIdProvider);
    final visibleLayers = widget.activeLayers.where((l) => l.isVisible).toList();
    final selectedLayer = visibleLayers.where((l) => l.image.id == selectedImageId).firstOrNull;

    return Center(
      child: AspectRatio(
        aspectRatio: widget.aspectRatio.ratioValue,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTapUp: (d) => _selectTopLayerAtGlobal(
                    d.globalPosition,
                    canvasSize,
                    visibleLayers,
                    selectedImageId,
                  ),
                  child: Container(
                    key: _canvasKey,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.black, borderRadius: BorderRadius.circular(4), border: Border.all(color: Theme.of(context).dividerColor, width: 1),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 12, offset: const Offset(0, 4))],
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (widget.bottomToTopTrackIds.isNotEmpty)
                          for (final tid in widget.bottomToTopTrackIds) ...[
                            if (tid == widget.textTrackId && widget.isTextTrackVisible)
                              ...widget.textOverlays.map((item) {
                                final tKey = _textKeys.putIfAbsent(item.id, () => GlobalKey());
                                return AnimatedTextOverlay(
                                  item: item,
                                  playheadMs: widget.playheadMs,
                                  contentKey: tKey,
                                );
                              })
                            else
                              ...visibleLayers
                                  .where((l) => l.image.trackId == tid)
                                  .map((l) => _buildTransformedLayer(l.image, constraints, selectedImageId)),
                          ]
                        else ...[
                          ...visibleLayers.map((l) => _buildTransformedLayer(l.image, constraints, selectedImageId)),
                          if (widget.isTextTrackVisible)
                            ...widget.textOverlays.map((item) {
                              final tKey = _textKeys.putIfAbsent(item.id, () => GlobalKey());
                              return AnimatedTextOverlay(
                                item: item,
                                playheadMs: widget.playheadMs,
                                contentKey: tKey,
                              );
                            }),
                        ],
                        if (widget.activeLayers.isEmpty && !widget.hasMedia)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.movie_creation_outlined, size: 40, color: AppColors.textMuted),
                                    SizedBox(height: 6),
                                    Text('Preview Stage', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textMuted)),
                                    SizedBox(height: 2),
                                    Text('Add images or background to begin', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (selectedLayer != null && !selectedLayer.image.isColorBackground)
                  TransformGizmo(
                    transform: (_ephemeralId == selectedLayer.image.id && _ephemeralTransform != null) ? _ephemeralTransform! : selectedLayer.image.transform,
                    canvasSize: canvasSize,
                    naturalImageSize: ImageDimensionService.getSize(selectedLayer.image.filePath),
                    fitMode: selectedLayer.image.fitMode,
                    onBodyTap: (globalPos) => _selectTopLayerAtGlobal(
                      globalPos,
                      canvasSize,
                      visibleLayers,
                      selectedImageId,
                    ),
                    onTransformChanged: (newT) => setState(() { _ephemeralId = selectedLayer.image.id; _ephemeralTransform = newT; }),
                    onTransformCommitted: (finalT) {
                      setState(() { _ephemeralId = null; _ephemeralTransform = null; });
                      ref.read(projectProvider.notifier).updateImageTransform(selectedLayer.image.id, finalT);
                    },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
