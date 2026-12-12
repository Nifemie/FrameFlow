import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/services/offline_stt_service.dart';

void main() {
  group('Offline STT source-range detection', () {
    test('recognizes a full-source request', () {
      expect(
        OfflineSttService.isRestrictedSourceRange(
          sourceStartOffsetMs: 0,
          sourceDurationMs: 60000,
          totalSourceDurationMs: 60000,
        ),
        isFalse,
      );
    });

    test('recognizes a clip split from the middle of its source', () {
      expect(
        OfflineSttService.isRestrictedSourceRange(
          sourceStartOffsetMs: 25000,
          sourceDurationMs: 35000,
          totalSourceDurationMs: 60000,
        ),
        isTrue,
      );
    });

    test('recognizes a shortened range that still starts at source zero', () {
      expect(
        OfflineSttService.isRestrictedSourceRange(
          sourceStartOffsetMs: 0,
          sourceDurationMs: 25000,
          totalSourceDurationMs: 60000,
        ),
        isTrue,
      );
    });
  });
}
