import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/services/clip_editing_service.dart';

void main() {
  group('Video Snapshot & Split Tests', () {
    test('findActiveVideoClipAt returns video clip only when playhead is strictly inside', () {
      const img = ImageItem(
        id: 'img1',
        filePath: 'C:/media/photo.png',
        displayName: 'photo.png',
        orderIndex: 0,
        startMs: 0,
        endMs: 3000,
        durationMs: 3000,
      );
      const vid = ImageItem(
        id: 'vid1',
        filePath: 'C:/media/clip.mp4',
        displayName: 'clip.mp4',
        orderIndex: 1,
        startMs: 3000,
        endMs: 8000,
        durationMs: 5000,
      );

      // On image -> null
      expect(ClipEditingService.findActiveVideoClipAt([img, vid], 1500), isNull);
      // Too close to edge -> null
      expect(ClipEditingService.findActiveVideoClipAt([img, vid], 3050), isNull);
      // Inside video -> vid1
      expect(ClipEditingService.findActiveVideoClipAt([img, vid], 6000)?.id, 'vid1');
    });

    test('snapshotAndSplitVideoAt splits 5s video at 3s and inserts 5s image with video before and after', () {
      const vid = ImageItem(
        id: 'vid1',
        filePath: 'C:/media/clip.mp4',
        displayName: 'clip.mp4',
        orderIndex: 0,
        startMs: 0,
        endMs: 5000,
        durationMs: 5000,
        sourceStartOffsetMs: 1000,
        sourceDurationMs: 10000,
      );
      const nextImg = ImageItem(
        id: 'img2',
        filePath: 'C:/media/after.jpg',
        displayName: 'after.jpg',
        orderIndex: 1,
        startMs: 5000,
        endMs: 8000,
        durationMs: 3000,
        userStartTimestampInput: '00:05.000',
        userEndTimestampInput: '00:08.000',
      );

      final res = ClipEditingService.snapshotAndSplitVideoAt(
        images: [vid, nextImg],
        playheadMs: 3000,
        snapshotPath: 'C:/docs/frameflow_snapshots/snap.png',
      );

      expect(res, isNotNull);
      final list = res!.images;
      expect(list.length, 4);

      // 1) Video before snapshot: 0..3000ms, source offset 1000ms
      expect(list[0].isVideo, isTrue);
      expect(list[0].startMs, 0);
      expect(list[0].endMs, 3000);
      expect(list[0].durationMs, 3000);
      expect(list[0].sourceStartOffsetMs, 1000);

      // 2) Newly created 5s image: 3000..8000ms
      expect(list[1].id, res.snapshotId);
      expect(list[1].isVideo, isFalse);
      expect(list[1].filePath, 'C:/docs/frameflow_snapshots/snap.png');
      expect(list[1].startMs, 3000);
      expect(list[1].endMs, 8000);
      expect(list[1].durationMs, 5000);

      // 3) Video after snapshot: 8000..10000ms, resumes at source offset 1000 + 3000 = 4000ms
      expect(list[2].isVideo, isTrue);
      expect(list[2].startMs, 8000);
      expect(list[2].endMs, 10000);
      expect(list[2].durationMs, 2000);
      expect(list[2].sourceStartOffsetMs, 4000);

      // 4) Subsequent clip shifted by +5000ms: 10000..13000ms
      expect(list[3].id, 'img2');
      expect(list[3].startMs, 10000);
      expect(list[3].endMs, 13000);
      expect(list[3].durationMs, 3000);
    });
  });
}
