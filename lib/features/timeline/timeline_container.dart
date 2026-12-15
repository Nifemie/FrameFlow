import 'dart:async';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../models/asset_bin_item.dart';
import '../../../models/image_item.dart';
import '../../../models/project.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/export_range_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/audio_probe_service.dart';
import '../../../services/clip_editing_service.dart';
import '../../../services/playback_controller.dart';
import '../../../services/timeline_arrangement_service.dart';
import '../../../services/video_metadata_service.dart';
import '../media/widgets/folder_import_dialog.dart';
import 'services/timeline_zoom_controller.dart';
import 'widgets/audio_waveform_strip.dart';
import 'widgets/external_timeline_file_drop_target.dart';
import 'widgets/media_track_strip.dart';
import 'widgets/playhead_needle.dart';
import 'widgets/text_timeline_strip.dart';
import 'widgets/timeline_ruler.dart';
import 'widgets/track_header_column.dart';
import '../../core/widgets/theme_gradient_mask.dart';

class TimelineContainer extends ConsumerStatefulWidget {
  const TimelineContainer({super.key});

  @override
  ConsumerState<TimelineContainer> createState() => _TimelineContainerState();
}

class _TimelineContainerState extends ConsumerState<TimelineContainer> {
  final ScrollController _scrollController = ScrollController();
  final ScrollController _tracksVerticalController = ScrollController();
  final ScrollController _headersVerticalController = ScrollController();
  final GlobalKey _timelineViewportKey = GlobalKey();
  bool _isSyncingScroll = false;
  bool _isSnapshottingFrame = false;

  double? _dragStartX, _dragStartScroll;
  double _dragCurrentPlayheadX = 0;
  bool _isDraggingNeedle = false;
  double _needleLastGlobalX = 0;
  double _needleLastGlobalY = 0;
  double _needlePointerOffsetX = 0;
  double _needlePxPerSec = 100.0;
  int _needleTotalMs = 0;
  Timer? _needleAutoScrollTimer;
  Offset? _marqueeStart;
  Offset? _marqueeCurrent;

  @override
  void initState() {
    super.initState();
    _tracksVerticalController.addListener(() {
      if (_isSyncingScroll) return;
      _isSyncingScroll = true;
      if (_headersVerticalController.hasClients) {
        _headersVerticalController.jumpTo(_tracksVerticalController.offset.clamp(0.0, _headersVerticalController.position.maxScrollExtent));
      }
      _isSyncingScroll = false;
    });
    _headersVerticalController.addListener(() {
      if (_isSyncingScroll) return;
      _isSyncingScroll = true;
      if (_tracksVerticalController.hasClients) {
        _tracksVerticalController.jumpTo(_headersVerticalController.offset.clamp(0.0, _tracksVerticalController.position.maxScrollExtent));
      }
      _isSyncingScroll = false;
    });
  }

  void _updateMarqueeSelection(
    Rect rect,
    Project project,
    List<TimelineTrackItem> tracks,
    double pxPerSec,
  ) {
    final scrollY = _tracksVerticalController.hasClients ? _tracksVerticalController.offset : 0.0;
    final msStart = ((rect.left / pxPerSec) * 1000).round();
    final msEnd = ((rect.right / pxPerSec) * 1000).round();
    final yMin = rect.top + scrollY;
    final yMax = rect.bottom + scrollY;

    final hitClips = <String>{};
    final hitTexts = <String>{};
    final hitAudios = <String>{};

    double curY = 22.0; // top _AutoCreateTrackDropZone height
    for (final tr in tracks) {
      double h = 64.0;
      if (tr.type == TrackType.text) {
        h = 32.0;
      } else if (tr.type == TrackType.audio) {
        h = 58.0;
      }
      final rowTop = curY;
      final rowBottom = curY + h;
      if (rowBottom >= yMin && rowTop <= yMax) {
        if (tr.isVideoOrBg) {
          for (final img in project.imagesForTrack(tr.id)) {
            if (img.endMs >= msStart && img.startMs <= msEnd) {
              hitClips.add(img.id);
            }
          }
        } else if (tr.type == TrackType.text) {
          final legacyTextTrackId = tracks.where((t) => t.type == TrackType.text).firstOrNull?.id;
          for (final ov in project.textOverlays) {
            if ((ov.trackId == tr.id || (ov.trackId == null && tr.id == legacyTextTrackId)) &&
                ov.endMs >= msStart && ov.startMs <= msEnd) {
              hitTexts.add(ov.id);
            }
          }
        } else if (tr.type == TrackType.audio) {
          for (final ac in project.effectiveAudioClips) {
            if (ac.endTimelineMs >= msStart && ac.startTimelineMs <= msEnd) {
              hitAudios.add(ac.id);
            }
          }
        }
      }
      curY += h + 4.0;
    }

    ref.read(selectedAudioClipIdsProvider.notifier).state = hitAudios;
    ref.read(selectedAudioClipIdProvider.notifier).state = hitAudios.isNotEmpty ? hitAudios.first : null;
    ref.read(selectedClipIdsProvider.notifier).state = hitClips;
    ref.read(selectedImageIdProvider.notifier).state = hitClips.isNotEmpty ? hitClips.first : null;
    ref.read(selectedTextOverlayIdsProvider.notifier).state = hitTexts;
    ref.read(selectedTextOverlayIdProvider.notifier).state = hitTexts.isNotEmpty ? hitTexts.first : null;
  }

  (int, int?) _snapPlayheadMs(int rawMs, double pxPerSec) {
    final snapOn = ref.read(snappingEnabledProvider);
    if (!snapOn) return (rawMs, null);
    final project = ref.read(projectProvider);
    final targets = <int>[
      0,
      if (project.totalDurationMs > 0) project.totalDurationMs,
      ...project.markers.map((m) => m.timestampMs),
      ...project.images.expand((i) => [i.startMs, i.endMs]),
      ...project.textOverlays.expand((t) => [t.startMs, t.endMs]),
      ...project.effectiveAudioClips.expand((a) => [a.startTimelineMs, a.endTimelineMs]),
    ];
    return TimelineArrangementService.snapToTargets(
      targetMs: rawMs,
      targets: targets,
      pxPerSec: pxPerSec,
      enabled: true,
    );
  }

  void _handleSeek(int ms) {
    final zoom = ref.read(timelineZoomProvider);
    final pxPerSec = TimelineZoomController.pxPerSec(zoom);
    final (snapped, _) = _snapPlayheadMs(ms, pxPerSec);
    ref.read(playbackControllerProvider).seek(snapped);
  }

  Future<void> _showEditBoundaryTimeDialog({
    required BuildContext context,
    required String title,
    required int currentMs,
    required int minMs,
    required int maxMs,
    required ValueChanged<int> onSaved,
  }) async {
    final ctrl = TextEditingController(text: TimeParser.formatStandard(currentMs));
    String? err;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: ThemeGradientMask(role: 'text', child: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ThemeGradientMask(role: 'secondaryText', child: Text(
                'Valid range: ${TimeParser.formatStandard(minMs)} – ${TimeParser.formatStandard(maxMs)}',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              )),
              const SizedBox(height: 8),
              TextField(
                controller: ctrl,
                autofocus: true,
                style: TextStyle(fontFamily: 'Consolas', fontSize: 13, color: AppColors.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Timecode (e.g. 00:05.00)',
                  errorText: err,
                ),
                onSubmitted: (_) {
                  final parsed = TimeParser.parseToMs(ctrl.text.trim());
                  if (parsed == null) {
                    setState(() => err = 'Invalid time format');
                    return;
                  }
                  if (parsed < minMs || parsed > maxMs) {
                    setState(() => err = 'Must be between ${TimeParser.formatStandard(minMs)} and ${TimeParser.formatStandard(maxMs)}');
                    return;
                  }
                  onSaved(parsed);
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
            ElevatedButton(
              onPressed: () {
                final parsed = TimeParser.parseToMs(ctrl.text.trim());
                if (parsed == null) {
                  setState(() => err = 'Invalid time format');
                  return;
                }
                if (parsed < minMs || parsed > maxMs) {
                  setState(() => err = 'Must be between ${TimeParser.formatStandard(minMs)} and ${TimeParser.formatStandard(maxMs)}');
                  return;
                }
                onSaved(parsed);
                Navigator.pop(ctx);
              },
              child: ThemeGradientMask(role: 'text', child: const Text('Apply')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showRulerContextMenu(
    BuildContext context,
    TapUpDetails details,
    int clickMs,
    int totalDurationMs,
  ) async {
    final rangeState = ref.read(exportRangeProvider);
    final rangeNotifier = ref.read(exportRangeProvider.notifier);
    final theme = ref.read(themeProvider);
    final rangeCol = theme.rangeColor;
    final timeLabel = TimeParser.formatStandard(clickMs);
    final hitSavedIdx = rangeState.savedRanges.indexWhere((r) => clickMs >= r.startMs && clickMs <= r.endMs);
    final hitActive = rangeState.hasRange && clickMs >= rangeState.inMs! && clickMs <= rangeState.outMs!;

    final selected = await showMenu<String>(
      context: context,
      color: Theme.of(context).cardColor,
      constraints: const BoxConstraints(minWidth: 230, maxWidth: 380),
      position: RelativeRect.fromLTRB(
        details.globalPosition.dx,
        details.globalPosition.dy,
        details.globalPosition.dx,
        details.globalPosition.dy,
      ),
      items: [
        PopupMenuItem(
          value: 'add_new_range_here',
          child: Row(children: [
            theme.iconWithGradient('rangeAdd', ThemeGradientMask(iconId: 'rangeAdd', child: Icon(Icons.add_box_outlined, size: 15, color: theme.iconColor('rangeAdd', rangeCol)))),
            const SizedBox(width: 8),
            Flexible(child: ThemeGradientMask(role: 'text', child: Text('Add New Range Here ($timeLabel)', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))),
          ]),
        ),
        PopupMenuItem(
          value: 'set_in',
          child: Row(children: [
            theme.iconWithGradient('rangeIn', ThemeGradientMask(iconId: 'rangeIn', child: Icon(Icons.first_page, size: 15, color: theme.iconColor('rangeIn', rangeCol)))),
            const SizedBox(width: 8),
            Flexible(child: ThemeGradientMask(role: 'text', child: Text('Set Export In Point ($timeLabel)', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))),
          ]),
        ),
        PopupMenuItem(
          value: 'set_out',
          child: Row(children: [
            theme.iconWithGradient('rangeOut', ThemeGradientMask(iconId: 'rangeOut', child: Icon(Icons.last_page, size: 15, color: theme.iconColor('rangeOut', rangeCol)))),
            const SizedBox(width: 8),
            Flexible(child: ThemeGradientMask(role: 'text', child: Text('Set Export Out Point ($timeLabel)', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))),
          ]),
        ),
        if (rangeState.hasRange)
          PopupMenuItem(
            value: 'queue_range',
            child: Row(children: [
              Icon(Icons.playlist_add, size: 15, color: rangeCol),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Save Range & Mark Next', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        if (hitSavedIdx >= 0)
          PopupMenuItem(
            value: 'delete_hit_saved',
            child: Row(children: [
              ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 15, color: AppColors.errorRed)),
              const SizedBox(width: 8),
              Flexible(
                child: ThemeGradientMask(role: 'error', child: Text(
                  'Delete Range #${hitSavedIdx + 1}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: AppColors.errorRed),
                )),
              ),
            ]),
          ),
        if (hitActive || (hitSavedIdx < 0 && (rangeState.inMs != null || rangeState.outMs != null)))
          PopupMenuItem(
            value: 'clear_range',
            child: Row(children: [
              ThemeGradientMask(role: 'text', child: Icon(Icons.clear_all, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Delete Active Range', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        if (rangeState.savedRanges.isNotEmpty)
          PopupMenuItem(
            value: 'clear_all_saved',
            child: Row(children: [
              ThemeGradientMask(role: 'error', child: Icon(Icons.layers_clear, size: 15, color: AppColors.errorRed)),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'error', child: Text('Delete All Ranges', style: TextStyle(fontSize: 12, color: AppColors.errorRed))),
            ]),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'add_marker',
          child: Row(children: [
            ThemeGradientMask(role: 'warning', child: Icon(Icons.bookmark_add_outlined, size: 15, color: AppColors.warningYellow)),
            const SizedBox(width: 8),
            Flexible(child: ThemeGradientMask(role: 'text', child: Text('Add Marker Here ($timeLabel)', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))),
          ]),
        ),
        PopupMenuItem(
          value: 'seek_here',
          child: Row(children: [
            ThemeGradientMask(role: 'button', child: Icon(Icons.my_location, size: 15, color: Theme.of(context).colorScheme.primary)),
            const SizedBox(width: 8),
            Flexible(child: ThemeGradientMask(role: 'text', child: Text('Move Playhead Here ($timeLabel)', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))),
          ]),
        ),
      ],
    );

    if (!mounted || selected == null) return;
    switch (selected) {
      case 'add_new_range_here':
        final maxMs = totalDurationMs > 500 ? totalDurationMs : 30000;
        final start = clickMs.clamp(0, maxMs - 500);
        final end = (start + 5000).clamp(start + 500, maxMs);
        rangeNotifier.addRange(ExportRange(startMs: start, endMs: end));
        break;
      case 'set_in':
        rangeNotifier.setInPoint(clickMs, totalDurationMs: totalDurationMs);
        break;
      case 'set_out':
        rangeNotifier.setOutPoint(clickMs, totalDurationMs: totalDurationMs);
        break;
      case 'queue_range':
        rangeNotifier.commitActiveRange();
        break;
      case 'delete_hit_saved':
        if (hitSavedIdx >= 0) rangeNotifier.removeSavedRange(hitSavedIdx);
        break;
      case 'clear_range':
        rangeNotifier.clearRange();
        break;
      case 'clear_all_saved':
        rangeNotifier.clearRange();
        rangeNotifier.clearSavedRanges();
        break;
      case 'add_marker':
        final count = ref.read(projectProvider).markers.length + 1;
        ref.read(projectProvider.notifier).addMarker(clickMs, label: 'Marker $count');
        break;
      case 'seek_here':
        _handleSeek(clickMs);
        break;
    }
  }

  double? _pointerLocalInViewportX() {
    final box = _timelineViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.globalToLocal(Offset(_needleLastGlobalX, _needleLastGlobalY)).dx;
  }

  double? _pointerContentX() {
    final localX = _pointerLocalInViewportX();
    if (localX == null || !_scrollController.hasClients) return null;
    final viewW = _scrollController.position.viewportDimension;
    return _scrollController.offset + localX.clamp(0.0, viewW) - 16.0;
  }

  void _applyNeedlePositionFromPointer() {
    final maxMs = max(_needleTotalMs, ref.read(projectProvider).totalDurationMs);
    final maxX = (maxMs / 1000.0) * _needlePxPerSec;
    final pointerX = _pointerContentX();
    if (pointerX != null) {
      _dragCurrentPlayheadX = (pointerX - _needlePointerOffsetX).clamp(0.0, maxX);
    }
    final rawMs = ((_dragCurrentPlayheadX / _needlePxPerSec) * 1000).round().clamp(0, maxMs);
    final (snappedMs, snapLine) = _snapPlayheadMs(rawMs, _needlePxPerSec);
    ref.read(activeSnapLineMsProvider.notifier).state = snapLine;
    ref.read(playbackControllerProvider).scrub(snappedMs.clamp(0, maxMs));
  }

  void _updateNeedleAutoScroll() {
    if (!_isDraggingNeedle || !_scrollController.hasClients) return;
    final off = _scrollController.offset;
    final viewW = _scrollController.position.viewportDimension;
    final maxExt = _scrollController.position.maxScrollExtent;
    final localX = _pointerLocalInViewportX();
    final visibleX = localX ?? (_dragCurrentPlayheadX - off + 16.0);

    double scrollStep = 0.0;
    if (visibleX > viewW - 36 && off < maxExt) {
      final edgeRatio = ((visibleX - (viewW - 36)) / 36.0).clamp(0.2, 2.0);
      scrollStep = 16.0 * edgeRatio;
    } else if (visibleX < 36 && off > 0) {
      final edgeRatio = ((36 - visibleX) / 36.0).clamp(0.2, 2.0);
      scrollStep = -16.0 * edgeRatio;
    }

    if (scrollStep != 0.0) {
      _scrollController.jumpTo((off + scrollStep).clamp(0.0, maxExt));
      _applyNeedlePositionFromPointer();
      if (_needleAutoScrollTimer == null || !_needleAutoScrollTimer!.isActive) {
        _needleAutoScrollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
          if (!mounted || !_isDraggingNeedle) {
            _needleAutoScrollTimer?.cancel();
            _needleAutoScrollTimer = null;
            return;
          }
          _updateNeedleAutoScroll();
        });
      }
    } else {
      _needleAutoScrollTimer?.cancel();
      _needleAutoScrollTimer = null;
    }
  }

  void _handleNeedleDragStart(DragStartDetails d, int ms, double pxPerSec) {
    ref.read(playbackControllerProvider).pause();
    _isDraggingNeedle = true;
    _needlePxPerSec = pxPerSec;
    _needleTotalMs = ref.read(projectProvider).totalDurationMs;
    _needleLastGlobalX = d.globalPosition.dx;
    _needleLastGlobalY = d.globalPosition.dy;
    _dragCurrentPlayheadX = (ms / 1000.0) * pxPerSec;
    final pointerX = _pointerContentX();
    _needlePointerOffsetX = pointerX == null ? 0.0 : pointerX - _dragCurrentPlayheadX;
    _applyNeedlePositionFromPointer();
  }

  void _handleNeedleDragUpdate(DragUpdateDetails d, double pxPerSec, int totalMs) {
    _needlePxPerSec = pxPerSec;
    _needleTotalMs = totalMs;
    _needleLastGlobalX = d.globalPosition.dx;
    _needleLastGlobalY = d.globalPosition.dy;
    _applyNeedlePositionFromPointer();
    _updateNeedleAutoScroll();
  }

  void _handleNeedleDragEnd() {
    _isDraggingNeedle = false;
    _needleAutoScrollTimer?.cancel();
    _needleAutoScrollTimer = null;
    ref.read(activeSnapLineMsProvider.notifier).state = null;
    final ms = ref.read(playheadPositionProvider);
    ref.read(playbackControllerProvider).seek(ms, syncAudioImmediately: true);
  }

  void _zoomFit() {
    final totalMs = ref.read(projectProvider).totalDurationMs;
    final viewportW = _scrollController.hasClients ? _scrollController.position.viewportDimension : 800.0;
    final fitZoom = TimelineZoomController.calculateFitZoom(totalDurationMs: totalMs, viewportWidth: viewportW);
    ref.read(timelineZoomProvider.notifier).state = fitZoom;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  Future<void> _snapshotVideoAtPlayhead(ImageItem videoClip, int playheadMs) async {
    if (_isSnapshottingFrame) return;
    setState(() => _isSnapshottingFrame = true);
    try {
      if (ref.read(isPlayingProvider)) {
        ref.read(playbackControllerProvider).pause();
      }
      final sourceMs = videoClip.sourceStartOffsetMs + (playheadMs - videoClip.startMs);
      final snapPath = await VideoMetadataService.extractFrameAtMs(
        videoClip.filePath,
        sourceMs,
      );
      if (!mounted) return;
      if (snapPath == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Could not extract frame from video at this position.'))),
        );
        return;
      }

      final newId = ref.read(projectProvider.notifier).snapshotAndSplitVideoAtPlayhead(
            playheadMs: playheadMs,
            snapshotPath: snapPath,
            preferredClipId: videoClip.id,
          );
      if (newId != null) {
        SelectionHelper.selectImage(ref, newId);
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: ThemeGradientMask(role: 'text', child: Text('📸 Snapshot created (5.0s image) & video split')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSnapshottingFrame = false);
    }
  }

  @override
  void dispose() {
    _needleAutoScrollTimer?.cancel();
    _scrollController.dispose();
    _tracksVerticalController.dispose();
    _headersVerticalController.dispose();
    super.dispose();
  }

  void _handleZoomAnchor(double delta, double localX, double currentZoom) {
    final newZoom = (currentZoom + delta).clamp(TimelineZoomController.minZoom, TimelineZoomController.maxZoom);
    if ((newZoom - currentZoom).abs() < 0.001) return;
    if (_scrollController.hasClients) {
      final newScroll = TimelineZoomController.calculateAnchoredScroll(currentScroll: _scrollController.offset, anchorScreenX: localX, oldZoom: currentZoom, newZoom: newZoom);
      ref.read(timelineZoomProvider.notifier).state = newZoom;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) _scrollController.jumpTo(newScroll.clamp(0.0, _scrollController.position.maxScrollExtent));
      });
    } else {
      ref.read(timelineZoomProvider.notifier).state = newZoom;
    }
  }

  void _handlePointerSignal(PointerSignalEvent event, double zoom) {
    if (event is! PointerScrollEvent) return;
    if (HardwareKeyboard.instance.isControlPressed) {
      _handleZoomAnchor(-event.scrollDelta.dy * 0.0015, event.localPosition.dx, zoom);
      return;
    }
    // Trackpad 2-finger horizontal swipe (event.scrollDelta.dx != 0) is natively handled
    // by SingleChildScrollView with momentum.
    // For standard mouse wheel (dx == 0, dy != 0), translate wheel ticks directly to horizontal timeline scrolling.
    if (_scrollController.hasClients && event.scrollDelta.dx == 0 && event.scrollDelta.dy != 0) {
      final target = (_scrollController.offset + event.scrollDelta.dy).clamp(0.0, _scrollController.position.maxScrollExtent);
      _scrollController.jumpTo(target);
    }
  }

  Future<void> _pickImagesForTrack(String trackId) async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: [...AppConstants.supportedImageExtensions, ...AppConstants.supportedVideoExtensions], allowMultiple: true);
    if (result != null) {
      final playheadMs = ref.read(playheadPositionProvider);
      ref.read(projectProvider.notifier).addImages(result.paths.whereType<String>().toList(), trackId: trackId, insertAtMs: playheadMs);
    }
  }

  Future<void> _pickFolderForTrack(String trackId) async {
    final folderPath = await FilePicker.platform.getDirectoryPath();
    if (folderPath == null || !mounted) return;
    showDialog(
      context: context,
      builder: (_) => FolderImportDialog(
        directoryPath: folderPath,
        onImportConfirmed: (paths, stamps) {
          if (paths.isEmpty) return;
          final playheadMs = ref.read(playheadPositionProvider);
          ref.read(projectProvider.notifier).addImages(paths, trackId: trackId, insertAtMs: playheadMs);
          if (stamps.isNotEmpty) ref.read(projectProvider.notifier).applyBulkTimestamps(stamps, trackId: trackId);
        },
      ),
    );
  }

  Future<void> _handleAutoCreateDropBin(
    List<AssetBinItem> items,
    int dropMs, {
    required bool insertAtTop,
  }) async {
    final notifier = ref.read(projectProvider.notifier);
    final hasAudio = items.any((a) => a.isAudio);
    final hasMedia = items.any((a) => !a.isAudio);
    if (hasAudio) {
      final audioTrackCount = ref.read(projectProvider).effectiveTracks.where((t) => t.type == TrackType.audio).length + 1;
      final audioTrackId = notifier.addTrack(
        name: 'Audio Track $audioTrackCount',
        type: TrackType.audio,
      );
      int cursor = dropMs;
      for (final a in items.where((x) => x.isAudio)) {
        int dur = a.trimmedDurationMs ?? a.sourceDurationMs ?? 0;
        if (dur <= 0) {
          dur = await AudioProbeService.getAudioDurationMs(a.filePath);
        }
        if (dur <= 0) dur = 5000;
        notifier.addAudioClip(
          a.filePath,
          a.displayName,
          dur,
          customStartMs: cursor,
          trackId: audioTrackId,
        );
        cursor += dur;
      }
    }
    if (hasMedia) {
      final existingVideoCount = ref.read(projectProvider).effectiveTracks.where((t) => t.isVideoOrBg).length;
      final newTrackId = notifier.addTrack(
        name: 'Assets ${existingVideoCount + 1}',
        type: existingVideoCount == 0 ? TrackType.mainVideo : TrackType.overlayVideo,
        insertAtTop: insertAtTop,
      );
      notifier.addAssetBinItems(
        items.where((x) => !x.isAudio).toList(),
        trackId: newTrackId,
        insertAtMs: dropMs,
      );
    }
  }

  void _handleAutoCreateDropClip(
    TimelineClipDragPayload payload,
    int dropMs, {
    required bool insertAtTop,
  }) {
    final notifier = ref.read(projectProvider.notifier);
    final existingVideoCount = ref.read(projectProvider).effectiveTracks.where((t) => t.isVideoOrBg).length;
    final newTrackId = notifier.addTrack(
      name: 'Assets ${existingVideoCount + 1}',
      type: existingVideoCount == 0 ? TrackType.mainVideo : TrackType.overlayVideo,
      insertAtTop: insertAtTop,
    );
    notifier.placeClipGroupOnTrack(
      clips: payload.clips,
      primaryClip: payload.primary,
      targetTrackId: newTrackId,
      startMs: dropMs,
      duplicate: HardwareKeyboard.instance.isShiftPressed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final project = ref.watch(projectProvider);
    final totalDurationMs = project.totalDurationMs;
    final tracks = project.effectiveTracks;
    final zoom = ref.watch(timelineZoomProvider);

    final pxPerSec = TimelineZoomController.pxPerSec(zoom);
    final viewportWidth = _scrollController.hasClients
        ? _scrollController.position.viewportDimension
        : 800.0;
    // Keep the scrollable canvas close to the real project end instead of
    // showing a fixed 10-second/1200px tail after the final item.
    final durationWidth = (totalDurationMs > 0 ? totalDurationMs / 1000.0 : 1.0) * pxPerSec;
    final contentWidth = max(viewportWidth, durationWidth + 24.0);

    ref.listen<int>(playheadPositionProvider, (prev, current) {
      if (prev == current || _isDraggingNeedle || !_scrollController.hasClients) return;
      final curX = 16.0 + (current / 1000.0) * pxPerSec;
      final off = _scrollController.offset;
      final viewW = _scrollController.position.viewportDimension;
      final maxExt = _scrollController.position.maxScrollExtent;
      if (curX >= off + viewW - 16) {
        // Page-turn: start the playhead back at the exact left beginning of the visible timeline
        _scrollController.jumpTo((curX - 16.0).clamp(0.0, maxExt));
      } else if (curX < off + 16) {
        _scrollController.jumpTo((curX - 16.0).clamp(0.0, maxExt));
      }
    });

    final theme = ref.watch(themeProvider);
    final timelineHeaderColor = Color.lerp(theme.timelineColor, AppColors.textPrimary, 0.04) ?? theme.timelineColor;

    return Container(
      decoration: BoxDecoration(color: theme.gradientFor('timeline') == null ? theme.timelineColor : null, gradient: theme.gradientFor('timeline')?.toGradient()),
      child: Column(
        children: [
          // Timeline Quick Control Bar: Zoom Slider & Fit to Project
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: timelineHeaderColor,
              border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor, width: 0.8)),
            ),
            child: Row(
              children: [
                theme.iconWithGradient('timelineHeader', ThemeGradientMask(iconId: 'timelineHeader', child: Icon(Icons.view_timeline_rounded, size: 14, color: theme.iconColor('timelineHeader', theme.buttonColor)))),
                const SizedBox(width: 6),
                ThemeGradientMask(role: 'text', child: Text(
                  'TIMELINE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: theme.textColor,
                    letterSpacing: 0.8,
                  ),
                )),
                const SizedBox(width: 12),
                // CapCut-style Snapping Toggle
                Consumer(
                  builder: (context, ref, _) {
                    final snapOn = ref.watch(snappingEnabledProvider);
                    final snapColor = theme.iconColor('snapToggle', theme.buttonColor);
                    return InkWell(
                      onTap: () => ref.read(snappingEnabledProvider.notifier).state = !snapOn,
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: snapOn ? snapColor.withValues(alpha: 0.2) : theme.cardSurfaceColor,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: snapOn ? snapColor : theme.borderColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.vertical_align_center, size: 11, color: snapOn ? snapColor : theme.secondaryTextColor)),
                            const SizedBox(width: 4),
                            ThemeGradientMask(role: 'secondaryText', child: Text(
                              snapOn ? 'Snap ON' : 'Snap OFF',
                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: snapOn ? snapColor : theme.secondaryTextColor),
                            )),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 8),
                // Add Timeline Marker at Playhead
                InkWell(
                  onTap: () {
                    final ms = ref.read(playheadPositionProvider);
                    ref.read(projectProvider.notifier).addMarker(ms, label: 'Marker ${project.markers.length + 1}');
                  },
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: theme.cardSurfaceColor,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: theme.borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        theme.iconWithGradient('markK', ThemeGradientMask(iconId: 'markK', child: Icon(Icons.bookmark_add_outlined, size: 11, color: theme.iconColor('markK', AppColors.warningYellow)))),
                        const SizedBox(width: 4),
                        ThemeGradientMask(role: 'text', child: Text('Mark (K)', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: theme.textColor))),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Auto-Rearrange from Left (Pack)
                InkWell(
                  onTap: () => ref.read(projectProvider.notifier).autoArrangeFromLeft(),
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: theme.cardSurfaceColor,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: theme.borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        theme.iconWithGradient('packLeft', ThemeGradientMask(iconId: 'packLeft', child: Icon(Icons.format_align_left, size: 11, color: theme.iconColor('packLeft', AppColors.accentBlue)))),
                        const SizedBox(width: 4),
                        ThemeGradientMask(role: 'text', child: Text('Pack Left', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: theme.textColor))),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Export Range In / Out / Clear Controls
                Consumer(
                  builder: (context, ref, _) {
                    final rangeState = ref.watch(exportRangeProvider);
                    final rangeNotifier = ref.read(exportRangeProvider.notifier);
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => rangeNotifier.setInPoint(
                            ref.read(playheadPositionProvider),
                            totalDurationMs: totalDurationMs,
                          ),
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: rangeState.inMs != null ? theme.rangeColor.withValues(alpha: 0.2) : Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: rangeState.inMs != null ? theme.rangeColor : theme.borderColor),
                            ),
                            child: ThemeGradientMask(role: 'secondaryText', child: Text(
                              'In (I)',
                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: rangeState.inMs != null ? theme.rangeColor : theme.secondaryTextColor),
                            )),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () => rangeNotifier.setOutPoint(
                            ref.read(playheadPositionProvider),
                            totalDurationMs: totalDurationMs,
                          ),
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: rangeState.outMs != null ? theme.rangeColor.withValues(alpha: 0.2) : Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: rangeState.outMs != null ? theme.rangeColor : theme.borderColor),
                            ),
                            child: ThemeGradientMask(role: 'secondaryText', child: Text(
                              'Out (O)',
                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: rangeState.outMs != null ? theme.rangeColor : theme.secondaryTextColor),
                            )),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () {
                            if (rangeState.hasRange) {
                              rangeNotifier.commitActiveRange();
                            } else {
                              final playhead = ref.read(playheadPositionProvider);
                              final maxMs = totalDurationMs > 500 ? totalDurationMs : 30000;
                              final start = playhead.clamp(0, maxMs - 500);
                              final end = (start + 5000).clamp(start + 500, maxMs);
                              rangeNotifier.addRange(ExportRange(startMs: start, endMs: end));
                            }
                          },
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: theme.rangeColor.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: theme.rangeColor),
                            ),
                            child: ThemeGradientMask(role: 'range', child: Text(
                              '+ Range',
                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: theme.rangeColor),
                            )),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Delete before playhead in active asset ([)',
                          child: InkWell(
                            onTap: () {
                              final ms = ref.read(playheadPositionProvider);
                              final selImg = ref.read(selectedImageIdProvider);
                              final selAud = ref.read(selectedAudioClipIdProvider);
                              final ok = ref.read(projectProvider.notifier).trimSingleAssetBeforePlayhead(
                                    ms,
                                    selectedImageId: selImg,
                                    selectedAudioId: selAud,
                                  );
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).clearSnackBars();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    duration: Duration(milliseconds: 1200),
                                    content: ThemeGradientMask(role: 'text', child: Text('Place playhead inside a single asset (>100ms from edges) to trim start')),
                                  ),
                                );
                              }
                            },
                            borderRadius: BorderRadius.circular(4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: theme.cardSurfaceColor,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: theme.borderColor),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ThemeGradientMask(role: 'button', child: Icon(Icons.first_page, size: 11, color: theme.buttonColor)),
                                  const SizedBox(width: 3),
                                  ThemeGradientMask(role: 'text', child: Text('Trim Start ([)', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: theme.textColor))),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Tooltip(
                          message: 'Cut & delete after playhead in active asset (])',
                          child: InkWell(
                            onTap: () {
                              final ms = ref.read(playheadPositionProvider);
                              final selImg = ref.read(selectedImageIdProvider);
                              final selAud = ref.read(selectedAudioClipIdProvider);
                              final ok = ref.read(projectProvider.notifier).trimSingleAssetAfterPlayhead(
                                    ms,
                                    selectedImageId: selImg,
                                    selectedAudioId: selAud,
                                  );
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).clearSnackBars();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    duration: Duration(milliseconds: 1200),
                                    content: ThemeGradientMask(role: 'text', child: Text('Place playhead inside a single asset (>100ms from edges) to trim end')),
                                  ),
                                );
                              }
                            },
                            borderRadius: BorderRadius.circular(4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: theme.cardSurfaceColor,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: theme.borderColor),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ThemeGradientMask(role: 'button', child: Icon(Icons.last_page, size: 11, color: theme.buttonColor)),
                                  const SizedBox(width: 3),
                                  ThemeGradientMask(role: 'text', child: Text('Trim End (])', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: theme.textColor))),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (rangeState.savedRanges.isNotEmpty || rangeState.hasRange) ...[
                          const SizedBox(width: 4),
                          Builder(
                            builder: (_) {
                              final totalCount = rangeState.savedRanges.length + (rangeState.hasRange ? 1 : 0);
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: theme.rangeColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: theme.rangeColor.withValues(alpha: 0.6)),
                                ),
                                child: ThemeGradientMask(role: 'range', child: Text(
                                  '$totalCount Range${totalCount == 1 ? '' : 's'}',
                                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: theme.rangeColor),
                                )),
                              );
                            },
                          ),
                        ],
                        if (rangeState.inMs != null || rangeState.outMs != null) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: rangeNotifier.clearRange,
                            borderRadius: BorderRadius.circular(4),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: Theme.of(context).dividerColor),
                              ),
                              child: ThemeGradientMask(role: 'text', child: Icon(Icons.close, size: 11, color: AppColors.textPrimary.withValues(alpha: 0.7))),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const Spacer(),
                IconButton(
                  icon: theme.iconWithGradient('zoomOutIn', ThemeGradientMask(iconId: 'zoomOutIn', child: Icon(Icons.remove, size: 14, color: theme.iconColor('zoomOutIn', AppColors.textSecondary)))),
                  tooltip: 'Zoom Out (-)',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  splashRadius: 14,
                  onPressed: () {
                    final z = (zoom - 0.25).clamp(TimelineZoomController.minZoom, TimelineZoomController.maxZoom);
                    ref.read(timelineZoomProvider.notifier).state = z;
                  },
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 100,
                  height: 20,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                      activeTrackColor: theme.iconColor('zoomSlider', theme.buttonColor),
                      thumbColor: theme.iconColor('zoomSlider', theme.buttonColor),
                      inactiveTrackColor: theme.borderColor,
                    ),
                    child: Slider(
                      value: zoom.clamp(TimelineZoomController.minZoom, TimelineZoomController.maxZoom),
                      min: TimelineZoomController.minZoom,
                      max: TimelineZoomController.maxZoom,
                      onChanged: (val) {
                        ref.read(timelineZoomProvider.notifier).state = val;
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: theme.iconWithGradient('zoomOutIn', ThemeGradientMask(iconId: 'zoomOutIn', child: Icon(Icons.add, size: 14, color: theme.iconColor('zoomOutIn', AppColors.textSecondary)))),
                  tooltip: 'Zoom In (+)',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  splashRadius: 14,
                  onPressed: () {
                    final z = (zoom + 0.25).clamp(TimelineZoomController.minZoom, TimelineZoomController.maxZoom);
                    ref.read(timelineZoomProvider.notifier).state = z;
                  },
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: _zoomFit,
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: theme.cardSurfaceColor,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: theme.borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        theme.iconWithGradient('zoomFit', ThemeGradientMask(iconId: 'zoomFit', child: Icon(Icons.fit_screen_rounded, size: 11, color: theme.iconColor('zoomFit', theme.buttonColor)))),
                        const SizedBox(width: 4),
                        ThemeGradientMask(role: 'text', child: Text('Fit', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: theme.textColor))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Main Tracks & Ruler Area
          Expanded(
            child: Row(
              children: [
                TrackHeaderColumn(scrollController: _headersVerticalController),
                Expanded(
                  child: Listener(
                    onPointerSignal: (e) => _handlePointerSignal(e, zoom),
                    onPointerDown: (e) {
                      if (e.buttons == 4 || (e.buttons == 1 && HardwareKeyboard.instance.isLogicalKeyPressed(LogicalKeyboardKey.space))) {
                        _dragStartX = e.position.dx;
                        _dragStartScroll = _scrollController.hasClients ? _scrollController.offset : 0;
                      }
                    },
                    onPointerMove: (e) {
                      if (_dragStartX != null && _dragStartScroll != null && _scrollController.hasClients) {
                        _scrollController.jumpTo((_dragStartScroll! - (e.position.dx - _dragStartX!)).clamp(0.0, _scrollController.position.maxScrollExtent));
                      }
                    },
                    onPointerUp: (_) => _dragStartX = _dragStartScroll = null,
                    child: RawScrollbar(
                      controller: _scrollController,
                      thumbVisibility: true,
                      trackVisibility: true,
                      thumbColor: Theme.of(context).dividerColor.withValues(alpha: 0.8),
                      thickness: 8,
                      radius: const Radius.circular(4),
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => SelectionHelper.clearAll(ref),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            return ScrollConfiguration(
                              behavior: ScrollConfiguration.of(context).copyWith(
                                dragDevices: {
                                  PointerDeviceKind.touch,
                                  PointerDeviceKind.trackpad,
                                  PointerDeviceKind.stylus,
                                  PointerDeviceKind.invertedStylus,
                                },
                              ),
                              child: SingleChildScrollView(
                                key: _timelineViewportKey,
                                controller: _scrollController,
                                scrollDirection: Axis.horizontal,
                                physics: const ClampingScrollPhysics(),
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: SizedBox(
                                width: contentWidth,
                                height: constraints.maxHeight,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        TimelineRuler(
                                          totalDurationMs: totalDurationMs,
                                          pixelsPerSecond: pxPerSec,
                                          onSeek: _handleSeek,
                                          onScrub: (ms) => ref.read(playbackControllerProvider).scrub(ms),
                                          onScrubEnd: () => ref.read(playbackControllerProvider).seek(ref.read(playheadPositionProvider), syncAudioImmediately: true),
                                          onSecondaryTapUp: (details, clickMs) => _showRulerContextMenu(context, details, clickMs, totalDurationMs),
                                        ),
                                        const SizedBox(height: 6),
                                        Expanded(
                                          child: LayoutBuilder(
                                            builder: (context, _) {
                                              // Keep the right-side scroll extent identical to the header list.
                                              // Its matching 84 px footer prevents the two columns from drifting at scroll limits.
                                              const remainingHeight = timelineVerticalScrollFooterExtent;
                                              return GestureDetector(
                                                behavior: HitTestBehavior.translucent,
                                                onPanStart: (d) {
                                                  setState(() {
                                                    _marqueeStart = d.localPosition;
                                                    _marqueeCurrent = d.localPosition;
                                                  });
                                                },
                                                onPanUpdate: (d) {
                                                  if (_marqueeStart == null) return;
                                                  setState(() => _marqueeCurrent = d.localPosition);
                                                  final rect = Rect.fromPoints(_marqueeStart!, _marqueeCurrent!);
                                                  _updateMarqueeSelection(rect, project, tracks, pxPerSec);
                                                },
                                                onPanEnd: (_) => setState(() {
                                                  _marqueeStart = null;
                                                  _marqueeCurrent = null;
                                                }),
                                                onPanCancel: () => setState(() {
                                                  _marqueeStart = null;
                                                  _marqueeCurrent = null;
                                                }),
                                                child: Stack(
                                                  children: [
                                                    SingleChildScrollView(
                                                      controller: _tracksVerticalController,
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                          // Top drop zone: drag above existing tracks to create an Assets track above
                                                          ExternalTimelineFileDropTarget(
                                                            pixelsPerSecond: pxPerSec,
                                                            contentWidth: contentWidth,
                                                            kind: ExternalTimelineDropKind.any,
                                                            child: _AutoCreateTrackDropZone(
                                                              contentWidth: contentWidth,
                                                              height: 22.0,
                                                              pxPerSec: pxPerSec,
                                                              isTopZone: true,
                                                              onDropBinItems: (items, dropMs) => _handleAutoCreateDropBin(items, dropMs, insertAtTop: true),
                                                              onDropClip: (payload, dropMs) => _handleAutoCreateDropClip(payload, dropMs, insertAtTop: true),
                                                            ),
                                                          ),
                                                          for (final tr in tracks) ...[
                                                            if (tr.isVideoOrBg) ...[
                                                              ExternalTimelineFileDropTarget(
                                                                trackId: tr.id,
                                                                pixelsPerSecond: pxPerSec,
                                                                contentWidth: contentWidth,
                                                                kind: ExternalTimelineDropKind.media,
                                                                child: Opacity(
                                                                  opacity: tr.isVisible ? 1.0 : 0.32,
                                                                  child: MediaTrackStrip(
                                                                    track: tr,
                                                                    images: project.imagesForTrack(tr.id),
                                                                    contentWidth: contentWidth,
                                                                    pxPerSec: pxPerSec,
                                                                    zoom: zoom,
                                                                    emptyLabel: '+ Add Videos / Images / BG to ${tr.name}',
                                                                    onAdd: () => _pickImagesForTrack(tr.id),
                                                                    onAddFolder: () => _pickFolderForTrack(tr.id),
                                                                  ),
                                                                ),
                                                              ),
                                                              const SizedBox(height: 4),
                                                            ] else if (tr.type == TrackType.text) ...[
                                                              Opacity(
                                                                opacity: tr.isVisible ? 1.0 : 0.32,
                                                                child: TextTimelineStrip(pxPerSec: pxPerSec, contentWidth: contentWidth, trackId: tr.id),
                                                              ),
                                                              const SizedBox(height: 4),
                                                            ] else if (tr.type == TrackType.audio) ...[
                                                              ExternalTimelineFileDropTarget(
                                                                trackId: tr.id,
                                                                pixelsPerSecond: pxPerSec,
                                                                contentWidth: contentWidth,
                                                                kind: ExternalTimelineDropKind.audio,
                                                                child: Opacity(
                                                                  opacity: tr.isVisible ? 1.0 : 0.32,
                                                                  child: AudioWaveformStrip(track: tr, pxPerSec: pxPerSec, contentWidth: contentWidth),
                                                                ),
                                                              ),
                                                              const SizedBox(height: 4),
                                                            ],
                                                          ],
                                                          // Auto-create track when dragging media or audio below existing tracks
                                                          ExternalTimelineFileDropTarget(
                                                            pixelsPerSecond: pxPerSec,
                                                            contentWidth: contentWidth,
                                                            kind: ExternalTimelineDropKind.any,
                                                            child: _AutoCreateTrackDropZone(
                                                              contentWidth: contentWidth,
                                                              height: remainingHeight,
                                                              pxPerSec: pxPerSec,
                                                              onDropBinItems: (items, dropMs) => _handleAutoCreateDropBin(items, dropMs, insertAtTop: false),
                                                              onDropClip: (payload, dropMs) => _handleAutoCreateDropClip(payload, dropMs, insertAtTop: false),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    if (_marqueeStart != null && _marqueeCurrent != null)
                                                      Positioned.fromRect(
                                                        rect: Rect.fromPoints(_marqueeStart!, _marqueeCurrent!),
                                                        child: IgnorePointer(
                                                          child: Container(
                                                            decoration: BoxDecoration(
                                                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                                                              border: Border.all(
                                                                color: Theme.of(context).colorScheme.primary,
                                                                width: 1.4,
                                                              ),
                                                              borderRadius: BorderRadius.circular(2),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ),

                                    // Timeline Markers (clickable pins + vertical guide lines)
                                    for (final marker in project.markers)
                                      Positioned(
                                        left: (marker.timestampMs / 1000) * pxPerSec - 6,
                                        top: 0,
                                        bottom: 0,
                                        width: 12,
                                        child: GestureDetector(
                                          onTap: () => _handleSeek(marker.timestampMs),
                                          onSecondaryTapUp: (details) async {
                                            final action = await showMenu<String>(
                                              context: context,
                                              color: Theme.of(context).cardColor,
                                              position: RelativeRect.fromLTRB(details.globalPosition.dx, details.globalPosition.dy, details.globalPosition.dx, details.globalPosition.dy),
                                              items: [
                                                PopupMenuItem(value: 'seek', child: ThemeGradientMask(role: 'text', child: Text('Jump to Marker', style: TextStyle(fontSize: 11, color: AppColors.textPrimary)))),
                                                PopupMenuItem(value: 'delete', child: ThemeGradientMask(role: 'error', child: Text('Delete Marker', style: TextStyle(fontSize: 11, color: AppColors.errorRed)))),
                                              ],
                                            );
                                            if (action == 'seek') _handleSeek(marker.timestampMs);
                                            if (action == 'delete') ref.read(projectProvider.notifier).removeMarker(marker.id);
                                          },
                                          child: Tooltip(
                                            message: marker.label,
                                            child: Column(
                                              children: [
                                                Icon(Icons.bookmark, size: 13, color: marker.color),
                                                Expanded(child: Container(width: 1, color: marker.color.withValues(alpha: 0.5))),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),

                                    // Export In / Out Range Highlights & Draggable Handles (Saved + Active)
                                    Consumer(
                                      builder: (context, ref, _) {
                                        final rangeState = ref.watch(exportRangeProvider);
                                        final rangeNotifier = ref.read(exportRangeProvider.notifier);
                                        final inMs = rangeState.inMs;
                                        final outMs = rangeState.outMs;
                                        if (inMs == null && outMs == null && rangeState.savedRanges.isEmpty) {
                                          return const SizedBox.shrink();
                                        }
                                        final effectiveIn = inMs ?? 0;
                                        final effectiveOut = outMs ?? totalDurationMs;
                                        final hasBand = (inMs != null || outMs != null) && effectiveOut > effectiveIn;
                                        final leftX = (effectiveIn / 1000) * pxPerSec;
                                        final rightX = (effectiveOut / 1000) * pxPerSec;

                                        return Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            // Saved multiple ranges
                                            for (int i = 0; i < rangeState.savedRanges.length; i++) ...[
                                              Builder(
                                                builder: (_) {
                                                  final r = rangeState.savedRanges[i];
                                                  final rLeft = (r.startMs / 1000) * pxPerSec;
                                                  final rRight = (r.endMs / 1000) * pxPerSec;
                                                  return Stack(
                                                    clipBehavior: Clip.none,
                                                    children: [
                                                      Positioned(
                                                        left: rLeft,
                                                        top: 0,
                                                        bottom: 0,
                                                        width: (rRight - rLeft).clamp(2.0, double.infinity),
                                                        child: IgnorePointer(
                                                          child: Container(
                                                            decoration: BoxDecoration(
                                                              color: theme.rangeColor.withValues(alpha: 0.12),
                                                              border: Border(
                                                                left: BorderSide(color: theme.rangeColor, width: 1.5),
                                                                right: BorderSide(color: theme.rangeColor, width: 1.5),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      // Badge #i + remove button
                                                      Positioned(
                                                        left: rLeft + 8,
                                                        top: 2,
                                                        child: Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                          decoration: BoxDecoration(
                                                            color: theme.rangeColor,
                                                            borderRadius: BorderRadius.circular(3),
                                                          ),
                                                          child: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              ThemeGradientMask(role: 'text', child: Text('#${i + 1}', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
                                                              const SizedBox(width: 3),
                                                              GestureDetector(
                                                                onTap: () => rangeNotifier.removeSavedRange(i),
                                                                child: ThemeGradientMask(role: 'text', child: Icon(Icons.close, size: 9, color: AppColors.textPrimary)),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                      // Draggable Left Handle
                                                      Positioned(
                                                        left: rLeft - 6,
                                                        top: 0,
                                                        width: 12,
                                                        height: 22,
                                                        child: MouseRegion(
                                                          cursor: SystemMouseCursors.resizeLeftRight,
                                                          child: GestureDetector(
                                                            behavior: HitTestBehavior.opaque,
                                                            onSecondaryTapUp: (_) => _showEditBoundaryTimeDialog(
                                                              context: context,
                                                              title: 'Set Range #${i + 1} Start Time',
                                                              currentMs: r.startMs,
                                                              minMs: 0,
                                                              maxMs: (r.endMs - 200).clamp(0, totalDurationMs),
                                                              onSaved: (ms) => rangeNotifier.updateSavedRange(i, r.copyWith(startMs: ms)),
                                                            ),
                                                            onHorizontalDragUpdate: (d) {
                                                              final deltaMs = ((d.delta.dx / pxPerSec) * 1000).round();
                                                              final cur = ref.read(exportRangeProvider).savedRanges[i];
                                                              final nextStart = (cur.startMs + deltaMs).clamp(0, cur.endMs - 200);
                                                              rangeNotifier.updateSavedRange(i, cur.copyWith(startMs: nextStart));
                                                            },
                                                            child: Container(
                                                              alignment: Alignment.center,
                                                              decoration: BoxDecoration(color: theme.rangeColor, borderRadius: BorderRadius.circular(2)),
                                                              child: ThemeGradientMask(role: 'text', child: Text('[', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      // Draggable Right Handle
                                                      Positioned(
                                                        left: rRight - 6,
                                                        top: 0,
                                                        width: 12,
                                                        height: 22,
                                                        child: MouseRegion(
                                                          cursor: SystemMouseCursors.resizeLeftRight,
                                                          child: GestureDetector(
                                                            behavior: HitTestBehavior.opaque,
                                                            onSecondaryTapUp: (_) => _showEditBoundaryTimeDialog(
                                                              context: context,
                                                              title: 'Set Range #${i + 1} End Time',
                                                              currentMs: r.endMs,
                                                              minMs: r.startMs + 200,
                                                              maxMs: totalDurationMs > r.startMs + 200 ? totalDurationMs : r.startMs + 200,
                                                              onSaved: (ms) => rangeNotifier.updateSavedRange(i, r.copyWith(endMs: ms)),
                                                            ),
                                                            onHorizontalDragUpdate: (d) {
                                                              final deltaMs = ((d.delta.dx / pxPerSec) * 1000).round();
                                                              final cur = ref.read(exportRangeProvider).savedRanges[i];
                                                              final maxEnd = totalDurationMs > cur.startMs + 200 ? totalDurationMs : cur.startMs + 200;
                                                              final nextEnd = (cur.endMs + deltaMs).clamp(cur.startMs + 200, maxEnd);
                                                              rangeNotifier.updateSavedRange(i, cur.copyWith(endMs: nextEnd));
                                                            },
                                                            child: Container(
                                                              alignment: Alignment.center,
                                                              decoration: BoxDecoration(color: theme.rangeColor, borderRadius: BorderRadius.circular(2)),
                                                              child: ThemeGradientMask(role: 'text', child: Text(']', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  );
                                                },
                                              ),
                                            ],
                                            // Active In/Out range
                                            if (hasBand) ...[
                                              Positioned(
                                                left: leftX,
                                                top: 0,
                                                bottom: 0,
                                                width: (rightX - leftX).clamp(2.0, double.infinity),
                                                child: IgnorePointer(
                                                  child: Container(
                                                    decoration: BoxDecoration(
                                                      color: theme.rangeColor.withValues(alpha: 0.14),
                                                      border: Border(
                                                        left: BorderSide(color: theme.rangeColor, width: 1.5),
                                                        right: BorderSide(color: theme.rangeColor, width: 1.5),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              if (rangeState.hasRange)
                                                Positioned(
                                                  left: leftX + 8,
                                                  top: 2,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                    decoration: BoxDecoration(
                                                      color: theme.rangeColor,
                                                      borderRadius: BorderRadius.circular(3),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        ThemeGradientMask(role: 'text', child: Text(
                                                          '#${rangeState.savedRanges.length + 1}',
                                                          style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                                        )),
                                                        const SizedBox(width: 3),
                                                        GestureDetector(
                                                          onTap: rangeNotifier.clearRange,
                                                          child: ThemeGradientMask(role: 'text', child: Icon(Icons.close, size: 9, color: AppColors.textPrimary)),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                            ],
                                            if (inMs != null)
                                              Positioned(
                                                left: leftX - 6,
                                                top: 0,
                                                width: 12,
                                                height: 22,
                                                child: MouseRegion(
                                                  cursor: SystemMouseCursors.resizeLeftRight,
                                                  child: GestureDetector(
                                                    behavior: HitTestBehavior.opaque,
                                                    onSecondaryTapUp: (_) => _showEditBoundaryTimeDialog(
                                                      context: context,
                                                      title: 'Set In Point Time',
                                                      currentMs: inMs,
                                                      minMs: 0,
                                                      maxMs: ((outMs ?? totalDurationMs) - 200).clamp(0, totalDurationMs),
                                                      onSaved: (ms) => rangeNotifier.setInPoint(ms, totalDurationMs: totalDurationMs),
                                                    ),
                                                    onHorizontalDragUpdate: (d) {
                                                      final deltaMs = ((d.delta.dx / pxPerSec) * 1000).round();
                                                      final curIn = ref.read(exportRangeProvider).inMs ?? 0;
                                                      final maxIn = (ref.read(exportRangeProvider).outMs ?? totalDurationMs) - 200;
                                                      final nextIn = (curIn + deltaMs).clamp(0, maxIn < 0 ? 0 : maxIn);
                                                      ref.read(exportRangeProvider.notifier).setInPoint(nextIn, totalDurationMs: totalDurationMs);
                                                    },
                                                    child: Container(
                                                      alignment: Alignment.center,
                                                      decoration: BoxDecoration(
                                                        color: theme.rangeColor,
                                                        borderRadius: BorderRadius.circular(2),
                                                      ),
                                                      child: ThemeGradientMask(role: 'text', child: Text('[', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (outMs != null)
                                              Positioned(
                                                left: rightX - 6,
                                                top: 0,
                                                width: 12,
                                                height: 22,
                                                child: MouseRegion(
                                                  cursor: SystemMouseCursors.resizeLeftRight,
                                                  child: GestureDetector(
                                                    behavior: HitTestBehavior.opaque,
                                                    onSecondaryTapUp: (_) => _showEditBoundaryTimeDialog(
                                                      context: context,
                                                      title: 'Set Out Point Time',
                                                      currentMs: outMs,
                                                      minMs: (inMs ?? 0) + 200,
                                                      maxMs: totalDurationMs > (inMs ?? 0) + 200 ? totalDurationMs : (inMs ?? 0) + 200,
                                                      onSaved: (ms) => rangeNotifier.setOutPoint(ms, totalDurationMs: totalDurationMs),
                                                    ),
                                                    onHorizontalDragUpdate: (d) {
                                                      final deltaMs = ((d.delta.dx / pxPerSec) * 1000).round();
                                                      final curOut = ref.read(exportRangeProvider).outMs ?? totalDurationMs;
                                                      final minOut = (ref.read(exportRangeProvider).inMs ?? 0) + 200;
                                                      final nextOut = (curOut + deltaMs).clamp(minOut, totalDurationMs > minOut ? totalDurationMs : minOut);
                                                      ref.read(exportRangeProvider.notifier).setOutPoint(nextOut, totalDurationMs: totalDurationMs);
                                                    },
                                                    child: Container(
                                                      alignment: Alignment.center,
                                                      decoration: BoxDecoration(
                                                        color: theme.rangeColor,
                                                        borderRadius: BorderRadius.circular(2),
                                                      ),
                                                      child: ThemeGradientMask(role: 'text', child: Text(']', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        );
                                      },
                                    ),

                                    // Active Magnetic Snap Guide Line
                                    Consumer(
                                      builder: (context, ref, _) {
                                        final snapMs = ref.watch(activeSnapLineMsProvider);
                                        if (snapMs == null) return const SizedBox.shrink();
                                        return Positioned(
                                          left: (snapMs / 1000) * pxPerSec,
                                          top: 0,
                                          bottom: 0,
                                          width: 1.5,
                                          child: IgnorePointer(
                                            child: Container(color: AppColors.accentBlue),
                                          ),
                                        );
                                      },
                                    ),

                                    Consumer(
                                      builder: (context, ref, _) {
                                        final curPlayheadMs = ref.watch(playheadPositionProvider);
                                        final playheadColor = ref.watch(themeProvider.select((t) => t.playheadColor));
                                        final images = ref.watch(projectProvider.select((p) => p.images));
                                        final selectedId = ref.watch(selectedImageIdProvider);
                                        final activeVideo = ClipEditingService.findActiveVideoClipAt(
                                          images,
                                          curPlayheadMs,
                                          preferredClipId: selectedId,
                                        );
                                        final curPlayheadX = (curPlayheadMs / 1000) * pxPerSec;
                                        return Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            PlayheadNeedle(
                                              positionX: curPlayheadX,
                                              height: constraints.maxHeight,
                                              color: playheadColor,
                                              onDragStart: (d) => _handleNeedleDragStart(d, curPlayheadMs, pxPerSec),
                                              onDragUpdate: (d) => _handleNeedleDragUpdate(d, pxPerSec, totalDurationMs),
                                              onDragEnd: _handleNeedleDragEnd,
                                            ),
                                            if (activeVideo != null)
                                              Positioned(
                                                left: (curPlayheadX + 8).clamp(4.0, max(4.0, contentWidth - 32)),
                                                top: 22,
                                                child: Tooltip(
                                                  message: 'Snapshot Frame & Split Video (5s Image)',
                                                  child: Material(
                                                    color: Colors.transparent,
                                                    child: InkWell(
                                                      onTap: _isSnapshottingFrame
                                                          ? null
                                                          : () => _snapshotVideoAtPlayhead(activeVideo, curPlayheadMs),
                                                      borderRadius: BorderRadius.circular(13),
                                                      child: Container(
                                                        width: 26,
                                                        height: 26,
                                                        decoration: BoxDecoration(
                                                          color: Theme.of(context).cardColor.withValues(alpha: 0.95),
                                                          shape: BoxShape.circle,
                                                          border: Border.all(color: playheadColor, width: 1.3),
                                                          boxShadow: const [
                                                            BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 2)),
                                                          ],
                                                        ),
                                                        alignment: Alignment.center,
                                                        child: _isSnapshottingFrame
                                                            ? SizedBox(
                                                                width: 12,
                                                                height: 12,
                                                                child: ThemeGradientMask(role: 'playhead', child: CircularProgressIndicator(strokeWidth: 1.8, color: playheadColor)),
                                                              )
                                                            : Icon(Icons.add_a_photo_outlined, size: 13, color: playheadColor),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AutoCreateTrackDropZone extends StatefulWidget {
  final double contentWidth;
  final double height;
  final double pxPerSec;
  final bool isTopZone;
  final void Function(List<AssetBinItem> items, int dropMs) onDropBinItems;
  final void Function(TimelineClipDragPayload payload, int dropMs) onDropClip;

  const _AutoCreateTrackDropZone({
    required this.contentWidth,
    required this.height,
    required this.pxPerSec,
    this.isTopZone = false,
    required this.onDropBinItems,
    required this.onDropClip,
  });

  @override
  State<_AutoCreateTrackDropZone> createState() => _AutoCreateTrackDropZoneState();
}

class _AutoCreateTrackDropZoneState extends State<_AutoCreateTrackDropZone> {
  int? _hoverMs;
  bool _isAudio = false;

  int _offsetToMs(
    BuildContext context,
    Offset globalOffset, {
    int pointerOffsetMs = 0,
  }) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || widget.pxPerSec <= 0) return 0;
    final dx = box.globalToLocal(globalOffset).dx.clamp(0.0, widget.contentWidth);
    return (((dx / widget.pxPerSec) * 1000).round() - pointerOffsetMs)
        .clamp(0, 36000000);
  }

  @override
  Widget build(BuildContext context) {
    return DragTarget<List<AssetBinItem>>(
      onWillAcceptWithDetails: (d) => d.data.isNotEmpty,
      onMove: (d) {
        final ms = _offsetToMs(context, d.offset);
        final isAud = d.data.any((a) => a.isAudio);
        if (_hoverMs != ms || _isAudio != isAud) {
          setState(() {
            _hoverMs = ms;
            _isAudio = isAud;
          });
        }
      },
      onLeave: (_) {
        if (_hoverMs != null) setState(() => _hoverMs = null);
      },
      onAcceptWithDetails: (d) {
        final ms = _offsetToMs(context, d.offset);
        setState(() => _hoverMs = null);
        widget.onDropBinItems(d.data, ms);
      },
      builder: (context, binCand, _) => DragTarget<TimelineClipDragPayload>(
        onWillAcceptWithDetails: (_) => true,
        onMove: (d) {
          final ms = _offsetToMs(context, d.offset, pointerOffsetMs: d.data.pointerOffsetMs);
          if (_hoverMs != ms || _isAudio) {
            setState(() {
              _hoverMs = ms;
              _isAudio = false;
            });
          }
        },
        onLeave: (_) {
          if (_hoverMs != null) setState(() => _hoverMs = null);
        },
        onAcceptWithDetails: (d) {
          final ms = _offsetToMs(context, d.offset, pointerOffsetMs: d.data.pointerOffsetMs);
          setState(() => _hoverMs = null);
          widget.onDropClip(d.data, ms);
        },
        builder: (context, clipCand, _) {
          final active = _hoverMs != null || binCand.isNotEmpty || clipCand.isNotEmpty;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: widget.contentWidth,
            height: widget.isTopZone && active ? 48.0 : widget.height,
            decoration: active
                ? BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Theme.of(context).colorScheme.primary, width: 1.8),
                  )
                : const BoxDecoration(color: Colors.transparent),
            child: active
                ? Stack(
                    children: [
                      if (_hoverMs != null)
                        Positioned(
                          left: (_hoverMs! / 1000.0) * widget.pxPerSec,
                          top: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ThemeGradientMask(role: 'text', child: Icon(
                                  _isAudio ? Icons.audiotrack : Icons.add_to_photos_outlined,
                                  size: 13,
                                  color: AppColors.textPrimary,
                                )),
                                const SizedBox(width: 4),
                                ThemeGradientMask(role: 'text', child: Text(
                                  _isAudio
                                      ? '+ Create Audio Track @ ${TimeParser.formatStandard(_hoverMs!)}'
                                      : '+ Create Assets Track @ ${TimeParser.formatStandard(_hoverMs!)}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textPrimary,
                                  ),
                                )),
                              ],
                            ),
                          ),
                        ),
                    ],
                  )
                : const SizedBox.shrink(),
          );
        },
      ),
    );
  }
}
