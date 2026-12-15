import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../models/asset_bin_item.dart';
import '../../../models/audio_clip_item.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/asset_bin_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/audio_probe_service.dart';
import '../../../services/offline_timestamp_service.dart';
import '../../../services/timeline_arrangement_service.dart';
import 'asset_context_menus.dart';
import 'audio_volume_dialog.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class AudioWaveformStrip extends ConsumerWidget {
  final TimelineTrackItem? track;
  final double pxPerSec;
  final double contentWidth;
  const AudioWaveformStrip({
    super.key,
    this.track,
    required this.pxPerSec,
    required this.contentWidth,
  });

  Future<void> _pickAudio(BuildContext context, WidgetRef ref, {int? explicitStartMs}) async {
    final notifier = ref.read(projectProvider.notifier);
    final audioAssets = ref.read(assetBinProvider).where((a) => a.isAudio).toList();
    final playheadMs = ref.read(playheadPositionProvider);
    final proj = ref.read(projectProvider);
    final clips = track != null ? proj.audioClipsForTrack(track!.id) : proj.effectiveAudioClips;
    final lastEnd = clips.isNotEmpty ? clips.last.endTimelineMs : 0;
    final cardColor = Theme.of(context).cardColor;
    final primary = Theme.of(context).colorScheme.primary;
    final dividerColor = Theme.of(context).dividerColor;
    final messenger = ScaffoldMessenger.maybeOf(context);
    int? customStart = explicitStartMs;

    if (customStart == null && clips.isNotEmpty) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          title: ThemeGradientMask(role: 'text', child: Text('Add Audio Track Placement', style: TextStyle(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.bold))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(dense: true, leading: Icon(Icons.vertical_align_center, color: primary, size: 18), title: ThemeGradientMask(role: 'text', child: Text('Start at Playhead (${TimeParser.formatStandard(playheadMs)})', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))), subtitle: ThemeGradientMask(role: 'secondaryText', child: Text('Leaves silent gap before track', style: TextStyle(fontSize: 10, color: AppColors.textSecondary))), onTap: () => Navigator.pop(ctx, 'playhead')),
              ListTile(dense: true, leading: Icon(Icons.fast_forward, color: primary, size: 18), title: ThemeGradientMask(role: 'text', child: Text('Snap after previous (${TimeParser.formatStandard(lastEnd)})', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))), subtitle: ThemeGradientMask(role: 'secondaryText', child: Text('Continuous audio without gap', style: TextStyle(fontSize: 10, color: AppColors.textSecondary))), onTap: () => Navigator.pop(ctx, 'append')),
            ],
          ),
        ),
      );
      if (choice == null) return;
      if (choice == 'playhead') customStart = playheadMs;
    }

    if (!context.mounted) return;
    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: ThemeGradientMask(role: 'text', child: Text('Add Audio', style: TextStyle(fontSize: 13.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              dense: true,
              leading: Icon(Icons.folder_open, color: primary, size: 18),
              title: ThemeGradientMask(role: 'text', child: Text('Pick from PC', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
              subtitle: ThemeGradientMask(role: 'secondaryText', child: Text('Browse audio files on your computer', style: TextStyle(fontSize: 10, color: AppColors.textSecondary))),
              onTap: () => Navigator.pop(ctx, 'pc'),
            ),
            ListTile(
              dense: true,
              leading: ThemeGradientMask(role: 'clip', child: Icon(Icons.inventory_2_outlined, color: AppColors.clipBlueLight, size: 18)),
              title: ThemeGradientMask(role: 'text', child: Text('Pick from Assets Window', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
              subtitle: ThemeGradientMask(role: 'secondaryText', child: Text(
                audioAssets.isEmpty ? 'No audio items in Assets Window yet' : '${audioAssets.length} audio asset(s) available',
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
              )),
              onTap: () => Navigator.pop(ctx, 'assets'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
        ],
      ),
    );
    if (source == null) return;

    if (source == 'pc') {
      final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['mp3', 'wav', 'm4a', 'aac', 'flac', 'ogg'], dialogTitle: 'Select Audio Track');
      if (result != null && result.files.single.path != null) {
        final path = result.files.single.path!, name = result.files.single.name;
        final dur = await AudioProbeService.getAudioDurationMs(path);
        if (dur > 0) {
          notifier.addAudioClip(
            path,
            name,
            dur,
            customStartMs: customStart,
            trackId: track?.id ?? 'track_a1',
          );
          messenger?.showSnackBar(SnackBar(content: ThemeGradientMask(role: 'text', child: Text('🎵 Added "$name"${customStart != null ? ' at ${TimeParser.formatStandard(customStart)}' : ''}!'))));
        }
      }
      return;
    }

    if (source == 'assets') {
      if (audioAssets.isEmpty) {
        messenger?.showSnackBar(const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('No audio assets in Assets Window yet.'))));
        return;
      }
      if (!context.mounted) return;
      final picked = await showDialog<AssetBinItem>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          title: ThemeGradientMask(role: 'text', child: Text('Pick Audio from Assets Window', style: TextStyle(fontSize: 13.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold))),
          content: SizedBox(
            width: 360,
            height: 260,
            child: ListView.separated(
              itemCount: audioAssets.length,
              separatorBuilder: (_, _) => ThemeGradientMask(role: 'border', child: Divider(height: 1, color: dividerColor)),
              itemBuilder: (_, idx) {
                final asset = audioAssets[idx];
                return ListTile(
                  dense: true,
                  leading: Icon(Icons.music_note, size: 16, color: primary),
                  title: ThemeGradientMask(role: 'text', child: Text(asset.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
                  subtitle: ThemeGradientMask(role: 'secondaryText', child: Text('Audio', style: TextStyle(fontSize: 10, color: AppColors.textSecondary))),
                  trailing: Icon(Icons.add_circle_outline, size: 16, color: primary),
                  onTap: () => Navigator.of(ctx).pop(asset),
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
          ],
        ),
      );
      if (picked != null) {
        int dur = picked.trimmedDurationMs ?? picked.sourceDurationMs ?? 0;
        if (dur <= 0) {
          dur = await AudioProbeService.getAudioDurationMs(picked.filePath);
        }
        if (dur <= 0) dur = 5000;
        notifier.addAudioClip(
          picked.filePath,
          picked.displayName,
          dur,
          customStartMs: customStart,
          trackId: track?.id ?? 'track_a1',
        );
        messenger?.showSnackBar(SnackBar(content: ThemeGradientMask(role: 'text', child: Text('🎵 Added "${picked.displayName}"${customStart != null ? ' at ${TimeParser.formatStandard(customStart)}' : ''}!'))));
      }
    }
  }

  Future<void> _handleAudioAssetDrop(
    BuildContext context,
    WidgetRef ref,
    List<AssetBinItem> dropped, {
    int? dropMs,
  }) async {
    final audioItems = dropped.where((a) => a.isAudio).toList();
    if (audioItems.isEmpty) return;
    int? cursorMs = dropMs;
    for (final item in audioItems) {
      int dur = item.trimmedDurationMs ?? item.sourceDurationMs ?? 0;
      if (dur <= 0) {
        dur = await AudioProbeService.getAudioDurationMs(item.filePath);
      }
      if (dur <= 0) dur = 5000;
      ref.read(projectProvider.notifier).addAudioClip(
            item.filePath,
            item.displayName,
            dur,
            customStartMs: cursorMs,
            trackId: track?.id ?? 'track_a1',
          );
      if (cursorMs != null) cursorMs += dur;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ThemeGradientMask(role: 'text', child: Text('🎵 Dropped ${audioItems.length} audio asset(s) onto Audio Track'))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider);
    final clips = track != null ? project.audioClipsForTrack(track!.id) : project.effectiveAudioClips;
    if (clips.isEmpty) {
      return DragTarget<List<AssetBinItem>>(
        onWillAcceptWithDetails: (d) => d.data.any((a) => a.isAudio),
        onAcceptWithDetails: (d) => _handleAudioAssetDrop(context, ref, d.data),
        builder: (context, candidateData, _) {
          final isHover = candidateData.isNotEmpty;
          return SizedBox(
            width: contentWidth,
            height: 38,
            child: Container(
              decoration: BoxDecoration(
                color: isHover
                    ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.2)
                    : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: isHover ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor,
                  width: isHover ? 1.5 : 0.8,
                ),
              ),
              child: Center(
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.on(Theme.of(context).colorScheme.surfaceContainerHighest),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  ),
                  onPressed: () => _pickAudio(context, ref),
                  icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.music_note, size: 14, color: Theme.of(context).colorScheme.primary)),
                  label: ThemeGradientMask(role: 'buttonText', child: Text(
                    '+ Add Audio Track / Music',
                    style: TextStyle(fontSize: 10.5, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
                  )),
                ),
              ),
            ),
          );
        },
      );
    }
    final lastEnd = clips.map((c) => c.endTimelineMs).reduce((a, b) => a > b ? a : b);
    final showCuesBar = ref.watch(showAudioWordCuesProvider) && clips.any((c) => c.wordCues.isNotEmpty);
    final stripHeight = showCuesBar ? 60.0 : 38.0;
    final topOffset = showCuesBar ? 22.0 : 0.0;

    return DragTarget<List<AssetBinItem>>(
      onWillAcceptWithDetails: (d) => d.data.any((a) => a.isAudio),
      onAcceptWithDetails: (d) {
        final box = context.findRenderObject() as RenderBox?;
        int? dropMs;
        if (box != null) {
          final localDx = box.globalToLocal(d.offset).dx.clamp(0.0, contentWidth);
          dropMs = ((localDx / pxPerSec) * 1000).round();
        }
        _handleAudioAssetDrop(context, ref, d.data, dropMs: dropMs);
      },
      builder: (context, candidateData, _) => SizedBox(
      width: contentWidth,
      height: stripHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (showCuesBar)
            ...clips
                .where((c) => c.wordCues.isNotEmpty)
                .map((clip) => _AudioWordCuesBar(
                      key: ValueKey('cues_${clip.id}'),
                      clip: clip,
                      pxPerSec: pxPerSec,
                    )),
          ...clips.map((clip) => _AudioClipCard(
                key: ValueKey(clip.id),
                clip: clip,
                pxPerSec: pxPerSec,
                topOffset: topOffset,
                snapPointsMs: <int>{
                  0,
                  ...project.images.map((i) => i.startMs),
                  ...project.images.map((i) => i.endMs),
                  ...clips.where((c) => c.id != clip.id).map((c) => c.startTimelineMs),
                  ...clips.where((c) => c.id != clip.id).map((c) => c.endTimelineMs),
                }.toList(),
              )),
          Positioned(
            left: (lastEnd / 1000) * pxPerSec + 4, top: topOffset + 7,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest, foregroundColor: Theme.of(context).colorScheme.primary, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), minimumSize: const Size(0, 24), side: BorderSide(color: Theme.of(context).colorScheme.primary)),
                  icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.add, size: 12)),
                  label: ThemeGradientMask(role: 'buttonText', child: const Text('Add Audio', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                  onPressed: () => _pickAudio(context, ref),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Snap last clip to audio ending',
                  icon: ThemeGradientMask(role: 'button', child: Icon(Icons.vertical_align_bottom, size: 14, color: Theme.of(context).colorScheme.primary)),
                  onPressed: () { final img = ref.read(projectProvider).images; if (img.isNotEmpty) ref.read(projectProvider.notifier).snapClipToAudio(img.last.id); },
                ),
              ],
            ),
          ),
          Consumer(
            builder: (context, ref, _) {
              final isPlaying = ref.watch(isPlayingProvider);
              if (isPlaying) return const SizedBox.shrink();
              final playheadMs = ref.watch(playheadPositionProvider);
              if (playheadMs <= lastEnd + 200) return const SizedBox.shrink();
              return Positioned(
                left: (playheadMs / 1000) * pxPerSec + 2,
                top: topOffset + 7,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.8),
                    foregroundColor: Theme.of(context).colorScheme.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    minimumSize: const Size(0, 24),
                    side: BorderSide(color: Theme.of(context).colorScheme.primary),
                  ),
                  icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.add_circle_outline, size: 11, color: Theme.of(context).colorScheme.primary)),
                  label: ThemeGradientMask(role: 'buttonText', child: Text(
                    'Add at ${TimeParser.formatStandard(playheadMs)}',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
                  )),
                  onPressed: () => _pickAudio(context, ref, explicitStartMs: playheadMs),
                ),
              );
            },
          ),
        ],
      ),
    ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final String fileName;
  final List<double>? peaks;
  final int fileStartOffsetMs;
  final int durationMs;
  final double volume;
  final Color waveformColor;

  _WaveformPainter({
    required this.fileName,
    this.peaks,
    this.fileStartOffsetMs = 0,
    this.durationMs = 0,
    this.volume = 1.0,
    Color? waveformColor,
  }) : waveformColor = waveformColor ?? AppColors.waveform;

  @override
  void paint(Canvas canvas, Size size) {
    final barPaint = Paint()..color = waveformColor.withValues(alpha: 0.85)..strokeWidth = 2.0..strokeCap = StrokeCap.round;
    final centerY = size.height / 2;
    const barSpacing = 3.0;
    final barCount = max(1, (size.width / barSpacing).floor());
    final maxHalfHeight = size.height / 2 - 3;

    if (peaks != null && peaks!.isNotEmpty && durationMs > 0) {
      final totalBins = peaks!.length;
      const binsPerSec = AudioProbeService.waveformBinsPerSecond;
      for (int i = 0; i < barCount; i++) {
        final x = i * barSpacing + 1.5;
        final tMs = fileStartOffsetMs + ((i + 0.5) / barCount) * durationMs;
        final binIdx = ((tMs * binsPerSec) / 1000.0).floor().clamp(0, totalBins - 1);
        final amp = (peaks![binIdx] * volume.clamp(0.0, 1.5)).clamp(0.03, 1.0) * maxHalfHeight;
        canvas.drawLine(Offset(x, centerY - amp), Offset(x, centerY + amp), barPaint);
      }
    } else {
      // Subtle baseline while real PCM peaks are decoding
      final flatPaint = Paint()..color = waveformColor.withValues(alpha: 0.35)..strokeWidth = 1.2;
      canvas.drawLine(Offset(0, centerY), Offset(size.width, centerY), flatPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) =>
      old.fileName != fileName ||
      old.peaks != peaks ||
      old.fileStartOffsetMs != fileStartOffsetMs ||
      old.durationMs != durationMs ||
      old.volume != volume ||
      old.waveformColor != waveformColor;
}

class _AudioClipCard extends ConsumerStatefulWidget {
  final AudioClipItem clip;
  final double pxPerSec;
  final double topOffset;
  final List<int> snapPointsMs;

  const _AudioClipCard({
    super.key,
    required this.clip,
    required this.pxPerSec,
    this.topOffset = 0,
    required this.snapPointsMs,
  });

  @override
  ConsumerState<_AudioClipCard> createState() => _AudioClipCardState();
}

class _AudioClipCardState extends ConsumerState<_AudioClipCard> {
  double _dragStartGlobalX = 0;
  double _leftTrimStartGlobalX = 0;
  double _rightTrimStartGlobalX = 0;
  int _initialStartMs = 0;
  int _currentDragStartMs = 0;
  Map<String, int> _multiAudioDragStarts = const {};
  double _dragVerticalAccum = 0;
  bool _dragWasDuplicate = false;
  int _initialDurationMs = 0;
  int _currentTrimEndDurMs = 0;
  int _currentTrimStartMs = 0;
  bool _isHovered = false;
  bool _isDragging = false;
  bool _isLeftTrimHovered = false;
  bool _isRightTrimHovered = false;

  @override
  void initState() {
    super.initState();
    _ensureWaveformLoaded();
  }

  @override
  void didUpdateWidget(covariant _AudioClipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clip.filePath != widget.clip.filePath) {
      _ensureWaveformLoaded();
    }
  }

  void _ensureWaveformLoaded() {
    if (AudioProbeService.getCachedWaveformPeaks(widget.clip.filePath) == null) {
      AudioProbeService.getWaveformPeaks(widget.clip.filePath).then((p) {
        if (p != null && mounted) setState(() {});
      });
    }
  }

  int _snapToNearest(int valueMs, {int thresholdMs = 150}) {
    if (!ref.read(snappingEnabledProvider)) {
      ref.read(activeSnapLineMsProvider.notifier).state = null;
      return valueMs;
    }
    final (snapped, line) = TimelineArrangementService.snapToTargets(
      targetMs: valueMs,
      targets: widget.snapPointsMs,
      pxPerSec: widget.pxPerSec,
      enabled: true,
    );
    ref.read(activeSnapLineMsProvider.notifier).state = line;
    return snapped;
  }

  void _selectThisClip() {
    SelectionHelper.selectAudioClip(ref, widget.clip.id);
  }

  @override
  Widget build(BuildContext context) {
    final clip = widget.clip;
    final selectedId = ref.watch(selectedAudioClipIdProvider);
    final selectedIds = ref.watch(selectedAudioClipIdsProvider);
    final isSelected = selectedId == clip.id || selectedIds.contains(clip.id);

    final left = (clip.startTimelineMs / 1000) * widget.pxPerSec;
    final width = max(50.0, (clip.durationMs / 1000) * widget.pxPerSec);
    final isHoveredOrSelected = _isHovered || isSelected;

    return Positioned(
      left: left,
      top: widget.topOffset,
      bottom: 0,
      width: width,
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // 1. Full-Clip Draggable Body
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _selectThisClip,
                onSecondaryTapUp: (details) => AssetContextMenus.showAudioClipMenu(
                  context: context,
                  ref: ref,
                  globalPosition: details.globalPosition,
                  clip: clip,
                ),
                onDoubleTap: () => showDialog(context: context, builder: (_) => AudioVolumeDialog(clip: clip)),
                onPanStart: (details) {
                  ref.read(projectProvider.notifier).recordSnapshot();
                  setState(() => _isDragging = true);
                  _dragStartGlobalX = details.globalPosition.dx;
                  _initialStartMs = clip.startTimelineMs;
                  _currentDragStartMs = clip.startTimelineMs;
                  _dragVerticalAccum = 0;
                  _dragWasDuplicate = false;
                  final isDup = HardwareKeyboard.instance.isShiftPressed;
                  final selIds = ref.read(selectedAudioClipIdsProvider);
                  final multi = selIds.length > 1 && selIds.contains(clip.id);
                  if (isDup) {
                    _dragWasDuplicate = true;
                    // Shift+drag duplicates first, then drags the copies
                    // while the originals stay in place (same as images).
                    final newIds = ref
                        .read(projectProvider.notifier)
                        .duplicateAudioClips(
                          multi ? selIds.toList() : [clip.id],
                          placeAfterOriginal: false,
                        );
                    final all = ref.read(projectProvider).effectiveAudioClips;
                    _multiAudioDragStarts = {
                      for (final a in all)
                        if (newIds.contains(a.id)) a.id: a.startTimelineMs,
                    };
                    if (newIds.isNotEmpty) {
                      SelectionHelper.selectAudioClip(ref, newIds.first);
                    }
                  } else if (multi) {
                    final all = ref.read(projectProvider).effectiveAudioClips;
                    _multiAudioDragStarts = {
                      for (final a in all)
                        if (selIds.contains(a.id)) a.id: a.startTimelineMs,
                    };
                  } else {
                    _multiAudioDragStarts = {clip.id: clip.startTimelineMs};
                    _selectThisClip();
                  }
                },
                onPanUpdate: (details) {
                  _dragVerticalAccum += details.delta.dy;
                  final deltaX = details.globalPosition.dx - _dragStartGlobalX;
                  final deltaMs = ((deltaX / widget.pxPerSec) * 1000).round();
                  int targetMs = max(0, _initialStartMs + deltaMs);
                  targetMs = _snapToNearest(targetMs, thresholdMs: 150);
                  if (targetMs != _currentDragStartMs) {
                    _currentDragStartMs = targetMs;
                    final appliedDelta = targetMs - _initialStartMs;
                    for (final entry in _multiAudioDragStarts.entries) {
                      ref.read(projectProvider.notifier).moveAudioClipStart(
                            entry.key,
                            max(0, entry.value + appliedDelta),
                            recordUndo: false,
                          );
                    }
                  }
                },
                onPanEnd: (_) {
                  setState(() => _isDragging = false);
                  ref.read(activeSnapLineMsProvider.notifier).state = null;
                  final ids = _multiAudioDragStarts.keys.toList();
                  if (ids.isEmpty) return;
                  final notifier = ref.read(projectProvider.notifier);
                  if (_dragWasDuplicate && _dragVerticalAccum.abs() > 48) {
                    // A Shift+drag that left the lane creates a new audio
                    // track for the copies.
                    final st = ref.read(projectProvider);
                    final n = st.effectiveTracks
                            .where((t) => t.type == TrackType.audio)
                            .length +
                        1;
                    final newTrackId = notifier.addTrack(
                      name: 'Audio Track $n',
                      type: TrackType.audio,
                      insertAfterTrackId: clip.trackId,
                    );
                    notifier.setAudioClipsTrack(ids, newTrackId);
                  } else if (_dragWasDuplicate) {
                    // A duplicate dropped back on the lane must never rest on
                    // top of another clip — settle it next to it.
                    notifier.resolveAudioOverlaps(ids);
                  }
                },
                onPanCancel: () {
                  setState(() => _isDragging = false);
                  ref.read(activeSnapLineMsProvider.notifier).state = null;
                },
                child: MouseRegion(
                  cursor: _isDragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                  child: Container(
                    margin: const EdgeInsets.only(right: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : (_isHovered ? AppColors.textPrimary.withValues(alpha: 0.38) : Theme.of(context).dividerColor),
                        width: isSelected ? 2.2 : 1.0,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.65),
                                blurRadius: 8,
                                spreadRadius: 1.5,
                              ),
                              const BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 2)),
                            ]
                          : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        // Waveform Canvas (real PCM peaks)
                        Positioned.fill(
                          child: Builder(
                            builder: (context) {
                              final peaks = AudioProbeService.getCachedWaveformPeaks(clip.filePath);
                              final wfColor = ref.watch(themeProvider.select((t) => t.waveformColor));
                              return Opacity(
                                opacity: isSelected ? 1.0 : 0.8,
                                child: ThemeGradientMask(role: 'waveform', child: CustomPaint(
                                  size: Size(width, 36),
                                  painter: _WaveformPainter(
                                    fileName: clip.fileName,
                                    peaks: peaks,
                                    fileStartOffsetMs: clip.fileStartOffsetMs,
                                    durationMs: clip.durationMs,
                                    volume: clip.volume,
                                    waveformColor: wfColor,
                                  ),
                                )),
                              );
                            },
                          ),
                        ),

                        // Audio Clip Badge & Info (wrapped in IgnorePointer so entire card responds to drag/click)
                        Positioned(
                          left: 12,
                          top: 6,
                          child: IgnorePointer(
                            ignoring: true,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Order badge
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: isSelected ? Theme.of(context).colorScheme.primary : AppColors.accentPurple,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ThemeGradientMask(role: 'text', child: Icon(Icons.music_note, size: 9, color: AppColors.textPrimary)),
                                      const SizedBox(width: 2),
                                      ThemeGradientMask(role: 'text', child: Text(
                                        '#${clip.orderIndex + 1}',
                                        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                      )),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  constraints: BoxConstraints(maxWidth: max(35.0, width - 95.0)),
                                  child: ThemeGradientMask(role: 'text', child: Text(
                                    clip.fileName,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                      color: isSelected ? AppColors.textPrimary : AppColors.textPrimary.withValues(alpha: 0.7),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  )),
                                ),
                                const SizedBox(width: 4),
                                // Volume Pill
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(3),
                                    border: Border.all(
                                      color: clip.volume == 0 ? AppColors.errorRed : Theme.of(context).colorScheme.primary,
                                      width: 0.5,
                                    ),
                                  ),
                                  child: ThemeGradientMask(role: 'error', child: Text(
                                    clip.volume == 0 ? 'MUTED' : '${(clip.volume * 100).round()}%',
                                    style: TextStyle(
                                      fontSize: 8,
                                      color: clip.volume == 0 ? AppColors.errorRed : Theme.of(context).colorScheme.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 2. Playhead Inline Split Cut Button (paused only to avoid per-frame waveform rebuilds)
            Consumer(
              builder: (context, ref, _) {
                final isPlaying = ref.watch(isPlayingProvider);
                if (isPlaying || width <= 40) return const SizedBox.shrink();
                final playheadMs = ref.watch(playheadPositionProvider);
                final canSplit = playheadMs > clip.startTimelineMs + 100 && playheadMs < clip.endTimelineMs - 100;
                final playheadOffset = ((playheadMs - clip.startTimelineMs) / 1000) * widget.pxPerSec;
                if (!canSplit || playheadOffset < 14 || playheadOffset > width - 14) {
                  return const SizedBox.shrink();
                }
                return Positioned(
                  left: playheadOffset - 9,
                  top: 9,
                  child: Tooltip(
                    message: 'Split Audio at Playhead (S)',
                    child: InkWell(
                      onTap: () => ref.read(projectProvider.notifier).splitAudioAtPlayhead(playheadMs),
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.clipBlueLight, width: 1.5),
                          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1))],
                        ),
                        child: Center(
                          child: ThemeGradientMask(role: 'clip', child: Icon(Icons.content_cut, size: 10, color: AppColors.clipBlueLight)),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),

            // 3. Left White Trim Handle (Trims Audio Start / Source Offset)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 14,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                onEnter: (_) => setState(() => _isLeftTrimHovered = true),
                onExit: (_) => setState(() => _isLeftTrimHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (details) {
                    _leftTrimStartGlobalX = details.globalPosition.dx;
                    _initialStartMs = clip.startTimelineMs;
                    _currentTrimStartMs = clip.startTimelineMs;
                    _selectThisClip();
                  },
                  onHorizontalDragUpdate: (details) {
                    final deltaX = details.globalPosition.dx - _leftTrimStartGlobalX;
                    final deltaMs = ((deltaX / widget.pxPerSec) * 1000).round();
                    int targetMs = _initialStartMs + deltaMs;
                    targetMs = _snapToNearest(targetMs, thresholdMs: 150);
                    if (targetMs != _currentTrimStartMs) {
                      _currentTrimStartMs = targetMs;
                      ref.read(projectProvider.notifier).trimAudioClipStart(clip.id, targetMs, recordUndo: false);
                    }
                  },
                  onHorizontalDragEnd: (_) {
                    ref.read(projectProvider.notifier).trimAudioClipStart(clip.id, _currentTrimStartMs, recordUndo: true);
                  },
                  child: Container(
                    width: 14,
                    color: _isLeftTrimHovered ? AppColors.textPrimary.withValues(alpha: 0.15) : Colors.transparent,
                    child: Center(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: (isHoveredOrSelected || _isLeftTrimHovered) ? 1.0 : 0.35,
                        child: Container(
                          width: 3,
                          height: 22,
                          decoration: BoxDecoration(
                            color: AppColors.textPrimary,
                            borderRadius: BorderRadius.circular(1.5),
                            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 2.5)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 4. Right White Trim Handle (Trims Audio End / Duration)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: 14,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                onEnter: (_) => setState(() => _isRightTrimHovered = true),
                onExit: (_) => setState(() => _isRightTrimHovered = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (details) {
                    _rightTrimStartGlobalX = details.globalPosition.dx;
                    _initialDurationMs = clip.durationMs;
                    _currentTrimEndDurMs = clip.durationMs;
                    _selectThisClip();
                  },
                  onHorizontalDragUpdate: (details) {
                    final deltaX = details.globalPosition.dx - _rightTrimStartGlobalX;
                    final deltaMs = ((deltaX / widget.pxPerSec) * 1000).round();
                    int targetDur = _initialDurationMs + deltaMs;
                    final targetEndMs = _snapToNearest(clip.startTimelineMs + targetDur, thresholdMs: 150);
                    targetDur = targetEndMs - clip.startTimelineMs;
                    if (targetDur != _currentTrimEndDurMs) {
                      _currentTrimEndDurMs = targetDur;
                      ref.read(projectProvider.notifier).trimAudioClipEnd(clip.id, targetDur, recordUndo: false);
                    }
                  },
                  onHorizontalDragEnd: (_) {
                    ref.read(projectProvider.notifier).trimAudioClipEnd(clip.id, _currentTrimEndDurMs, recordUndo: true);
                  },
                  child: Container(
                    width: 14,
                    color: _isRightTrimHovered ? AppColors.textPrimary.withValues(alpha: 0.15) : Colors.transparent,
                    child: Center(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: (isHoveredOrSelected || _isRightTrimHovered) ? 1.0 : 0.35,
                        child: Container(
                          width: 3,
                          height: 22,
                          decoration: BoxDecoration(
                            color: AppColors.textPrimary,
                            borderRadius: BorderRadius.circular(1.5),
                            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 2.5)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 5. Side Circular Action Button (Split / Audio Options on clip edge)
            if (isHoveredOrSelected)
              Positioned(
                right: -9,
                top: 9,
                child: _AudioSideSplitButton(clip: clip),
              ),
          ],
        ),
      ),
    );
  }
}

class _AudioSideSplitButton extends ConsumerWidget {
  final AudioClipItem clip;
  const _AudioSideSplitButton({required this.clip});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'Split / Audio Options',
      padding: EdgeInsets.zero,
      color: Theme.of(context).cardColor,
      offset: const Offset(0, 22),
      onSelected: (val) {
        final playheadMs = ref.read(playheadPositionProvider);
        if (val == 'split_playhead') {
          ref.read(projectProvider.notifier).splitAudioAtPlayhead(playheadMs);
        } else if (val == 'split_half') {
          ref.read(projectProvider.notifier).splitSpecificAudioClip(clip.id);
        } else if (val == 'volume') {
          showDialog(context: context, builder: (_) => AudioVolumeDialog(clip: clip));
        } else if (val == 'delete') {
          ref.read(projectProvider.notifier).deleteAudioClip(clip.id);
          ref.read(selectedAudioClipIdProvider.notifier).state = null;
        }
      },
      itemBuilder: (_) {
        final playheadMs = ref.read(playheadPositionProvider);
        final isPlayheadInside = playheadMs > clip.startTimelineMs + 100 && playheadMs < clip.endTimelineMs - 100;
        return [
          if (isPlayheadInside)
            PopupMenuItem(
              value: 'split_playhead',
              child: Row(
                children: [
                  ThemeGradientMask(role: 'button', child: Icon(Icons.content_cut, size: 14, color: Theme.of(context).colorScheme.primary)),
                  const SizedBox(width: 8),
                  ThemeGradientMask(role: 'text', child: Text('Split at Playhead (${TimeParser.formatStandard(playheadMs)})', style: TextStyle(fontSize: 11, color: AppColors.textPrimary, fontWeight: FontWeight.bold))),
                ],
              ),
            ),
        PopupMenuItem(
          value: 'split_half',
          child: Row(
            children: [
              ThemeGradientMask(role: 'clip', child: Icon(Icons.call_split, size: 14, color: AppColors.clipBlueLight)),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Split in Half (50/50)', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'volume',
          child: Row(
            children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.volume_up, size: 14, color: Theme.of(context).colorScheme.primary)),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Adjust Volume / Reduce Sound', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 14, color: AppColors.errorRed)),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'error', child: Text('Delete Audio Clip', style: TextStyle(fontSize: 11, color: AppColors.errorRed))),
            ],
          ),
        ),
      ];
      },
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.textPrimary, width: 1.5),
          boxShadow: const [
            BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1)),
          ],
        ),
        child: Center(
          child: ThemeGradientMask(role: 'text', child: Icon(Icons.content_cut, size: 10, color: AppColors.textPrimary)),
        ),
      ),
    );
  }
}

/// Renders spoken-word cues in a compact 20px strip directly above an audio clip
/// using a lightweight [CustomPainter] inside [RepaintBoundary] so even thousands
/// of words render smoothly with zero UI freezing.
class _AudioWordCuesBar extends ConsumerStatefulWidget {
  final AudioClipItem clip;
  final double pxPerSec;

  const _AudioWordCuesBar({
    super.key,
    required this.clip,
    required this.pxPerSec,
  });

  @override
  ConsumerState<_AudioWordCuesBar> createState() => _AudioWordCuesBarState();
}

class _AudioWordCuesBarState extends ConsumerState<_AudioWordCuesBar> {
  @override
  void initState() {
    super.initState();
    _ensurePeaksLoaded();
  }

  @override
  void didUpdateWidget(covariant _AudioWordCuesBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clip.filePath != widget.clip.filePath) {
      _ensurePeaksLoaded();
    }
  }

  void _ensurePeaksLoaded() {
    if (AudioProbeService.getCachedWaveformPeaks(widget.clip.filePath) == null) {
      AudioProbeService.getWaveformPeaks(widget.clip.filePath).then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final clip = widget.clip;
    final pxPerSec = widget.pxPerSec;
    final clipLeft = (clip.startTimelineMs / 1000.0) * pxPerSec;
    final clipWidth = max(50.0, (clip.durationMs / 1000.0) * pxPerSec);
    final wfColor = ref.watch(themeProvider.select((t) => t.waveformColor));
    final displayMode = ref.watch(audioWordCueDisplayModeProvider);
    final peaks = AudioProbeService.getCachedWaveformPeaks(clip.filePath);
    final visibleCues = OfflineTimestampService.filterWordCuesForDisplay(
      clip.wordCues,
      displayMode,
      waveformPeaks: peaks,
    );

    return Positioned(
      left: clipLeft,
      top: 0,
      height: 20,
      width: clipWidth,
      child: Builder(
        builder: (context) => RepaintBoundary(
          child: ThemeGradientMask(role: 'waveform', child: CustomPaint(
            size: Size(clipWidth, 20),
            painter: _WordCuesPainter(
              wordCues: visibleCues,
              fileStartOffsetMs: clip.fileStartOffsetMs,
              durationMs: clip.durationMs,
              pxPerSec: pxPerSec,
              accentColor: wfColor,
              bgColor: Theme.of(context).cardColor,
            ),
          )),
        ),
      ),
    );
  }
}

class _WordCuesPainter extends CustomPainter {
  final List<AudioWordCue> wordCues;
  final int fileStartOffsetMs;
  final int durationMs;
  final double pxPerSec;
  final Color accentColor;
  final Color bgColor;

  _WordCuesPainter({
    required this.wordCues,
    required this.fileStartOffsetMs,
    required this.durationMs,
    required this.pxPerSec,
    Color? accentColor,
    Color? bgColor,
  })  : accentColor = accentColor ?? AppColors.waveform,
        bgColor = bgColor ?? AppColors.surface;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()..color = bgColor.withValues(alpha: 0.88);
    final borderPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(3));
    canvas.drawRRect(rrect, bgPaint);
    canvas.drawRRect(rrect, borderPaint);

    canvas.save();
    canvas.clipRRect(rrect);

    final tickPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.75)
      ..strokeWidth = 1.2;

    final srcStart = fileStartOffsetMs;
    final srcEnd = srcStart + durationMs;
    double nextFreeX = 0.0;

    for (final cue in wordCues) {
      if (cue.endMs <= srcStart) continue;
      if (cue.startMs >= srcEnd) break;
      final relStartMs = max(0, cue.startMs - srcStart);
      final x = (relStartMs / 1000.0) * pxPerSec;
      if (x >= size.width - 4) break;

      // Only skip if the tick position itself is obscured by the previous word's
      // text. At low zoom the gap between words may be smaller than their rendered
      // text, so we always draw the tick and clamp the word label to the remaining
      // space rather than dropping the word entirely.
      final availWidth = max(4.0, (nextFreeX > x) ? size.width - nextFreeX - 2 : size.width - x - 4);

      final tp = TextPainter(
        text: TextSpan(
          text: cue.text,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
            height: 1.1,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: availWidth);

      // Always draw the tick mark so position is always visible.
      canvas.drawLine(Offset(x, 3), Offset(x, size.height - 3), tickPaint);

      // Draw the label only if there's at least 10px of horizontal space
      // starting at the later of x+3 or nextFreeX.
      final labelX = max(x + 3, nextFreeX);
      if (labelX < size.width - 6 && tp.width > 0) {
        tp.paint(canvas, Offset(labelX, (size.height - tp.height) / 2));
      }
      // Advance cursor: tick is 1px + 3px gap, label needs tp.width + 3px gap.
      nextFreeX = labelX + tp.width + 3.0;
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WordCuesPainter oldDelegate) {
    return oldDelegate.wordCues != wordCues ||
        oldDelegate.fileStartOffsetMs != fileStartOffsetMs ||
        oldDelegate.durationMs != durationMs ||
        oldDelegate.pxPerSec != pxPerSec ||
        oldDelegate.accentColor != accentColor;
  }
}

