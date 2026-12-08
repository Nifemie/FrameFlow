import 'package:uuid/uuid.dart';

import '../core/utils/time_parser.dart';
import '../models/image_item.dart';
import 'timing_engine.dart';

/// Service dedicated to clip-level operations: splitting, cutting, deleting, and duplicating.
class ClipEditingService {
  static const _uuid = Uuid();

  /// Splits the image clip currently beneath [playheadMs] into two independent clips.
  /// Returns null if playhead is not inside a clip or is too close (<100ms) to an edge.
  static List<ImageItem>? splitClipAt({
    required List<ImageItem> images,
    required int playheadMs,
    int? voiceOverDurationMs,
  }) {
    if (images.isEmpty) return null;

    final activeIdx = TimingEngine.findActiveImageIndex(images, playheadMs);
    if (activeIdx < 0 || activeIdx >= images.length) return null;

    final target = images[activeIdx];
    // Prevent zero-length slices (must be at least 100ms from edges)
    if (playheadMs <= target.startMs + 100 || playheadMs >= target.endMs - 100) {
      return null;
    }

    final splitTimeStr = TimeParser.formatDetailed(playheadMs);
    final splitOffsetMs = playheadMs - target.startMs;

    final partA = target.copyWith(
      displayName: _cleanPartName(target.displayName, 1),
      userEndTimestampInput: splitTimeStr,
    );

    final partBEndStr = target.userEndTimestampInput ?? TimeParser.formatDetailed(target.endMs);

    final partB = ImageItem(
      id: _uuid.v4(),
      filePath: target.filePath,
      displayName: _cleanPartName(target.displayName, 2),
      orderIndex: target.orderIndex + 1,
      userEndTimestampInput: partBEndStr,
      fitMode: target.fitMode,
      trackId: target.trackId,
      backgroundColorValue: target.backgroundColorValue,
      backgroundGradient: target.backgroundGradient,
      sourceStartOffsetMs: target.sourceStartOffsetMs + splitOffsetMs,
      sourceDurationMs: target.sourceDurationMs,
      mediaWidth: target.mediaWidth,
      mediaHeight: target.mediaHeight,
      transform: target.transform,
      animations: target.animations,
    );

    final updated = List<ImageItem>.from(images);
    updated[activeIdx] = partA;
    updated.insert(activeIdx + 1, partB);

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
    );
  }

  /// Finds the active video clip at [playheadMs] (strictly >100ms inside its edges).
  /// Prefers [preferredClipId] when provided and matching.
  static ImageItem? findActiveVideoClipAt(
    List<ImageItem> images,
    int playheadMs, {
    String? preferredClipId,
  }) {
    bool isInsideVideo(ImageItem img) =>
        img.isVideo && playheadMs > img.startMs + 100 && playheadMs < img.endMs - 100;

    if (preferredClipId != null) {
      for (final img in images) {
        if (img.id == preferredClipId && isInsideVideo(img)) return img;
      }
    }
    for (final img in images) {
      if (isInsideVideo(img)) return img;
    }
    return null;
  }

  /// Splits the active video clip at [playheadMs] into:
  ///   1) Video before [playheadMs]
  ///   2) A [snapshotDurationMs] (default 5s) image from [snapshotPath]
  ///   3) Video after [playheadMs] (resuming from the exact split frame)
  /// Shifts any subsequent clips on the same track by +[snapshotDurationMs].
  static ({List<ImageItem> images, String snapshotId})? snapshotAndSplitVideoAt({
    required List<ImageItem> images,
    required int playheadMs,
    required String snapshotPath,
    String? preferredClipId,
    int snapshotDurationMs = 5000,
    int? voiceOverDurationMs,
  }) {
    if (images.isEmpty) return null;
    final target = findActiveVideoClipAt(
      images,
      playheadMs,
      preferredClipId: preferredClipId,
    );
    if (target == null) return null;

    final activeIdx = images.indexWhere((img) => img.id == target.id);
    if (activeIdx < 0) return null;

    final splitOffsetMs = playheadMs - target.startMs;
    final splitTimeStr = TimeParser.formatDetailed(playheadMs);
    final snapEndMs = playheadMs + snapshotDurationMs;
    final snapEndStr = TimeParser.formatDetailed(snapEndMs);
    final partBEndMs = target.endMs + snapshotDurationMs;
    final partBEndStr = TimeParser.formatDetailed(partBEndMs);
    final sourceFrameMs = target.sourceStartOffsetMs + splitOffsetMs;

    final partA = target.copyWith(
      displayName: _cleanPartName(target.displayName, 1),
      userStartTimestampInput: target.userStartTimestampInput ?? TimeParser.formatDetailed(target.startMs),
      userEndTimestampInput: splitTimeStr,
    );

    final snapshotId = _uuid.v4();
    final dotIdx = target.displayName.lastIndexOf('.');
    final baseName = dotIdx > 0 ? target.displayName.substring(0, dotIdx) : target.displayName;
    final snapshotItem = ImageItem(
      id: snapshotId,
      filePath: snapshotPath,
      displayName: '$baseName (Frame ${(sourceFrameMs / 1000).toStringAsFixed(1)}s)',
      orderIndex: target.orderIndex + 1,
      userStartTimestampInput: splitTimeStr,
      userEndTimestampInput: snapEndStr,
      fitMode: target.fitMode,
      trackId: target.trackId,
      mediaWidth: target.mediaWidth,
      mediaHeight: target.mediaHeight,
      transform: target.transform,
    );

    final partB = ImageItem(
      id: _uuid.v4(),
      filePath: target.filePath,
      displayName: _cleanPartName(target.displayName, 2),
      orderIndex: target.orderIndex + 2,
      userStartTimestampInput: snapEndStr,
      userEndTimestampInput: partBEndStr,
      fitMode: target.fitMode,
      trackId: target.trackId,
      backgroundColorValue: target.backgroundColorValue,
      backgroundGradient: target.backgroundGradient,
      sourceStartOffsetMs: sourceFrameMs,
      sourceDurationMs: target.sourceDurationMs,
      mediaWidth: target.mediaWidth,
      mediaHeight: target.mediaHeight,
      transform: target.transform,
      animations: target.animations,
      isMuted: target.isMuted,
    );

    final updated = <ImageItem>[];
    for (int i = 0; i < images.length; i++) {
      final img = images[i];
      if (i == activeIdx) {
        updated.add(partA);
        updated.add(snapshotItem);
        updated.add(partB);
      } else if (img.trackId == target.trackId && img.startMs >= target.endMs) {
        updated.add(img.copyWith(
          userStartTimestampInput: TimeParser.formatDetailed(img.startMs + snapshotDurationMs),
          userEndTimestampInput: TimeParser.formatDetailed(img.endMs + snapshotDurationMs),
        ));
      } else {
        updated.add(img);
      }
    }

    final recalculated = TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
      snapFinalImageToAudio: false,
    );
    return (images: recalculated, snapshotId: snapshotId);
  }

  /// Duplicates a clip and inserts it immediately after the original.
  static List<ImageItem> duplicateClip({
    required List<ImageItem> images,
    required String clipId,
    int? voiceOverDurationMs,
  }) {
    final idx = images.indexWhere((img) => img.id == clipId);
    if (idx < 0) return images;

    final original = images[idx];
    final copy = ImageItem(
      id: _uuid.v4(),
      filePath: original.filePath,
      displayName: '${original.displayName} (Copy)',
      orderIndex: original.orderIndex + 1,
      userEndTimestampInput: null,
      fitMode: original.fitMode,
      trackId: original.trackId,
      backgroundColorValue: original.backgroundColorValue,
      backgroundGradient: original.backgroundGradient,
    );

    final updated = List<ImageItem>.from(images);
    updated.insert(idx + 1, copy);

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
    );
  }

  /// Removes a clip from the sequence with ripple adjustment.
  static List<ImageItem> deleteClip({
    required List<ImageItem> images,
    required String clipId,
    bool ripple = true,
    int? voiceOverDurationMs,
  }) {
    if (!ripple) {
      return deleteClipPreservingGaps(
        images: images,
        clipIdsToDelete: {clipId},
        voiceOverDurationMs: voiceOverDurationMs,
      );
    }
    final filtered = images.where((img) => img.id != clipId).toList();
    return TimingEngine.calculateSequence(
      images: filtered,
      voiceOverDurationMs: voiceOverDurationMs,
    );
  }

  /// Removes one or multiple clips while leaving blank empty regions (gaps) in their place,
  /// preserving the tracks and timeline positioning of all other clips.
  static List<ImageItem> deleteClipPreservingGaps({
    required List<ImageItem> images,
    required Set<String> clipIdsToDelete,
    int? voiceOverDurationMs,
  }) {
    if (images.isEmpty || clipIdsToDelete.isEmpty) return images;

    final updated = <ImageItem>[];
    for (int i = 0; i < images.length; i++) {
      final img = images[i];
      if (clipIdsToDelete.contains(img.id)) {
        // Skip deleted clip, leaving its exact space as a blank gap
        continue;
      }

      // Lock existing start and end times so adjacent clips do not ripple
      final startSec = (img.startMs / 1000.0).toStringAsFixed(2);
      final endSec = (img.endMs / 1000.0).toStringAsFixed(2);
      updated.add(img.copyWith(
        userStartTimestampInput: startSec,
        userEndTimestampInput: endSec,
        clearValidationError: true,
      ));
    }

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
      snapFinalImageToAudio: false,
    );
  }

  /// Trims or extends clip end boundary.
  /// If a blank gap exists immediately after [clipId], extending consumes the blank gap first
  /// without moving subsequent clips; only overflow beyond the gap pushes subsequent clips forward.
  static List<ImageItem> rippleTrimClipEnd({
    required List<ImageItem> images,
    required String clipId,
    required int newEndMs,
    int? voiceOverDurationMs,
  }) {
    final idx = images.indexWhere((img) => img.id == clipId);
    if (idx < 0) return images;

    final target = images[idx];
    final minEnd = target.startMs + 200;
    final clampedEnd = newEndMs < minEnd ? minEnd : newEndMs;
    final deltaMs = clampedEnd - target.endMs;
    if (deltaMs == 0) return images;

    // Find the immediate next clip on the same track to see if there is a blank gap after target
    ImageItem? nextOnTrack;
    for (int i = idx + 1; i < images.length; i++) {
      if (images[i].trackId == target.trackId) {
        nextOnTrack = images[i];
        break;
      }
    }

    final gapAfterTarget = nextOnTrack != null ? (nextOnTrack.startMs - target.endMs).clamp(0, 36000000) : 0;

    // If extending (deltaMs > 0): consume blank gap first, only push subsequent clips by overflow.
    // If shrinking (deltaMs < 0): if there was already a blank gap, keep subsequent clips in place;
    // if adjacent (gapAfterTarget == 0), ripple-pull subsequent clips backward.
    final int pushDeltaMs;
    if (deltaMs > 0) {
      pushDeltaMs = deltaMs > gapAfterTarget ? (deltaMs - gapAfterTarget) : 0;
    } else {
      pushDeltaMs = gapAfterTarget > 0 ? 0 : deltaMs;
    }

    final updated = <ImageItem>[];
    for (int i = 0; i < images.length; i++) {
      final img = images[i];
      if (img.trackId != target.trackId) {
        updated.add(img);
        continue;
      }
      if (i < idx) {
        updated.add(img);
      } else if (i == idx) {
        updated.add(img.copyWith(
          userStartTimestampInput: img.userStartTimestampInput ?? (img.startMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (clampedEnd / 1000.0).toStringAsFixed(2),
        ));
      } else {
        if (pushDeltaMs == 0) {
          // Lock subsequent clip at its exact position so only the blank gap shrinks/widens
          updated.add(img.copyWith(
            userStartTimestampInput: img.userStartTimestampInput ?? (img.startMs / 1000.0).toStringAsFixed(2),
            userEndTimestampInput: img.userEndTimestampInput ?? (img.endMs / 1000.0).toStringAsFixed(2),
          ));
        } else {
          final shiftedStart = img.startMs + pushDeltaMs;
          final shiftedEnd = img.endMs + pushDeltaMs;
          updated.add(img.copyWith(
            userStartTimestampInput: (shiftedStart / 1000.0).toStringAsFixed(2),
            userEndTimestampInput: (shiftedEnd / 1000.0).toStringAsFixed(2),
          ));
        }
      }
    }

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
      snapFinalImageToAudio: false,
    );
  }

  /// Trims or extends clip start boundary from the left edge.
  /// Expanding left into a blank gap reduces only the blank gap; dragging further past the
  /// previous clip's end pushes [clipId]'s end and subsequent clips forward.
  static List<ImageItem> trimClipStart({
    required List<ImageItem> images,
    required String clipId,
    required int newStartMs,
    int? voiceOverDurationMs,
  }) {
    final idx = images.indexWhere((img) => img.id == clipId);
    if (idx < 0) return images;

    final target = images[idx];
    int prevIdx = -1;
    ImageItem? prevOnTrack;
    for (int i = idx - 1; i >= 0; i--) {
      if (images[i].trackId == target.trackId) {
        prevIdx = i;
        prevOnTrack = images[i];
        break;
      }
    }

    // Expanding leftward can reduce the immediate left asset down to 200ms minimum,
    // without ever expanding rightward or pushing subsequent clips.
    final minAllowedStart = prevOnTrack != null ? prevOnTrack.startMs + 200 : 0;
    final maxAllowedStart = target.endMs - 200;
    final int actualStartMs = newStartMs < minAllowedStart
        ? minAllowedStart
        : (newStartMs > maxAllowedStart ? maxAllowedStart : newStartMs);

    final updated = <ImageItem>[];
    for (int i = 0; i < images.length; i++) {
      final img = images[i];
      if (img.trackId != target.trackId) {
        updated.add(img);
        continue;
      }
      if (i == prevIdx && actualStartMs < img.endMs) {
        updated.add(img.copyWith(
          userStartTimestampInput: (img.startMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (actualStartMs / 1000.0).toStringAsFixed(2),
        ));
      } else if (i == idx) {
        updated.add(img.copyWith(
          userStartTimestampInput: (actualStartMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (target.endMs / 1000.0).toStringAsFixed(2),
        ));
      } else {
        updated.add(img);
      }
    }

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
      snapFinalImageToAudio: false,
    );
  }

  /// Trims ONLY [clipId] so everything before [playheadMs] is deleted,
  /// leaving all other clips on the track at their exact positions.
  static List<ImageItem>? trimSingleClipBeforePlayhead({
    required List<ImageItem> images,
    required String clipId,
    required int playheadMs,
    int? voiceOverDurationMs,
  }) {
    final idx = images.indexWhere((img) => img.id == clipId);
    if (idx < 0) return null;
    final target = images[idx];
    if (playheadMs <= target.startMs + 100 || playheadMs >= target.endMs - 100) {
      return null;
    }

    final cutDelta = playheadMs - target.startMs;
    final updated = <ImageItem>[];
    for (int i = 0; i < images.length; i++) {
      final img = images[i];
      if (i == idx) {
        updated.add(img.copyWith(
          userStartTimestampInput: TimeParser.formatDetailed(playheadMs),
          userEndTimestampInput: TimeParser.formatDetailed(target.endMs),
          sourceStartOffsetMs: img.isVideo ? (img.sourceStartOffsetMs + cutDelta) : img.sourceStartOffsetMs,
        ));
      } else if (img.trackId == target.trackId) {
        updated.add(img.copyWith(
          userStartTimestampInput: img.userStartTimestampInput ?? TimeParser.formatDetailed(img.startMs),
          userEndTimestampInput: img.userEndTimestampInput ?? TimeParser.formatDetailed(img.endMs),
        ));
      } else {
        updated.add(img);
      }
    }

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
      snapFinalImageToAudio: false,
    );
  }

  /// Cuts and deletes everything after [playheadMs] on ONLY [clipId],
  /// leaving all other clips on the track at their exact positions.
  static List<ImageItem>? trimSingleClipAfterPlayhead({
    required List<ImageItem> images,
    required String clipId,
    required int playheadMs,
    int? voiceOverDurationMs,
  }) {
    final idx = images.indexWhere((img) => img.id == clipId);
    if (idx < 0) return null;
    final target = images[idx];
    if (playheadMs <= target.startMs + 100 || playheadMs >= target.endMs - 100) {
      return null;
    }

    final updated = <ImageItem>[];
    for (int i = 0; i < images.length; i++) {
      final img = images[i];
      if (i == idx) {
        updated.add(img.copyWith(
          userStartTimestampInput: img.userStartTimestampInput ?? TimeParser.formatDetailed(target.startMs),
          userEndTimestampInput: TimeParser.formatDetailed(playheadMs),
        ));
      } else if (img.trackId == target.trackId) {
        updated.add(img.copyWith(
          userStartTimestampInput: img.userStartTimestampInput ?? TimeParser.formatDetailed(img.startMs),
          userEndTimestampInput: img.userEndTimestampInput ?? TimeParser.formatDetailed(img.endMs),
        ));
      } else {
        updated.add(img);
      }
    }

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
      snapFinalImageToAudio: false,
    );
  }

  static String _cleanPartName(String original, int partNum) {
    final base = original.replaceAll(RegExp(r'\s*\(Part\s*\d+\)$'), '');
    return '$base (Part $partNum)';
  }

  /// Switches [clipId] onto `[targetStartMs, targetEndMs]`. If another clip on
  /// the same track already occupies that slot, that clip moves to [clipId]'s
  /// previous `[startMs, endMs]` slot.
  static List<ImageItem> matchClipSwitchTimestamp({
    required List<ImageItem> images,
    required String clipId,
    required int targetStartMs,
    required int targetEndMs,
    int? voiceOverDurationMs,
  }) {
    final idx = images.indexWhere((img) => img.id == clipId);
    if (idx < 0 || targetEndMs <= targetStartMs) return images;

    final target = images[idx];
    String? swapId;
    int bestOverlap = 0;
    for (final other in images) {
      if (other.id == target.id || other.trackId != target.trackId) continue;
      final ovStart = other.startMs > targetStartMs ? other.startMs : targetStartMs;
      final ovEnd = other.endMs < targetEndMs ? other.endMs : targetEndMs;
      final overlap = ovEnd - ovStart;
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        swapId = other.id;
      }
    }

    final updated = <ImageItem>[];
    for (final img in images) {
      if (img.id == target.id) {
        updated.add(img.copyWith(
          userStartTimestampInput: (targetStartMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (targetEndMs / 1000.0).toStringAsFixed(2),
        ));
      } else if (swapId != null && img.id == swapId) {
        updated.add(img.copyWith(
          userStartTimestampInput: (target.startMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: (target.endMs / 1000.0).toStringAsFixed(2),
        ));
      } else if (img.trackId == target.trackId) {
        updated.add(img.copyWith(
          userStartTimestampInput: img.userStartTimestampInput ?? (img.startMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: img.userEndTimestampInput ?? (img.endMs / 1000.0).toStringAsFixed(2),
        ));
      } else {
        updated.add(img);
      }
    }

    updated.sort((a, b) {
      if (a.trackId != b.trackId) return a.trackId.compareTo(b.trackId);
      final sa = TimeParser.parseToMs(a.userStartTimestampInput ?? '') ?? a.startMs;
      final sb = TimeParser.parseToMs(b.userStartTimestampInput ?? '') ?? b.startMs;
      return sa.compareTo(sb);
    });

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
      snapFinalImageToAudio: false,
    );
  }

  /// Aligns [clipId] to `timestamps[startRowIndex]` and aligns every
  /// subsequent clip on the same track to the following timestamps. Any excess
  /// clips beyond `timestamps.length` are placed sequentially after [audioEndMs].
  static List<ImageItem> matchClipAlignAllAfter({
    required List<ImageItem> images,
    required String clipId,
    required List<({int startMs, int endMs})> timestamps,
    required int startRowIndex,
    required int audioEndMs,
    bool continuousEndingScope = true,
    int? voiceOverDurationMs,
  }) {
    final target = images.where((i) => i.id == clipId).firstOrNull;
    if (target == null || startRowIndex < 0 || startRowIndex >= timestamps.length) {
      return images;
    }

    final trackClips = images.where((i) => i.trackId == target.trackId).toList()
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    final clipIdx = trackClips.indexWhere((i) => i.id == clipId);
    if (clipIdx < 0) return images;

    final lastTsEnd = timestamps.isNotEmpty ? timestamps.last.endMs : 0;
    int excessCursor = audioEndMs > lastTsEnd ? audioEndMs : lastTsEnd;

    final replacements = <String, ImageItem>{};
    int? prevEndMs;
    for (int i = 0; i < trackClips.length; i++) {
      final c = trackClips[i];
      if (i < clipIdx) {
        replacements[c.id] = c.copyWith(
          userStartTimestampInput: c.userStartTimestampInput ?? (c.startMs / 1000.0).toStringAsFixed(2),
          userEndTimestampInput: c.userEndTimestampInput ?? (c.endMs / 1000.0).toStringAsFixed(2),
        );
        prevEndMs = c.endMs;
      } else {
        final offset = i - clipIdx;
        final rowIdx = startRowIndex + offset;
        if (rowIdx < timestamps.length) {
          final ts = timestamps[rowIdx];
          final s = continuousEndingScope
              ? (prevEndMs ?? (rowIdx == 0 ? 0 : ts.startMs))
              : ts.startMs;
          final e = ts.endMs > s + 200 ? ts.endMs : s + 200;
          prevEndMs = e;
          replacements[c.id] = c.copyWith(
            userStartTimestampInput: (s / 1000.0).toStringAsFixed(2),
            userEndTimestampInput: (e / 1000.0).toStringAsFixed(2),
          );
        } else {
          final dur = c.durationMs > 0 ? c.durationMs : 3000;
          final s = excessCursor;
          final e = s + dur;
          excessCursor = e;
          replacements[c.id] = c.copyWith(
            userStartTimestampInput: (s / 1000.0).toStringAsFixed(2),
            userEndTimestampInput: (e / 1000.0).toStringAsFixed(2),
          );
        }
      }
    }

    final updated = <ImageItem>[
      for (final img in images) replacements[img.id] ?? img,
    ];

    return TimingEngine.calculateSequence(
      images: updated,
      voiceOverDurationMs: voiceOverDurationMs,
      snapFinalImageToAudio: false,
    );
  }
}
