import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/image_item.dart';
import '../models/manual_timeline_preset.dart';

final manualTimelinesProvider =
    StateNotifierProvider<ManualTimelineNotifier, List<ManualTimelinePreset>>(
  (ref) => ManualTimelineNotifier(),
);

class ManualTimelineNotifier extends StateNotifier<List<ManualTimelinePreset>> {
  static const _uuid = Uuid();

  ManualTimelineNotifier() : super(const []) {
    _load();
  }

  Future<File?> _getStorageFile() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}\\manual_timelines.json');
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    try {
      final file = await _getStorageFile();
      if (file == null || !await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;
      state = decoded
          .map((e) => ManualTimelinePreset.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final file = await _getStorageFile();
      if (file == null) return;
      await file.writeAsString(
        const JsonEncoder.withIndent('  ')
            .convert(state.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<ManualTimelinePreset> addPreset({
    required String name,
    required List<ManualTimelineSlot> slots,
  }) async {
    final preset = ManualTimelinePreset(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? 'Manual Timeline ${state.length + 1}' : name.trim(),
      slots: slots,
      createdAt: DateTime.now(),
    );
    state = [preset, ...state];
    await _save();
    return preset;
  }

  Future<void> updatePreset(ManualTimelinePreset updated) async {
    state = state.map((p) => p.id == updated.id ? updated : p).toList();
    await _save();
  }

  Future<void> deletePreset(String id) async {
    state = state.where((p) => p.id != id).toList();
    await _save();
  }

  Future<ManualTimelinePreset?> captureFromTrack({
    required String name,
    required List<ImageItem> trackClips,
  }) async {
    if (trackClips.isEmpty) return null;
    final sorted = List<ImageItem>.from(trackClips)
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    final slots = sorted
        .map((c) => ManualTimelineSlot(
              startMs: c.startMs,
              endMs: c.endMs,
              label: c.displayName,
            ))
        .toList();
    return addPreset(name: name, slots: slots);
  }
}
