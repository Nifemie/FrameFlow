import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/constants/app_constants.dart';
import 'asset_animation.dart';
import 'asset_transform.dart';
import 'gradient_spec.dart';

enum ImageFitMode { fit, fill, blurredBackground, center }

@immutable
class ImageItem {
  final String id;
  final String filePath;
  final String displayName;
  final int orderIndex;
  final String? userStartTimestampInput;
  final String? userEndTimestampInput;
  final int startMs;
  final int endMs;
  final int durationMs;
  final ImageFitMode fitMode;
  final String? validationError;
  final int? backgroundColorValue;

  /// Optional gradient fill for colour mattes. Overrides [backgroundColorValue] when set.
  final GradientSpec? backgroundGradient;
  final String trackId;
  final AssetTransform transform;
  final List<AssetAnimation> animations;
  final int? mediaWidth;
  final int? mediaHeight;
  final int? sourceDurationMs;
  final int sourceStartOffsetMs;
  final bool isMuted;
  final bool isMarked;

  const ImageItem({
    required this.id,
    required this.filePath,
    required this.displayName,
    required this.orderIndex,
    this.userStartTimestampInput,
    this.userEndTimestampInput,
    this.startMs = 0,
    this.endMs = 0,
    this.durationMs = 0,
    this.fitMode = ImageFitMode.fit,
    this.validationError,
    this.backgroundColorValue,
    this.backgroundGradient,
    this.trackId = 'track_v1',
    this.transform = AssetTransform.identity,
    this.animations = const [],
    this.mediaWidth,
    this.mediaHeight,
    this.sourceDurationMs,
    this.sourceStartOffsetMs = 0,
    this.isMuted = false,
    this.isMarked = false,
  });

  bool get isColorBackground => backgroundColorValue != null;
  Color? get backgroundColor => backgroundColorValue != null ? Color(backgroundColorValue!) : null;
  bool get isVideo => filePath.isNotEmpty && AppConstants.isVideoFile(filePath);
  bool get isImage => filePath.isNotEmpty && !isColorBackground && !isVideo;

  ImageItem copyWith({
    String? id,
    String? filePath,
    String? displayName,
    int? orderIndex,
    String? userStartTimestampInput,
    String? userEndTimestampInput,
    int? startMs,
    int? endMs,
    int? durationMs,
    ImageFitMode? fitMode,
    String? validationError,
    bool clearValidationError = false,
    bool clearStartTimestamp = false,
    bool clearBackgroundColor = false,
    int? backgroundColorValue,
    GradientSpec? backgroundGradient,
    bool clearBackgroundGradient = false,
    String? trackId,
    AssetTransform? transform,
    List<AssetAnimation>? animations,
    int? mediaWidth,
    int? mediaHeight,
    int? sourceDurationMs,
    int? sourceStartOffsetMs,
    bool? isMuted,
    bool? isMarked,
  }) {
    return ImageItem(
      id: id ?? this.id,
      filePath: filePath ?? this.filePath,
      displayName: displayName ?? this.displayName,
      orderIndex: orderIndex ?? this.orderIndex,
      userStartTimestampInput: clearStartTimestamp ? null : (userStartTimestampInput ?? this.userStartTimestampInput),
      userEndTimestampInput: userEndTimestampInput ?? this.userEndTimestampInput,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      durationMs: durationMs ?? this.durationMs,
      fitMode: fitMode ?? this.fitMode,
      validationError: clearValidationError ? null : (validationError ?? this.validationError),
      backgroundColorValue: clearBackgroundColor ? null : (backgroundColorValue ?? this.backgroundColorValue),
      backgroundGradient: (clearBackgroundColor || clearBackgroundGradient) ? null : (backgroundGradient ?? this.backgroundGradient),
      trackId: trackId ?? this.trackId,
      transform: transform ?? this.transform,
      animations: animations ?? this.animations,
      mediaWidth: mediaWidth ?? this.mediaWidth,
      mediaHeight: mediaHeight ?? this.mediaHeight,
      sourceDurationMs: sourceDurationMs ?? this.sourceDurationMs,
      sourceStartOffsetMs: sourceStartOffsetMs ?? this.sourceStartOffsetMs,
      isMuted: isMuted ?? this.isMuted,
      isMarked: isMarked ?? this.isMarked,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ImageItem &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          filePath == other.filePath &&
          displayName == other.displayName &&
          orderIndex == other.orderIndex &&
          userStartTimestampInput == other.userStartTimestampInput &&
          userEndTimestampInput == other.userEndTimestampInput &&
          startMs == other.startMs &&
          endMs == other.endMs &&
          durationMs == other.durationMs &&
          fitMode == other.fitMode &&
          validationError == other.validationError &&
          backgroundColorValue == other.backgroundColorValue &&
          backgroundGradient == other.backgroundGradient &&
          trackId == other.trackId &&
          transform == other.transform &&
          sourceStartOffsetMs == other.sourceStartOffsetMs &&
          isMuted == other.isMuted &&
          isMarked == other.isMarked &&
          listEquals(animations, other.animations);

  @override
  int get hashCode => Object.hash(
        id, filePath, displayName, orderIndex, userStartTimestampInput,
        userEndTimestampInput, startMs, endMs, durationMs, fitMode,
        validationError, backgroundColorValue, backgroundGradient, trackId, transform, sourceStartOffsetMs, isMuted, isMarked, Object.hashAll(animations),
      );
}

class TimelineClipDragPayload {
  final ImageItem primary;
  final List<ImageItem> clips;
  int pointerOffsetMs;

  TimelineClipDragPayload({
    required this.primary,
    required this.clips,
    this.pointerOffsetMs = 0,
  });

  int get spanDurationMs {
    if (clips.isEmpty) return primary.durationMs > 0 ? primary.durationMs : 5000;
    int minStart = clips.first.startMs;
    int maxEnd = clips.first.endMs;
    for (final c in clips) {
      if (c.startMs < minStart) minStart = c.startMs;
      if (c.endMs > maxEnd) maxEnd = c.endMs;
    }
    return (maxEnd - minStart).clamp(200, 36000000);
  }
}
