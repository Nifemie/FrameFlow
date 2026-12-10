import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/asset_bin_item.dart';
import '../../../models/project.dart';
import '../../../providers/asset_bin_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/video_metadata_service.dart';
import '../../../services/video_playback_engine.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

/// Viewport preview shown when an asset is selected in the Assets Window.
/// For images, displays the image inside the project frame.
/// For videos, displays a live video preview with an interactive Range
/// visualizer to set In/Out trim bounds before adding to the timeline.
class AssetBinPreview extends ConsumerStatefulWidget {
  final AssetBinItem item;
  final VideoAspectRatio aspectRatio;

  const AssetBinPreview({
    super.key,
    required this.item,
    required this.aspectRatio,
  });

  @override
  ConsumerState<AssetBinPreview> createState() => _AssetBinPreviewState();
}

class _AssetBinPreviewState extends ConsumerState<AssetBinPreview> {
  Player? _player;
  VideoController? _controller;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<bool>? _playSub;
  bool _isPlaying = false;
  int _currentPosMs = 0;
  late final TextEditingController _startCtrl = TextEditingController();
  late final TextEditingController _endCtrl = TextEditingController();
  late final FocusNode _startFocus = FocusNode();
  late final FocusNode _endFocus = FocusNode();

  int get _totalMs =>
      (widget.item.sourceDurationMs != null && widget.item.sourceDurationMs! > 200)
          ? widget.item.sourceDurationMs!
          : 10000;

  int get _startMs => widget.item.sourceStartOffsetMs.clamp(0, _totalMs - 200);

  int get _endMs => (widget.item.customEndOffsetMs ?? _totalMs).clamp(_startMs + 200, _totalMs);

  void _syncRangeControllers() {
    if (!_startFocus.hasFocus) {
      _startCtrl.text = TimeParser.formatStandard(_startMs);
    }
    if (!_endFocus.hasFocus) {
      _endCtrl.text = TimeParser.formatStandard(_endMs);
    }
  }

  @override
  void initState() {
    super.initState();
    _syncRangeControllers();
    _startFocus.addListener(() {
      if (!_startFocus.hasFocus) _commitStart(_startCtrl.text);
    });
    _endFocus.addListener(() {
      if (!_endFocus.hasFocus) _commitEnd(_endCtrl.text);
    });
    _initMedia();
  }

  @override
  void didUpdateWidget(covariant AssetBinPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.filePath != widget.item.filePath) {
      _disposePlayer();
      _syncRangeControllers();
      _initMedia();
    } else if (oldWidget.item.sourceStartOffsetMs != widget.item.sourceStartOffsetMs ||
        oldWidget.item.customEndOffsetMs != widget.item.customEndOffsetMs) {
      _syncRangeControllers();
    }
  }

  Future<void> _initMedia() async {
    _currentPosMs = widget.item.sourceStartOffsetMs;
    if ((!widget.item.isVideo && !widget.item.isAudio) || VideoPlaybackEngine.isTestEnvironment) return;

    if (widget.item.isVideo) {
      VideoMetadataService.getThumbnailPath(widget.item.filePath).then((t) {
        if (t != null && mounted) setState(() {});
      });
    }

    try {
      final player = Player();
      final controller = widget.item.isVideo ? VideoController(player) : null;
      _player = player;
      _controller = controller;

      _posSub = player.stream.position.listen((pos) {
        if (!mounted) return;
        final ms = pos.inMilliseconds;
        final startMs = _startMs;
        final outMs = _endMs;
        if (_isPlaying) {
          if (ms < startMs - 80) {
            player.seek(Duration(milliseconds: startMs));
          } else if (ms >= outMs) {
            player.pause();
            player.seek(Duration(milliseconds: startMs));
            setState(() => _currentPosMs = startMs);
            return;
          }
        }
        setState(() => _currentPosMs = ms);
      });

      _playSub = player.stream.playing.listen((playing) {
        if (mounted) setState(() => _isPlaying = playing);
      });

      await player.open(Media(widget.item.filePath), play: false);
      if (!mounted || _player != player) {
        await player.dispose();
        return;
      }
      if (widget.item.sourceStartOffsetMs > 0) {
        await player.seek(Duration(milliseconds: widget.item.sourceStartOffsetMs));
      }
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('AssetBinPreview._initMedia error: $e');
    }
  }

  void _disposePlayer() {
    _posSub?.cancel();
    _playSub?.cancel();
    _posSub = null;
    _playSub = null;
    _player?.dispose();
    _player = null;
    _controller = null;
    _isPlaying = false;
  }

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    _startFocus.dispose();
    _endFocus.dispose();
    _disposePlayer();
    super.dispose();
  }

  void _commitStart(String text) {
    final parsed = TimeParser.parseToMs(text);
    if (parsed == null) {
      _startCtrl.text = TimeParser.formatStandard(_startMs);
      return;
    }
    final clamped = parsed.clamp(0, _endMs - 200);
    ref.read(assetBinProvider.notifier).setVideoTrim(widget.item.id, clamped, _endMs);
    _startCtrl.text = TimeParser.formatStandard(clamped);
    _currentPosMs = clamped;
    _player?.seek(Duration(milliseconds: clamped));
  }

  void _commitEnd(String text) {
    final parsed = TimeParser.parseToMs(text);
    if (parsed == null) {
      _endCtrl.text = TimeParser.formatStandard(_endMs);
      return;
    }
    final clamped = parsed.clamp(_startMs + 200, _totalMs);
    ref.read(assetBinProvider.notifier).setVideoTrim(widget.item.id, _startMs, clamped);
    _endCtrl.text = TimeParser.formatStandard(clamped);
    if (_currentPosMs >= clamped || _currentPosMs < _startMs) {
      if (_isPlaying) _player?.pause();
      _currentPosMs = _startMs;
      _player?.seek(Duration(milliseconds: _startMs));
    }
  }

  void _togglePlay() async {
    final player = _player;
    if (player == null) return;
    if (_isPlaying) {
      await player.pause();
    } else {
      final startMs = _startMs;
      final outMs = _endMs;
      if (_currentPosMs < startMs || _currentPosMs >= outMs - 50) {
        _currentPosMs = startMs;
        await player.seek(Duration(milliseconds: startMs));
      }
      await player.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = ref.watch(themeProvider);
    final rangeColor = theme.rangeColor;

    final totalMs = (item.sourceDurationMs != null && item.sourceDurationMs! > 200)
        ? item.sourceDurationMs!
        : 10000;
    final startMs = item.sourceStartOffsetMs.clamp(0, totalMs - 200);
    final endMs = (item.customEndOffsetMs ?? totalMs).clamp(startMs + 200, totalMs);

    return Column(
      children: [
        // Top preview banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: rangeColor.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              theme.iconWithGradient('assetPreview', ThemeGradientMask(iconId: 'assetPreview', child: Icon(
                item.isAudio
                    ? Icons.music_note
                    : (item.isVideo ? Icons.videocam_outlined : Icons.image_outlined),
                size: 14,
                color: theme.iconColor('assetPreview', rangeColor),
              ))),
              const SizedBox(width: 6),
              Flexible(
                child: ThemeGradientMask(role: 'text', child: Text(
                  'ASSET PREVIEW • #${item.orderIndex + 1} ${item.displayName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: theme.textColor,
                  ),
                )),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'Close Asset Preview',
                child: InkWell(
                  onTap: () {
                    ref.read(previewedAssetBinIdProvider.notifier).state = null;
                    ref.read(selectedAssetBinIdsProvider.notifier).state = {};
                  },
                  child: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.close, size: 15, color: AppColors.textSecondary)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Preview Canvas — explicitly sized to fill available space while keeping aspect ratio
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth.isFinite ? constraints.maxWidth : 640.0;
              final maxH = constraints.maxHeight.isFinite ? constraints.maxHeight : 360.0;
              final ratio = widget.aspectRatio.ratioValue;
              double w = maxW;
              double h = w / ratio;
              if (h > maxH) {
                h = maxH;
                w = h * ratio;
              }
              return Center(
                child: SizedBox(
                  width: w,
                  height: h,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black,
                      border: Border.all(color: rangeColor.withValues(alpha: 0.6), width: 1.5),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: item.isAudio
                        ? _buildAudioPreview(item, rangeColor)
                        : (item.isVideo
                            ? _buildVideoPreview(item)
                            : Image.file(
                                File(item.filePath),
                                fit: BoxFit.contain,
                                width: w,
                                height: h,
                                errorBuilder: (_, _, _) => Center(
                                  child: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.broken_image, size: 36, color: AppColors.textMuted)),
                                ),
                              )),
                  ),
                ),
              );
            },
          ),
        ),
        // Video / Audio Range Visualizer
        if (item.isVideo || item.isAudio) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: rangeColor.withValues(alpha: 0.45)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Tooltip(
                      message: 'Drag range handles to set video In / Out before adding to timeline',
                      child: theme.iconWithGradient('rangeTimestamp', ThemeGradientMask(iconId: 'rangeTimestamp', child: Icon(
                        Icons.linear_scale,
                        size: 16,
                        color: theme.iconColor('rangeTimestamp', rangeColor),
                      ))),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'In / Out',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: rangeColor),
                    ),
                    const SizedBox(width: 8),
                    _buildTimeField(
                      controller: _startCtrl,
                      focusNode: _startFocus,
                      maxMs: _endMs - 200,
                      accent: rangeColor,
                      tooltip: 'Start time (MM:SS.ms or seconds, Up/Down arrows step)',
                      onSubmit: _commitStart,
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: ThemeGradientMask(role: 'text', child: Text('→', style: TextStyle(fontSize: 11, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                    ),
                    _buildTimeField(
                      controller: _endCtrl,
                      focusNode: _endFocus,
                      minMs: _startMs + 200,
                      maxMs: _totalMs,
                      accent: rangeColor,
                      tooltip: 'End time (MM:SS.ms or seconds, Up/Down arrows step)',
                      onSubmit: _commitEnd,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ThemeGradientMask(role: 'secondaryText', child: Text(
                        '(${((endMs - startMs) / 1000.0).toStringAsFixed(1)}s)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Consolas', fontSize: 10.5, color: theme.secondaryTextColor),
                      )),
                    ),
                    IconButton(
                      icon: Icon(
                        _isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                        size: 22,
                        color: rangeColor,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      tooltip: _isPlaying ? 'Pause Preview' : 'Play Selected Range',
                      onPressed: _togglePlay,
                    ),
                  ],
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: rangeColor,
                    inactiveTrackColor: Theme.of(context).dividerColor,
                    thumbColor: rangeColor,
                    overlayColor: rangeColor.withValues(alpha: 0.2),
                    rangeThumbShape: const RoundRangeSliderThumbShape(enabledThumbRadius: 7),
                    trackHeight: 4,
                  ),
                  child: RangeSlider(
                    values: RangeValues(startMs.toDouble(), endMs.toDouble()),
                    min: 0,
                    max: totalMs.toDouble(),
                    onChanged: (vals) {
                      final newStart = vals.start.round();
                      final newEnd = vals.end.round();
                      if (newEnd <= newStart + 200) return;
                      ref.read(assetBinProvider.notifier).setVideoTrim(item.id, newStart, newEnd);
                      final seekTarget = (newStart != startMs) ? newStart : newEnd;
                      _player?.seek(Duration(milliseconds: seekTarget));
                    },
                  ),
                ),
                Builder(
                  builder: (context) {
                    final clampedPos = _currentPosMs.clamp(startMs, endMs);
                    final elapsedMs = clampedPos - startMs;
                    final rangeDurMs = endMs - startMs;
                    final remainingMs = endMs - clampedPos;
                    return Row(
                      children: [
                        Text(
                          TimeParser.formatStandard(elapsedMs),
                          style: TextStyle(fontFamily: 'Consolas', fontSize: 10, fontWeight: FontWeight.bold, color: rangeColor),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              activeTrackColor: theme.buttonColor,
                              inactiveTrackColor: Theme.of(context).dividerColor,
                              thumbColor: theme.buttonColor,
                              overlayColor: theme.buttonColor.withValues(alpha: 0.2),
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                              trackHeight: 2.5,
                            ),
                            child: Slider(
                              value: clampedPos.toDouble(),
                              min: startMs.toDouble(),
                              max: endMs.toDouble(),
                              onChanged: (v) {
                                final ms = v.round();
                                setState(() => _currentPosMs = ms);
                                _player?.seek(Duration(milliseconds: ms));
                              },
                            ),
                          ),
                        ),
                        ThemeGradientMask(role: 'secondaryText', child: Text(
                          '${TimeParser.formatStandard(rangeDurMs)} • -${(remainingMs / 1000.0).toStringAsFixed(1)}s left',
                          style: TextStyle(fontFamily: 'Consolas', fontSize: 10, color: theme.secondaryTextColor),
                        )),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAudioPreview(AssetBinItem item, Color rangeColor) {
    return GestureDetector(
      onTap: _togglePlay,
      child: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: rangeColor.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                  border: Border.all(color: rangeColor.withValues(alpha: 0.6), width: 2),
                ),
                child: Icon(
                  _isPlaying ? Icons.graphic_eq : Icons.music_note_rounded,
                  size: 44,
                  color: rangeColor,
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ThemeGradientMask(role: 'text', child: Text(
                  item.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                )),
              ),
              const SizedBox(height: 4),
              ThemeGradientMask(role: 'secondaryText', child: Text(
                _isPlaying ? 'Playing Audio Range (Click to Pause)' : 'Audio Asset (Click to Play Range)',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideoPreview(AssetBinItem item) {
    final thumbPath = VideoMetadataService.getCachedThumbnail(item.filePath);
    final fallback = (thumbPath != null && File(thumbPath).existsSync())
        ? Image.file(File(thumbPath), fit: BoxFit.contain)
        : Center(
            child: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.movie_creation_outlined, size: 40, color: AppColors.textMuted)),
          );

    if (VideoPlaybackEngine.isTestEnvironment || _controller == null) {
      return fallback;
    }

    return ValueListenableBuilder<int?>(
      valueListenable: _controller!.id,
      builder: (_, textureId, _) {
        if (textureId == null) return fallback;
        return Stack(
          fit: StackFit.expand,
          children: [
            fallback,
            Video(
              key: ValueKey('bin_preview_${item.id}'),
              controller: _controller!,
              fit: BoxFit.contain,
              fill: Colors.transparent,
              controls: NoVideoControls,
            ),
          ],
        );
      },
    );
  }

  Widget _buildTimeField({
    required TextEditingController controller,
    required FocusNode focusNode,
    int minMs = 0,
    required int maxMs,
    required Color accent,
    required String tooltip,
    required ValueChanged<String> onSubmit,
  }) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 70,
        height: 24,
        child: ArrowStepWrapper(
          controller: controller,
          isTimestamp: true,
          minValue: minMs.toDouble(),
          maxValue: maxMs.toDouble(),
          onStepApplied: onSubmit,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Consolas', fontSize: 11, color: AppColors.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              filled: true,
              fillColor: Theme.of(context).scaffoldBackgroundColor,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: BorderSide(color: Theme.of(context).dividerColor, width: 0.8),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(4),
                borderSide: BorderSide(color: accent, width: 1.2),
              ),
            ),
            onSubmitted: onSubmit,
          ),
        ),
      ),
    );
  }
}
