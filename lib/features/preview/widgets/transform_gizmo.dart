import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/asset_transform.dart';
import '../../../models/image_item.dart';

class TransformGizmo extends StatefulWidget {
  final AssetTransform transform;
  final Size canvasSize;
  final Size? naturalImageSize;
  final ImageFitMode fitMode;
  final ValueChanged<AssetTransform> onTransformChanged;
  final ValueChanged<AssetTransform> onTransformCommitted;
  final ValueChanged<Offset>? onBodyTap;

  const TransformGizmo({
    super.key,
    required this.transform,
    required this.canvasSize,
    this.naturalImageSize,
    this.fitMode = ImageFitMode.fit,
    required this.onTransformChanged,
    required this.onTransformCommitted,
    this.onBodyTap,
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
  State<TransformGizmo> createState() => _TransformGizmoState();
}

class _TransformGizmoState extends State<TransformGizmo> {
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
    setState(() {
      _isInteracting = true;
      _current = _current.copyWith(
        positionX: (_moveStartPosX + dx).clamp(-2.0, 2.0),
        positionY: (_moveStartPosY + dy).clamp(-2.0, 2.0),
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
    final newRot = _rotateStartValue + deltaAngle;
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

    return Positioned(
      left: centerX - (boxW * 0.5),
      top: centerY - (boxH * 0.5),
      width: boxW,
      height: boxH,
      child: Transform.rotate(
        angle: _current.rotation,
        child: Stack(
          key: _boxKey,
          clipBehavior: Clip.none,
          children: [
            // Main selection frame & move area
            GestureDetector(
              onTapUp: (d) => widget.onBodyTap?.call(d.globalPosition),
              onPanStart: _onMoveStart,
              onPanUpdate: _onMoveUpdate,
              onPanEnd: (_) => _onGestureEnd(),
              child: MouseRegion(
                cursor: SystemMouseCursors.move,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: AppColors.accentBlue.withValues(alpha: 0.95),
                      width: 1.6,
                    ),
                    color: AppColors.accentBlue.withValues(alpha: 0.04),
                  ),
                ),
              ),
            ),

            // 4 Corner Handles (Scale dot + Hover Rotate & Scale icons)
            _CornerScaleRotateHandle(
              left: -8,
              top: -8,
              cursor: SystemMouseCursors.resizeUpLeftDownRight,
              rotateOffset: const Offset(-14, -14),
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onRotateStart: _onRotateStart,
              onRotateUpdate: _onRotateUpdate,
              onEnd: _onGestureEnd,
            ),
            _CornerScaleRotateHandle(
              right: -8,
              top: -8,
              cursor: SystemMouseCursors.resizeUpRightDownLeft,
              rotateOffset: const Offset(14, -14),
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onRotateStart: _onRotateStart,
              onRotateUpdate: _onRotateUpdate,
              onEnd: _onGestureEnd,
            ),
            _CornerScaleRotateHandle(
              left: -8,
              bottom: -8,
              cursor: SystemMouseCursors.resizeUpRightDownLeft,
              rotateOffset: const Offset(-14, 14),
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onRotateStart: _onRotateStart,
              onRotateUpdate: _onRotateUpdate,
              onEnd: _onGestureEnd,
            ),
            _CornerScaleRotateHandle(
              right: -8,
              bottom: -8,
              cursor: SystemMouseCursors.resizeUpLeftDownRight,
              rotateOffset: const Offset(14, 14),
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onRotateStart: _onRotateStart,
              onRotateUpdate: _onRotateUpdate,
              onEnd: _onGestureEnd,
            ),

            // Top-center dedicated Rotate Handle with icon
            Positioned(
              left: boxW * 0.5 - 10,
              top: -28,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onPanStart: _onRotateStart,
                    onPanUpdate: _onRotateUpdate,
                    onPanEnd: (_) => _onGestureEnd(),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: AppColors.accentBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                        ),
                        child: const Icon(Icons.rotate_right, size: 12, color: Colors.white),
                      ),
                    ),
                  ),
                  Container(width: 1.5, height: 8, color: AppColors.accentBlue),
                ],
              ),
            ),

            // Live transform feedback pill
            if (_isInteracting && _activeFeedback.isNotEmpty)
              Positioned(
                bottom: -24,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppColors.accentBlue, width: 0.8),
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

/// Corner handle: white dot scales; hovering at the corner angle reveals both
/// Scale and Rotate icons so you can scale or rotate directly from any corner.
class _CornerScaleRotateHandle extends StatefulWidget {
  final double? left;
  final double? right;
  final double? top;
  final double? bottom;
  final MouseCursor cursor;
  final Offset rotateOffset;
  final GestureDragStartCallback onScaleStart;
  final GestureDragUpdateCallback onScaleUpdate;
  final GestureDragStartCallback onRotateStart;
  final GestureDragUpdateCallback onRotateUpdate;
  final VoidCallback onEnd;

  const _CornerScaleRotateHandle({
    this.left,
    this.right,
    this.top,
    this.bottom,
    required this.cursor,
    required this.rotateOffset,
    required this.onScaleStart,
    required this.onScaleUpdate,
    required this.onRotateStart,
    required this.onRotateUpdate,
    required this.onEnd,
  });

  @override
  State<_CornerScaleRotateHandle> createState() => _CornerScaleRotateHandleState();
}

class _CornerScaleRotateHandleState extends State<_CornerScaleRotateHandle> {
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
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Outer Rotate hotspot & icon at the corner angle when hovered
            if (_hovered)
              Transform.translate(
                offset: widget.rotateOffset,
                child: GestureDetector(
                  onPanStart: widget.onRotateStart,
                  onPanUpdate: widget.onRotateUpdate,
                  onPanEnd: (_) => widget.onEnd(),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Tooltip(
                      message: 'Drag to Rotate',
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.accentBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.3),
                          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                        ),
                        child: const Icon(Icons.rotate_right, size: 11, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            // Primary white dot for Scaling (shows Scale icon on hover)
            GestureDetector(
              onPanStart: widget.onScaleStart,
              onPanUpdate: widget.onScaleUpdate,
              onPanEnd: (_) => widget.onEnd(),
              child: MouseRegion(
                cursor: widget.cursor,
                child: Tooltip(
                  message: 'Drag to Scale',
                  child: Container(
                    width: _hovered ? 16 : 13,
                    height: _hovered ? 16 : 13,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.accentBlue, width: 2),
                      boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 4)],
                    ),
                    child: _hovered
                        ? const Icon(Icons.open_in_full, size: 9, color: AppColors.accentBlue)
                        : null,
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
