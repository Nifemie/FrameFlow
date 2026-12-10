import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/text_overlay_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/timeline_arrangement_service.dart';
import 'asset_context_menus.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class TextTimelineItem extends ConsumerStatefulWidget {
  final TextOverlayItem item;
  final double pxPerSec;
  final bool isSelected;
  final int? nextItemStartMs;
  final List<int> boundaries;

  const TextTimelineItem({
    super.key,
    required this.item,
    required this.pxPerSec,
    required this.isSelected,
    this.nextItemStartMs,
    required this.boundaries,
  });

  @override
  ConsumerState<TextTimelineItem> createState() => _TextTimelineItemState();
}

class _TextTimelineItemState extends ConsumerState<TextTimelineItem> {
  double _accumulatedDelta = 0.0;
  int _dragStartMs = 0;
  int _dragDurationMs = 0;
  Map<String, int> _multiDragStarts = const {};

  int _snap(int target) {
    final snapOn = ref.read(snappingEnabledProvider);
    final (snapped, line) = TimelineArrangementService.snapToTargets(
      targetMs: target,
      targets: widget.boundaries,
      pxPerSec: widget.pxPerSec,
      enabled: snapOn,
    );
    ref.read(activeSnapLineMsProvider.notifier).state = line;
    return snapped;
  }

  void _onMoveStart() {
    ref.read(projectProvider.notifier).recordSnapshot();
    _accumulatedDelta = 0.0;
    _dragStartMs = widget.item.startMs;
    _dragDurationMs = widget.item.durationMs;
    final selIds = ref.read(selectedTextOverlayIdsProvider);
    if (selIds.length > 1 && selIds.contains(widget.item.id)) {
      final all = ref.read(projectProvider).textOverlays;
      _multiDragStarts = {
        for (final t in all)
          if (selIds.contains(t.id)) t.id: t.startMs,
      };
    } else {
      _multiDragStarts = const {};
    }
  }

  void _onResizeLeftStart() {
    ref.read(projectProvider.notifier).recordSnapshot();
    _accumulatedDelta = 0.0;
    _dragStartMs = widget.item.startMs;
    _dragDurationMs = widget.item.durationMs;
  }

  void _onResizeLeftUpdate(DragUpdateDetails d) {
    _accumulatedDelta += d.delta.dx;
    final deltaMs = ((_accumulatedDelta / widget.pxPerSec) * 1000).round();
    final maxEnd = _dragStartMs + _dragDurationMs;
    final rawStart = (_dragStartMs + deltaMs).clamp(0, maxEnd - 200);
    final candStart = _snap(rawStart).clamp(0, maxEnd - 200);
    ref.read(projectProvider.notifier).trimTextOverlay(widget.item.id, startMs: candStart, durationMs: maxEnd - candStart, recordUndo: false);
  }

  void _onResizeRightStart() {
    ref.read(projectProvider.notifier).recordSnapshot();
    _accumulatedDelta = 0.0;
    _dragDurationMs = widget.item.durationMs;
  }

  void _onResizeRightUpdate(DragUpdateDetails d) {
    _accumulatedDelta += d.delta.dx;
    final deltaMs = ((_accumulatedDelta / widget.pxPerSec) * 1000).round();
    final rawDur = max(200, _dragDurationMs + deltaMs);
    final candEnd = _snap(widget.item.startMs + rawDur);
    final candDur = max(200, candEnd - widget.item.startMs);
    ref.read(projectProvider.notifier).trimTextOverlay(widget.item.id, durationMs: candDur, recordUndo: false);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final left = (item.startMs / 1000) * widget.pxPerSec;
    final rawWidth = (item.durationMs / 1000) * widget.pxPerSec;
    double width = max(40.0, rawWidth);
    if (widget.nextItemStartMs != null) {
      final maxAllowedWidth = ((widget.nextItemStartMs! - item.startMs) / 1000) * widget.pxPerSec;
      if (maxAllowedWidth > 0) {
        width = min(width, max(6.0, maxAllowedWidth));
      }
    }
    final isSelected = widget.isSelected;
    final theme = ref.watch(themeProvider);
    final textCol = theme.textTrackColor;

    return Positioned(
      left: left, top: 1, bottom: 1, width: width,
      child: ThemeGradientBorder(
        role: isSelected ? 'button' : 'textTrack',
        borderRadius: BorderRadius.circular(4),
        width: isSelected ? 1.5 : 1.0,
        child: Container(
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? (theme.gradientFor('button') == null ? theme.buttonColor.withValues(alpha: 0.35) : null)
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          gradient: isSelected ? theme.gradientFor('button')?.withOpacity(0.35).toGradient() : null,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: theme.gradientFor(isSelected ? 'button' : 'textTrack') == null
                ? (isSelected ? theme.buttonColor : textCol.withValues(alpha: 0.6))
                : Colors.transparent,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              left: 14, right: 14,
              child: GestureDetector(
                onTap: () {
                  final keys = HardwareKeyboard.instance.logicalKeysPressed;
                  final ctrl = keys.contains(LogicalKeyboardKey.controlLeft) ||
                      keys.contains(LogicalKeyboardKey.controlRight) ||
                      keys.contains(LogicalKeyboardKey.metaLeft) ||
                      keys.contains(LogicalKeyboardKey.metaRight);
                  final shift = keys.contains(LogicalKeyboardKey.shiftLeft) ||
                      keys.contains(LogicalKeyboardKey.shiftRight);
                  if (ctrl) {
                    SelectionHelper.selectTextOverlay(ref, item.id, additive: true);
                  } else if (shift) {
                    final anchorId = ref.read(selectedTextOverlayIdProvider);
                    final overlays = List.of(ref.read(projectProvider).textOverlays)
                      ..sort((a, b) => a.startMs.compareTo(b.startMs));
                    final aIdx = overlays.indexWhere((t) => t.id == anchorId);
                    final bIdx = overlays.indexWhere((t) => t.id == item.id);
                    if (aIdx >= 0 && bIdx >= 0) {
                      final lo = min(aIdx, bIdx), hi = max(aIdx, bIdx);
                      final range = {for (int i = lo; i <= hi; i++) overlays[i].id};
                      ref.read(selectedClipIdsProvider.notifier).state = {};
                      ref.read(selectedImageIdProvider.notifier).state = null;
                      ref.read(selectedAudioClipIdProvider.notifier).state = null;
                      ref.read(selectedTextOverlayIdsProvider.notifier).state = range;
                      ref.read(selectedTextOverlayIdProvider.notifier).state = item.id;
                    } else {
                      SelectionHelper.selectTextOverlay(ref, item.id);
                    }
                  } else {
                    SelectionHelper.selectTextOverlay(ref, item.id);
                  }
                },
                onSecondaryTapUp: (details) => AssetContextMenus.showTextOverlayMenu(
                  context: context,
                  ref: ref,
                  globalPosition: details.globalPosition,
                  item: item,
                ),
                onHorizontalDragStart: (_) => _onMoveStart(),
                onHorizontalDragUpdate: (d) {
                  _accumulatedDelta += d.delta.dx;
                  final deltaMs = ((_accumulatedDelta / widget.pxPerSec) * 1000).round();
                  final rawStart = max(0, _dragStartMs + deltaMs);
                  final snapOn = ref.read(snappingEnabledProvider);
                  int finalStart = rawStart;
                  int? snapLine;
                  if (snapOn) {
                    final (snappedS, lineS) = TimelineArrangementService.snapToTargets(
                      targetMs: rawStart,
                      targets: widget.boundaries,
                      pxPerSec: widget.pxPerSec,
                      enabled: true,
                    );
                    final (snappedE, lineE) = TimelineArrangementService.snapToTargets(
                      targetMs: rawStart + _dragDurationMs,
                      targets: widget.boundaries,
                      pxPerSec: widget.pxPerSec,
                      enabled: true,
                    );
                    if (lineS != null && (lineE == null || (snappedS - rawStart).abs() <= (snappedE - (rawStart + _dragDurationMs)).abs())) {
                      finalStart = snappedS;
                      snapLine = lineS;
                    } else if (lineE != null) {
                      finalStart = max(0, snappedE - _dragDurationMs);
                      snapLine = lineE;
                    }
                  }
                  ref.read(activeSnapLineMsProvider.notifier).state = snapLine;
                  if (_multiDragStarts.length > 1) {
                    final appliedDelta = finalStart - _dragStartMs;
                    for (final entry in _multiDragStarts.entries) {
                      ref.read(projectProvider.notifier).trimTextOverlay(
                            entry.key,
                            startMs: max(0, entry.value + appliedDelta),
                            recordUndo: false,
                          );
                    }
                  } else {
                    ref.read(projectProvider.notifier).trimTextOverlay(widget.item.id, startMs: finalStart, recordUndo: false);
                  }
                },
                onHorizontalDragEnd: (_) => ref.read(activeSnapLineMsProvider.notifier).state = null,
                onHorizontalDragCancel: () => ref.read(activeSnapLineMsProvider.notifier).state = null,
                child: Container(
                  color: Colors.transparent, padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: LayoutBuilder(
                    builder: (_, box) {
                      final w = box.maxWidth;
                      return Row(
                        children: [
                          if (w >= 44) ...[
                            Icon(Icons.title, size: 12, color: textCol),
                            if (item.isMarked && w >= 60) ...[
                              const SizedBox(width: 2),
                              Icon(Icons.bookmark, size: 11, color: textCol),
                            ],
                            const SizedBox(width: 4),
                          ],
                          Expanded(child: ThemeGradientMask(role: 'text', child: Text(item.text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: theme.textColor), overflow: TextOverflow.ellipsis))),
                          if (w >= 72)
                            Text('${(item.durationMs / 1000).toStringAsFixed(1)}s', style: TextStyle(fontSize: 8.5, color: textCol)),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0, top: 0, bottom: 0, width: 14,
              child: Tooltip(
                message: 'Drag to adjust start time',
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) => _onResizeLeftStart(),
                    onHorizontalDragUpdate: _onResizeLeftUpdate,
                    onHorizontalDragEnd: (_) => ref.read(activeSnapLineMsProvider.notifier).state = null,
                    onHorizontalDragCancel: () => ref.read(activeSnapLineMsProvider.notifier).state = null,
                    child: Container(
                      alignment: Alignment.centerLeft, padding: const EdgeInsets.only(left: 3),
                      child: Container(width: 3, height: 16, decoration: BoxDecoration(color: textCol, borderRadius: BorderRadius.circular(1.5))),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 0, top: 0, bottom: 0, width: 14,
              child: Tooltip(
                message: 'Drag to expand/shrink across timeline',
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) => _onResizeRightStart(),
                    onHorizontalDragUpdate: _onResizeRightUpdate,
                    onHorizontalDragEnd: (_) => ref.read(activeSnapLineMsProvider.notifier).state = null,
                    onHorizontalDragCancel: () => ref.read(activeSnapLineMsProvider.notifier).state = null,
                    child: Container(
                      alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 3),
                      child: Container(width: 3, height: 16, decoration: BoxDecoration(color: textCol, borderRadius: BorderRadius.circular(1.5))),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}