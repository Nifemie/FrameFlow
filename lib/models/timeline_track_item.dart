import 'package:flutter/material.dart';
import 'gradient_spec.dart';

enum TrackType { backgroundUnderlay, mainVideo, overlayVideo, text, audio }

@immutable
class TimelineTrackItem {
  final String id;
  final String name;
  final TrackType type;
  final bool isVisible;
  final bool isMuted;
  final int orderIndex;
  final int? colorValue;
  final GradientSpec? colorGradient;

  const TimelineTrackItem({
    required this.id,
    required this.name,
    required this.type,
    this.isVisible = true,
    this.isMuted = false,
    required this.orderIndex,
    this.colorValue,
    this.colorGradient,
  });

  Color? get customColor => colorValue != null ? Color(colorValue!) : null;
  bool get canMute => type == TrackType.audio || type == TrackType.mainVideo || type == TrackType.overlayVideo;
  bool get isUnderlay => type == TrackType.backgroundUnderlay;
  bool get isVideoOrBg => type == TrackType.mainVideo || type == TrackType.backgroundUnderlay || type == TrackType.overlayVideo;

  TimelineTrackItem copyWith({
    String? id,
    String? name,
    TrackType? type,
    bool? isVisible,
    bool? isMuted,
    int? orderIndex,
    int? colorValue,
    GradientSpec? colorGradient,
    bool clearColor = false,
    bool clearColorGradient = false,
  }) {
    return TimelineTrackItem(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      isVisible: isVisible ?? this.isVisible,
      isMuted: isMuted ?? this.isMuted,
      orderIndex: orderIndex ?? this.orderIndex,
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
      colorGradient: clearColorGradient ? null : (colorGradient ?? this.colorGradient),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'isVisible': isVisible,
    'isMuted': isMuted,
    'orderIndex': orderIndex,
    if (colorValue != null) 'colorValue': colorValue,
    if (colorGradient != null) 'colorGradient': colorGradient!.toJson(),
  };

  factory TimelineTrackItem.fromJson(Map<String, dynamic> json) => TimelineTrackItem(
    id: json['id'] as String,
    name: json['name'] as String,
    type: TrackType.values.firstWhere((t) => t.name == json['type'], orElse: () => TrackType.mainVideo),
    isVisible: json['isVisible'] as bool? ?? true,
    isMuted: json['isMuted'] as bool? ?? false,
    orderIndex: json['orderIndex'] as int? ?? 0,
    colorValue: json['colorValue'] as int?,
    colorGradient: GradientSpec.fromJson(json['colorGradient']),
  );
}
