import 'package:flutter/foundation.dart';

@immutable
class AssetBinItem {
  final String id;
  final String filePath;
  final String displayName;
  final bool isVideo;
  final bool isAudio;
  final int sourceStartOffsetMs;
  final int? customEndOffsetMs;
  final int? sourceDurationMs;
  final int orderIndex;

  const AssetBinItem({
    required this.id,
    required this.filePath,
    required this.displayName,
    this.isVideo = false,
    this.isAudio = false,
    this.sourceStartOffsetMs = 0,
    this.customEndOffsetMs,
    this.sourceDurationMs,
    required this.orderIndex,
  });

  bool get hasTrim =>
      (isVideo || isAudio) &&
      (sourceStartOffsetMs > 0 ||
          (customEndOffsetMs != null &&
              (sourceDurationMs == null || customEndOffsetMs! < sourceDurationMs!)));

  int? get trimmedDurationMs {
    if (!isVideo && !isAudio) return null;
    final end = customEndOffsetMs ?? sourceDurationMs;
    if (end == null || end <= sourceStartOffsetMs) return null;
    return end - sourceStartOffsetMs;
  }

  AssetBinItem copyWith({
    String? id,
    String? filePath,
    String? displayName,
    bool? isVideo,
    bool? isAudio,
    int? sourceStartOffsetMs,
    int? customEndOffsetMs,
    bool clearCustomEnd = false,
    int? sourceDurationMs,
    int? orderIndex,
  }) {
    return AssetBinItem(
      id: id ?? this.id,
      filePath: filePath ?? this.filePath,
      displayName: displayName ?? this.displayName,
      isVideo: isVideo ?? this.isVideo,
      isAudio: isAudio ?? this.isAudio,
      sourceStartOffsetMs: sourceStartOffsetMs ?? this.sourceStartOffsetMs,
      customEndOffsetMs: clearCustomEnd ? null : (customEndOffsetMs ?? this.customEndOffsetMs),
      sourceDurationMs: sourceDurationMs ?? this.sourceDurationMs,
      orderIndex: orderIndex ?? this.orderIndex,
    );
  }
}
