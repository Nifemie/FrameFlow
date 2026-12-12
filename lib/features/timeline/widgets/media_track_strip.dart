import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../models/asset_bin_item.dart';
import '../../../models/image_item.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/asset_bin_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/playback_controller.dart';
import '../../../services/timeline_arrangement_service.dart';
import 'asset_context_menus.dart';
import 'timeline_clip.dart';
import 'timeline_gap_item.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class MediaTrackStrip extends ConsumerStatefulWidget {
  final TimelineTrackItem track;
  final List<ImageItem> images;
  final double contentWidth;
  final double pxPerSec;
  final double zoom;
  final String emptyLabel;
  final VoidCallback onAdd;
  final VoidCallback? onAddFolder;

  const MediaTrackStrip({
    super.key,
    required this.track,
    required this.images,
    required this.contentWidth,
    required this.pxPerSec,
    required this.zoom,
    required this.emptyLabel,
    required this.onAdd,
    this.onAddFolder,
  });

  @override
  ConsumerState<MediaTrackStrip> createState() => _MediaTrackStripState();
}

class _MediaTrackStripState extends ConsumerState<MediaTrackStrip> {
  int? _hoverDropStartMs;
  int? _hoverDropDurMs;
  bool _isBinHover = false;
  bool _isClipHover = false;

  TimelineTrackItem get track => widget.track;
  List<ImageItem> get images => widget.images;
  double get contentWidth => widget.contentWidth;
  double get pxPerSec => widget.pxPerSec;
  double get zoom => widget.zoom;
  String get emptyLabel => widget.emptyLabel;
  VoidCallback get onAdd => widget.onAdd;
  VoidCallback? get onAddFolder => widget.onAddFolder;

  void _clearHover() {
    if (_hoverDropStartMs != null || _isBinHover || _isClipHover) {
      setState(() {
        _hoverDropStartMs = null;
        _hoverDropDurMs = null;
        _isBinHover = false;
        _isClipHover = false;
      });
    }
  }

  Widget _buildDropGhostOverlay() {
    if (_hoverDropStartMs == null || _hoverDropDurMs == null) {
      return const SizedBox.shrink();
    }
    final left = (_hoverDropStartMs! / 1000.0) * pxPerSec;
    final width = max(24.0, (_hoverDropDurMs! / 1000.0) * pxPerSec);
    final label = TimeParser.formatStandard(_hoverDropStartMs!);
    return Positioned(
      left: left,
      top: 2,
      bottom: 2,
      width: width,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Theme.of(context).colorScheme.primary, width: 1.8),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.35),
                blurRadius: 8,
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3,
                child: Container(color: AppColors.accentBlue),
              ),
              Positioned(
                left: 6,
                top: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: ThemeGradientMask(role: 'text', child: Text(
                    'Drop @ $label',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  )),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildGaps(WidgetRef ref) {
    final explicitGaps = ref.watch(projectProvider.select((p) => p.explicitGaps));
    return explicitGaps
        .where((g) => g.trackId == track.id && g.durationMs > 100)
        .map((g) => TimelineGapItem(
              key: ValueKey('gap_${g.id}'),
              gapId: g.id,
              startMs: g.startMs,
              endMs: g.endMs,
              pxPerSec: pxPerSec,
              trackId: g.trackId,
              onTap: () => ref.read(playbackControllerProvider).seek(g.startMs),
            ))
        .toList();
  }

  int _computeDropStartMs(
    BuildContext context,
    WidgetRef ref,
    Offset globalOffset, {
    int pointerOffsetMs = 0,
  }) {
    final box = context.findRenderObject() as RenderBox?;
    int rawMs = 0;
    if (box != null && box.hasSize) {
      // childDragAnchorStrategy anchors globalOffset at the dragged clip's exact left edge
      final local = box.globalToLocal(globalOffset);
      rawMs = (((local.dx.clamp(0.0, box.size.width) / pxPerSec) * 1000).round() -
              pointerOffsetMs)
          .clamp(0, 36000000);
    }
    final snapOn = ref.read(snappingEnabledProvider);
    if (!snapOn) return rawMs;
    final project = ref.read(projectProvider);
    final targets = <int>[
      0,
      ref.read(playheadPositionProvider),
      ...project.markers.map((m) => m.timestampMs),
      ...project.images.expand((i) => [i.startMs, i.endMs]),
    ];
    final (snapped, _) = TimelineArrangementService.snapToTargets(
      targetMs: rawMs,
      targets: targets,
      pxPerSec: pxPerSec,
      enabled: true,
    );
    return snapped;
  }

  (int startMs, int endMs) _emptyRangeAt(WidgetRef ref, int clickMs) {
    final sorted = List<ImageItem>.from(images)..sort((a, b) => a.startMs.compareTo(b.startMs));
    int emptyStart = 0;
    int? emptyEnd;
    for (final img in sorted) {
      if (img.endMs <= clickMs) {
        emptyStart = img.endMs;
      } else if (img.startMs >= clickMs) {
        emptyEnd = img.startMs;
        break;
      }
    }
    if (emptyEnd == null) {
      final totalMs = ref.read(projectProvider).totalDurationMs;
      emptyEnd = totalMs > emptyStart + 200 ? totalMs : emptyStart + 5000;
    }
    return (emptyStart, max(emptyStart + 200, emptyEnd));
  }

  Future<void> _showFillFromAssetsDialog(
    BuildContext context,
    WidgetRef ref, {
    required int emptyStartMs,
    required int emptyEndMs,
  }) async {
    final mediaAssets = ref.read(assetBinProvider).where((a) => !a.isAudio).toList();
    if (mediaAssets.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Assets Window has no images or videos yet.'))),
        );
      }
      return;
    }

    final rangeLabel =
        '${TimeParser.formatStandard(emptyStartMs)} → ${TimeParser.formatStandard(emptyEndMs)}';

    final picked = await showDialog<AssetBinItem>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: ThemeGradientMask(role: 'text', child: Text(
          'Fill Space ($rangeLabel) from Assets',
          style: TextStyle(fontSize: 13.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        )),
        content: SizedBox(
          width: 360,
          height: 300,
          child: ListView.separated(
            itemCount: mediaAssets.length,
            separatorBuilder: (_, _) => ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
            itemBuilder: (_, idx) {
              final asset = mediaAssets[idx];
              return ListTile(
                dense: true,
                leading: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: ThemeGradientMask(role: 'button', child: Text(
                    '#${asset.orderIndex + 1}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  )),
                ),
                title: ThemeGradientMask(role: 'text', child: Text(
                  asset.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                )),
                subtitle: ThemeGradientMask(role: 'secondaryText', child: Text(
                  asset.isVideo ? 'Video' : 'Image',
                  style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                )),
                trailing: ThemeGradientMask(role: 'button', child: Icon(Icons.add_circle_outline, size: 16, color: Theme.of(context).colorScheme.primary)),
                onTap: () => Navigator.of(ctx).pop(asset),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: ThemeGradientMask(role: 'text', child: const Text('Cancel')),
          ),
        ],
      ),
    );

    if (picked != null) {
      ref.read(projectProvider.notifier).fillBlankGap(
            startMs: emptyStartMs,
            endMs: emptyEndMs,
            trackId: track.id,
            isColorBg: false,
            imagePath: picked.filePath,
          );
    }
  }

  void _openTimelineMenuAt(BuildContext context, WidgetRef ref, TapUpDetails details) {
    final clickMs = ((details.localPosition.dx.clamp(0.0, contentWidth) / pxPerSec) * 1000).round();
    final (emptyStart, emptyEnd) = _emptyRangeAt(ref, clickMs);

    AssetContextMenus.showTimelineMenu(
      context: context,
      ref: ref,
      globalPosition: details.globalPosition,
      track: track,
      clickMs: clickMs,
      emptyStartMs: emptyStart,
      emptyEndMs: emptyEnd,
      onFillEmptyFromAssets: () => _showFillFromAssetsDialog(
        context,
        ref,
        emptyStartMs: emptyStart,
        emptyEndMs: emptyEnd,
      ),
      onFillEmptyWithMedia: () async {
        final res = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: [...AppConstants.supportedImageExtensions, ...AppConstants.supportedVideoExtensions],
        );
        if (res != null && res.paths.isNotEmpty && res.paths.first != null) {
          ref.read(projectProvider.notifier).fillBlankGap(
            startMs: emptyStart,
            endMs: emptyEnd,
            trackId: track.id,
            isColorBg: false,
            imagePath: res.paths.first!,
          );
        }
      },
      onFillEmptyWithColor: () {
        ref.read(projectProvider.notifier).fillBlankGap(
          startMs: emptyStart,
          endMs: emptyEnd,
          trackId: track.id,
          isColorBg: true,
          color: const Color(0xFF1E293B),
        );
      },
      onAddMedia: onAdd,
      onAddFolder: onAddFolder,
      onAddBg: () => ref.read(projectProvider.notifier).addColorBackground(
        trackId: track.id,
        insertAtMs: ref.read(playheadPositionProvider),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedId = ref.watch(selectedImageIdProvider);
    final selectedIds = ref.watch(selectedClipIdsProvider);
    final activeTheme = ref.watch(themeProvider);
    final bool isAnyHover = _isBinHover || _isClipHover;

    if (images.isEmpty) {
      final accent = Theme.of(context).colorScheme.primary;
      final addMediaColor = activeTheme.actionButtonColorFor('timelineAddMedia', accent);
      final importFolderColor = activeTheme.actionButtonColorFor('timelineImportFolder', accent);
      final addMediaIconColor = activeTheme.iconColors['trackAddMedia'] ?? addMediaColor;
      final importFolderIconColor = activeTheme.iconColors['importFolder'] ?? importFolderColor;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (details) => _openTimelineMenuAt(context, ref, details),
        child: DragTarget<List<AssetBinItem>>(
          onWillAcceptWithDetails: (d) => d.data.any((a) => !a.isAudio),
          onMove: (details) {
            final dropStartMs = _computeDropStartMs(context, ref, details.offset);
            final dur = details.data
                .where((a) => !a.isAudio)
                .fold<int>(0, (s, a) => s + (a.trimmedDurationMs ?? 5000));
            final nextDur = dur > 0 ? dur : 5000;
            if (!_isBinHover || _hoverDropStartMs != dropStartMs || _hoverDropDurMs != nextDur) {
              setState(() {
                _isBinHover = true;
                _hoverDropStartMs = dropStartMs;
                _hoverDropDurMs = nextDur;
              });
            }
          },
          onLeave: (_) => _clearHover(),
          onAcceptWithDetails: (details) {
            final dropStartMs = _computeDropStartMs(context, ref, details.offset);
            _clearHover();
            ref.read(projectProvider.notifier).addAssetBinItems(
                  details.data,
                  trackId: track.id,
                  insertAtMs: dropStartMs,
                );
          },
          builder: (context, binCandidates, _) {
            return DragTarget<TimelineClipDragPayload>(
          onWillAcceptWithDetails: (_) => true,
          onMove: (details) {
            final dropStartMs = _computeDropStartMs(context, ref, details.offset, pointerOffsetMs: details.data.pointerOffsetMs);
            final dur = details.data.spanDurationMs;
            if (!_isClipHover || _hoverDropStartMs != dropStartMs || _hoverDropDurMs != dur) {
              setState(() {
                _isClipHover = true;
                _hoverDropStartMs = dropStartMs;
                _hoverDropDurMs = dur;
              });
            }
          },
          onLeave: (_) => _clearHover(),
          onAcceptWithDetails: (details) {
            final dropStartMs = _computeDropStartMs(context, ref, details.offset, pointerOffsetMs: details.data.pointerOffsetMs);
            final isDup = HardwareKeyboard.instance.isShiftPressed;
            _clearHover();
            ref.read(projectProvider.notifier).placeClipGroupOnTrack(
              clips: details.data.clips,
              primaryClip: details.data.primary,
              targetTrackId: track.id,
              startMs: dropStartMs,
              duplicate: isDup,
            );
          },
        builder: (context, candidateData, _) {
          final isDropHover = isAnyHover || candidateData.isNotEmpty || binCandidates.isNotEmpty;
          final accent = Theme.of(context).colorScheme.primary;
          return Container(
            height: 64, width: contentWidth,
            decoration: BoxDecoration(
              color: isDropHover ? accent.withValues(alpha: 0.14) : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: isDropHover ? accent : Theme.of(context).dividerColor, width: isDropHover ? 1.8 : 0.8),
            ),
            child: Stack(
              children: [
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: accent,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        onPressed: onAdd,
                        icon: ThemeGradientMask(role: 'timelineAddMedia', iconId: 'trackAddMedia', child: Icon(Icons.add_photo_alternate, size: 14, color: addMediaIconColor)),
                        label: ThemeGradientMask(role: 'timelineAddMedia', child: Text(emptyLabel, style: TextStyle(fontSize: 10.5, color: addMediaColor, fontWeight: FontWeight.bold))),
                      ),
                      if (onAddFolder != null) ...[
                        const SizedBox(width: 8),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: accent,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                          onPressed: onAddFolder,
                          icon: ThemeGradientMask(role: 'timelineImportFolder', iconId: 'importFolder', child: Icon(Icons.folder_open, size: 14, color: importFolderIconColor)),
                          label: ThemeGradientMask(role: 'timelineImportFolder', child: Text('Import Folder', style: TextStyle(fontSize: 10.5, color: importFolderColor, fontWeight: FontWeight.bold))),
                        ),
                      ],
                    ],
                  ),
                ),
                _buildDropGhostOverlay(),
              ],
            ),
          );
        },
          );
          },
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) => _openTimelineMenuAt(context, ref, details),
      child: DragTarget<List<AssetBinItem>>(
        onWillAcceptWithDetails: (d) => d.data.any((a) => !a.isAudio),
        onMove: (details) {
          final dropStartMs = _computeDropStartMs(context, ref, details.offset);
          final dur = details.data
              .where((a) => !a.isAudio)
              .fold<int>(0, (s, a) => s + (a.trimmedDurationMs ?? 5000));
          final nextDur = dur > 0 ? dur : 5000;
          if (!_isBinHover || _hoverDropStartMs != dropStartMs || _hoverDropDurMs != nextDur) {
            setState(() {
              _isBinHover = true;
              _hoverDropStartMs = dropStartMs;
              _hoverDropDurMs = nextDur;
            });
          }
        },
        onLeave: (_) => _clearHover(),
        onAcceptWithDetails: (details) {
          final dropStartMs = _computeDropStartMs(context, ref, details.offset);
          _clearHover();
          ref.read(projectProvider.notifier).addAssetBinItems(
                details.data,
                trackId: track.id,
                insertAtMs: dropStartMs,
              );
        },
        builder: (context, binCandidates, _) => DragTarget<TimelineClipDragPayload>(
        onWillAcceptWithDetails: (_) => true,
        onMove: (details) {
          final dropStartMs = _computeDropStartMs(context, ref, details.offset, pointerOffsetMs: details.data.pointerOffsetMs);
          final dur = details.data.spanDurationMs;
          if (!_isClipHover || _hoverDropStartMs != dropStartMs || _hoverDropDurMs != dur) {
            setState(() {
              _isClipHover = true;
              _hoverDropStartMs = dropStartMs;
              _hoverDropDurMs = dur;
            });
          }
        },
        onLeave: (_) => _clearHover(),
        onAcceptWithDetails: (details) {
          final dropped = details.data;
          final dropStartMs = _computeDropStartMs(context, ref, details.offset, pointerOffsetMs: details.data.pointerOffsetMs);
          final isDup = HardwareKeyboard.instance.isShiftPressed;
          _clearHover();
          ref.read(projectProvider.notifier).placeClipGroupOnTrack(
            clips: dropped.clips,
            primaryClip: dropped.primary,
            targetTrackId: track.id,
            startMs: dropStartMs,
            duplicate: isDup,
          );
        },
      builder: (context, candidateData, _) {
        final isDropHover = isAnyHover || candidateData.isNotEmpty || binCandidates.isNotEmpty;
        return Container(
          height: 64, width: contentWidth,
          decoration: isDropHover ? BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
            border: Border.all(color: Theme.of(context).colorScheme.primary, width: 1.8),
            borderRadius: BorderRadius.circular(4),
          ) : const BoxDecoration(color: Colors.transparent),
          child: Stack(
            children: [
              ..._buildGaps(ref),
              ...images.map((img) {
                final isSelected = selectedIds.contains(img.id) || img.id == selectedId;
                return Positioned(
                  left: (img.startMs / 1000) * pxPerSec, top: 0, bottom: 0,
                  width: max(2.0, (img.durationMs / 1000) * pxPerSec),
                  child: TimelineClip(
                    key: ValueKey(img.id), item: img, isSelected: isSelected, zoomScale: zoom,
                    onTap: () {
                      final isCtrl = HardwareKeyboard.instance.isControlPressed;
                      final isShift = HardwareKeyboard.instance.isShiftPressed;

                      if (isCtrl) {
                        final current = Set<String>.from(ref.read(selectedClipIdsProvider));
                        if (current.contains(img.id)) {
                          current.remove(img.id);
                        } else {
                          current.add(img.id);
                        }
                        ref.read(selectedClipIdsProvider.notifier).state = current;
                        ref.read(selectedImageIdProvider.notifier).state = current.isNotEmpty ? current.last : null;
                      } else if (isShift && selectedId != null) {
                        final idx1 = images.indexWhere((i) => i.id == selectedId);
                        final idx2 = images.indexWhere((i) => i.id == img.id);
                        if (idx1 >= 0 && idx2 >= 0) {
                          final start = min(idx1, idx2);
                          final end = max(idx1, idx2);
                          final range = images.sublist(start, end + 1).map((i) => i.id).toSet();
                          ref.read(selectedClipIdsProvider.notifier).state = range;
                        }
                      } else {
                        SelectionHelper.selectImage(ref, img.id);
                      }
                    },
                  ),
                );
              }),
              _buildDropGhostOverlay(),
            ],
          ),
        );
      },
    ),
    ),
    );
  }
}
