import 'package:flutter/foundation.dart';
import '../core/utils/time_parser.dart';

@immutable
class ManualTimelineSlot {
  final int startMs;
  final int endMs;
  final String? label;

  const ManualTimelineSlot({
    required this.startMs,
    required this.endMs,
    this.label,
  });

  int get durationMs => (endMs - startMs).clamp(200, 3600000);

  String toRangeString() =>
      '${TimeParser.formatStandard(startMs)} - ${TimeParser.formatStandard(endMs)}';

  Map<String, dynamic> toJson() => {
        'startMs': startMs,
        'endMs': endMs,
        if (label != null) 'label': label,
      };

  factory ManualTimelineSlot.fromJson(Map<String, dynamic> json) =>
      ManualTimelineSlot(
        startMs: json['startMs'] as int? ?? 0,
        endMs: json['endMs'] as int? ?? 1000,
        label: json['label'] as String?,
      );
}

@immutable
class ManualTimelinePreset {
  final String id;
  final String name;
  final List<ManualTimelineSlot> slots;
  final DateTime createdAt;

  const ManualTimelinePreset({
    required this.id,
    required this.name,
    required this.slots,
    required this.createdAt,
  });

  int get totalDurationMs => slots.isEmpty ? 0 : slots.last.endMs;

  List<String> toTimestampList() => slots.map((s) => s.toRangeString()).toList();

  ManualTimelinePreset copyWith({
    String? id,
    String? name,
    List<ManualTimelineSlot>? slots,
    DateTime? createdAt,
  }) {
    return ManualTimelinePreset(
      id: id ?? this.id,
      name: name ?? this.name,
      slots: slots ?? this.slots,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'slots': slots.map((s) => s.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory ManualTimelinePreset.fromJson(Map<String, dynamic> json) =>
      ManualTimelinePreset(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? 'Untitled Timeline',
        slots: (json['slots'] as List<dynamic>? ?? const [])
            .map((s) => ManualTimelineSlot.fromJson(s as Map<String, dynamic>))
            .toList(),
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );
}
