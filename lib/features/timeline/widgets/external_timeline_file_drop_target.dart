import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/natural_sort.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/project_provider.dart';
import '../../../services/audio_probe_service.dart';

/// Accepts files dragged directly from the desktop file manager onto the
/// timeline. Files are routed by type: images and videos land on media tracks,
/// audio lands on audio tracks. The hovered track is used when it accepts the
/// type; otherwise the first track of the right kind is used, so a drop
/// anywhere on the timeline works.
enum ExternalTimelineDropKind { media, audio, any }

class ExternalTimelineFileDropTarget extends ConsumerStatefulWidget {
  final Widget child;
  final String trackId;
  final double pixelsPerSecond;
  final double contentWidth;
  final ExternalTimelineDropKind kind;

  const ExternalTimelineFileDropTarget({
    super.key,
    required this.child,
    this.trackId = '',
    required this.pixelsPerSecond,
    required this.contentWidth,
    required this.kind,
  });

  @override
  ConsumerState<ExternalTimelineFileDropTarget> createState() =>
      _ExternalTimelineFileDropTargetState();
}

class _ExternalTimelineFileDropTargetState
    extends ConsumerState<ExternalTimelineFileDropTarget> {
  bool _dragging = false;
  Offset? _localPosition;
  Timer? _dragHeartbeat;

  /// Keeps the drag highlight alive while the OS keeps reporting drag
  /// updates and auto-clears it when the drag stops reporting (a dropped or
  /// cancelled drag that never fired an exit event) so the overlay can never
  /// stay stuck.
  void _markDragging(Offset localPosition) {
    _dragHeartbeat?.cancel();
    _dragHeartbeat = Timer(const Duration(milliseconds: 600), () {
      if (mounted && _dragging) {
        setState(() {
          _dragging = false;
          _localPosition = null;
        });
      }
    });
    setState(() {
      _dragging = true;
      _localPosition = localPosition;
    });
  }

  void _clearDragging() {
    _dragHeartbeat?.cancel();
    setState(() {
      _dragging = false;
      _localPosition = null;
    });
  }

  @override
  void dispose() {
    _dragHeartbeat?.cancel();
    super.dispose();
  }

  bool _isSupportedPath(String path) {
    final extension = p.extension(path).toLowerCase().replaceFirst('.', '');
    return AppConstants.supportedImageExtensions.contains(extension) ||
        AppConstants.supportedVideoExtensions.contains(extension) ||
        AppConstants.supportedAudioExtensions.contains(extension);
  }

  List<String> _collectSupportedPaths(List<DropItem> items) {
    final paths = <String>[];
    for (final item in items) {
      final path = item.path;
      try {
        if (FileSystemEntity.typeSync(path) == FileSystemEntityType.directory) {
          final nested =
              Directory(path)
                  .listSync(recursive: true, followLinks: false)
                  .whereType<File>()
                  .map((file) => file.path)
                  .where(_isSupportedPath)
                  .toList()
                ..sort(
                  (a, b) => NaturalSort.compare(p.basename(a), p.basename(b)),
                );
          paths.addAll(nested);
        } else if (FileSystemEntity.typeSync(path) ==
                FileSystemEntityType.file &&
            _isSupportedPath(path)) {
          paths.add(path);
        }
      } on FileSystemException {
        // Ignore inaccessible files/directories and continue with the rest.
      }
    }
    return paths;
  }

  int _dropTimeMs(Offset localPosition) {
    if (widget.pixelsPerSecond <= 0) return 0;
    final dx = localPosition.dx.clamp(0.0, widget.contentWidth);
    return ((dx / widget.pixelsPerSecond) * 1000).round();
  }

  Future<void> _handleDrop(DropDoneDetails details) async {
    if (!mounted) return;
    _clearDragging();

    final paths = _collectSupportedPaths(details.files);
    final dropTimeMs = _dropTimeMs(details.localPosition);
    if (paths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Drop supported image, video or audio files onto the timeline.',
          ),
        ),
      );
      return;
    }

    // Route each file by its own type: the hovered track when it accepts that
    // type, otherwise the first track of the right kind.
    final project = ref.read(projectProvider);
    String? mediaTrackId =
        widget.kind == ExternalTimelineDropKind.media ? widget.trackId : null;
    String? audioTrackId =
        widget.kind == ExternalTimelineDropKind.audio ? widget.trackId : null;
    for (final tr in project.effectiveTracks) {
      if (mediaTrackId == null && tr.isVideoOrBg) mediaTrackId = tr.id;
      if (audioTrackId == null && tr.type == TrackType.audio) {
        audioTrackId = tr.id;
      }
    }

    final mediaPaths = <String>[];
    final audioPaths = <String>[];
    for (final path in paths) {
      final ext = p.extension(path).toLowerCase().replaceFirst('.', '');
      if (AppConstants.supportedAudioExtensions.contains(ext)) {
        audioPaths.add(path);
      } else {
        mediaPaths.add(path);
      }
    }

    if (mediaPaths.isNotEmpty && mediaTrackId != null) {
      ref
          .read(projectProvider.notifier)
          .addImages(mediaPaths, trackId: mediaTrackId, insertAtMs: dropTimeMs);
    }

    var addedAudio = 0;
    if (audioPaths.isNotEmpty) {
      if (audioTrackId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Create an audio track before dropping audio files.'),
          ),
        );
      } else {
        var cursorMs = dropTimeMs;
        for (final path in audioPaths) {
          final durationMs = await AudioProbeService.getAudioDurationMs(path);
          if (!mounted) return;
          if (durationMs <= 0) continue;
          ref
              .read(projectProvider.notifier)
              .addAudioClip(
                path,
                p.basename(path),
                durationMs,
                customStartMs: cursorMs,
                trackId: audioTrackId,
              );
          cursorMs += durationMs;
          addedAudio++;
        }
        if (addedAudio == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not read duration for the dropped audio files.',
              ),
            ),
          );
          return;
        }
      }
    }

    if (mounted && (mediaPaths.isNotEmpty || addedAudio > 0)) {
      final count = mediaPaths.length + addedAudio;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added $count file${count == 1 ? '' : 's'} at ${_formatTime(dropTimeMs)}',
          ),
        ),
      );
    }
  }

  String _formatTime(int ms) {
    final totalSeconds = ms ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    final centiseconds = (ms % 1000) ~/ 10;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}.${centiseconds.toString().padLeft(2, '0')}';
  }

  String get _dragLabel => switch (widget.kind) {
    ExternalTimelineDropKind.audio => 'Drop audio files here',
    ExternalTimelineDropKind.media => 'Drop images or videos here',
    ExternalTimelineDropKind.any => 'Drop images, videos or audio here',
  };

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return DropTarget(
      onDragEntered: (details) => _markDragging(details.localPosition),
      onDragUpdated: (details) => _markDragging(details.localPosition),
      onDragExited: (_) => _clearDragging(),
      onDragDone: _handleDrop,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          widget.child,
          if (_dragging)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    border: Border.all(color: accent, width: 2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).cardColor.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _localPosition == null
                            ? _dragLabel
                            : '$_dragLabel · ${_formatTime(_dropTimeMs(_localPosition!))}',
                        style: TextStyle(
                          color: Theme.of(context).textTheme.bodyMedium?.color,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
