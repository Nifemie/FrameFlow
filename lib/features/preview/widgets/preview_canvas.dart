import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/asset_transform.dart';
import '../../../models/image_item.dart';
import '../../../models/project.dart';
import '../../../models/preview_guide_grid.dart';
import '../../../models/text_overlay_item.dart';
import '../../../services/caption_timing_helper.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../services/animation_transform_evaluator.dart';
import '../../../services/image_dimension_service.dart';
import '../../../services/video_metadata_service.dart';
import '../../../services/video_playback_engine.dart';
import 'animated_text_overlay.dart';
import 'transform_gizmo.dart';
import '../../../core/widgets/theme_gradient_mask.dart';
import '../../shell/widgets/advanced_color_picker_dialog.dart';
import '../../timeline/widgets/asset_context_menus.dart';

class PreviewCanvas extends ConsumerStatefulWidget {
  final List<({ImageItem image, bool isVisible})> activeLayers;
  final VideoAspectRatio aspectRatio;
  final bool hasMedia;
  final List<TextOverlayItem> textOverlays;
  final int playheadMs;
  final bool isTextTrackVisible;
  final List<String> bottomToTopTrackIds;
  final String textTrackId;
  final List<String> textTrackIds;
  final List<String> visibleTextTrackIds;
  final String legacyTextTrackId;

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
    this.textTrackIds = const [],
    this.visibleTextTrackIds = const [],
    this.legacyTextTrackId = 'track_t1',
  });

  @override
  ConsumerState<PreviewCanvas> createState() => _PreviewCanvasState();
}

class _PreviewCanvasState extends ConsumerState<PreviewCanvas> {
  final GlobalKey _canvasKey = GlobalKey();
  final Map<String, GlobalKey> _textKeys = {};
  AssetTransform? _ephemeralTransform;
  String? _ephemeralId;
  List<TextOverlayItem> _overlaysForTrack(String trackId) => widget.textOverlays
      .where((item) => item.trackId == trackId || (item.trackId == null && trackId == widget.legacyTextTrackId))
      .toList();

  List<TextOverlayItem> get _textOverlaysInRenderOrder {
    if (widget.textTrackIds.isEmpty) return widget.textOverlays;
    return [for (final id in widget.bottomToTopTrackIds) if (widget.textTrackIds.contains(id)) ..._overlaysForTrack(id)];
  }

  List<Offset> _snapTargetsFor({String? excludeImageId, String? excludeTextId}) {
    final targets = <Offset>[];
    for (final layer in widget.activeLayers) {
      if (!layer.isVisible || layer.image.id == excludeImageId) continue;
      targets.add(Offset(layer.image.transform.positionX, layer.image.transform.positionY));
    }
    for (final item in _textOverlaysInRenderOrder) {
      if (item.id == excludeTextId) continue;
      if (widget.visibleTextTrackIds.isNotEmpty &&
          item.trackId != null &&
          !widget.visibleTextTrackIds.contains(item.trackId)) {
        continue;
      }
      if (widget.playheadMs < item.startMs || widget.playheadMs > item.endMs) continue;
      targets.add(Offset(item.positionX, item.positionY));
    }
    return targets;
  }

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
      return Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          color: item.backgroundGradient == null ? (item.backgroundColor ?? Colors.black) : null,
          gradient: item.backgroundGradient?.toGradient(),
        ),
      );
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
              child: ThemeGradientMask(role: 'button', child: Icon(Icons.movie_creation_rounded, size: 40, color: Theme.of(context).colorScheme.primary)),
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
          ThemeGradientMask(role: 'error', child: Icon(Icons.broken_image, size: 48, color: AppColors.errorRed)),
          const SizedBox(height: 8),
          ThemeGradientMask(role: 'mutedText', child: Text('Image file not found', style: TextStyle(color: AppColors.textMuted))),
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
      if (!widget.isTextTrackVisible && widget.visibleTextTrackIds.isEmpty) return false;
      final ordered = _textOverlaysInRenderOrder;
      for (int i = ordered.length - 1; i >= 0; i--) {
        final t = ordered[i];
        if (widget.visibleTextTrackIds.isNotEmpty && t.trackId != null && !widget.visibleTextTrackIds.contains(t.trackId)) continue;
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
    final baseSize = TransformGizmo.computeBaseSize(
      canvasSize,
      ImageDimensionService.getSize(item.filePath),
      item.fitMode,
    );
    final boxW = math.max(24.0, baseSize.width * baseT.scaleX);
    final boxH = math.max(24.0, baseSize.height * baseT.scaleY);
    final centerX = (canvasSize.width * 0.5) + (baseT.positionX * canvasSize.width * 0.5);
    final centerY = (canvasSize.height * 0.5) + (baseT.positionY * canvasSize.height * 0.5);

    Widget content = _buildImageContent(item);
    if (item.animations.isNotEmpty) {
      final elapsed = widget.playheadMs - item.startMs;
      final animT = AnimationTransformEvaluator.evaluate(
        baseTransform: AssetTransform.identity,
        animations: item.animations,
        clipElapsedMs: elapsed,
        clipDurationMs: item.durationMs,
      );
      final innerOffsetX = animT.positionX * boxW * 0.5;
      final innerOffsetY = animT.positionY * boxH * 0.5;
      content = Transform.translate(
        offset: Offset(innerOffsetX, innerOffsetY),
        child: Transform.rotate(
          angle: animT.rotation,
          child: Transform.scale(
            scaleX: animT.scaleX.clamp(0.001, 10.0),
            scaleY: animT.scaleY.clamp(0.001, 10.0),
            child: Opacity(
              opacity: (baseT.opacity * animT.opacity).clamp(0.0, 1.0),
              child: content,
            ),
          ),
        ),
      );
    } else {
      content = Opacity(opacity: baseT.opacity.clamp(0.0, 1.0), child: content);
    }

    return Positioned(
      left: centerX - (boxW * 0.5),
      top: centerY - (boxH * 0.5),
      width: boxW,
      height: boxH,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: isSelected
            ? null
            : (details) => AssetContextMenus.showMediaClipMenu(
                context: context,
                ref: ref,
                globalPosition: details.globalPosition,
                item: item,
              ),
        child: Transform.rotate(
          angle: baseT.rotation,
          child: ClipRect(
            child: content,
          ),
        ),
      ),
    );
  }

  Future<void> _showGuideSettings(PreviewGuideGrid initial) async {
    final xController = TextEditingController(text: '${initial.columns}');
    final yController = TextEditingController(text: '${initial.rows}');
    var visible = initial.visible;
    var snapping = initial.snapEnabled;
    var guideColor = initial.lineColor;
    final result = await showDialog<PreviewGuideGrid>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Viewport guides'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(child: TextField(controller: xController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'X divisions', hintText: 'e.g. 3'))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: yController, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Y divisions', hintText: 'e.g. 3'))),
              ]),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Show guide lines'), value: visible, onChanged: (v) => setDialogState(() => visible = v)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Snap items to guides'), value: snapping, onChanged: (v) => setDialogState(() => snapping = v)),
              Row(children: [
                const Expanded(child: Text('Guide line colour')),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => AdvancedColorPickerDialog(
                      title: 'Guide line colour',
                      initialColor: guideColor,
                      onColorChanged: (color) => setDialogState(() => guideColor = color),
                    ),
                  ),
                  child: Container(
                    width: 72,
                    height: 30,
                    decoration: BoxDecoration(
                      color: guideColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.colorize,
                      size: 16,
                      color: guideColor.computeLuminance() > 0.5 ? Colors.black : Colors.white,
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              const Text('Snaps item centres to grid divisions and nearby items. Normal: 2 px / 5°. Hold Shift: 10 px / 45°.', style: TextStyle(fontSize: 12)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(onPressed: () {
              final columns = int.tryParse(xController.text.trim());
              final rows = int.tryParse(yController.text.trim());
              if (columns == null || rows == null || columns < 1 || rows < 1) return;
              Navigator.pop(dialogContext, initial.copyWith(columns: columns, rows: rows, visible: visible, snapEnabled: snapping, lineColor: guideColor));
            }, child: const Text('Apply')),
          ],
        ),
      ),
    );
    xController.dispose();
    yController.dispose();
    if (result != null && mounted) ref.read(previewGuideGridProvider.notifier).state = result;
  }

  @override
  Widget build(BuildContext context) {
    final selectedImageId = ref.watch(selectedImageIdProvider);
    final visibleLayers = widget.activeLayers.where((l) => l.isVisible).toList();
    final selectedLayer = visibleLayers.where((l) => l.image.id == selectedImageId).firstOrNull;
    // v24: per-caption sentence-animation envelopes (pop in before the first
    // word, pop out after the last, paced by the gaps around each block).
    final animEnvelopes = CaptionTimingHelper.resolveAnimEnvelopes(widget.textOverlays);

    return Center(
      child: AspectRatio(
        aspectRatio: widget.aspectRatio.ratioValue,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
            final guideGrid = ref.watch(previewGuideGridProvider);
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
                            if (widget.textTrackIds.contains(tid) && widget.visibleTextTrackIds.contains(tid))
                              ..._overlaysForTrack(tid).map((item) {
                                final tKey = _textKeys.putIfAbsent(item.id, () => GlobalKey());
                                final env = animEnvelopes[item.id];
                                return AnimatedTextOverlay(
                                  item: item,
                                  playheadMs: widget.playheadMs,
                                  contentKey: tKey,
                                  viewportSize: canvasSize,
                                  snapTargets: _snapTargetsFor(excludeTextId: item.id),
                                  animInStartMs: env?.inStartMs,
                                  animInEndMs: env?.inEndMs,
                                  animOutStartMs: env?.outStartMs,
                                  animOutEndMs: env?.outEndMs,
                                );
                              })
                            else
                              ...visibleLayers
                                  .where((l) => l.image.trackId == tid)
                                  .map((l) => _buildTransformedLayer(l.image, constraints, selectedImageId)),
                          ],
                        if (widget.bottomToTopTrackIds.isNotEmpty && widget.textTrackIds.isEmpty && widget.isTextTrackVisible)
                          ...widget.textOverlays.map((item) {
                            final tKey = _textKeys.putIfAbsent(item.id, () => GlobalKey());
                            final env = animEnvelopes[item.id];
                            return AnimatedTextOverlay(
                              item: item,
                              playheadMs: widget.playheadMs,
                              contentKey: tKey,
                              viewportSize: canvasSize,
                              snapTargets: _snapTargetsFor(excludeTextId: item.id),
                              animInStartMs: env?.inStartMs,
                              animInEndMs: env?.inEndMs,
                              animOutStartMs: env?.outStartMs,
                              animOutEndMs: env?.outEndMs,
                            );
                          })
                        else if (widget.bottomToTopTrackIds.isEmpty) ...[
                          ...visibleLayers.map((l) => _buildTransformedLayer(l.image, constraints, selectedImageId)),
                          if (widget.textTrackIds.isEmpty && widget.isTextTrackVisible)
                            ...widget.textOverlays.map((item) {
                              final tKey = _textKeys.putIfAbsent(item.id, () => GlobalKey());
                              final env = animEnvelopes[item.id];
                              return AnimatedTextOverlay(
                                item: item,
                                playheadMs: widget.playheadMs,
                                contentKey: tKey,
                                viewportSize: canvasSize,
                                snapTargets: _snapTargetsFor(excludeTextId: item.id),
                                animInStartMs: env?.inStartMs,
                                animInEndMs: env?.inEndMs,
                                animOutStartMs: env?.outStartMs,
                                animOutEndMs: env?.outEndMs,
                              );
                            }),
                        ],
                        if (guideGrid.visible)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(painter: _ViewportGuidePainter(guideGrid.columns, guideGrid.rows, guideGrid.lineColor)),
                            ),
                          ),
                        if (widget.activeLayers.isEmpty && !widget.hasMedia)
                          Center(
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ThemeGradientMask(role: 'mutedText', child: Icon(Icons.movie_creation_outlined, size: 40, color: AppColors.textMuted)),
                                    SizedBox(height: 6),
                                    ThemeGradientMask(role: 'mutedText', child: Text('Preview Stage', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textMuted))),
                                    SizedBox(height: 2),
                                    ThemeGradientMask(role: 'mutedText', child: Text('Add images or background to begin', style: TextStyle(fontSize: 10, color: AppColors.textMuted))),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: guideGrid.snapEnabled ? 'Turn viewport snapping off' : 'Turn viewport snapping on',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.align_horizontal_center_rounded, size: 18, color: guideGrid.snapEnabled ? Colors.amberAccent : Colors.white),
                          onPressed: () => ref.read(previewGuideGridProvider.notifier).state =
                              guideGrid.copyWith(snapEnabled: !guideGrid.snapEnabled),
                        ),
                        IconButton(
                          tooltip: 'Viewport guides and snapping settings',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.grid_on, size: 18, color: guideGrid.visible ? Colors.amberAccent : Colors.white),
                          onPressed: () => _showGuideSettings(guideGrid),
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
                    snapTargets: _snapTargetsFor(excludeImageId: selectedLayer.image.id),
                    onBodyTap: (globalPos) => _selectTopLayerAtGlobal(
                      globalPos,
                      canvasSize,
                      visibleLayers,
                      selectedImageId,
                    ),
                    onSecondaryTapUp: (details) => AssetContextMenus.showMediaClipMenu(
                      context: context,
                      ref: ref,
                      globalPosition: details.globalPosition,
                      item: selectedLayer.image,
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

class _ViewportGuidePainter extends CustomPainter {
  final int columns;
  final int rows;
  final Color lineColor;
  const _ViewportGuidePainter(this.columns, this.rows, this.lineColor);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: lineColor.a * 0.82)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < columns; i++) {
      final x = size.width * i / columns;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var i = 1; i < rows; i++) {
      final y = size.height * i / rows;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ViewportGuidePainter oldDelegate) =>
      oldDelegate.columns != columns || oldDelegate.rows != rows || oldDelegate.lineColor != lineColor;
}
