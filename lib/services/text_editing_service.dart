import 'package:uuid/uuid.dart';
import '../models/text_overlay_item.dart';

class TextEditingService {
  static const _uuid = Uuid();

  static TextOverlayItem createDefaultOverlay({
    required int startMs,
    int durationMs = 3000,
    String text = 'FrameFlow Title',
  }) {
    return TextOverlayItem(
      id: _uuid.v4(),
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
    final sorted = List<TextOverlayItem>.from(list)
      ..sort((a, b) {
        final cmp = a.startMs.compareTo(b.startMs);
        if (cmp != 0) return cmp;
        if (anchorId != null) {
          if (a.id == anchorId && b.id != anchorId) return -1;
          if (b.id == anchorId && a.id != anchorId) return 1;
        }
        return a.id.compareTo(b.id);
      });

    final result = <TextOverlayItem>[];
    int prevEndMs = 0;
    for (int i = 0; i < sorted.length; i++) {
      final item = sorted[i];
      final safeStart = item.startMs < 0 ? 0 : item.startMs;
      final clampedStart = i == 0 ? safeStart : (safeStart < prevEndMs ? prevEndMs : safeStart);
      final updated = clampedStart == item.startMs ? item : item.copyWith(startMs: clampedStart);
      result.add(updated);
      prevEndMs = updated.endMs;
    }
    return result;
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
