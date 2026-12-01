import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/text_overlay_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';

class AnimatedTextOverlay extends ConsumerStatefulWidget {
  final TextOverlayItem item;
  final int playheadMs;
  final GlobalKey? contentKey;

  const AnimatedTextOverlay({
    super.key,
    required this.item,
    required this.playheadMs,
    this.contentKey,
  });

  @override
  ConsumerState<AnimatedTextOverlay> createState() => _AnimatedTextOverlayState();
}

class _AnimatedTextOverlayState extends ConsumerState<AnimatedTextOverlay> {
  final GlobalKey _fallbackBoxKey = GlobalKey();
  late final TextEditingController _inlineCtrl;
  late final FocusNode _inlineFocus;
  bool _isEditingInline = false;
  double _dragX = 0.0;
  double _dragY = 0.0;
  double _scaleStart = 1.0;
  double _scaleStartDist = 1.0;
  double _rotateStartAngle = 0.0;
  double _rotateStartVal = 0.0;

  @override
  void initState() {
    super.initState();
    _inlineCtrl = TextEditingController(text: widget.item.text);
    _inlineFocus = FocusNode();
    _inlineFocus.addListener(() {
      if (!_inlineFocus.hasFocus && _isEditingInline && mounted) {
        setState(() => _isEditingInline = false);
      }
    });
  }

  @override
  void didUpdateWidget(covariant AnimatedTextOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditingInline && oldWidget.item.text != widget.item.text) {
      _inlineCtrl.text = widget.item.text;
    }
  }

  @override
  void dispose() {
    _inlineCtrl.dispose();
    _inlineFocus.dispose();
    super.dispose();
  }

  void _startInlineEdit() {
    SelectionHelper.selectTextOverlay(ref, widget.item.id);
    ref.read(projectProvider.notifier).recordSnapshot();
    _inlineCtrl.text = widget.item.text;
    setState(() => _isEditingInline = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _inlineFocus.requestFocus();
        _inlineCtrl.selection = TextSelection(baseOffset: 0, extentOffset: _inlineCtrl.text.length);
      }
    });
  }

  GlobalKey get _boxKey => widget.contentKey ?? _fallbackBoxKey;

  Offset _globalCenter() {
    final box = _boxKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      return box.localToGlobal(Offset(box.size.width * 0.5, box.size.height * 0.5));
    }
    return Offset.zero;
  }

  void _onScaleStart(DragStartDetails d) {
    ref.read(projectProvider.notifier).recordSnapshot();
    _scaleStart = widget.item.scale;
    _scaleStartDist = max(12.0, (d.globalPosition - _globalCenter()).distance);
  }

  void _onScaleUpdate(DragUpdateDetails d) {
    final dist = max(4.0, (d.globalPosition - _globalCenter()).distance);
    final newScale = (_scaleStart * (dist / _scaleStartDist)).clamp(0.25, 5.0);
    ref.read(projectProvider.notifier).updateTextOverlay(
          widget.item.copyWith(scale: newScale),
          recordUndo: false,
        );
  }

  void _onRotateStart(DragStartDetails d) {
    ref.read(projectProvider.notifier).recordSnapshot();
    final c = _globalCenter();
    _rotateStartAngle = atan2(d.globalPosition.dy - c.dy, d.globalPosition.dx - c.dx);
    _rotateStartVal = widget.item.rotation;
  }

  void _onRotateUpdate(DragUpdateDetails d) {
    final c = _globalCenter();
    final cur = atan2(d.globalPosition.dy - c.dy, d.globalPosition.dx - c.dx);
    double delta = cur - _rotateStartAngle;
    while (delta > pi) {
      delta -= 2 * pi;
    }
    while (delta < -pi) {
      delta += 2 * pi;
    }
    ref.read(projectProvider.notifier).updateTextOverlay(
          widget.item.copyWith(rotation: _rotateStartVal + delta),
          recordUndo: false,
        );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final playheadMs = widget.playheadMs;
    if (playheadMs < item.startMs || playheadMs > item.endMs) return const SizedBox.shrink();

    final isSelected = ref.watch(selectedTextOverlayIdProvider) == item.id;
    final elapsed = playheadMs - item.startMs;
    final remaining = item.endMs - playheadMs;
    final inMs = max(50, item.animationDurationMs);
    final outMs = max(50, item.animationOutDurationMs);
    final rawIn = (elapsed / inMs).clamp(0.0, 1.0);
    final rawOut = (remaining / outMs).clamp(0.0, 1.0);
    final pIn = item.easing.curve.transform(rawIn);
    final pOut = item.easing.curve.transform(rawOut);

    double opacity = item.opacity;
    double scale = item.scale;
    double offsetX = 0.0, offsetY = 0.0, rotation = item.rotation;
    String displayText = item.text;

    switch (item.animationType) {
      case TextAnimationType.fadeIn: opacity *= pIn; break;
      case TextAnimationType.fadeOut: opacity *= pOut; break;
      case TextAnimationType.fadeBoth: opacity *= (elapsed < inMs ? pIn : pOut); break;
      case TextAnimationType.slideUp:
        if (elapsed < inMs) { offsetY = (1.0 - pIn) * 40.0; opacity *= pIn; }
        else if (remaining < outMs) { offsetY = -(1.0 - pOut) * 40.0; opacity *= pOut; }
        break;
      case TextAnimationType.slideDown:
        if (elapsed < inMs) { offsetY = -(1.0 - pIn) * 40.0; opacity *= pIn; }
        else if (remaining < outMs) { offsetY = (1.0 - pOut) * 40.0; opacity *= pOut; }
        break;
      case TextAnimationType.slideLeft:
        if (elapsed < inMs) { offsetX = (1.0 - pIn) * 60.0; opacity *= pIn; }
        else if (remaining < outMs) { offsetX = -(1.0 - pOut) * 60.0; opacity *= pOut; }
        break;
      case TextAnimationType.slideRight:
        if (elapsed < inMs) { offsetX = -(1.0 - pIn) * 60.0; opacity *= pIn; }
        else if (remaining < outMs) { offsetX = (1.0 - pOut) * 60.0; opacity *= pOut; }
        break;
      case TextAnimationType.zoomIn:
        if (elapsed < inMs) { scale *= pIn; opacity *= pIn; }
        else if (remaining < outMs) { scale *= pOut; opacity *= pOut; }
        break;
      case TextAnimationType.bounce:
        if (elapsed < inMs) { scale *= Curves.elasticOut.transform(rawIn); opacity *= pIn; }
        else if (remaining < outMs) { scale *= pOut; opacity *= pOut; }
        break;
      case TextAnimationType.typewriter:
        if (elapsed < inMs && item.text.isNotEmpty) {
          final count = (item.text.length * pIn).round().clamp(1, item.text.length);
          displayText = item.text.substring(0, count);
        } else if (remaining < outMs) { opacity *= pOut; }
        break;
      case TextAnimationType.rotateIn:
        if (elapsed < inMs) { rotation = (1.0 - pIn) * -0.5; opacity *= pIn; scale *= (0.5 + 0.5 * pIn); }
        else if (remaining < outMs) { opacity *= pOut; }
        break;
      case TextAnimationType.popScale:
        if (elapsed < inMs) { scale *= (0.2 + 0.8 * pIn); opacity *= pIn; }
        else if (remaining < outMs) { scale *= pOut; opacity *= pOut; }
        break;
      case TextAnimationType.none: break;
    }

    if (item.isUppercase) {
      displayText = displayText.toUpperCase();
    }
    final shadows = item.hasShadow ? [Shadow(color: item.shadowColor, blurRadius: item.shadowBlur, offset: Offset(item.shadowOffsetX, item.shadowOffsetY))] : null;
    final style = TextStyle(
      fontFamily: item.fontFamily,
      fontSize: item.fontSize,
      color: item.textColor,
      fontWeight: item.isBold ? FontWeight.bold : FontWeight.normal,
      fontStyle: item.isItalic ? FontStyle.italic : FontStyle.normal,
      letterSpacing: item.letterSpacing,
      height: item.lineHeight,
      shadows: shadows,
    );

    return Align(
      alignment: Alignment(item.positionX, item.positionY),
      child: Transform.translate(
        offset: Offset(offsetX, offsetY),
        child: Transform.rotate(
          angle: rotation,
          child: Transform.scale(
            scale: scale.clamp(0.01, 5.0),
            child: Opacity(
              opacity: opacity.clamp(0.0, 1.0),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(34.0),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.move,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          SelectionHelper.selectTextOverlay(ref, item.id);
                        },
                        onDoubleTap: _startInlineEdit,
                        onPanStart: (_) {
                          if (_isEditingInline) return;
                          SelectionHelper.selectTextOverlay(ref, item.id);
                          _dragX = item.positionX;
                          _dragY = item.positionY;
                          ref.read(projectProvider.notifier).recordSnapshot();
                        },
                        onPanUpdate: (details) {
                          if (_isEditingInline) return;
                          final box = context.findRenderObject() as RenderBox?;
                          final w = (box != null && box.hasSize && box.size.width > 50) ? box.size.width : 500.0;
                          final h = (box != null && box.hasSize && box.size.height > 50) ? box.size.height : 300.0;
                          _dragX = (_dragX + (details.delta.dx / (w / 2.0))).clamp(-1.0, 1.0);
                          _dragY = (_dragY + (details.delta.dy / (h / 2.0))).clamp(-1.0, 1.0);
                          ref.read(projectProvider.notifier).updateTextOverlay(
                            item.copyWith(positionX: _dragX, positionY: _dragY),
                            recordUndo: false,
                          );
                        },
                        child: Container(
                          key: _boxKey,
                          padding: item.hasBackground
                              ? EdgeInsets.symmetric(horizontal: item.backgroundPaddingX, vertical: item.backgroundPaddingY)
                              : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: (item.hasBackground || isSelected)
                              ? BoxDecoration(
                                  color: item.hasBackground
                                      ? item.backgroundColor.withValues(alpha: item.backgroundOpacity.clamp(0.0, 1.0))
                                      : null,
                                  border: isSelected
                                      ? Border.all(color: AppColors.accentBlue.withValues(alpha: 0.95), width: 1.6)
                                      : null,
                                  borderRadius: BorderRadius.circular(item.hasBackground ? item.backgroundRadius : 4),
                                )
                              : null,
                          child: _isEditingInline
                              ? IntrinsicWidth(
                                  child: TextField(
                                    controller: _inlineCtrl,
                                    focusNode: _inlineFocus,
                                    autofocus: true,
                                    maxLines: null,
                                    textAlign: item.textAlign,
                                    style: style,
                                    cursorColor: AppColors.accentBlue,
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      border: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    onChanged: (val) => ref.read(projectProvider.notifier).updateTextOverlay(
                                          item.copyWith(text: val),
                                          recordUndo: false,
                                        ),
                                    onSubmitted: (_) => setState(() => _isEditingInline = false),
                                  ),
                                )
                              : (item.hasOutline
                                  ? Stack(
                                      children: [
                                        Text(displayText, textAlign: item.textAlign, style: style.copyWith(foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = item.outlineWidth..color = item.outlineColor)),
                                        Text(displayText, textAlign: item.textAlign, style: style),
                                      ],
                                    )
                                  : Text(displayText, textAlign: item.textAlign, style: style)),
                        ),
                      ),
                    ),
                  ),
                  if (isSelected) ...[
                    // Top-center rotation handle
                    Positioned(
                      top: 2,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanStart: _onRotateStart,
                            onPanUpdate: _onRotateUpdate,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: AppColors.accentBlue,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.5),
                                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                                ),
                                child: const Icon(Icons.rotate_right, size: 13, color: Colors.white),
                              ),
                            ),
                          ),
                          Container(width: 1.5, height: 10, color: AppColors.accentBlue),
                        ],
                      ),
                    ),
                    // 4 White Corner Scale Dots
                    _buildScaleDot(left: 24, top: 24, cursor: SystemMouseCursors.resizeUpLeftDownRight),
                    _buildScaleDot(right: 24, top: 24, cursor: SystemMouseCursors.resizeUpRightDownLeft),
                    _buildScaleDot(left: 24, bottom: 24, cursor: SystemMouseCursors.resizeUpRightDownLeft),
                    _buildScaleDot(right: 24, bottom: 24, cursor: SystemMouseCursors.resizeUpLeftDownRight),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScaleDot({
    double? left,
    double? right,
    double? top,
    double? bottom,
    required MouseCursor cursor,
  }) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: _onScaleStart,
          onPanUpdate: _onScaleUpdate,
          child: SizedBox(
            width: 20,
            height: 20,
            child: Center(
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.accentBlue, width: 2),
                  boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 4)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
