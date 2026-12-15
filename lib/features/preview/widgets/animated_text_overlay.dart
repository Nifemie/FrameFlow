import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/keyframe_item.dart';
import '../../../models/text_overlay_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/caption_timing_helper.dart';
import '../../../services/emoji_text_helper.dart';
import '../../../core/widgets/theme_gradient_mask.dart';
import '../../timeline/widgets/asset_context_menus.dart';

class AnimatedTextOverlay extends ConsumerStatefulWidget {
  final TextOverlayItem item;
  final int playheadMs;
  final GlobalKey? contentKey;
  final Size viewportSize;
  final List<Offset> snapTargets;
  // v24: the sentence-animation envelope - the entrance window starts before
  // the first word and the exit window ends after the last word ("the pop in
  // animation should happen before the first word ... so that the action word
  // can pick it up"). Null = no choreography, show exactly for the words.
  final int? animInStartMs;
  final int? animInEndMs;
  final int? animOutStartMs;
  final int? animOutEndMs;

  const AnimatedTextOverlay({
    super.key,
    required this.item,
    required this.playheadMs,
    this.contentKey,
    this.viewportSize = const Size(500, 300),
    this.snapTargets = const [],
    this.animInStartMs,
    this.animInEndMs,
    this.animOutStartMs,
    this.animOutEndMs,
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
  Offset? _lastDragGlobalPosition;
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

  void _onScaleEnd(DragEndDetails _) {
    final count = ref.read(projectProvider).textOverlays.length;
    if (count > 1 && (widget.item.scale - _scaleStart).abs() > 0.01 && mounted) {
      final newScale = widget.item.scale;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          content: Text('Caption scale set to ${(newScale * 100).round()}% for this caption'),
          action: SnackBarAction(
            label: 'Apply to All ($count)',
            onPressed: () => ref.read(projectProvider.notifier).applyTextSizeToAll(scale: newScale),
          ),
        ),
      );
    }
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
    final snappedRotation = ref.read(previewGuideGridProvider).snapRotation(
      _rotateStartVal + delta,
      shiftHeld: HardwareKeyboard.instance.isShiftPressed,
    );
    ref.read(projectProvider.notifier).updateTextOverlay(
          widget.item.copyWith(rotation: snappedRotation),
          recordUndo: false,
        );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final isSelected = ref.watch(selectedTextOverlayIdProvider) == item.id;
    // v24: the sentence animation covers the whole block of text - the box
    // lives on an envelope that starts BEFORE the first word and ends after
    // the last ("the pop in animation should happen before the first word ...
    // so that the action word can pick it up"). Null envelope = plain box.
    final hasAnimEnvelope = widget.animInStartMs != null && widget.animOutEndMs != null;
    final envelopeStart =
        hasAnimEnvelope ? min(widget.animInStartMs!, item.startMs) : item.startMs;
    final envelopeEnd =
        hasAnimEnvelope ? max(widget.animOutEndMs!, item.endMs) : item.endMs;
    final isWithinTime = widget.playheadMs >= envelopeStart && widget.playheadMs <= envelopeEnd;
    // v22 - the silencer rule: "places with no words should not show
    // captions". Inside the words' own window the caption hides during
    // wordless pauses; the anim windows before the first word and after the
    // last word ARE the sentence animation (the pop in / pop out). The
    // caption being edited always stays visible.
    final inWordWindow =
        widget.playheadMs >= item.startMs && widget.playheadMs <= item.endMs;
    final isSpeaking =
        !inWordWindow || CaptionTimingHelper.isSpeechActive(item, widget.playheadMs);
    if ((!isWithinTime || !isSpeaking) && !isSelected) return const SizedBox.shrink();

    // Sub-millisecond clock: the playhead in microseconds (falls back to the
    // millisecond playhead so nothing ever goes stale).
    final int playheadUs = max(ref.watch(playheadMicrosProvider), widget.playheadMs * 1000);

    // Keep the actively edited text visible in the preview even when the
    // playhead is outside its timeline interval. This is preview-only; the
    // item's actual timing and rendered export are unchanged.
    final int previewPlayheadMs = isWithinTime
        ? widget.playheadMs
        : item.startMs +
            min(max(0, item.animationDurationMs), max(0, item.durationMs - 1)).toInt();
    final int previewPlayheadUs =
        isWithinTime ? playheadUs : previewPlayheadMs * 1000;
    // v24: the entrance and exit windows come from the envelope (already
    // time-stretched to the block and flexed to the gaps around it by
    // CaptionTimingHelper.resolveAnimEnvelopes): ONE pop in and ONE pop out
    // per block - "the whole block ... will pop in and pop out for that 2
    // seconds, not popping in and out multiple times in that 2 secs".
    final inStart =
        hasAnimEnvelope ? widget.animInStartMs! : item.startMs;
    final inEnd =
        hasAnimEnvelope ? max(widget.animInEndMs ?? item.startMs, item.startMs) : item.startMs;
    final outStart =
        hasAnimEnvelope ? min(widget.animOutStartMs ?? item.endMs, item.endMs) : item.endMs;
    final outEnd =
        hasAnimEnvelope ? widget.animOutEndMs! : item.endMs;
    // Action-word timing stays pinned to the WORDS (the display cues' own
    // clock), never to the anim envelope: "the action word instantly picks up
    // the first said word, so that it doesnt get ommited".
    final wordElapsedMs = previewPlayheadMs - item.startMs;
    final inMs = max(1, inEnd - inStart);
    final outMs = max(1, outEnd - outStart);
    // v26: when a neighbour's exit consumed all the gap there is no room for
    // this block's gesture - report it as already done so the box never
    // re-runs its entrance at the first word ("the action word instantly
    // picks up the first said word" - nothing re-triggers inside the block).
    final elapsed = inEnd > inStart ? previewPlayheadMs - inStart : inMs;
    final remaining = outEnd > outStart ? outEnd - previewPlayheadMs : outMs;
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
      case TextAnimationType.zoomOut:
        if (elapsed < inMs) { scale *= (1.6 - 0.6 * pIn); opacity *= pIn; }
        else if (remaining < outMs) { scale *= (1.0 + 0.4 * (1.0 - pOut)); opacity *= pOut; }
        break;
      case TextAnimationType.blurIn:
        if (elapsed < inMs) { scale *= (1.15 - 0.15 * pIn); opacity *= pIn; }
        else if (remaining < outMs) { opacity *= pOut; }
        break;
      case TextAnimationType.flipX:
        if (elapsed < inMs) { scale *= (0.3 + 0.7 * pIn); offsetY = (1.0 - pIn) * 18.0; opacity *= pIn; }
        else if (remaining < outMs) { offsetY = -(1.0 - pOut) * 18.0; opacity *= pOut; }
        break;
      case TextAnimationType.flipY:
        if (elapsed < inMs) { scale *= (0.3 + 0.7 * pIn); offsetX = (1.0 - pIn) * 18.0; opacity *= pIn; }
        else if (remaining < outMs) { offsetX = -(1.0 - pOut) * 18.0; opacity *= pOut; }
        break;
      case TextAnimationType.skewSlide:
        if (elapsed < inMs) { offsetX = -(1.0 - pIn) * 50.0; rotation = (1.0 - pIn) * -0.15; opacity *= pIn; }
        else if (remaining < outMs) { offsetX = (1.0 - pOut) * 50.0; opacity *= pOut; }
        break;
      case TextAnimationType.dropBounce:
        if (elapsed < inMs) { offsetY = -(1.0 - Curves.bounceOut.transform(rawIn)) * 55.0; opacity *= rawIn.clamp(0.0, 1.0); }
        else if (remaining < outMs) { offsetY = (1.0 - pOut) * 30.0; opacity *= pOut; }
        break;
      case TextAnimationType.swingIn:
        if (elapsed < inMs) { rotation = sin((1.0 - rawIn) * pi * 2.0) * (1.0 - rawIn) * 0.35; opacity *= pIn; }
        else if (remaining < outMs) { opacity *= pOut; }
        break;
      case TextAnimationType.pulse:
        scale *= (1.0 + sin((elapsed / 220.0) * pi) * 0.08);
        break;
      case TextAnimationType.shake:
        if (elapsed < inMs) { offsetX = sin(rawIn * pi * 6.0) * (1.0 - rawIn) * 14.0; }
        break;
      case TextAnimationType.float:
        offsetY += sin((elapsed / 420.0) * pi) * 6.0;
        break;
      case TextAnimationType.wipeReveal:
        if (elapsed < inMs && item.text.isNotEmpty) {
          final count = (item.text.length * pIn).round().clamp(1, item.text.length);
          displayText = item.text.substring(0, count);
        } else if (remaining < outMs) { opacity *= pOut; }
        break;
      case TextAnimationType.expandWidth:
        if (elapsed < inMs) { scale *= (0.4 + 0.6 * pIn); opacity *= pIn; }
        else if (remaining < outMs) { scale *= pOut; opacity *= pOut; }
        break;
      case TextAnimationType.none: break;
    }

    if (item.isUppercase) {
      displayText = displayText.toUpperCase();
    } else if (item.isLowercase) {
      displayText = displayText.toLowerCase();
    }
    final selColor = ref.watch(themeProvider.select((t) => t.selectionBorderColor));
    final shadows = <Shadow>[
      if (item.hasGlow) ...[
        Shadow(color: item.glowColor.withValues(alpha: 0.9), blurRadius: item.glowBlur),
        Shadow(color: item.glowColor.withValues(alpha: 0.55), blurRadius: item.glowBlur * 1.8),
      ],
      if (item.hasShadow)
        Shadow(color: item.shadowColor, blurRadius: item.shadowBlur, offset: Offset(item.shadowOffsetX, item.shadowOffsetY)),
    ];
    final style = TextStyle(
      fontFamily: item.fontFamily,
      fontSize: item.fontSize,
      color: item.textColor,
      fontWeight: item.effectiveFontWeight,
      fontStyle: item.isItalic ? FontStyle.italic : FontStyle.normal,
      letterSpacing: item.letterSpacing,
      height: item.lineHeight,
      shadows: shadows.isEmpty ? null : shadows,
    );
    final progress = (wordElapsedMs / max(1, item.durationMs)).clamp(0.0, 1.0);

    return Align(
      alignment: Alignment.center,
      child: Transform.translate(
        // Centre-based placement, matching image layers and the PNG caption
        // export: positionX/positionY of 1.0 puts the caption's centre on the
        // frame edge; values past that carry it outside the frame (up to 3.0).
        offset: Offset(
          offsetX + item.positionX * widget.viewportSize.width / 2.0,
          offsetY + item.positionY * widget.viewportSize.height / 2.0,
        ),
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
                        onSecondaryTapUp: (details) => AssetContextMenus.showTextOverlayMenu(
                          context: context,
                          ref: ref,
                          globalPosition: details.globalPosition,
                          item: item,
                        ),
                        onDoubleTap: _startInlineEdit,
                        onPanStart: (details) {
                          if (_isEditingInline) return;
                          SelectionHelper.selectTextOverlay(ref, item.id);
                          _dragX = item.positionX;
                          _dragY = item.positionY;
                          _lastDragGlobalPosition = details.globalPosition;
                          ref.read(projectProvider.notifier).recordSnapshot();
                        },
                        onPanUpdate: (details) {
                          if (_isEditingInline) return;
                          final previousGlobal = _lastDragGlobalPosition ?? details.globalPosition;
                          final globalDelta = details.globalPosition - previousGlobal;
                          _lastDragGlobalPosition = details.globalPosition;
                          final w = widget.viewportSize.width > 50 ? widget.viewportSize.width : 500.0;
                          final h = widget.viewportSize.height > 50 ? widget.viewportSize.height : 300.0;
                          final proposed = Offset(
                            (_dragX + globalDelta.dx / (w / 2.0)).clamp(-3.0, 3.0),
                            (_dragY + globalDelta.dy / (h / 2.0)).clamp(-3.0, 3.0),
                          );
                          final snapped = ref.read(previewGuideGridProvider).snapPosition(
                            proposed,
                            widget.viewportSize,
                            snapTargets: widget.snapTargets,
                            shiftHeld: HardwareKeyboard.instance.isShiftPressed,
                          );
                          _dragX = snapped.dx;
                          _dragY = snapped.dy;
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
                                  color: item.hasBackground && item.backgroundGradient == null
                                      ? item.backgroundColor.withValues(alpha: item.backgroundOpacity.clamp(0.0, 1.0))
                                      : null,
                                  gradient: item.hasBackground
                                      ? item.backgroundGradient?.withOpacity(item.backgroundOpacity.clamp(0.0, 1.0)).toGradient()
                                      : null,
                                  border: isSelected
                                      ? Border.all(color: selColor.withValues(alpha: 0.95), width: 1.6)
                                      : (item.hasBackground && item.hasBackgroundBorder
                                          ? Border.all(color: item.backgroundBorderColor, width: item.backgroundBorderWidth)
                                          : null),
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
                                    cursorColor: selColor,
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
                              : _buildEffectCaption(item, displayText, style, progress, wordElapsedMs, previewPlayheadUs),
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
                                  color: selColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.5),
                                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                                ),
                                child: ThemeGradientMask(role: 'text', child: const Icon(Icons.rotate_right, size: 13, color: Colors.white)),
                              ),
                            ),
                          ),
                          Container(width: 1.5, height: 10, color: selColor),
                        ],
                      ),
                    ),
                    // 4 White Corner Scale Dots
                    _buildScaleDot(left: 24, top: 24, cursor: SystemMouseCursors.resizeUpLeftDownRight, borderColor: selColor),
                    _buildScaleDot(right: 24, top: 24, cursor: SystemMouseCursors.resizeUpRightDownLeft, borderColor: selColor),
                    _buildScaleDot(left: 24, bottom: 24, cursor: SystemMouseCursors.resizeUpRightDownLeft, borderColor: selColor),
                    _buildScaleDot(right: 24, bottom: 24, cursor: SystemMouseCursors.resizeUpLeftDownRight, borderColor: selColor),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  FontWeight _weightFromInt(int v) {
    switch (v) {
      case 100: return FontWeight.w100;
      case 200: return FontWeight.w200;
      case 300: return FontWeight.w300;
      case 400: return FontWeight.w400;
      case 500: return FontWeight.w500;
      case 600: return FontWeight.w600;
      case 700: return FontWeight.w700;
      case 800: return FontWeight.w800;
      case 900: return FontWeight.w900;
      default: return FontWeight.w700;
    }
  }

  TextSpan _buildRichSpan(
    TextOverlayItem item,
    String text,
    TextStyle baseStyle, {
    int charOffset = 0,
    bool isStroke = false,
    bool useAccentGradient = false,
    List<(int, int)> hiddenRanges = const [],
  }) {
    if ((item.spanStyles.isEmpty && hiddenRanges.isEmpty) || text.isEmpty) {
      return TextSpan(text: text, style: baseStyle);
    }
    final endOffset = charOffset + text.length;
    final cuts = <int>{0, text.length};
    for (final s in item.spanStyles) {
      final localStart = (s.start - charOffset).clamp(0, text.length);
      final localEnd = (s.end - charOffset).clamp(0, text.length);
      if (localStart < localEnd) {
        cuts.add(localStart);
        cuts.add(localEnd);
      }
    }
    for (final r in hiddenRanges) {
      cuts.add(r.$1.clamp(0, text.length));
      cuts.add(r.$2.clamp(0, text.length));
    }
    if (cuts.length <= 2 &&
        !item.spanStyles.any((s) => s.start <= charOffset && s.end >= endOffset)) {
      return TextSpan(text: text, style: baseStyle);
    }
    final sortedCuts = cuts.toList()..sort();
    final children = <TextSpan>[];
    for (int i = 0; i < sortedCuts.length - 1; i++) {
      final a = sortedCuts[i];
      final b = sortedCuts[i + 1];
      if (a >= b) continue;
      final absMid = charOffset + a;
      TextStyle segStyle = baseStyle;
      final isHidden = hiddenRanges.any((r) => r.$1 <= absMid && absMid < r.$2);
      if (isHidden) {
        // Words show when they are being said: an unspoken word keeps its
        // space in the layout but paints nothing - fill, stroke or shadow.
        segStyle = TextStyle(
          fontFamily: baseStyle.fontFamily,
          fontSize: baseStyle.fontSize,
          fontWeight: baseStyle.fontWeight,
          fontStyle: baseStyle.fontStyle,
          letterSpacing: baseStyle.letterSpacing,
          height: baseStyle.height,
          color: Colors.transparent,
          foreground: Paint()..color = Colors.transparent,
        );
      } else {
        for (final s in item.spanStyles) {
          if (s.start <= absMid && s.end > absMid) {
            segStyle = segStyle.copyWith(
              fontFamily: s.fontFamily ?? segStyle.fontFamily,
              fontSize: s.fontSize ?? segStyle.fontSize,
              fontWeight: s.fontWeightValue != null
                  ? _weightFromInt(s.fontWeightValue!)
                  : segStyle.fontWeight,
              fontStyle: s.isItalic != null
                  ? (s.isItalic! ? FontStyle.italic : FontStyle.normal)
                  : segStyle.fontStyle,
              color: isStroke || useAccentGradient || s.textGradient != null
                  ? null
                  : (s.textColor ?? segStyle.color),
              foreground: !isStroke && !useAccentGradient && s.textGradient != null
                  ? (Paint()..shader = s.textGradient!.withOpacity(segStyle.color?.a ?? 1.0).createShader(
                      Rect.fromLTWH(0, 0, max(1.0, text.length * (segStyle.fontSize ?? 20) * 0.7), segStyle.fontSize ?? 20),
                    ))
                  : segStyle.foreground,
              backgroundColor: isStroke ? null : (s.backgroundColor ?? segStyle.backgroundColor),
            );
          }
        }
      }
      children.add(TextSpan(text: text.substring(a, b), style: segStyle));
    }
    return TextSpan(children: children);
  }

  Widget _buildPlainOrOutlined(
    TextOverlayItem item,
    String text,
    TextStyle style, {
    int charOffset = 0,
    double opacityFactor = 1.0,
    bool isActiveWord = false,
    List<(int, int)> hiddenRanges = const [],
  }) {
    final op = opacityFactor.clamp(0.0, 1.0);
    if (op <= 0.001) {
      return Opacity(
        opacity: 0.0,
        child: Text(text, textAlign: item.textAlign, style: style),
      );
    }
    var baseStyle = style;
    if (isActiveWord && item.accentOverrideShadow) {
      final actShadows = <Shadow>[
        if (item.hasGlow) ...[
          Shadow(color: item.glowColor.withValues(alpha: 0.9), blurRadius: item.glowBlur),
          Shadow(color: item.glowColor.withValues(alpha: 0.55), blurRadius: item.glowBlur * 1.8),
        ],
        if (item.accentHasShadow)
          Shadow(
            color: item.accentShadowColor,
            blurRadius: item.accentShadowBlur,
            offset: Offset(item.accentShadowOffsetX, item.accentShadowOffsetY),
          ),
      ];
      baseStyle = baseStyle.copyWith(shadows: actShadows.isEmpty ? const [] : actShadows);
    }
    final scaledStyle = op < 0.999 && baseStyle.shadows != null
        ? baseStyle.copyWith(
            shadows: baseStyle.shadows!
                .map((s) => Shadow(
                      color: s.color.withValues(alpha: (s.color.a * op).clamp(0.0, 1.0)),
                      blurRadius: s.blurRadius,
                      offset: s.offset,
                    ))
                .toList(),
          )
        : baseStyle;
    final useOutline = isActiveWord && item.accentOverrideOutline
        ? item.accentHasOutline
        : item.hasOutline;
    final outColor = isActiveWord && item.accentOverrideOutline
        ? item.accentOutlineColor
        : item.outlineColor;
    final outWidth = isActiveWord && item.accentOverrideOutline
        ? item.accentOutlineWidth
        : item.outlineWidth;
    final hasSpans = item.spanStyles.isNotEmpty;
    final hasEmoji = EmojiTextHelper.containsEmoji(text);
    final emojiFontSize = EmojiTextHelper.resolveEmojiFontSize(
      sentenceFontSize: item.fontSize,
      mode: item.emojiScaleMode,
      accentScale: item.accentScale,
      customEmojiScale: item.emojiScale,
    );
    Widget buildText(TextStyle s, {bool isStroke = false}) {
      if (hasSpans || hiddenRanges.isNotEmpty) {
        return Text.rich(
          _buildRichSpan(
            item,
            text,
            s,
            charOffset: charOffset,
            isStroke: isStroke,
            useAccentGradient: isActiveWord && item.accentGradient != null && !isStroke,
            hiddenRanges: hiddenRanges,
          ),
          textAlign: item.textAlign,
        );
      }
      if (hasEmoji) {
        return Text.rich(
          EmojiTextHelper.buildScaledTextSpan(
            text: text,
            baseStyle: s,
            emojiFontSize: emojiFontSize,
            isStroke: isStroke,
          ),
          textAlign: item.textAlign,
        );
      }
      return Text(text, textAlign: item.textAlign, style: s);
    }

    // Gradient fill: only for words drawn in the regular text colour (accent
    // words, contrast text and effect colours keep their own colours).
    final fillColor = scaledStyle.color;
    final accentGradient = isActiveWord ? item.accentGradient : null;
    final grad = accentGradient ?? item.textGradient;
    final spanHasExplicitFill = item.spanStyles.any((span) =>
        span.start < charOffset + text.length && span.end > charOffset &&
        (span.textColor != null || span.textGradient != null));
    final useGradient = grad != null &&
        (item.effectMode != CaptionEffectMode.gradientText || accentGradient != null) &&
        fillColor != null &&
        (!spanHasExplicitFill || accentGradient != null) &&
        (accentGradient != null ||
            (fillColor.toARGB32() & 0x00FFFFFF) == (item.textColor.toARGB32() & 0x00FFFFFF));
    Widget buildFill() {
      if (!useGradient) return buildText(scaledStyle);
      final g = grad.withOpacity(fillColor.a.clamp(0.0, 1.0));
      final hasShadows = scaledStyle.shadows != null && scaledStyle.shadows!.isNotEmpty;
      final gradientText = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => g.createShader(bounds),
        child: buildText(scaledStyle.copyWith(color: Colors.white, shadows: const [])),
      );
      if (!hasShadows) return gradientText;
      return Stack(
        children: [
          // Shadows/glow keep their own colours underneath the gradient fill.
          buildText(scaledStyle.copyWith(color: Colors.transparent)),
          gradientText,
        ],
      );
    }

    if (!useOutline) {
      return buildFill();
    }
    final strokeStyle = scaledStyle.copyWith(
      color: null,
      shadows: null,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = outWidth
        ..color = outColor.withValues(alpha: (outColor.a * op).clamp(0.0, 1.0)),
    );
    return Stack(
      children: [
        buildText(strokeStyle, isStroke: true),
        buildFill(),
      ],
    );
  }

  Widget _buildEffectCaption(
    TextOverlayItem item,
    String displayText,
    TextStyle style,
    double progress,
    int elapsedMs,
    int playheadUs,
  ) {
    final matches = RegExp(r'\S+').allMatches(displayText).toList();
    // v21: the whole caption text is visible from the moment its box starts
    // (the pre-v20 look). Only the action-word accent moves word by word,
    // and each one lands exactly at its own cue onset on the microsecond
    // clock - "the action words come at the exact time".
    final visibleCount = matches.length;
    final hiddenRanges = const <(int, int)>[];
    // v23: every word must get its accent moment ("it is a beautiful day" -
    // "day"/"it" were omitted). Display cues are strictly increasing with one
    // slot per visible word, and the style's action-word anims time-stretch
    // with the same rate as the box anims so the whole choreography keeps its
    // feel at any caption length.
    final stretch = CaptionTimingHelper.stretchStyleAnim(
      animInMs: item.animationDurationMs,
      animOutMs: item.animationOutDurationMs,
      durationMs: max(1, item.endMs - item.startMs),
    );
    final displayItem = item.wordTimings.isNotEmpty
        ? item.copyWith(
            wordTimings:
                CaptionTimingHelper.buildDisplayWordCues(item, matches.length),
          )
        : item;
    final accentInMs = max(1, (item.accentAnimInMs * stretch.scale).round());
    final accentOutMs = max(1, (item.accentAnimOutMs * stretch.scale).round());
    if (item.layoutMode == CaptionLayoutMode.singleWord && matches.isNotEmpty) {
      final words = matches.map((m) => m.group(0)!).toList();
      final wordTiming = CaptionTimingHelper.resolveActiveWordTiming(
        item: displayItem,
        wordCount: words.length,
        elapsedMs: elapsedMs,
        playheadUs: playheadUs,
      );
      // Hold the last spoken word until the next one's onset. v24: during the
      // pop-in (before the first onset) the first word shows unaccented -
      // "the action word instantly picks up the first said word" at its onset.
      final activeIdx = elapsedMs < 0 ? 0 : min(wordTiming.activeIdx, max(0, visibleCount - 1));
      final leadPhase = elapsedMs < 0;
      final isAccentMode = item.effectMode == CaptionEffectMode.activeWordColor ||
          item.effectMode == CaptionEffectMode.activeWordBox ||
          item.effectMode == CaptionEffectMode.wordChips;
      final wordOp = ((isAccentMode && !leadPhase) ? item.accentOpacity : item.textOpacity)
          .clamp(0.0, 1.0);
      final wordDurationMs = wordTiming.wordDurationMs;
      final wordElapsedMs = wordTiming.wordElapsedMs;
      return _wrapActionWordAnim(
        isActive: elapsedMs >= 0,
        animType: item.accentAnimationType,
        easing: item.accentEasing,
        wordElapsedMs: wordElapsedMs,
        wordDurationMs: wordDurationMs,
        animInMs: accentInMs,
        animOutMs: accentOutMs,
        child: Container(
          padding: item.accentHasBackground && !leadPhase
              ? EdgeInsets.symmetric(horizontal: item.accentBackgroundPaddingX, vertical: item.accentBackgroundPaddingY)
              : (!leadPhase && (item.effectMode == CaptionEffectMode.activeWordBox ||
                      item.effectMode == CaptionEffectMode.wordChips)
                  ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
                  : EdgeInsets.zero),
          decoration: item.accentHasBackground && !leadPhase
              ? BoxDecoration(
                  color: item.accentBackgroundGradient == null ? item.accentBackgroundColor.withValues(alpha: item.accentBackgroundOpacity.clamp(0.0, 1.0)) : null,
                  gradient: item.accentBackgroundGradient?.withOpacity(item.accentBackgroundOpacity.clamp(0.0, 1.0)).toGradient(),
                  borderRadius: BorderRadius.circular(item.accentBackgroundRadius),
                )
              : (!leadPhase && (item.effectMode == CaptionEffectMode.activeWordBox || item.effectMode == CaptionEffectMode.wordChips)
                  ? BoxDecoration(
                      color: item.accentColor,
                      borderRadius: BorderRadius.circular(5),
                    )
                  : null),
          child: _buildPlainOrOutlined(
            item,
            words[activeIdx],
            style.copyWith(
              fontSize: (style.fontSize ?? item.fontSize) * item.accentScale.clamp(0.6, 2.0),
              fontFamily: item.accentFontFamily ?? style.fontFamily,
              fontWeight: item.accentFontWeightValue != null
                  ? _weightFromInt(item.accentFontWeightValue!)
                  : style.fontWeight,
              fontStyle: item.accentIsItalic != null
                  ? (item.accentIsItalic! ? FontStyle.italic : FontStyle.normal)
                  : style.fontStyle,
              color: (leadPhase
                      ? item.textColor
                      : (item.effectMode == CaptionEffectMode.activeWordColor
                          ? item.accentColor
                          : ((item.effectMode == CaptionEffectMode.activeWordBox || item.effectMode == CaptionEffectMode.wordChips)
                              ? (item.accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white)
                              : item.textColor)))
                  .withValues(alpha: wordOp),
            ),
            charOffset: matches[activeIdx].start,
            opacityFactor: wordOp,
            isActiveWord: !leadPhase,
          ),
        ),
      );
    }

    switch (item.effectMode) {
      case CaptionEffectMode.activeWordColor:
      case CaptionEffectMode.activeWordBox:
      case CaptionEffectMode.wordChips:
        if (matches.isEmpty) return _buildPlainOrOutlined(item, displayText, style, opacityFactor: item.textOpacity);
        final words = matches.map((m) => m.group(0)!).toList();
        final wordTiming = CaptionTimingHelper.resolveActiveWordTiming(
          item: displayItem,
          wordCount: words.length,
          elapsedMs: elapsedMs,
          playheadUs: playheadUs,
        );
        // v24: during the pop-in (before the first word onset) no word is
        // active yet - "the action word instantly picks up the first said
        // word" at its onset, never before.
        final activeIdx = elapsedMs < 0 ? -1 : wordTiming.activeIdx;
        final wordDurationMs = wordTiming.wordDurationMs;
        final wordElapsedMs = wordTiming.wordElapsedMs;
        Widget buildWord(int i) {
          final isAct = i == activeIdx;
          final wordOp = (isAct ? item.accentOpacity : item.textOpacity).clamp(0.0, 1.0);
          // Unspoken words keep their space but stay invisible until their
          // exact cue onset (the sub-millisecond reveal).
          return Opacity(
            opacity: i < visibleCount ? 1.0 : 0.0,
            child: _wrapActionWordAnim(
            isActive: isAct,
            animType: item.accentAnimationType,
            easing: item.accentEasing,
            wordElapsedMs: wordElapsedMs,
            wordDurationMs: wordDurationMs,
            animInMs: accentInMs,
            animOutMs: accentOutMs,
            child: Container(
              padding: (item.accentHasBackground && isAct)
                  ? EdgeInsets.symmetric(horizontal: item.accentBackgroundPaddingX, vertical: item.accentBackgroundPaddingY)
                  : (item.effectMode == CaptionEffectMode.wordChips ||
                          (item.effectMode == CaptionEffectMode.activeWordBox && isAct)
                      ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
                      : EdgeInsets.zero),
              decoration: item.effectMode == CaptionEffectMode.wordChips
                  ? BoxDecoration(
                      color: (isAct ? item.accentColor : item.backgroundColor).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(6),
                    )
                  : (isAct && item.accentHasBackground
                      ? BoxDecoration(
                          color: item.accentBackgroundGradient == null ? item.accentBackgroundColor.withValues(alpha: item.accentBackgroundOpacity.clamp(0.0, 1.0)) : null,
                          gradient: item.accentBackgroundGradient?.withOpacity(item.accentBackgroundOpacity.clamp(0.0, 1.0)).toGradient(),
                          borderRadius: BorderRadius.circular(item.accentBackgroundRadius),
                        )
                      : (item.effectMode == CaptionEffectMode.activeWordBox && isAct
                          ? BoxDecoration(
                              color: item.accentColor,
                              borderRadius: BorderRadius.circular(5),
                            )
                          : null)),
              child: _buildPlainOrOutlined(
                item,
                words[i],
                style.copyWith(
                  fontSize: (style.fontSize ?? item.fontSize) *
                      (isAct ? item.accentScale.clamp(0.6, 2.0) : 1.0),
                  fontFamily: (isAct && item.accentFontFamily != null)
                      ? item.accentFontFamily
                      : style.fontFamily,
                  fontWeight: (isAct && item.accentFontWeightValue != null)
                      ? _weightFromInt(item.accentFontWeightValue!)
                      : style.fontWeight,
                  fontStyle: (isAct && item.accentIsItalic != null)
                      ? (item.accentIsItalic! ? FontStyle.italic : FontStyle.normal)
                      : style.fontStyle,
                  color: (item.effectMode == CaptionEffectMode.activeWordColor && isAct
                          ? item.accentColor
                          : ((item.effectMode == CaptionEffectMode.activeWordBox && isAct)
                              ? (item.accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white)
                              : item.textColor))
                      .withValues(alpha: wordOp),
                ),
                charOffset: matches[i].start,
                opacityFactor: wordOp,
                isActiveWord: isAct,
              ),
            ),
          ),
          );
        }

        final wrapAlign = item.textAlign == TextAlign.left
            ? WrapAlignment.start
            : (item.textAlign == TextAlign.right ? WrapAlignment.end : WrapAlignment.center);
        if (item.layoutMode == CaptionLayoutMode.doubleLine && matches.length >= 2) {
          final mid = (matches.length / 2).ceil();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: item.textAlign == TextAlign.left
                ? CrossAxisAlignment.start
                : (item.textAlign == TextAlign.right ? CrossAxisAlignment.end : CrossAxisAlignment.center),
            children: [
              Wrap(
                alignment: wrapAlign,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: item.wordSpacing,
                runSpacing: 4,
                children: [for (int i = 0; i < mid; i++) buildWord(i)],
              ),
              SizedBox(height: item.lineGap),
              Wrap(
                alignment: wrapAlign,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: item.wordSpacing,
                runSpacing: 4,
                children: [for (int i = mid; i < matches.length; i++) buildWord(i)],
              ),
            ],
          );
        }
        return Wrap(
          alignment: wrapAlign,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: item.wordSpacing,
          runSpacing: 4,
          children: [for (int i = 0; i < matches.length; i++) buildWord(i)],
        );

      case CaptionEffectMode.underlineSweep:
        return IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPlainOrOutlined(item, displayText, style, hiddenRanges: hiddenRanges),
              const SizedBox(height: 3),
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.05, 1.0),
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: item.accentColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

      case CaptionEffectMode.progressBar:
        return IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPlainOrOutlined(item, displayText, style, hiddenRanges: hiddenRanges),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3.5,
                  backgroundColor: Colors.white24,
                  valueColor: AlwaysStoppedAnimation<Color>(item.accentColor),
                ),
              ),
            ],
          ),
        );

      case CaptionEffectMode.sideRail:
        return IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 4,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: item.accentColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Flexible(child: _buildPlainOrOutlined(item, displayText, style, hiddenRanges: hiddenRanges)),
            ],
          ),
        );

      case CaptionEffectMode.gradientText:
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            colors: [item.textColor, item.accentColor],
          ).createShader(bounds),
          child: hiddenRanges.isEmpty
              ? Text(displayText, textAlign: item.textAlign, style: style.copyWith(color: Colors.white))
              : Text.rich(
                  _buildRichSpan(item, displayText, style.copyWith(color: Colors.white), hiddenRanges: hiddenRanges),
                  textAlign: item.textAlign,
                ),
        );

      case CaptionEffectMode.extrude3d:
        return Stack(
          children: [
            Transform.translate(
              offset: const Offset(3, 3),
              child: hiddenRanges.isEmpty
                  ? Text(displayText, textAlign: item.textAlign, style: style.copyWith(color: item.accentColor, shadows: null))
                  : Text.rich(_buildRichSpan(item, displayText, style.copyWith(color: item.accentColor, shadows: null), hiddenRanges: hiddenRanges), textAlign: item.textAlign),
            ),
            Transform.translate(
              offset: const Offset(1.5, 1.5),
              child: hiddenRanges.isEmpty
                  ? Text(displayText, textAlign: item.textAlign, style: style.copyWith(color: item.accentColor.withValues(alpha: 0.7), shadows: null))
                  : Text.rich(_buildRichSpan(item, displayText, style.copyWith(color: item.accentColor.withValues(alpha: 0.7), shadows: null), hiddenRanges: hiddenRanges), textAlign: item.textAlign),
            ),
            _buildPlainOrOutlined(item, displayText, style, hiddenRanges: hiddenRanges),
          ],
        );

      case CaptionEffectMode.rgbGlitch:
        return Stack(
          children: [
            Transform.translate(
              offset: const Offset(-2, 0),
              child: hiddenRanges.isEmpty
                  ? Text(displayText, textAlign: item.textAlign, style: style.copyWith(color: Colors.redAccent.withValues(alpha: 0.75), shadows: null))
                  : Text.rich(_buildRichSpan(item, displayText, style.copyWith(color: Colors.redAccent.withValues(alpha: 0.75), shadows: null), hiddenRanges: hiddenRanges), textAlign: item.textAlign),
            ),
            Transform.translate(
              offset: const Offset(2, 0),
              child: hiddenRanges.isEmpty
                  ? Text(displayText, textAlign: item.textAlign, style: style.copyWith(color: Colors.cyanAccent.withValues(alpha: 0.75), shadows: null))
                  : Text.rich(_buildRichSpan(item, displayText, style.copyWith(color: Colors.cyanAccent.withValues(alpha: 0.75), shadows: null), hiddenRanges: hiddenRanges), textAlign: item.textAlign),
            ),
            _buildPlainOrOutlined(item, displayText, style, hiddenRanges: hiddenRanges),
          ],
        );

      case CaptionEffectMode.none:
        final words = matches.map((m) => m.group(0)!).toList();
        if (item.layoutMode == CaptionLayoutMode.doubleLine && words.length >= 2) {
          final mid = (words.length / 2).ceil();
          final topText = words.sublist(0, mid).join(' ');
          final bottomText = words.sublist(mid).join(' ');
          final topMatches = RegExp(r'\S+').allMatches(topText).toList();
          final bottomMatches = RegExp(r'\S+').allMatches(bottomText).toList();
          final topHidden = <(int, int)>[
            for (int t = visibleCount; t < topMatches.length; t++) (topMatches[t].start, topMatches[t].end),
          ];
          final bottomHidden = <(int, int)>[
            for (int t = max(0, visibleCount - mid); t < bottomMatches.length; t++)
              (bottomMatches[t].start, bottomMatches[t].end),
          ];
          final styled = style.copyWith(color: item.textColor.withValues(alpha: (item.textColor.a * item.textOpacity).clamp(0.0, 1.0)));
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildPlainOrOutlined(item, topText, styled, opacityFactor: item.textOpacity, hiddenRanges: topHidden),
              SizedBox(height: item.lineGap),
              _buildPlainOrOutlined(item, bottomText, styled, opacityFactor: item.textOpacity, hiddenRanges: bottomHidden),
            ],
          );
        }
        return _buildPlainOrOutlined(
          item,
          displayText,
          style.copyWith(color: item.textColor.withValues(alpha: (item.textColor.a * item.textOpacity).clamp(0.0, 1.0))),
          opacityFactor: item.textOpacity,
          hiddenRanges: hiddenRanges,
        );
    }
  }

  Widget _wrapActionWordAnim({
    required bool isActive,
    required TextAnimationType animType,
    required KeyframeEasing easing,
    required int wordElapsedMs,
    required int wordDurationMs,
    required int animInMs,
    required int animOutMs,
    required Widget child,
  }) {
    if (!isActive || animType == TextAnimationType.none) return child;
    final scaled = CaptionTimingHelper.resolveRelativeAnimDurations(
      animInMs: animInMs,
      animOutMs: animOutMs,
      actualDurationMs: wordDurationMs,
      maxBudgetRatio: 0.70,
    );
    // v29: the accent must LAND exactly with the spoken word - "the action
    // words appear a little late or doesn't appear exactly when the word was
    // spoken"; "the action word instantly picks up the said word". The
    // entrance gesture is snapped to its landing state AT the cue onset (no
    // slide/fade arriving after the word started); the exit release at the
    // word's own end keeps the style's feel.
    final inMs = 1;
    final outMs = max(1, scaled.outMs);
    final remainingMs = max(0, wordDurationMs - wordElapsedMs);
    const rawIn = 1.0;
    final rawOut = scaled.outMs <= 0 ? 1.0 : (remainingMs / outMs).clamp(0.0, 1.0);
    final pIn = easing.curve.transform(rawIn);
    final pOut = easing.curve.transform(rawOut);
    // The accent is fully present from its first instant - it snaps on with
    // the spoken word and never leaves a dim/offset gap.
    final safeInOp = 1.0;
    final safeOutOp = (0.35 + 0.65 * pOut).clamp(0.0, 1.0);

    switch (animType) {
      case TextAnimationType.fadeIn:
        return Opacity(opacity: safeInOp, child: child);
      case TextAnimationType.fadeOut:
        return Opacity(opacity: safeOutOp, child: child);
      case TextAnimationType.fadeBoth:
        return Opacity(
          opacity: wordElapsedMs < inMs ? safeInOp : (remainingMs < outMs ? safeOutOp : 1.0),
          child: child,
        );
      case TextAnimationType.slideUp:
        final dy = wordElapsedMs < inMs ? (1.0 - pIn) * 14 : (remainingMs < outMs ? -(1.0 - pOut) * 14 : 0.0);
        return Transform.translate(offset: Offset(0, dy), child: child);
      case TextAnimationType.slideDown:
        final dy = wordElapsedMs < inMs ? -(1.0 - pIn) * 14 : (remainingMs < outMs ? (1.0 - pOut) * 14 : 0.0);
        return Transform.translate(offset: Offset(0, dy), child: child);
      case TextAnimationType.slideLeft:
        final dx = wordElapsedMs < inMs ? (1.0 - pIn) * 18 : (remainingMs < outMs ? -(1.0 - pOut) * 18 : 0.0);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      case TextAnimationType.slideRight:
        final dx = wordElapsedMs < inMs ? -(1.0 - pIn) * 18 : (remainingMs < outMs ? (1.0 - pOut) * 18 : 0.0);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      case TextAnimationType.bounce:
        return Transform.translate(offset: Offset(0, -sin(rawIn * pi) * 8), child: child);
      case TextAnimationType.dropBounce:
        final dy = wordElapsedMs < inMs ? -(1.0 - Curves.bounceOut.transform(rawIn)) * 18 : 0.0;
        return Transform.translate(offset: Offset(0, dy), child: child);
      case TextAnimationType.rotateIn:
        return Transform.rotate(angle: (1.0 - pIn) * -0.25, child: child);
      case TextAnimationType.swingIn:
        return Transform.rotate(angle: sin((1.0 - rawIn) * pi * 2.0) * (1.0 - rawIn) * 0.28, child: child);
      case TextAnimationType.shake:
        return Transform.translate(offset: Offset(sin(rawIn * pi * 5.0) * (1.0 - rawIn) * 8, 0), child: child);
      case TextAnimationType.pulse:
        return Transform.translate(offset: Offset(0, -sin(rawIn * pi) * 5), child: child);
      case TextAnimationType.float:
        return Transform.translate(offset: Offset(0, sin((wordElapsedMs / 180.0) * pi) * 4), child: child);
      case TextAnimationType.skewSlide:
        return Transform.translate(offset: Offset(-(1.0 - pIn) * 14, 0), child: Transform.rotate(angle: (1.0 - pIn) * -0.12, child: child));
      case TextAnimationType.zoomIn:
      case TextAnimationType.zoomOut:
      case TextAnimationType.popScale:
      case TextAnimationType.blurIn:
      case TextAnimationType.flipX:
      case TextAnimationType.flipY:
      case TextAnimationType.expandWidth:
        final op = wordElapsedMs < inMs ? safeInOp : (remainingMs < outMs ? safeOutOp : 1.0);
        return Opacity(opacity: op, child: Transform.translate(offset: Offset(0, -sin(rawIn * pi) * 4), child: child));
      case TextAnimationType.typewriter:
      case TextAnimationType.wipeReveal:
      case TextAnimationType.none:
        return child;
    }
  }

  Widget _buildScaleDot({
    double? left,
    double? right,
    double? top,
    double? bottom,
    required MouseCursor cursor,
    required Color borderColor,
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
          onPanEnd: _onScaleEnd,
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
                  border: Border.all(color: borderColor, width: 2),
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
