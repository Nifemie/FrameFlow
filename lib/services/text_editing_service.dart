import 'package:uuid/uuid.dart';
import '../models/text_overlay_item.dart';

class TextEditingService {
  static const _uuid = Uuid();

  static TextOverlayItem createDefaultOverlay({
    required int startMs,
    int durationMs = 3000,
    String text = 'FrameFlow Title',
    String? trackId,
  }) {
    return TextOverlayItem(
      id: _uuid.v4(),
      trackId: trackId,
      text: text,
      startMs: startMs,
      durationMs: durationMs,
    );
  }

  /// Ensures text overlays never overlap by pushing any overlapping item
  /// immediately next to the preceding item (`startMs = prev.endMs`).
  static List<TextOverlayItem> resolveNoOverlap(
    List<TextOverlayItem> list, {
    String? anchorId,
  }) {
    if (list.length <= 1) return list;
    final byTrack = <String?, List<TextOverlayItem>>{};
    for (final item in list) {
      byTrack.putIfAbsent(item.trackId, () => []).add(item);
    }
    final resolvedById = <String, TextOverlayItem>{};
    for (final group in byTrack.values) {
      final sorted = List<TextOverlayItem>.from(group)..sort((a, b) {
        final cmp = a.startMs.compareTo(b.startMs);
        if (cmp != 0) return cmp;
        if (anchorId != null) {
          if (a.id == anchorId && b.id != anchorId) return -1;
          if (b.id == anchorId && a.id != anchorId) return 1;
        }
        return a.id.compareTo(b.id);
      });
      var prevEndMs = 0;
      for (var i = 0; i < sorted.length; i++) {
        final item = sorted[i];
        final safeStart = item.startMs < 0 ? 0 : item.startMs;
        final clampedStart = i == 0 ? safeStart : (safeStart < prevEndMs ? prevEndMs : safeStart);
        final updated = clampedStart == item.startMs ? item : item.copyWith(startMs: clampedStart);
        resolvedById[updated.id] = updated;
        prevEndMs = updated.endMs;
      }
    }
    return list.map((item) => resolvedById[item.id] ?? item).toList();
  }

  static List<TextOverlayItem> addOverlay(List<TextOverlayItem> list, TextOverlayItem item) {
    return resolveNoOverlap([...list, item], anchorId: item.id);
  }

  static List<TextOverlayItem> updateOverlay(List<TextOverlayItem> list, TextOverlayItem updated) {
    final mapped = list.map((item) => item.id == updated.id ? updated : item).toList();
    return resolveNoOverlap(mapped, anchorId: updated.id);
  }

  static List<TextOverlayItem> deleteOverlay(List<TextOverlayItem> list, String id) {
    return list.where((item) => item.id != id).toList();
  }

  static List<TextOverlayItem> trimOverlay(List<TextOverlayItem> list, String id, {int? startMs, int? durationMs}) {
    final mapped = list.map((item) {
      if (item.id != id) return item;
      final newStart = startMs != null ? (startMs < 0 ? 0 : startMs) : item.startMs;
      final newDur = durationMs != null ? (durationMs < 200 ? 200 : durationMs) : item.durationMs;
      return item.copyWith(startMs: newStart, durationMs: newDur);
    }).toList();
    return resolveNoOverlap(mapped, anchorId: id);
  }

  static List<TextOverlayItem> findActiveOverlays(List<TextOverlayItem> list, int playheadMs) {
    return list.where((item) => playheadMs >= item.startMs && playheadMs <= item.endMs).toList();
  }
}
