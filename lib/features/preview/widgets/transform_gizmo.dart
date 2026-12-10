import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../models/asset_transform.dart';
import '../../../models/image_item.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class TransformGizmo extends ConsumerStatefulWidget {
  final AssetTransform transform;
  final Size canvasSize;
  final Size? naturalImageSize;
  final ImageFitMode fitMode;
  final ValueChanged<AssetTransform> onTransformChanged;
  final ValueChanged<AssetTransform> onTransformCommitted;
  final ValueChanged<Offset>? onBodyTap;
  final GestureTapUpCallback? onSecondaryTapUp;
  final List<Offset> snapTargets;

  const TransformGizmo({
    super.key,
    required this.transform,
    required this.canvasSize,
    this.naturalImageSize,
    this.fitMode = ImageFitMode.fit,
    required this.onTransformChanged,
    required this.onTransformCommitted,
    this.onBodyTap,
    this.onSecondaryTapUp,
    this.snapTargets = const [],
  });

  static Size computeBaseSize(
    Size canvasSize,
    Size? naturalImageSize,
    ImageFitMode fitMode,
  ) {
    final cW = canvasSize.width;
    final cH = canvasSize.height;
    double baseW = cW;
    double baseH = cH;
    if (naturalImageSize != null &&
        naturalImageSize.height > 0 &&
        (fitMode == ImageFitMode.fit ||
            fitMode == ImageFitMode.blurredBackground)) {
      final imgAspect = naturalImageSize.width / naturalImageSize.height;
      final canvasAspect = cW / cH;
      if (imgAspect > canvasAspect) {
        baseW = cW;
        baseH = cW / imgAspect;
      } else {
        baseH = cH;
        baseW = cH * imgAspect;
      }
    } else if (naturalImageSize != null && fitMode == ImageFitMode.center) {
      baseW = min(cW, naturalImageSize.width);
      baseH = min(cH, naturalImageSize.height);
    }
    return Size(baseW, baseH);
  }

  static bool hitTestLayer({
    required Offset canvasLocalPos,
    required Size canvasSize,
    required AssetTransform transform,
    required Size? naturalImageSize,
    required ImageFitMode fitMode,
  }) {
    final base = computeBaseSize(canvasSize, naturalImageSize, fitMode);
    final boxW = max(24.0, base.width * transform.scaleX);
    final boxH = max(24.0, base.height * transform.scaleY);
    final center = Offset(
      (canvasSize.width * 0.5) + (transform.positionX * canvasSize.width * 0.5),
      (canvasSize.height * 0.5) + (transform.positionY * canvasSize.height * 0.5),
    );
    final d = canvasLocalPos - center;
    final cosA = cos(-transform.rotation);
    final sinA = sin(-transform.rotation);
    final rx = d.dx * cosA - d.dy * sinA;
    final ry = d.dx * sinA + d.dy * cosA;
    return rx.abs() <= boxW * 0.5 && ry.abs() <= boxH * 0.5;
  }

  @override
  ConsumerState<TransformGizmo> createState() => _TransformGizmoState();
}

class _TransformGizmoState extends ConsumerState<TransformGizmo> {
  late AssetTransform _current;
  bool _isInteracting = false;
  String _activeFeedback = '';
  Offset _moveStartGlobal = Offset.zero;
  double _moveStartPosX = 0.0;
  double _moveStartPosY = 0.0;

  double _scaleStartScale = 1.0;
  double _scaleStartDist = 1.0;

  double _rotateStartAngle = 0.0;
  double _rotateStartValue = 0.0;

  final GlobalKey _boxKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _current = widget.transform;
  }

  @override
  void didUpdateWidget(covariant TransformGizmo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isInteracting && widget.transform != oldWidget.transform) {
      _current = widget.transform;
    }
  }

  Offset _globalAssetCenter() {
    final box = _boxKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      return box.localToGlobal(Offset(box.size.width * 0.5, box.size.height * 0.5));
    }
    return Offset.zero;
  }

  void _onMoveStart(DragStartDetails details) {
    _moveStartGlobal = details.globalPosition;
    _moveStartPosX = _current.positionX;
    _moveStartPosY = _current.positionY;
    setState(() => _isInteracting = true);
  }

  void _onMoveUpdate(DragUpdateDetails details) {
    final delta = details.globalPosition - _moveStartGlobal;
    final dx = delta.dx / (widget.canvasSize.width * 0.5);
    final dy = delta.dy / (widget.canvasSize.height * 0.5);
    final grid = ref.read(previewGuideGridProvider);
    final proposed = Offset(
      (_moveStartPosX + dx).clamp(-2.0, 2.0),
      (_moveStartPosY + dy).clamp(-2.0, 2.0),
    );
    final snapped = grid.snapPosition(
      proposed,
      widget.canvasSize,
      snapTargets: widget.snapTargets,
      shiftHeld: HardwareKeyboard.instance.isShiftPressed,
    );
    setState(() {
      _isInteracting = true;
      _current = _current.copyWith(
        positionX: snapped.dx,
        positionY: snapped.dy,
      );
      _activeFeedback =
          'X: ${(_current.positionX * 100).round()}%  Y: ${(_current.positionY * 100).round()}%';
    });
    widget.onTransformChanged(_current);
  }

  void _onScaleStart(DragStartDetails details) {
    final center = _globalAssetCenter();
    _scaleStartDist = max(12.0, (details.globalPosition - center).distance);
    _scaleStartScale = _current.scaleX;
    setState(() => _isInteracting = true);
  }

  void _onScaleUpdate(DragUpdateDetails details) {
    final center = _globalAssetCenter();
    final curDist = max(4.0, (details.globalPosition - center).distance);
    final ratio = curDist / _scaleStartDist;
    final newScale = (_scaleStartScale * ratio).clamp(0.05, 5.0);
    setState(() {
      _isInteracting = true;
      _current = _current.copyWith(scaleX: newScale, scaleY: newScale);
      _activeFeedback = 'Scale: ${(newScale * 100).round()}%';
    });
    widget.onTransformChanged(_current);
  }

  void _onRotateStart(DragStartDetails details) {
    final center = _globalAssetCenter();
    _rotateStartAngle = atan2(
      details.globalPosition.dy - center.dy,
      details.globalPosition.dx - center.dx,
    );
    _rotateStartValue = _current.rotation;
    setState(() => _isInteracting = true);
  }

  void _onRotateUpdate(DragUpdateDetails details) {
    final center = _globalAssetCenter();
    final curAngle = atan2(
      details.globalPosition.dy - center.dy,
      details.globalPosition.dx - center.dx,
    );
    double deltaAngle = curAngle - _rotateStartAngle;
    while (deltaAngle > pi) {
      deltaAngle -= 2 * pi;
    }
    while (deltaAngle < -pi) {
      deltaAngle += 2 * pi;
    }
    final proposedRotation = _rotateStartValue + deltaAngle;
    final newRot = ref.read(previewGuideGridProvider).snapRotation(
      proposedRotation,
      shiftHeld: HardwareKeyboard.instance.isShiftPressed,
    );
    setState(() {
      _isInteracting = true;
      _current = _current.copyWith(rotation: newRot);
      _activeFeedback = 'Rot: ${(newRot * 180 / pi).round()}°';
    });
    widget.onTransformChanged(_current);
  }

  void _onGestureEnd() {
    setState(() {
      _isInteracting = false;
      _activeFeedback = '';
    });
    widget.onTransformCommitted(_current);
  }

  @override
  Widget build(BuildContext context) {
    final selColor = ref.watch(themeProvider.select((t) => t.selectionBorderColor));
    final cW = widget.canvasSize.width;
    final cH = widget.canvasSize.height;
    final baseSize = TransformGizmo.computeBaseSize(
      widget.canvasSize,
      widget.naturalImageSize,
      widget.fitMode,
    );
    final baseW = baseSize.width;
    final baseH = baseSize.height;

    final boxW = max(24.0, baseW * _current.scaleX);
    final boxH = max(24.0, baseH * _current.scaleY);
    final centerX = (cW * 0.5) + (_current.positionX * cW * 0.5);
    final centerY = (cH * 0.5) + (_current.positionY * cH * 0.5);
    const pad = 36.0;

    return Positioned(
      left: centerX - (boxW * 0.5) - pad,
      top: centerY - (boxH * 0.5) - pad,
      width: boxW + pad * 2,
      height: boxH + pad * 2,
      child: Transform.rotate(
        angle: _current.rotation,
        child: Stack(
          key: _boxKey,
          clipBehavior: Clip.none,
          children: [
            // Main selection frame & move area
            Positioned(
              left: pad,
              top: pad,
              width: boxW,
              height: boxH,
              child: GestureDetector(
                onTapUp: (d) => widget.onBodyTap?.call(d.globalPosition),
                onSecondaryTapUp: widget.onSecondaryTapUp,
                onPanStart: _onMoveStart,
                onPanUpdate: _onMoveUpdate,
                onPanEnd: (_) => _onGestureEnd(),
                child: MouseRegion(
                  cursor: SystemMouseCursors.move,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: selColor.withValues(alpha: 0.95),
                        width: 1.6,
                      ),
                      color: selColor.withValues(alpha: 0.04),
                    ),
                  ),
                ),
              ),
            ),

            // 4 Corner White Dots (Scale ONLY — completely inside padded hit-test bounds)
            _CornerScaleHandle(
              left: pad - 10,
              top: pad - 10,
              cursor: SystemMouseCursors.resizeUpLeftDownRight,
              accentColor: selColor,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onEnd: _onGestureEnd,
            ),
            _CornerScaleHandle(
              right: pad - 10,
              top: pad - 10,
              cursor: SystemMouseCursors.resizeUpRightDownLeft,
              accentColor: selColor,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onEnd: _onGestureEnd,
            ),
            _CornerScaleHandle(
              left: pad - 10,
              bottom: pad - 10,
              cursor: SystemMouseCursors.resizeUpRightDownLeft,
              accentColor: selColor,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onEnd: _onGestureEnd,
            ),
            _CornerScaleHandle(
              right: pad - 10,
              bottom: pad - 10,
              cursor: SystemMouseCursors.resizeUpLeftDownRight,
              accentColor: selColor,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onEnd: _onGestureEnd,
            ),

            // Top-center dedicated Rotate Handle (completely inside padded hit-test bounds)
            Positioned(
              left: pad + boxW * 0.5 - 12,
              top: pad - 32,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: _onRotateStart,
                    onPanUpdate: _onRotateUpdate,
                    onPanEnd: (_) => _onGestureEnd(),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: selColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                        ),
                        child: ThemeGradientMask(role: 'text', child: const Icon(Icons.rotate_right, size: 14, color: Colors.white)),
                      ),
                    ),
                  ),
                  Container(width: 1.5, height: 8, color: selColor),
                ],
              ),
            ),

            // Live transform feedback pill
            if (_isInteracting && _activeFeedback.isNotEmpty)
              Positioned(
                bottom: pad - 24,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: selColor, width: 0.8),
                    ),
                    child: Text(
                      _activeFeedback,
                      style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Corner handle: white dot that only scales smoothly.
class _CornerScaleHandle extends StatefulWidget {
  final double? left;
  final double? right;
  final double? top;
  final double? bottom;
  final MouseCursor cursor;
  final Color accentColor;
  final GestureDragStartCallback onScaleStart;
  final GestureDragUpdateCallback onScaleUpdate;
  final VoidCallback onEnd;

  const _CornerScaleHandle({
    this.left,
    this.right,
    this.top,
    this.bottom,
    required this.cursor,
    required this.accentColor,
    required this.onScaleStart,
    required this.onScaleUpdate,
    required this.onEnd,
  });

  @override
  State<_CornerScaleHandle> createState() => _CornerScaleHandleState();
}

class _CornerScaleHandleState extends State<_CornerScaleHandle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.left,
      right: widget.right,
      top: widget.top,
      bottom: widget.bottom,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: widget.cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: widget.onScaleStart,
          onPanUpdate: widget.onScaleUpdate,
          onPanEnd: (_) => widget.onEnd(),
          child: SizedBox(
            width: 20,
            height: 20,
            child: Center(
              child: Container(
                width: _hovered ? 15 : 12,
                height: _hovered ? 15 : 12,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: widget.accentColor, width: 2),
                  boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 4)],
                ),
                child: _hovered
                    ? Icon(Icons.open_in_full, size: 8, color: widget.accentColor)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
