import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/time_parser.dart';
import '../features/timestamps/services/csv_service.dart';
import '../models/asset_animation.dart';
import '../models/asset_bin_item.dart';
import '../models/asset_transform.dart';
import '../models/audio_clip_item.dart';
import '../models/image_item.dart';
import '../models/project.dart';
import '../models/text_overlay_item.dart';
import '../models/timeline_gap.dart';
import '../models/timeline_marker.dart';
import '../models/timeline_track_item.dart';
import '../models/voice_over.dart';
import '../services/alignment_service.dart';
import '../services/asset_animation_service.dart';
import '../services/animation_randomisation_engine.dart';
import '../services/audio_editing_service.dart';
import '../services/audio_probe_service.dart';
import '../services/caption_presets_library.dart';
import '../services/clip_editing_service.dart';
import '../services/text_editing_service.dart';
import '../services/timeline_arrangement_service.dart';
import '../services/timing_engine.dart';
import '../services/undo_redo_manager.dart';
import '../services/video_metadata_service.dart';
import '../models/gradient_spec.dart';

class ProjectNotifier extends StateNotifier<Project> {
  static const _uuid = Uuid();
  final UndoRedoManager _undoRedo = UndoRedoManager();

  ProjectNotifier() : super(Project(id: _uuid.v4(), name: 'Untitled Project'));

  bool get canUndo => _undoRedo.canUndo;
  bool get canRedo => _undoRedo.canRedo;
  bool undo() { final p = _undoRedo.undo(state); if (p != null) { state = p; return true; } return false; }
  bool redo() { final n = _undoRedo.redo(state); if (n != null) { state = n; return true; } return false; }
  void setProjectName(String name) { _undoRedo.recordSnapshot(state); state = state.copyWith(name: name); }

  /// Replaces the underlying media file of a timeline clip while keeping its
  /// timeline slot (start/end/duration), track, transform, and animations.
  void replaceImageMedia(
    String imageId, {
    required String newFilePath,
    String? newDisplayName,
    int sourceStartOffsetMs = 0,
    int? sourceDurationMs,
  }) {
    _undoRedo.recordSnapshot(state);
    final displayName = newDisplayName ?? p.basename(newFilePath);
    final isVideo = AppConstants.supportedVideoExtensions.contains(
      p.extension(newFilePath).toLowerCase().replaceAll('.', ''),
    );
    state = state.copyWith(
      images: state.images.map((img) {
        if (img.id != imageId) return img;
        return img.copyWith(
          filePath: newFilePath,
          displayName: displayName,
          sourceStartOffsetMs: sourceStartOffsetMs,
          sourceDurationMs: sourceDurationMs,
        );
      }).toList(),
    );
    if (sourceDurationMs == null && isVideo) {
      AudioProbeService.getAudioDurationMs(newFilePath).then((dur) {
        if (dur > 0 && mounted) {
          state = state.copyWith(
            images: state.images
                .map((i) => i.id == imageId ? i.copyWith(sourceDurationMs: dur) : i)
                .toList(),
          );
        }
      });
    }
  }

  /// Replaces the underlying audio file of a timeline audio clip while keeping
  /// its timeline start position.
  void replaceAudioMedia(
    String audioId, {
    required String newFilePath,
    required String newFileName,
    required int newSourceDurationMs,
  }) {
    _undoRedo.recordSnapshot(state);
    final updated = state.effectiveAudioClips.map((c) {
      if (c.id != audioId) return c;
      final clampedDur = c.durationMs.clamp(200, newSourceDurationMs > 200 ? newSourceDurationMs : c.durationMs);
      return c.copyWith(
        filePath: newFilePath,
        fileName: newFileName,
        fileStartOffsetMs: 0,
        durationMs: clampedDur,
        sourceDurationMs: newSourceDurationMs,
        wordCues: const [],
        transcriptScript: '',
      );
    }).toList();
    state = state.copyWith(audioClips: updated);
  }

  /// Imports one or more [AssetBinItem]s (preserving pre-import video trim, custom names,
  /// and optional bulk timestamps) onto [trackId] at [insertAtMs] (or appended if null).
  void addAssetBinItems(
    List<AssetBinItem> assets, {
    String trackId = 'track_v1',
    int? insertAtMs,
    List<String>? timestamps,
  }) {
    if (assets.isEmpty) return;
    _undoRedo.recordSnapshot(state);

    final trackClips = state.images.where((i) => i.trackId == trackId).toList()
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    final otherClips = state.images.where((i) => i.trackId != trackId).toList();

    final newItems = <ImageItem>[];
    int cursorMs = insertAtMs?.clamp(0, 36000000) ??
        (trackClips.isEmpty ? 0 : trackClips.last.endMs);

    for (final asset in assets) {
      final dur = asset.trimmedDurationMs ?? TimingEngine.defaultImageDurationMs;
      final endMs = cursorMs + dur;
      newItems.add(ImageItem(
        id: _uuid.v4(),
        filePath: asset.filePath,
        displayName: asset.displayName,
        orderIndex: 0,
        trackId: trackId,
        startMs: cursorMs,
        endMs: endMs,
        durationMs: dur,
        sourceStartOffsetMs: asset.sourceStartOffsetMs,
        sourceDurationMs: asset.sourceDurationMs ?? asset.customEndOffsetMs,
        userStartTimestampInput: insertAtMs != null ? (cursorMs / 1000.0).toStringAsFixed(2) : null,
        userEndTimestampInput: (insertAtMs != null || asset.hasTrim)
            ? (endMs / 1000.0).toStringAsFixed(2)
            : null,
      ));
      cursorMs = endMs;
    }

    final combined = [...trackClips, ...newItems]
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    final reindexed = <ImageItem>[];
    for (int i = 0; i < combined.length; i++) {
      reindexed.add(combined[i].copyWith(orderIndex: i));
    }

    state = state.copyWith(
      images: TimingEngine.calculateSequence(
        images: [...otherClips, ...reindexed],
        voiceOverDurationMs: state.voiceOver?.durationMs,
        snapFinalImageToAudio: false,
      ),
    );

    if (timestamps != null && timestamps.isNotEmpty) {
      // Apply timestamps specifically to the newly added items if they were appended/placed
      final addedIds = newItems.map((e) => e.id).toSet();
      final updated = List<ImageItem>.from(state.images);
      int tsIdx = 0;
      for (int i = 0; i < updated.length && tsIdx < timestamps.length; i++) {
        if (!addedIds.contains(updated[i].id)) continue;
        final stamp = timestamps[tsIdx++];
        final range = CsvService.splitRange(stamp);
        if (range != null) {
          updated[i] = updated[i].copyWith(
            userStartTimestampInput: range[0],
            userEndTimestampInput: range[1],
          );
        } else {
          updated[i] = updated[i].copyWith(userEndTimestampInput: stamp);
        }
      }
      state = state.copyWith(
        images: TimingEngine.calculateSequence(
          images: updated,
          voiceOverDurationMs: state.voiceOver?.durationMs,
          snapFinalImageToAudio: false,
        ),
      );
    }
  }

  void addImages(List<String> paths, {String trackId = 'track_v1', int? insertAtMs}) {
    if (paths.isEmpty) return;
    _undoRedo.recordSnapshot(state);

    final trackClips = state.images.where((i) => i.trackId == trackId).toList()
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    final otherClips = state.images.where((i) => i.trackId != trackId).toList();

    List<ImageItem> combinedTrack;
    if (insertAtMs == null) {
      final items = paths.map((path) => ImageItem(
        id: _uuid.v4(), filePath: path, displayName: p.basename(path),
        orderIndex: trackClips.length, trackId: trackId,
      )).toList();
      combinedTrack = [...trackClips, ...items];
    } else {
      final clampedAt = insertAtMs.clamp(0, 36000000);
      const defaultDur = TimingEngine.defaultImageDurationMs;
      final newItems = <ImageItem>[];
      int cursorMs = clampedAt;
      for (int i = 0; i < paths.length; i++) {
        final path = paths[i];
        newItems.add(ImageItem(
          id: _uuid.v4(),
          filePath: path,
          displayName: p.basename(path),
          orderIndex: 0,
          trackId: trackId,
          startMs: cursorMs,
          endMs: cursorMs + defaultDur,
          durationMs: defaultDur,
          userStartTimestampInput: (cursorMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: ((cursorMs + defaultDur) / 1000.0).toStringAsFixed(2),
        ));
        cursorMs += defaultDur;
      }

      final totalAddedDur = newItems.length * defaultDur;
      final adjustedExisting = <ImageItem>[];
      for (final existing in trackClips) {
        if (existing.endMs <= clampedAt) {
          // Before insertion point: keep exact position
          adjustedExisting.add(existing.copyWith(
            userStartTimestampInput: existing.userStartTimestampInput ?? (existing.startMs / 1000.0).toStringAsFixed(2),
            userEndTimestampInput: existing.userEndTimestampInput ?? (existing.endMs / 1000.0).toStringAsFixed(2),
          ));
        } else if (existing.startMs >= clampedAt + totalAddedDur) {
          // After inserted items with enough blank space: keep exact position
          adjustedExisting.add(existing.copyWith(
            userStartTimestampInput: existing.userStartTimestampInput ?? (existing.startMs / 1000.0).toStringAsFixed(2),
            userEndTimestampInput: existing.userEndTimestampInput ?? (existing.endMs / 1000.0).toStringAsFixed(2),
          ));
        } else {
          // Overlaps insertion range: shift right so inserted asset fits cleanly at playhead
          final shift = (clampedAt + totalAddedDur) - existing.startMs;
          final ns = existing.startMs + shift;
          final ne = existing.endMs + shift;
          adjustedExisting.add(existing.copyWith(
            startMs: ns,
            endMs: ne,
            userStartTimestampInput: (ns / 1000.0).toStringAsFixed(2),
            userEndTimestampInput: (ne / 1000.0).toStringAsFixed(2),
          ));
        }
      }

      combinedTrack = [...adjustedExisting, ...newItems]
        ..sort((a, b) => a.startMs.compareTo(b.startMs));
    }

    final items = combinedTrack.where((i) => paths.contains(i.filePath)).toList();
    state = state.copyWith(
      images: TimingEngine.calculateSequence(
        images: [...otherClips, ...combinedTrack],
        voiceOverDurationMs: state.voiceOver?.durationMs,
        snapFinalImageToAudio: false,
      ),
    );

    for (final item in items) {
      if (item.isVideo) {
        VideoMetadataService.resolveDuration(item.filePath).then((durMs) {
          if (durMs > 0) {
            final current = state.images.where((img) => img.id == item.id).firstOrNull;
            if (current != null) {
              final withSource = state.images.map((img) => img.id == item.id ? img.copyWith(sourceDurationMs: durMs) : img).toList();
              state = state.copyWith(images: withSource);
              final newEnd = current.startMs + durMs;
              updateTimestamp(item.id, (newEnd / 1000).toStringAsFixed(2), recordUndo: false);
            }
          }
        });
        VideoMetadataService.getThumbnailPath(item.filePath);
        VideoMetadataService.getAudioTrackPath(item.filePath);
      }
    }
  }

  void addColorBackground({Color color = const Color(0xFF1E293B), int durationMs = 3000, int? targetIndex, String trackId = 'track_v1', int? insertAtMs}) {
    _undoRedo.recordSnapshot(state);
    if (insertAtMs != null) {
      final clampedAt = insertAtMs.clamp(0, 36000000);
      final item = ImageItem(
        id: _uuid.v4(), filePath: 'color_background', displayName: 'Color BG',
        orderIndex: 0, startMs: clampedAt, endMs: clampedAt + durationMs, durationMs: durationMs,
        userStartTimestampInput: (clampedAt / 1000.0).toStringAsFixed(2),
        userEndTimestampInput: ((clampedAt + durationMs) / 1000.0).toStringAsFixed(2),
        backgroundColorValue: color.toARGB32(), trackId: trackId,
      );
      final trackClips = state.images.where((i) => i.trackId == trackId).toList()
        ..add(item)
        ..sort((a, b) => a.startMs.compareTo(b.startMs));
      final otherClips = state.images.where((i) => i.trackId != trackId).toList();
      state = state.copyWith(images: TimingEngine.calculateSequence(images: [...otherClips, ...trackClips], voiceOverDurationMs: state.voiceOver?.durationMs, snapFinalImageToAudio: false));
      return;
    }
    final idx = (targetIndex ?? state.images.length).clamp(0, state.images.length);
    final item = ImageItem(
      id: _uuid.v4(), filePath: 'color_background', displayName: 'Color BG',
      orderIndex: idx, durationMs: durationMs, backgroundColorValue: color.toARGB32(), trackId: trackId,
    );
    final updated = List<ImageItem>.from(state.images)..insert(idx, item);
    for (int i = 0; i < updated.length; i++) { updated[i] = updated[i].copyWith(orderIndex: i); }
    state = state.copyWith(images: TimingEngine.calculateSequence(images: updated, voiceOverDurationMs: state.voiceOver?.durationMs, snapFinalImageToAudio: false));
  }

  void updateImageColor(String imageId, Color color, {bool recordUndo = true}) {
    if (recordUndo) _undoRedo.recordSnapshot(state);
    final updated = state.images.map((img) => img.id == imageId ? img.copyWith(backgroundColorValue: color.toARGB32()) : img).toList();
    state = state.copyWith(images: updated);
  }

  /// Sets (or clears, when [gradient] is null) the gradient fill of a colour matte.
  void updateImageGradient(String imageId, GradientSpec? gradient, {bool recordUndo = true}) {
    if (recordUndo) _undoRedo.recordSnapshot(state);
    final updated = state.images.map((img) {
      if (img.id != imageId) return img;
      return gradient == null
          ? img.copyWith(clearBackgroundGradient: true)
          : img.copyWith(
              backgroundGradient: gradient,
              backgroundColorValue: img.backgroundColorValue ?? gradient.primaryColor.toARGB32(),
            );
    }).toList();
    state = state.copyWith(images: updated);
  }

  void insertImagesAt(int targetIndex, List<String> paths, {String trackId = 'track_v1'}) {
    if (paths.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    final idx = targetIndex.clamp(0, state.images.length);
    final items = paths.map((path) => ImageItem(id: _uuid.v4(), filePath: path, displayName: p.basename(path), orderIndex: idx, trackId: trackId)).toList();
    final updated = List<ImageItem>.from(state.images)..insertAll(idx, items);
    for (int i = 0; i < updated.length; i++) { updated[i] = updated[i].copyWith(orderIndex: i); }
    state = state.copyWith(images: TimingEngine.calculateSequence(images: updated, voiceOverDurationMs: state.voiceOver?.durationMs, snapFinalImageToAudio: false));

    for (final item in items) {
      if (item.isVideo) {
        VideoMetadataService.resolveDuration(item.filePath).then((durMs) {
          if (durMs > 0) {
            final current = state.images.where((img) => img.id == item.id).firstOrNull;
            if (current != null) {
              final withSource = state.images.map((img) => img.id == item.id ? img.copyWith(sourceDurationMs: durMs) : img).toList();
              state = state.copyWith(images: withSource);
              final newEnd = current.startMs + durMs;
              updateTimestamp(item.id, (newEnd / 1000).toStringAsFixed(2), recordUndo: false);
            }
          }
        });
        VideoMetadataService.getThumbnailPath(item.filePath);
        VideoMetadataService.getAudioTrackPath(item.filePath);
      }
    }
  }

  void trimClipEnd(String imageId, int newEndMs, {bool recordUndo = true}) {
    if (recordUndo) _undoRedo.recordSnapshot(state);
    final updatedImages = ClipEditingService.rippleTrimClipEnd(images: state.images, clipId: imageId, newEndMs: newEndMs, voiceOverDurationMs: state.voiceOver?.durationMs);
    state = state.copyWith(
      images: updatedImages,
      explicitGaps: _reconcileGapsWithClips(state.explicitGaps, updatedImages),
    );
  }

  void trimClipStart(String imageId, int newStartMs, {bool recordUndo = true}) {
    if (recordUndo) _undoRedo.recordSnapshot(state);
    final updatedImages = ClipEditingService.trimClipStart(images: state.images, clipId: imageId, newStartMs: newStartMs, voiceOverDurationMs: state.voiceOver?.durationMs);
    state = state.copyWith(
      images: updatedImages,
      explicitGaps: _reconcileGapsWithClips(state.explicitGaps, updatedImages),
    );
  }

  void snapClipToAudio(String imageId) { if (state.voiceOver != null) trimClipEnd(imageId, state.voiceOver!.durationMs); }
  void removeImage(String id, {bool preserveGap = true}) {
    if (preserveGap) {
      removeClipsPreservingGaps({id});
      return;
    }
    _undoRedo.recordSnapshot(state);
    final updated = TimingEngine.calculateSequence(images: state.images.where((img) => img.id != id).toList(), voiceOverDurationMs: state.voiceOver?.durationMs, snapFinalImageToAudio: false);
    state = _pruneEmptySecondaryTracks(state.copyWith(images: updated));
  }

  void removeClipsPreservingGaps(Set<String> clipIds) {
    if (clipIds.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    final updated = ClipEditingService.deleteClipPreservingGaps(
      images: state.images,
      clipIdsToDelete: clipIds,
      voiceOverDurationMs: state.voiceOver?.durationMs,
    );
    state = _pruneEmptySecondaryTracks(state.copyWith(
      images: updated,
    ));
  }

  /// Explicitly creates a blank space of [durationMs] at [startMs] on [trackId].
  void createBlankAtPlayhead(String trackId, int startMs, {int durationMs = 3000}) {
    _undoRedo.recordSnapshot(state);
    final clampedStart = startMs.clamp(0, 36000000);
    final dur = durationMs.clamp(200, 3600000);

    final shiftedImages = state.images.map((img) {
      if (img.trackId == trackId && img.startMs >= clampedStart) {
        final ns = img.startMs + dur;
        final ne = img.endMs + dur;
        return img.copyWith(
          userStartTimestampInput: (ns / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (ne / 1000.0).toStringAsFixed(2),
        );
      }
      return img;
    }).toList();

    final calculated = TimingEngine.calculateSequence(
      images: shiftedImages,
      voiceOverDurationMs: state.voiceOver?.durationMs,
      snapFinalImageToAudio: false,
    );
    final gap = TimelineGap(
      id: _uuid.v4(),
      trackId: trackId,
      startMs: clampedStart,
      endMs: clampedStart + dur,
    );
    state = state.copyWith(
      images: calculated,
      explicitGaps: [...state.explicitGaps, gap],
    );
  }

  /// Deletes an explicit blank space (optionally rippling subsequent clips left).
  void removeExplicitGap(String gapId, {bool ripple = true}) {
    final gap = state.explicitGaps.where((g) => g.id == gapId).firstOrNull;
    if (gap == null) return;
    _undoRedo.recordSnapshot(state);
    final remainingGaps = state.explicitGaps.where((g) => g.id != gapId).toList();
    if (!ripple) {
      state = state.copyWith(explicitGaps: remainingGaps);
      return;
    }
    final dur = gap.durationMs;
    final shiftedImages = state.images.map((img) {
      if (img.trackId == gap.trackId && img.startMs >= gap.endMs) {
        final ns = (img.startMs - dur).clamp(0, 36000000);
        final ne = (img.endMs - dur).clamp(ns + 200, 36000000);
        return img.copyWith(
          userStartTimestampInput: (ns / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (ne / 1000.0).toStringAsFixed(2),
        );
      }
      return img;
    }).toList();
    state = state.copyWith(
      images: TimingEngine.calculateSequence(
        images: shiftedImages,
        voiceOverDurationMs: state.voiceOver?.durationMs,
        snapFinalImageToAudio: false,
      ),
      explicitGaps: remainingGaps,
    );
  }

  /// Shrinks or removes explicit gaps that are now covered by clips.
  List<TimelineGap> _reconcileGapsWithClips(List<TimelineGap> gaps, List<ImageItem> images) {
    if (gaps.isEmpty) return const [];
    final result = <TimelineGap>[];
    for (final gap in gaps) {
      int gStart = gap.startMs;
      int gEnd = gap.endMs;
      final trackClips = images.where((i) => i.trackId == gap.trackId).toList();
      bool fullyCovered = false;
      for (final c in trackClips) {
        if (c.startMs <= gStart && c.endMs >= gEnd) {
          fullyCovered = true;
          break;
        }
        if (c.startMs <= gStart && c.endMs > gStart && c.endMs < gEnd) {
          gStart = c.endMs;
        }
        if (c.startMs > gStart && c.startMs < gEnd && c.endMs >= gEnd) {
          gEnd = c.startMs;
        }
      }
      if (!fullyCovered && gEnd - gStart > 100) {
        result.add(gap.copyWith(startMs: gStart, endMs: gEnd));
      }
    }
    return result;
  }

  Project _pruneEmptySecondaryTracks(Project p) {
    if (p.tracks.isEmpty) return p;
    final remaining = p.tracks.where((t) {
      if (t.type == TrackType.mainVideo || t.id == 'track_v1') return true;
      if (t.type == TrackType.audio) return p.audioClips.isNotEmpty || p.voiceOver != null;
      if (t.type == TrackType.text) return p.textOverlays.isNotEmpty;
      return p.images.any((img) => img.trackId == t.id);
    }).toList();
    return remaining.length == p.tracks.length ? p : p.copyWith(tracks: remaining);
  }

  void applyAlignment({required Set<String> targetIds, required AlignmentType type}) {
    if (targetIds.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      images: AlignmentService.alignMultiple(
        allImages: state.images,
        targetIds: targetIds,
        type: type,
      ),
    );
  }
  void reorderImages(int oldIndex, int newIndex) {
    _undoRedo.recordSnapshot(state);
    final list = List<ImageItem>.from(state.images);
    final item = list.removeAt(oldIndex);
    list.insert(newIndex > oldIndex ? newIndex - 1 : newIndex, item);
    state = state.copyWith(images: TimingEngine.calculateSequence(images: list, voiceOverDurationMs: state.voiceOver?.durationMs, snapFinalImageToAudio: false));
  }

  void moveImageClipStart(String clipId, int newStartMs) { _undoRedo.recordSnapshot(state); state = state.copyWith(images: TimelineArrangementService.moveClipStart(images: state.images, clipId: clipId, newStartMs: newStartMs, voiceOverDurationMs: state.voiceOver?.durationMs)); }

  /// Places a dropped clip onto [targetTrackId] at [startMs] while strictly preserving its duration.
  /// Moves the clip by default; duplicates only when [duplicate] is true (Shift+Drag).
  void placeClipOnTrack({
    required ImageItem clip,
    required String targetTrackId,
    required int startMs,
    bool duplicate = false,
  }) {
    _undoRedo.recordSnapshot(state);
    final dur = clip.durationMs > 0 ? clip.durationMs : TimingEngine.defaultImageDurationMs;
    int clampedStart = startMs.clamp(0, 36000000);

    final existingIdx = state.images.indexWhere((i) => i.id == clip.id);

    final updated = <ImageItem>[];
    final othersOnTrack = <ImageItem>[];
    for (int i = 0; i < state.images.length; i++) {
      final img = state.images[i];
      if (!duplicate && i == existingIdx) continue;
      if (img.trackId == targetTrackId) {
        othersOnTrack.add(img);
      } else {
        updated.add(img);
      }
    }
    othersOnTrack.sort((a, b) => a.startMs.compareTo(b.startMs));

    // If dropped slightly onto the back half of a preceding clip, dock cleanly right after it
    // instead of pushing that earlier clip forward and leaving a blank hole at the start.
    for (final img in othersOnTrack) {
      final midMs = img.startMs + (img.durationMs ~/ 2);
      if (clampedStart >= midMs && clampedStart < img.endMs) {
        clampedStart = img.endMs;
        break;
      }
    }

    final endMs = clampedStart + dur;
    final newOrMoved = clip.copyWith(
      id: (duplicate && existingIdx >= 0) ? _uuid.v4() : clip.id,
      trackId: targetTrackId,
      startMs: clampedStart,
      endMs: endMs,
      durationMs: dur,
      userStartTimestampInput: (clampedStart / 1000.0).toStringAsFixed(2),
      userEndTimestampInput: (endMs / 1000.0).toStringAsFixed(2),
      clearValidationError: true,
    );

    int pushCursor = endMs;

    for (final img in othersOnTrack) {
      if (img.endMs <= clampedStart) {
        // Before dropped clip: keep exact position
        updated.add(img.copyWith(
          userStartTimestampInput: img.userStartTimestampInput ?? (img.startMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: img.userEndTimestampInput ?? (img.endMs / 1000.0).toStringAsFixed(2),
        ));
      } else if (img.startMs >= pushCursor) {
        // After dropped clip without overlap: keep exact position
        updated.add(img.copyWith(
          userStartTimestampInput: img.userStartTimestampInput ?? (img.startMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: img.userEndTimestampInput ?? (img.endMs / 1000.0).toStringAsFixed(2),
        ));
        pushCursor = img.endMs;
      } else {
        // Overlaps dropped clip: shift right so dropped clip stays exactly where user stopped
        final imgDur = img.durationMs > 0 ? img.durationMs : TimingEngine.defaultImageDurationMs;
        final ns = pushCursor;
        final ne = ns + imgDur;
        updated.add(img.copyWith(
          startMs: ns,
          endMs: ne,
          userStartTimestampInput: (ns / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (ne / 1000.0).toStringAsFixed(2),
        ));
        pushCursor = ne;
      }
    }
    updated.add(newOrMoved);
    updated.sort((a, b) {
      if (a.trackId != b.trackId) return a.trackId.compareTo(b.trackId);
      return a.startMs.compareTo(b.startMs);
    });

    final calculated = TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: state.voiceOver?.durationMs,
      snapFinalImageToAudio: false,
    );
    state = state.copyWith(
      images: calculated,
      explicitGaps: _reconcileGapsWithClips(state.explicitGaps, calculated),
    );
  }
  /// Places a group of selected clips onto [targetTrackId] preserving their relative spacing.
  /// Moves by default; duplicates only when [duplicate] is true (Shift+Drag).
  void placeClipGroupOnTrack({
    required List<ImageItem> clips,
    required ImageItem primaryClip,
    required String targetTrackId,
    required int startMs,
    int? groupStartMs,
    bool compact = false,
    bool duplicate = false,
  }) {
    if (clips.length <= 1) {
      placeClipOnTrack(
        clip: primaryClip,
        targetTrackId: targetTrackId,
        startMs: startMs,
        duplicate: duplicate,
      );
      return;
    }
    _undoRedo.recordSnapshot(state);
    final sortedGroup = List<ImageItem>.from(clips)..sort((a, b) => a.startMs.compareTo(b.startMs));
    final minGroupStart = sortedGroup.first.startMs;
    int rawDelta = startMs - primaryClip.startMs;
    if (minGroupStart + rawDelta < 0) {
      rawDelta = -minGroupStart;
    }

    final movingIds = sortedGroup.map((c) => c.id).toSet();
    final updated = <ImageItem>[];
    final othersOnTarget = <ImageItem>[];
    for (final img in state.images) {
      if (!duplicate && movingIds.contains(img.id)) continue;
      if (img.trackId == targetTrackId) {
        othersOnTarget.add(img);
      } else {
        updated.add(img);
      }
    }

    final movedGroup = <ImageItem>[];
    var compactCursor = (groupStartMs ?? startMs).clamp(0, 36000000);
    for (final c in sortedGroup) {
      final dur = c.durationMs > 0 ? c.durationMs : TimingEngine.defaultImageDurationMs;
      final ns = compact
          ? compactCursor
          : (c.startMs + rawDelta).clamp(0, 36000000);
      final ne = ns + dur;
      if (compact) compactCursor = ne;
      movedGroup.add(c.copyWith(
        id: duplicate ? _uuid.v4() : c.id,
        trackId: targetTrackId,
        startMs: ns,
        endMs: ne,
        durationMs: dur,
        userStartTimestampInput: (ns / 1000.0).toStringAsFixed(2),
        userEndTimestampInput: (ne / 1000.0).toStringAsFixed(2),
        clearValidationError: true,
      ));
    }

    final groupMinStart = movedGroup.first.startMs;
    int pushCursor = movedGroup.map((c) => c.endMs).reduce((a, b) => a > b ? a : b);
    othersOnTarget.sort((a, b) => a.startMs.compareTo(b.startMs));
    for (final img in othersOnTarget) {
      if (img.endMs <= groupMinStart || img.startMs >= pushCursor) {
        updated.add(img.copyWith(
          userStartTimestampInput: img.userStartTimestampInput ?? (img.startMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: img.userEndTimestampInput ?? (img.endMs / 1000.0).toStringAsFixed(2),
        ));
        if (img.startMs >= pushCursor) pushCursor = img.endMs;
      } else {
        final dur = img.durationMs > 0 ? img.durationMs : TimingEngine.defaultImageDurationMs;
        final ns = pushCursor;
        final ne = ns + dur;
        updated.add(img.copyWith(
          startMs: ns,
          endMs: ne,
          userStartTimestampInput: (ns / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (ne / 1000.0).toStringAsFixed(2),
        ));
        pushCursor = ne;
      }
    }
    updated.addAll(movedGroup);
    updated.sort((a, b) {
      if (a.trackId != b.trackId) return a.trackId.compareTo(b.trackId);
      return a.startMs.compareTo(b.startMs);
    });

    final calculated = TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: state.voiceOver?.durationMs,
      snapFinalImageToAudio: false,
    );
    state = state.copyWith(
      images: calculated,
      explicitGaps: _reconcileGapsWithClips(state.explicitGaps, calculated),
    );
  }

  void swapClipContent(String idA, String idB) {
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      images: TimelineArrangementService.swapClipContent(
        images: state.images,
        idA: idA,
        idB: idB,
      ),
    );
  }

  void swapImageClips(String idA, String idB) { _undoRedo.recordSnapshot(state); state = state.copyWith(images: TimelineArrangementService.swapClips(images: state.images, idA: idA, idB: idB, voiceOverDurationMs: state.voiceOver?.durationMs)); }
  void reorderAndOccupy(String draggedId, String targetId, {required bool insertBefore}) { _undoRedo.recordSnapshot(state); state = state.copyWith(images: TimelineArrangementService.reorderAndOccupy(images: state.images, draggedId: draggedId, targetId: targetId, insertBefore: insertBefore, voiceOverDurationMs: state.voiceOver?.durationMs)); }
  void fillBlankGap({required int startMs, required int endMs, required String trackId, required bool isColorBg, String? imagePath, Color? color, String? existingClipId}) {
    _undoRedo.recordSnapshot(state);
    final List<ImageItem> nextImages;
    if (existingClipId != null) {
      nextImages = TimelineArrangementService.fillGapWithClip(images: state.images, clipId: existingClipId, startMs: startMs, gapEndMs: endMs, targetTrackId: trackId, voiceOverDurationMs: state.voiceOver?.durationMs);
    } else {
      nextImages = TimelineArrangementService.fillGap(images: state.images, startMs: startMs, endMs: endMs, trackId: trackId, isColorBg: isColorBg, imagePath: imagePath, color: color, voiceOverDurationMs: state.voiceOver?.durationMs);
    }
    state = state.copyWith(
      images: nextImages,
      explicitGaps: _reconcileGapsWithClips(state.explicitGaps, nextImages),
    );
  }
  void insertAssetAfterClip({required ImageItem afterClip, required bool isColorBg, String? imagePath, Color? color}) {
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      images: TimelineArrangementService.insertAfterClip(
        images: state.images,
        afterClip: afterClip,
        isColorBg: isColorBg,
        imagePath: imagePath,
        color: color,
        voiceOverDurationMs: state.voiceOver?.durationMs,
      ),
    );
    if (imagePath != null) {
      final matches = state.images.where((i) => i.filePath == imagePath).toList();
      if (matches.isNotEmpty && matches.last.isVideo) {
        final inserted = matches.last;
        VideoMetadataService.resolveDuration(imagePath).then((durMs) {
          if (durMs > 0) {
            final current = state.images.where((img) => img.id == inserted.id).firstOrNull;
            if (current != null) {
              final withSource = state.images.map((img) => img.id == inserted.id ? img.copyWith(sourceDurationMs: durMs) : img).toList();
              state = state.copyWith(images: withSource);
              final newEnd = current.startMs + durMs;
              updateTimestamp(inserted.id, (newEnd / 1000).toStringAsFixed(2), recordUndo: false);
            }
          }
        });
        VideoMetadataService.getThumbnailPath(imagePath);
        VideoMetadataService.getAudioTrackPath(imagePath);
      }
    }
  }

  void updateTimestamp(String imageId, String? timestampInput, {bool recordUndo = true}) {
    if (recordUndo) _undoRedo.recordSnapshot(state);
    state = state.copyWith(images: TimingEngine.updateImageTimestamp(images: state.images, imageId: imageId, newTimestampInput: timestampInput, voiceOverDurationMs: state.voiceOver?.durationMs));
  }

  /// Sets a specific source range [sourceStartMs..sourceEndMs] for a video clip
  /// (e.g., 5min to 8min out of a 10min video -> 3min timeline clip).
  void updateVideoSourceRange(String clipId, int sourceStartMs, int sourceEndMs) {
    final idx = state.images.indexWhere((img) => img.id == clipId);
    if (idx < 0) return;
    final clip = state.images[idx];
    final clampedStart = sourceStartMs.clamp(0, (clip.sourceDurationMs ?? sourceEndMs) - 200);
    final clampedEnd = sourceEndMs.clamp(clampedStart + 200, clip.sourceDurationMs ?? sourceEndMs);
    final newDurationMs = clampedEnd - clampedStart;

    _undoRedo.recordSnapshot(state);
    final newEndTimelineMs = clip.startMs + newDurationMs;
    final updated = List<ImageItem>.from(state.images);
    updated[idx] = clip.copyWith(
      sourceStartOffsetMs: clampedStart,
      userStartTimestampInput: clip.userStartTimestampInput ?? (clip.startMs / 1000.0).toStringAsFixed(2),
      userEndTimestampInput: (newEndTimelineMs / 1000.0).toStringAsFixed(2),
    );
    state = state.copyWith(
      images: TimingEngine.calculateSequence(
        images: updated,
        voiceOverDurationMs: state.voiceOver?.durationMs,
        snapFinalImageToAudio: false,
      ),
    );
  }

  void matchClipSwitchTimestamp({
    required String clipId,
    required int targetStartMs,
    required int targetEndMs,
  }) {
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      images: ClipEditingService.matchClipSwitchTimestamp(
        images: state.images,
        clipId: clipId,
        targetStartMs: targetStartMs,
        targetEndMs: targetEndMs,
        voiceOverDurationMs: state.voiceOver?.durationMs,
      ),
    );
  }

  void matchClipAlignAllAfter({
    required String clipId,
    required List<({int startMs, int endMs})> timestamps,
    required int startRowIndex,
    bool continuousEndingScope = true,
  }) {
    _undoRedo.recordSnapshot(state);
    final clips = state.effectiveAudioClips;
    final lastAudioEnd = clips.isNotEmpty
        ? clips.map((c) => c.endTimelineMs).reduce((a, b) => a > b ? a : b)
        : (state.voiceOver?.durationMs ?? 0);
    state = state.copyWith(
      images: ClipEditingService.matchClipAlignAllAfter(
        images: state.images,
        clipId: clipId,
        timestamps: timestamps,
        startRowIndex: startRowIndex,
        audioEndMs: lastAudioEnd,
        continuousEndingScope: continuousEndingScope,
        voiceOverDurationMs: state.voiceOver?.durationMs,
      ),
    );
  }

  void autoArrangeFromLeft({String? trackId}) {
    _undoRedo.recordSnapshot(state);
    if (trackId != null) {
      final target = state.effectiveTracks.where((t) => t.id == trackId).firstOrNull;
      if (target?.type == TrackType.text) {
        state = state.copyWith(
          textOverlays: TimelineArrangementService.autoArrangeCaptionsFromLeft(state.textOverlays),
        );
        return;
      }
    }
    state = state.copyWith(
      images: TimelineArrangementService.autoArrangeFromLeft(
        images: state.images,
        trackId: trackId,
        voiceOverDurationMs: state.voiceOver?.durationMs,
      ),
      textOverlays: trackId == null
          ? TimelineArrangementService.autoArrangeCaptionsFromLeft(state.textOverlays)
          : state.textOverlays,
      explicitGaps: trackId == null
          ? const []
          : state.explicitGaps.where((g) => g.trackId != trackId).toList(),
    );
  }

  void toggleAssetMark(String id) {
    _undoRedo.recordSnapshot(state);
    if (state.images.any((i) => i.id == id)) {
      state = state.copyWith(
        images: state.images.map((i) => i.id == id ? i.copyWith(isMarked: !i.isMarked) : i).toList(),
      );
      return;
    }
    if (state.textOverlays.any((t) => t.id == id)) {
      state = state.copyWith(
        textOverlays: state.textOverlays.map((t) => t.id == id ? t.copyWith(isMarked: !t.isMarked) : t).toList(),
      );
      return;
    }
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    if (clips.any((a) => a.id == id)) {
      state = state.copyWith(
        audioClips: clips.map((a) => a.id == id ? a.copyWith(isMarked: !a.isMarked) : a).toList(),
      );
    }
  }

  void addMarker(int timestampMs, {String label = 'Marker', int colorValue = 0xFFFF5C36}) {
    _undoRedo.recordSnapshot(state);
    final m = TimelineMarker(
      id: _uuid.v4(),
      timestampMs: timestampMs.clamp(0, 36000000),
      label: label,
      colorValue: colorValue,
    );
    final updated = [...state.markers, m]..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
    state = state.copyWith(markers: updated);
  }

  void removeMarker(String markerId) {
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(markers: state.markers.where((m) => m.id != markerId).toList());
  }

  void renameMarker(String markerId, String newLabel) {
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      markers: state.markers.map((m) => m.id == markerId ? m.copyWith(label: newLabel) : m).toList(),
    );
  }
  void updateStartTimestamp(String imageId, String? startInput) { _undoRedo.recordSnapshot(state); state = state.copyWith(images: TimingEngine.updateImageStartTimestamp(images: state.images, imageId: imageId, newStartInput: startInput, voiceOverDurationMs: state.voiceOver?.durationMs)); }
  void applyBulkTimestamps(List<String> timestampList, {String? trackId, bool snapFinalImageToAudio = true}) { _undoRedo.recordSnapshot(state); state = state.copyWith(images: TimingEngine.applyBulkTimestamps(images: state.images, timestampList: timestampList, voiceOverDurationMs: state.voiceOver?.durationMs, trackId: trackId, snapFinalImageToAudio: snapFinalImageToAudio)); }

  String? stampCurrentCutPoint(int currentMs) {
    if (state.images.isEmpty) return null;
    final idx = TimingEngine.findActiveImageIndex(state.images, currentMs);
    if (idx < 0 || idx >= state.images.length || currentMs <= state.images[idx].startMs) return null;
    updateTimestamp(state.images[idx].id, (currentMs / 1000).toStringAsFixed(2));
    return state.images[idx].displayName;
  }

  bool splitAtPlayhead(int playheadMs) {
    final res = ClipEditingService.splitClipAt(images: state.images, playheadMs: playheadMs, voiceOverDurationMs: state.voiceOver?.durationMs);
    if (res == null) return false;
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(images: res);
    return true;
  }

  /// Splits the active video at [playheadMs], inserts a 5s image from
  /// [snapshotPath], and returns the new image clip's ID.
  String? snapshotAndSplitVideoAtPlayhead({
    required int playheadMs,
    required String snapshotPath,
    String? preferredClipId,
    int snapshotDurationMs = 5000,
  }) {
    final res = ClipEditingService.snapshotAndSplitVideoAt(
      images: state.images,
      playheadMs: playheadMs,
      snapshotPath: snapshotPath,
      preferredClipId: preferredClipId,
      snapshotDurationMs: snapshotDurationMs,
      voiceOverDurationMs: state.voiceOver?.durationMs,
    );
    if (res == null) return null;
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(images: res.images);
    return res.snapshotId;
  }

  void duplicateImage(String imageId) { _undoRedo.recordSnapshot(state); state = state.copyWith(images: ClipEditingService.duplicateClip(images: state.images, clipId: imageId, voiceOverDurationMs: state.voiceOver?.durationMs)); }

  /// Duplicates audio clips (Duplicate menu / Ctrl+D / Shift+drag).
  /// Returns the ids of the newly created copies.
  List<String> duplicateAudioClips(
    List<String> clipIds, {
    bool placeAfterOriginal = true,
  }) {
    _undoRedo.recordSnapshot(state);
    final base = state.audioClips.isNotEmpty
        ? state.audioClips
        : state.effectiveAudioClips;
    if (base.isEmpty || clipIds.isEmpty) return const [];
    final before = {for (final c in base) c.id};
    final updated = AudioEditingService.duplicateClips(
      clips: base,
      clipIds: clipIds,
      placeAfterOriginal: placeAfterOriginal,
    );
    state = state.copyWith(audioClips: updated);
    return [for (final c in updated) if (!before.contains(c.id)) c.id];
  }

  /// Settles freshly placed clips next to their neighbours (no overlaps).
  void resolveAudioOverlaps(List<String> clipIds) {
    if (clipIds.isEmpty) return;
    final clips = state.audioClips.isNotEmpty
        ? state.audioClips
        : state.effectiveAudioClips;
    final pushed = AudioEditingService.pushPastOverlaps(clips, clipIds);
    for (var i = 0; i < clips.length; i++) {
      if (clips[i].startTimelineMs != pushed[i].startTimelineMs) {
        state = state.copyWith(audioClips: pushed);
        return;
      }
    }
  }

  /// Moves audio clips onto another track (used when a Shift+drag leaves the
  /// clip's lane and a new audio track is created to hold the copies).
  void setAudioClipsTrack(List<String> clipIds, String trackId) {
    if (clipIds.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    final clips = state.audioClips.isNotEmpty
        ? state.audioClips
        : state.effectiveAudioClips;
    state = state.copyWith(
      audioClips: [
        for (final c in clips)
          clipIds.contains(c.id) ? c.copyWith(trackId: trackId) : c,
      ],
    );
  }
  void updateFitMode(String imageId, ImageFitMode mode) { _undoRedo.recordSnapshot(state); state = state.copyWith(images: state.images.map((img) => img.id == imageId ? img.copyWith(fitMode: mode) : img).toList()); }

  void setVoiceOver(VoiceOver voiceOver) {
    _undoRedo.recordSnapshot(state);
    final clip = AudioClipItem(id: _uuid.v4(), filePath: voiceOver.filePath, fileName: voiceOver.fileName, startTimelineMs: 0, durationMs: voiceOver.durationMs, orderIndex: 0);
    state = state.copyWith(voiceOver: voiceOver, audioClips: [clip], images: TimingEngine.calculateSequence(images: state.images, voiceOverDurationMs: voiceOver.durationMs, snapFinalImageToAudio: false));
  }

  void addExtractedAudioClip({
    required String filePath,
    required String fileName,
    required int startTimelineMs,
    required int durationMs,
    required String trackId,
  }) {
    _undoRedo.recordSnapshot(state);
    var cur = List<AudioClipItem>.from(state.audioClips);
    if (cur.isEmpty && state.voiceOver != null) {
      cur = [
        AudioClipItem(
          id: _uuid.v4(),
          filePath: state.voiceOver!.filePath,
          fileName: state.voiceOver!.fileName,
          startTimelineMs: 0,
          durationMs: state.voiceOver!.durationMs,
          orderIndex: 0,
        ),
      ];
    }
    final newClip = AudioClipItem(
      id: _uuid.v4(),
      filePath: filePath,
      fileName: fileName,
      trackId: trackId,
      startTimelineMs: startTimelineMs,
      durationMs: durationMs,
      sourceDurationMs: durationMs,
      orderIndex: cur.length,
    );
    cur.add(newClip);
    state = state.copyWith(
      audioClips: cur,
      voiceOver: state.voiceOver ?? VoiceOver(filePath: filePath, fileName: fileName, durationMs: startTimelineMs + durationMs),
    );
  }

  void addAudioClip(String filePath, String fileName, int durationMs, {int? customStartMs, String trackId = 'track_a1'}) {
    _undoRedo.recordSnapshot(state);
    var cur = state.audioClips;
    if (cur.isEmpty && state.voiceOver != null) {
      cur = [AudioClipItem(id: _uuid.v4(), filePath: state.voiceOver!.filePath, fileName: state.voiceOver!.fileName, startTimelineMs: 0, durationMs: state.voiceOver!.durationMs, orderIndex: 0)];
    }
    final updated = AudioEditingService.appendAudioClip(
      existingClips: cur,
      filePath: filePath,
      fileName: fileName,
      durationMs: durationMs,
      customStartMs: customStartMs,
      trackId: trackId,
    );
    state = state.copyWith(audioClips: updated, voiceOver: updated.isNotEmpty ? VoiceOver(filePath: updated.first.filePath, fileName: updated.first.fileName, durationMs: updated.fold<int>(0, (s, c) => s + c.durationMs)) : null);
  }

  void moveAudioClipStart(String clipId, int newStartMs, {bool recordUndo = true}) {
    if (recordUndo) _undoRedo.recordSnapshot(state);
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    state = state.copyWith(audioClips: AudioEditingService.moveClipStart(clips: clips, clipId: clipId, newStartMs: newStartMs));
  }

  void applyAudioBulkTimestamps(List<String> timestampList) {
    if (timestampList.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    final clips = List<AudioClipItem>.from(state.effectiveAudioClips);
    if (clips.isEmpty) return;

    final updated = <AudioClipItem>[];
    for (int i = 0; i < clips.length; i++) {
      final clip = clips[i];
      if (i < timestampList.length) {
        final stampText = timestampList[i];
        final range = CsvService.splitRange(stampText);
        final startMs = range != null
            ? (TimeParser.parseToMs(range[0]) ?? clip.startTimelineMs)
            : (TimeParser.parseToMs(stampText) ?? clip.startTimelineMs);
        updated.add(clip.copyWith(startTimelineMs: startMs));
      } else {
        updated.add(clip);
      }
    }

    updated.sort((a, b) => a.startTimelineMs.compareTo(b.startTimelineMs));
    final reindexed = <AudioClipItem>[];
    for (int i = 0; i < updated.length; i++) {
      reindexed.add(updated[i].copyWith(orderIndex: i));
    }
    state = state.copyWith(audioClips: reindexed);
  }

  void trimAudioClipEnd(String clipId, int newDurationMs, {bool recordUndo = true}) {
    if (recordUndo) _undoRedo.recordSnapshot(state);
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    final res = AudioEditingService.trimClipEnd(clips: clips, clipId: clipId, newDurationMs: newDurationMs);
    state = state.copyWith(audioClips: res);
  }

  void trimAudioClipStart(String clipId, int newStartTimelineMs, {bool recordUndo = true}) {
    if (recordUndo) _undoRedo.recordSnapshot(state);
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    final res = AudioEditingService.trimClipStart(clips: clips, clipId: clipId, newStartTimelineMs: newStartTimelineMs);
    state = state.copyWith(audioClips: res);
  }

  bool splitAudioAtPlayhead(int playheadMs) {
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    final res = AudioEditingService.splitAudioClipAt(clips: clips, playheadMs: playheadMs);
    if (res != null) {
      _undoRedo.recordSnapshot(state);
      state = state.copyWith(audioClips: res);
      return true;
    }
    return false;
  }

  bool splitSpecificAudioClip(String clipId, {int? atTimelineMs}) {
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    final res = AudioEditingService.splitSpecificClip(clips: clips, clipId: clipId, splitTimelineMs: atTimelineMs);
    if (res != null) {
      _undoRedo.recordSnapshot(state);
      state = state.copyWith(audioClips: res);
      return true;
    }
    return false;
  }

  bool smartSplitAtPlayhead(int playheadMs, {String? selectedAudioId}) {
    if (selectedAudioId != null) {
      final audioOk = splitAudioAtPlayhead(playheadMs);
      if (audioOk) return true;
    }
    final imageOk = splitAtPlayhead(playheadMs);
    if (imageOk) return true;
    final audioOk = splitAudioAtPlayhead(playheadMs);
    if (audioOk) return true;
    return false;
  }

  /// Resolves the single active clip (image/video OR audio) under [playheadMs]
  /// and deletes everything BEFORE [playheadMs] in that single asset only (`[`).
  bool trimSingleAssetBeforePlayhead(
    int playheadMs, {
    String? selectedImageId,
    String? selectedAudioId,
  }) {
    final targetImage = _resolveSingleImageAtPlayhead(playheadMs, selectedImageId);
    if (targetImage != null) {
      final res = ClipEditingService.trimSingleClipBeforePlayhead(
        images: state.images,
        clipId: targetImage.id,
        playheadMs: playheadMs,
        voiceOverDurationMs: state.voiceOver?.durationMs,
      );
      if (res == null) return false;
      _undoRedo.recordSnapshot(state);
      state = state.copyWith(images: res);
      return true;
    }

    final targetAudio = _resolveSingleAudioAtPlayhead(playheadMs, selectedAudioId);
    if (targetAudio != null) {
      trimAudioClipStart(targetAudio.id, playheadMs);
      return true;
    }
    return false;
  }

  /// Resolves the single active clip (image/video OR audio) under [playheadMs]
  /// and cuts & deletes everything AFTER [playheadMs] in that single asset only (`]`).
  bool trimSingleAssetAfterPlayhead(
    int playheadMs, {
    String? selectedImageId,
    String? selectedAudioId,
  }) {
    final targetImage = _resolveSingleImageAtPlayhead(playheadMs, selectedImageId);
    if (targetImage != null) {
      final res = ClipEditingService.trimSingleClipAfterPlayhead(
        images: state.images,
        clipId: targetImage.id,
        playheadMs: playheadMs,
        voiceOverDurationMs: state.voiceOver?.durationMs,
      );
      if (res == null) return false;
      _undoRedo.recordSnapshot(state);
      state = state.copyWith(images: res);
      return true;
    }

    final targetAudio = _resolveSingleAudioAtPlayhead(playheadMs, selectedAudioId);
    if (targetAudio != null) {
      final newDur = playheadMs - targetAudio.startTimelineMs;
      if (newDur < 200) return false;
      trimAudioClipEnd(targetAudio.id, newDur);
      return true;
    }
    return false;
  }

  ImageItem? _resolveSingleImageAtPlayhead(int playheadMs, String? selectedImageId) {
    bool inside(ImageItem img) =>
        state.isTrackVisible(img.trackId) &&
        playheadMs > img.startMs + 100 &&
        playheadMs < img.endMs - 100;

    if (selectedImageId != null) {
      for (final img in state.images) {
        if (img.id == selectedImageId && inside(img)) return img;
      }
    }
    for (final img in state.images) {
      if (inside(img)) return img;
    }
    return null;
  }

  AudioClipItem? _resolveSingleAudioAtPlayhead(int playheadMs, String? selectedAudioId) {
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    bool inside(AudioClipItem c) =>
        state.isTrackVisible(c.trackId) &&
        playheadMs > c.startTimelineMs + 100 &&
        playheadMs < c.endTimelineMs - 100;

    if (selectedAudioId != null) {
      for (final c in clips) {
        if (c.id == selectedAudioId && inside(c)) return c;
      }
    }
    for (final c in clips) {
      if (inside(c)) return c;
    }
    return null;
  }

  void deleteAudioClip(String clipId) {
    _undoRedo.recordSnapshot(state);
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    // Clip-scoped delete: removing one clip must never move the others
    // (or re-stack clips on other tracks).
    final res = AudioEditingService.deleteAudioClip(clips: clips, clipId: clipId, ripple: false);
    state = state.copyWith(
      audioClips: res,
      voiceOver: res.isNotEmpty ? VoiceOver(filePath: res.first.filePath, fileName: res.first.fileName, durationMs: res.fold<int>(0, (s, c) => s + c.durationMs)) : null,
      clearVoiceOver: res.isEmpty,
    );
  }

  void setAudioClipVolume(String clipId, double volume) {
    _undoRedo.recordSnapshot(state);
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    state = state.copyWith(audioClips: AudioEditingService.updateVolume(clips: clips, clipId: clipId, volume: volume));
  }

  void trimAudioClip(String clipId, int newDurationMs) => trimAudioClipEnd(clipId, newDurationMs);

  /// Sets a specific source range [sourceStartMs..sourceEndMs] for an audio clip
  /// (e.g., 5min to 8min out of a 10min audio -> 3min timeline clip).
  void updateAudioSourceRange(String clipId, int sourceStartMs, int sourceEndMs) {
    _undoRedo.recordSnapshot(state);
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    final res = AudioEditingService.updateSourceRange(
      clips: clips,
      clipId: clipId,
      sourceStartMs: sourceStartMs,
      sourceEndMs: sourceEndMs,
    );
    state = state.copyWith(
      audioClips: res,
      voiceOver: res.isNotEmpty
          ? VoiceOver(
              filePath: res.first.filePath,
              fileName: res.first.fileName,
              durationMs: res.fold<int>(0, (s, c) => s + c.durationMs),
            )
          : null,
    );
  }

  /// Stores word-level spoken cues on a specific audio clip.
  void setAudioClipWordCues(
    String clipId, {
    required String scriptText,
    required List<AudioWordCue> wordCues,
  }) {
    _undoRedo.recordSnapshot(state);
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    final updated = clips
        .map((c) => c.id == clipId ? c.copyWith(transcriptScript: scriptText, wordCues: wordCues) : c)
        .toList();
    state = state.copyWith(audioClips: updated);
  }

  /// Attaches word-level spoken cues to all timeline audio clips matching [filePath].
  void attachWordCuesForAudioPath(
    String filePath, {
    required String scriptText,
    required List<AudioWordCue> wordCues,
  }) {
    final targetNorm = filePath.toLowerCase();
    final clips = state.audioClips.isNotEmpty ? state.audioClips : state.effectiveAudioClips;
    if (!clips.any((c) => c.filePath.toLowerCase() == targetNorm)) return;
    final updated = clips
        .map((c) => c.filePath.toLowerCase() == targetNorm
            ? c.copyWith(transcriptScript: scriptText, wordCues: wordCues)
            : c)
        .toList();
    state = state.copyWith(audioClips: updated);
  }
  void removeVoiceOver() { _undoRedo.recordSnapshot(state); state = state.copyWith(clearVoiceOver: true, images: TimingEngine.calculateSequence(images: state.images, voiceOverDurationMs: null, snapFinalImageToAudio: false)); }
  void toggleTimingMode() { _undoRedo.recordSnapshot(state); state = state.copyWith(timingMode: state.timingMode == TimingMode.automatic ? TimingMode.manual : TimingMode.automatic); }

  void toggleTrackVisibility(String trackId) {
    _undoRedo.recordSnapshot(state);
    final updated = state.effectiveTracks.map((t) => t.id == trackId ? t.copyWith(isVisible: !t.isVisible) : t).toList();
    state = state.copyWith(tracks: updated);
  }

  void toggleTrackMute(String trackId) {
    _undoRedo.recordSnapshot(state);
    final updated = state.effectiveTracks.map((t) => t.id == trackId ? t.copyWith(isMuted: !t.isMuted) : t).toList();
    state = state.copyWith(tracks: updated);
  }

  void toggleImageMute(String imageId) {
    _undoRedo.recordSnapshot(state);
    final updated = state.images.map((img) => img.id == imageId ? img.copyWith(isMuted: !img.isMuted) : img).toList();
    state = state.copyWith(images: updated);
  }

  String addTrack({required String name, required TrackType type, bool? insertAtTop, String? insertAfterTrackId}) {
    _undoRedo.recordSnapshot(state);
    final current = List<TimelineTrackItem>.from(state.effectiveTracks);
    final id = 'track_${_uuid.v4().substring(0, 8)}';
    final newTrack = TimelineTrackItem(id: id, name: name, type: type, orderIndex: 0);
    final putTop = insertAtTop ?? (type == TrackType.overlayVideo);
    if (insertAfterTrackId != null) {
      final afterIdx = current.indexWhere((t) => t.id == insertAfterTrackId);
      if (afterIdx >= 0) {
        current.insert(afterIdx + 1, newTrack);
      } else {
        current.add(newTrack);
      }
    } else if (putTop) {
      current.insert(0, newTrack);
    } else if (type == TrackType.overlayVideo || type == TrackType.mainVideo) {
      final lastVideoIdx = current.lastIndexWhere((t) => t.type == TrackType.mainVideo || t.type == TrackType.overlayVideo);
      if (lastVideoIdx >= 0) {
        current.insert(lastVideoIdx + 1, newTrack);
      } else {
        current.insert(0, newTrack);
      }
    } else {
      current.add(newTrack);
    }
    final reindexed = [
      for (int i = 0; i < current.length; i++) current[i].copyWith(orderIndex: i),
    ];
    state = state.copyWith(tracks: reindexed);
    return id;
  }

  void renameTrack(String trackId, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    final updated = state.effectiveTracks
        .map((t) => t.id == trackId ? t.copyWith(name: trimmed) : t)
        .toList();
    state = state.copyWith(tracks: updated);
  }

  void setTrackColor(String trackId, int? colorValue) {
    _undoRedo.recordSnapshot(state);
    final updated = state.effectiveTracks
        .map((t) => t.id == trackId
            ? (colorValue == null ? t.copyWith(clearColor: true, clearColorGradient: true) : t.copyWith(colorValue: colorValue, clearColorGradient: true))
            : t)
        .toList();
    state = state.copyWith(tracks: updated);
  }

  void setTrackGradient(String trackId, GradientSpec? gradient) {
    _undoRedo.recordSnapshot(state);
    final updated = state.effectiveTracks
        .map((t) => t.id == trackId
            ? (gradient == null ? t.copyWith(clearColorGradient: true) : t.copyWith(colorGradient: gradient))
            : t)
        .toList();
    state = state.copyWith(tracks: updated);
  }

  void reorderTracks(int oldIndex, int newIndex) {
    final list = List<TimelineTrackItem>.from(state.effectiveTracks);
    if (oldIndex < 0 || oldIndex >= list.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    newIndex = newIndex.clamp(0, list.length - 1);
    if (oldIndex == newIndex) return;
    _undoRedo.recordSnapshot(state);
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    final reindexed = [
      for (int i = 0; i < list.length; i++) list[i].copyWith(orderIndex: i),
    ];
    state = state.copyWith(tracks: reindexed);
  }

  void removeTrack(String trackId) {
    _undoRedo.recordSnapshot(state);
    final current = state.effectiveTracks;
    final target = current.where((t) => t.id == trackId).firstOrNull;
    final filtered = current.where((t) => t.id != trackId).toList();
    // Keep at least one track if user deletes the very last remaining track,
    // otherwise remove the track (including Assets 1) and its clips cleanly.
    final updatedTracks = filtered.isNotEmpty
        ? [for (int i = 0; i < filtered.length; i++) filtered[i].copyWith(orderIndex: i)]
        : current;
    final isAudio = target?.type == TrackType.audio;
    // v28: generated captions carry trackId == null and belong to the FIRST
    // text track (the same rule the timeline strip uses to show them there).
    // "Delete / Clear Timeline" on that track must delete them too - "the
    // delete options doesnt work on text / caption timeline".
    final firstTextTrackId =
        current.where((t) => t.type == TrackType.text).firstOrNull?.id;
    // v30: "delete button on the left track dont work for the whole caption" -
    // the deleted text track must take ALL of its captions with it: the ones
    // pinned to it (trackId match, handled below) AND the generated ones
    // (trackId == null) that live on the first text track or on the last text
    // track standing - otherwise they survive and the track auto-reappears.
    final textTrackRemains = filtered.any((t) => t.type == TrackType.text);
    final dropsUntrackedTexts = trackId == firstTextTrackId ||
        (target?.type == TrackType.text && !textTrackRemains);
    state = state.copyWith(
      tracks: updatedTracks,
      images: state.images.where((i) => i.trackId != trackId).toList(),
      // Clip-scoped removal: only the deleted track's clips go, never the
      // ones sitting on the other audio tracks.
      audioClips: state.audioClips.where((c) => c.trackId != trackId).toList(),
      clearVoiceOver: isAudio && state.audioClips.every((c) => c.trackId == trackId),
      textOverlays: state.textOverlays
          .where((t) =>
              t.trackId != trackId &&
              !(dropsUntrackedTexts && t.trackId == null))
          .toList(),
    );
  }

  void recordSnapshot() => _undoRedo.recordSnapshot(state);
  void addTextOverlay(TextOverlayItem item) { _undoRedo.recordSnapshot(state); state = state.copyWith(textOverlays: TextEditingService.addOverlay(state.textOverlays, item)); }
  void updateTextOverlay(TextOverlayItem item, {bool recordUndo = true}) { if (recordUndo) _undoRedo.recordSnapshot(state); state = state.copyWith(textOverlays: TextEditingService.updateOverlay(state.textOverlays, item)); }
  void updateTextOverlaysById(Map<String, TextOverlayItem> updates, {bool recordUndo = true}) {
    if (updates.isEmpty) return;
    if (recordUndo) _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      textOverlays: state.textOverlays.map((item) => updates[item.id] ?? item).toList(),
    );
  }
  void deleteTextOverlay(String id) { _undoRedo.recordSnapshot(state); state = _pruneEmptySecondaryTracks(state.copyWith(textOverlays: TextEditingService.deleteOverlay(state.textOverlays, id))); }
  void deleteTextOverlays(Set<String> ids) {
    if (ids.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    state = _pruneEmptySecondaryTracks(
      state.copyWith(
        textOverlays: state.textOverlays.where((t) => !ids.contains(t.id)).toList(),
      ),
    );
  }
  void applyCaptionPresetToSelected(Set<String> ids, CaptionPreset preset) {
    if (ids.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      textOverlays: state.textOverlays
          .map((t) => ids.contains(t.id) ? preset.applyStyleTo(t) : t)
          .toList(),
    );
  }
  void trimTextOverlay(String id, {int? startMs, int? durationMs, bool recordUndo = true}) { if (recordUndo) _undoRedo.recordSnapshot(state); state = state.copyWith(textOverlays: TextEditingService.trimOverlay(state.textOverlays, id, startMs: startMs, durationMs: durationMs)); }
  void applyCaptionPreset(String id, CaptionPreset preset) {
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      textOverlays: state.textOverlays.map((t) => t.id == id ? preset.applyStyleTo(t) : t).toList(),
    );
  }
  void applyCaptionPresetToAll(CaptionPreset preset) {
    if (state.textOverlays.isEmpty) return;
    _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      textOverlays: state.textOverlays.map(preset.applyStyleTo).toList(),
    );
  }
  void applyTextSizeToAll({double? fontSize, double? scale, bool recordUndo = true}) {
    if (state.textOverlays.isEmpty) return;
    if (recordUndo) _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      textOverlays: state.textOverlays
          .map((t) => t.copyWith(fontSize: fontSize ?? t.fontSize, scale: scale ?? t.scale))
          .toList(),
    );
  }

  void updateImagesById(Map<String, ImageItem> updates, {bool recordUndo = true}) {
    if (updates.isEmpty) return;
    if (recordUndo) _undoRedo.recordSnapshot(state);
    state = state.copyWith(
      images: state.images.map((item) => updates[item.id] ?? item).toList(),
    );
  }
  void updateImageTransform(String imageId, AssetTransform t, {bool recordUndo = true}) { if (recordUndo) _undoRedo.recordSnapshot(state); state = AssetAnimationService.updateTransform(state, imageId, t); }
  void addImageAnimation(String imageId, AssetAnimation a) { _undoRedo.recordSnapshot(state); state = AssetAnimationService.addAnimation(state, imageId, a); }
  void removeImageAnimation(String imageId, String animId) { _undoRedo.recordSnapshot(state); state = AssetAnimationService.removeAnimation(state, imageId, animId); }
  void updateImageAnimation(String imageId, AssetAnimation a) { _undoRedo.recordSnapshot(state); state = AssetAnimationService.updateAnimation(state, imageId, a); }
  void clearImageAnimations(String imageId) { _undoRedo.recordSnapshot(state); state = AssetAnimationService.clearAnimations(state, imageId); }
  void applyAnimationRandomisation(List<ProposedAssignment> a, {int durationMs = 600}) { _undoRedo.recordSnapshot(state); state = AssetAnimationService.applyRandomisation(state, a, durationMs: durationMs); }

  void setAspectRatio(VideoAspectRatio r) => state = state.copyWith(aspectRatio: r);
  void setResolution(VideoResolution res) => state = state.copyWith(resolution: res);
  void newProject() { _undoRedo.clear(); state = Project(id: _uuid.v4(), name: 'Untitled Project'); }
  void loadProject(Project l) { _undoRedo.clear(); state = l; }
}

final projectProvider = StateNotifierProvider<ProjectNotifier, Project>((ref) => ProjectNotifier());

/// Holds the active `.frameflow` file path once the user has saved/named or
/// opened a project; `null` indicates an unsaved project.
final savedProjectPathProvider = StateProvider<String?>((ref) => null);
