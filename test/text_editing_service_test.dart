import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/text_editing_service.dart';

void main() {
  group('TextEditingService No-Overlap Tests', () {
    test('addOverlay pushes overlapping text immediately next to previous item', () {
      const first = TextOverlayItem(
        id: 't1',
        text: 'First',
        startMs: 1000,
        durationMs: 1000,
      );
      const second = TextOverlayItem(
        id: 't2',
        text: 'Second',
        startMs: 1500,
        durationMs: 800,
      );

      final result = TextEditingService.addOverlay([first], second);
      expect(result.length, 2);
      expect(result[0].startMs, 1000);
      expect(result[0].endMs, 2000);
      expect(result[1].startMs, 2000);
      expect(result[1].endMs, 2800);
    });

    test('trimOverlay expanding into next item pushes next item immediately after it', () {
      const first = TextOverlayItem(
        id: 't1',
        text: 'First',
        startMs: 0,
        durationMs: 500,
      );
      const second = TextOverlayItem(
        id: 't2',
        text: 'Second',
        startMs: 600,
        durationMs: 800,
      );

      final result = TextEditingService.trimOverlay([first, second], 't1', durationMs: 900);
      expect(result[0].startMs, 0);
      expect(result[0].endMs, 900);
      expect(result[1].startMs, 900);
      expect(result[1].endMs, 1700);
    });

    test('resolveNoOverlap cascades multiple overlapping items sequentially', () {
      const a = TextOverlayItem(id: 'a', text: 'A', startMs: 100, durationMs: 400);
      const b = TextOverlayItem(id: 'b', text: 'B', startMs: 200, durationMs: 300);
      const c = TextOverlayItem(id: 'c', text: 'C', startMs: 250, durationMs: 500);

      final result = TextEditingService.resolveNoOverlap([a, b, c]);
      expect(result[0].startMs, 100);
      expect(result[0].endMs, 500);
      expect(result[1].startMs, 500);
      expect(result[1].endMs, 800);
      expect(result[2].startMs, 800);
      expect(result[2].endMs, 1300);
    });
  });
}
