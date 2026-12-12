import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/natural_sort.dart';
import '../../../providers/project_provider.dart';
import '../../../services/audio_probe_service.dart';

/// Accepts files dragged directly from the desktop file manager onto one
/// compatible timeline track. Image/video files share media tracks; audio files
/// are accepted only by audio tracks.
enum ExternalTimelineDropKind { media, audio }

class ExternalTimelineFileDropTarget extends ConsumerStatefulWidget {
  final Widget child;
  final String trackId;
  final double pixelsPerSecond;
  final double contentWidth;
  final ExternalTimelineDropKind kind;

  const ExternalTimelineFileDropTarget({
    super.key,
    required this.child,
    required this.trackId,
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

  bool _isSupportedPath(String path) {
    final extension = p.extension(path).toLowerCase().replaceFirst('.', '');
    if (widget.kind == ExternalTimelineDropKind.audio) {
      return AppConstants.supportedAudioExtensions.contains(extension);
    }
    return AppConstants.supportedImageExtensions.contains(extension) ||
        AppConstants.supportedVideoExtensions.contains(extension);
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
    setState(() {
      _dragging = false;
      _localPosition = null;
    });

    final paths = _collectSupportedPaths(details.files);
    final dropTimeMs = _dropTimeMs(details.localPosition);
    if (paths.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.kind == ExternalTimelineDropKind.audio
                ? 'Drop supported audio files onto an audio track.'
                : 'Drop supported image or video files onto a media track.',
          ),
        ),
      );
      return;
    }

    if (widget.kind == ExternalTimelineDropKind.media) {
      ref
          .read(projectProvider.notifier)
          .addImages(paths, trackId: widget.trackId, insertAtMs: dropTimeMs);
    } else {
      var cursorMs = dropTimeMs;
      var addedCount = 0;
      for (final path in paths) {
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
              trackId: widget.trackId,
            );
        cursorMs += durationMs;
        addedCount++;
      }
      if (addedCount == 0) {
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

    if (mounted) {
      final count = paths.length;
      final noun = widget.kind == ExternalTimelineDropKind.audio
          ? 'audio file${count == 1 ? '' : 's'}'
          : 'media file${count == 1 ? '' : 's'}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added $count $noun at ${_formatTime(dropTimeMs)}'),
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

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final label = widget.kind == ExternalTimelineDropKind.audio
        ? 'Drop audio files here'
        : 'Drop images or videos here';
    return DropTarget(
      onDragEntered: (details) => setState(() {
        _dragging = true;
        _localPosition = details.localPosition;
      }),
      onDragUpdated: (details) => setState(() {
        _dragging = true;
        _localPosition = details.localPosition;
      }),
      onDragExited: (_) => setState(() {
        _dragging = false;
        _localPosition = null;
      }),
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
                            ? label
                            : '$label · ${_formatTime(_dropTimeMs(_localPosition!))}',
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
