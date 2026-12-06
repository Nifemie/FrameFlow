import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/core/constants/app_constants.dart';
import 'package:frameflow/models/asset_transform.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/providers/selection_provider.dart';
import 'package:frameflow/services/alignment_service.dart';
import 'package:frameflow/services/clip_editing_service.dart';
import 'package:frameflow/services/timeline_arrangement_service.dart';

void main() {
  group('Video & Media Import Constants Tests', () {
    test('Recognizes video file formats', () {
      expect(AppConstants.isVideoFile('video.mp4'), isTrue);
      expect(AppConstants.isVideoFile('clip.MOV'), isTrue);
      expect(AppConstants.isVideoFile('movie.webm'), isTrue);
      expect(AppConstants.isVideoFile('capture.avi'), isTrue);
      expect(AppConstants.isVideoFile('stream.mkv'), isTrue);
      expect(AppConstants.isVideoFile('photo.png'), isFalse);
    });

    test('Recognizes image and audio file formats', () {
      expect(AppConstants.isImageFile('photo.jpg'), isTrue);
      expect(AppConstants.isImageFile('pic.png'), isTrue);
      expect(AppConstants.isAudioFile('narration.mp3'), isTrue);
      expect(AppConstants.isAudioFile('track.wav'), isTrue);
    });
  });

  group('Gap-Preserving Clip Deletion Tests', () {
    test('Deleting middle clip leaves an empty gap and preserves timing of adjacent clips', () {
      const clipA = ImageItem(
        id: 'clipA', filePath: 'a.png', displayName: 'Clip A', orderIndex: 0,
        startMs: 0, endMs: 5000, durationMs: 5000, userStartTimestampInput: '0.00', userEndTimestampInput: '5.00',
      );
      const clipB = ImageItem(
        id: 'clipB', filePath: 'b.png', displayName: 'Clip B', orderIndex: 1,
        startMs: 5000, endMs: 10000, durationMs: 5000, userStartTimestampInput: '5.00', userEndTimestampInput: '10.00',
      );
      const clipC = ImageItem(
        id: 'clipC', filePath: 'c.png', displayName: 'Clip C', orderIndex: 2,
        startMs: 10000, endMs: 15000, durationMs: 5000, userStartTimestampInput: '10.00', userEndTimestampInput: '15.00',
      );

      final initial = [clipA, clipB, clipC];
      final result = ClipEditingService.deleteClipPreservingGaps(
        images: initial,
        clipIdsToDelete: {'clipB'},
      );

      expect(result.length, equals(2));
      expect(result.first.id, equals('clipA'));
      expect(result.first.startMs, equals(0));
      expect(result.first.endMs, equals(5000));

      // Clip C must remain at 10000 to 15000 — NOT rippled back to 5000!
      expect(result.last.id, equals('clipC'));
      expect(result.last.startMs, equals(10000));
      expect(result.last.endMs, equals(15000));
    });

    test('Deleting multiple clips leaves multiple respective gaps', () {
      const clipA = ImageItem(
        id: 'clipA', filePath: 'a.png', displayName: 'Clip A', orderIndex: 0,
        startMs: 0, endMs: 4000, durationMs: 4000, userStartTimestampInput: '0.00', userEndTimestampInput: '4.00',
      );
      const clipB = ImageItem(
        id: 'clipB', filePath: 'b.png', displayName: 'Clip B', orderIndex: 1,
        startMs: 4000, endMs: 8000, durationMs: 4000, userStartTimestampInput: '4.00', userEndTimestampInput: '8.00',
      );
      const clipC = ImageItem(
        id: 'clipC', filePath: 'c.png', displayName: 'Clip C', orderIndex: 2,
        startMs: 8000, endMs: 12000, durationMs: 4000, userStartTimestampInput: '8.00', userEndTimestampInput: '12.00',
      );
      const clipD = ImageItem(
        id: 'clipD', filePath: 'd.png', displayName: 'Clip D', orderIndex: 3,
        startMs: 12000, endMs: 16000, durationMs: 4000, userStartTimestampInput: '12.00', userEndTimestampInput: '16.00',
      );

      final result = ClipEditingService.deleteClipPreservingGaps(
        images: [clipA, clipB, clipC, clipD],
        clipIdsToDelete: {'clipB', 'clipD'},
      );

      expect(result.length, equals(2));
      expect(result[0].id, equals('clipA'));
      expect(result[0].startMs, equals(0));
      expect(result[0].endMs, equals(4000));

      expect(result[1].id, equals('clipC'));
      expect(result[1].startMs, equals(8000));
      expect(result[1].endMs, equals(12000));
    });
  });

  group('Alignment & Distribution Service Tests', () {
    test('Align single asset to canvas positions', () {
      const transform = AssetTransform(positionX: 0.2, positionY: 0.4);

      final left = AlignmentService.alignSingle(transform, AlignmentType.left);
      expect(left.positionX, equals(-0.75));

      final centerH = AlignmentService.alignSingle(transform, AlignmentType.horizontalCenter);
      expect(centerH.positionX, equals(0.0));

      final right = AlignmentService.alignSingle(transform, AlignmentType.right);
      expect(right.positionX, equals(0.75));

      final top = AlignmentService.alignSingle(transform, AlignmentType.top);
      expect(top.positionY, equals(-0.75));

      final centerV = AlignmentService.alignSingle(transform, AlignmentType.verticalCenter);
      expect(centerV.positionY, equals(0.0));

      final bottom = AlignmentService.alignSingle(transform, AlignmentType.bottom);
      expect(bottom.positionY, equals(0.75));

      final centerCanvas = AlignmentService.alignSingle(transform, AlignmentType.centerCanvas);
      expect(centerCanvas.positionX, equals(0.0));
      expect(centerCanvas.positionY, equals(0.0));
    });

    test('Align multiple assets to common edge', () {
      const item1 = ImageItem(
        id: 'item1', filePath: '1.png', displayName: 'Item 1', orderIndex: 0,
        transform: AssetTransform(positionX: -0.5, positionY: -0.2),
      );
      const item2 = ImageItem(
        id: 'item2', filePath: '2.png', displayName: 'Item 2', orderIndex: 1,
        transform: AssetTransform(positionX: 0.3, positionY: 0.4),
      );

      final alignedLeft = AlignmentService.alignMultiple(
        allImages: [item1, item2],
        targetIds: {'item1', 'item2'},
        type: AlignmentType.left,
      );

      // Both should share minX = -0.5
      expect(alignedLeft[0].transform.positionX, equals(-0.5));
      expect(alignedLeft[1].transform.positionX, equals(-0.5));

      final alignedRight = AlignmentService.alignMultiple(
        allImages: [item1, item2],
        targetIds: {'item1', 'item2'},
        type: AlignmentType.right,
      );

      // Both should share maxX = 0.3
      expect(alignedRight[0].transform.positionX, equals(0.3));
      expect(alignedRight[1].transform.positionX, equals(0.3));
    });

    test('Match Width and Match Height across selected assets', () {
      const item1 = ImageItem(
        id: 'item1', filePath: '1.png', displayName: 'Item 1', orderIndex: 0,
        transform: AssetTransform(scaleX: 1.5, scaleY: 1.2),
      );
      const item2 = ImageItem(
        id: 'item2', filePath: '2.png', displayName: 'Item 2', orderIndex: 1,
        transform: AssetTransform(scaleX: 0.8, scaleY: 0.6),
      );

      final matchedWidth = AlignmentService.alignMultiple(
        allImages: [item1, item2],
        targetIds: {'item1', 'item2'},
        type: AlignmentType.matchWidth,
      );

      expect(matchedWidth[0].transform.scaleX, equals(1.5));
      expect(matchedWidth[1].transform.scaleX, equals(1.5));
    });
  });

  group('Workspace Focus Mode Tests', () {
    test('Focus modes have expected values', () {
      expect(WorkspaceFocusMode.values.contains(WorkspaceFocusMode.normal), isTrue);
      expect(WorkspaceFocusMode.values.contains(WorkspaceFocusMode.timeline), isTrue);
      expect(WorkspaceFocusMode.values.contains(WorkspaceFocusMode.preview), isTrue);
      expect(WorkspaceFocusMode.values.contains(WorkspaceFocusMode.media), isTrue);
    });
  });

  group('Caption Pack Left Tests', () {
    test('autoArrangeCaptionsFromLeft packs captions sequentially from 0ms', () {
      const c1 = TextOverlayItem(id: 'c1', text: 'Second', startMs: 5000, durationMs: 1200);
      const c2 = TextOverlayItem(id: 'c2', text: 'First', startMs: 1000, durationMs: 1500);
      const c3 = TextOverlayItem(id: 'c3', text: 'Third', startMs: 9000, durationMs: 800);

      final packed = TimelineArrangementService.autoArrangeCaptionsFromLeft([c1, c2, c3]);

      expect(packed.map((c) => c.id).toList(), equals(['c2', 'c1', 'c3']));
      expect(packed[0].startMs, equals(0));
      expect(packed[0].endMs, equals(1500));
      expect(packed[1].startMs, equals(1500));
      expect(packed[1].endMs, equals(2700));
      expect(packed[2].startMs, equals(2700));
      expect(packed[2].endMs, equals(3500));
    });
  });

  group('Leftward Clip Expansion Tests', () {
    test('Expanding clip leftward reduces only immediate left clip and keeps right end fixed', () {
      const c1 = ImageItem(id: 'c1', filePath: '1.png', displayName: '1', orderIndex: 0, startMs: 0, endMs: 3000, durationMs: 3000, trackId: 'track_v1');
      const c2 = ImageItem(id: 'c2', filePath: '2.png', displayName: '2', orderIndex: 1, startMs: 3000, endMs: 6000, durationMs: 3000, trackId: 'track_v1');
      const c3 = ImageItem(id: 'c3', filePath: '3.png', displayName: '3', orderIndex: 2, startMs: 6000, endMs: 9000, durationMs: 3000, trackId: 'track_v1');

      final res = ClipEditingService.trimClipStart(
        images: [c1, c2, c3],
        clipId: 'c2',
        newStartMs: 2000,
      );

      expect(res[0].startMs, equals(0));
      expect(res[0].endMs, equals(2000));
      expect(res[1].startMs, equals(2000));
      expect(res[1].endMs, equals(6000));
      expect(res[2].startMs, equals(6000));
      expect(res[2].endMs, equals(9000));
    });
  });

  group('Match to Timestamp (Switch & Align All After) Tests', () {
    test('matchClipSwitchTimestamp swaps positions with asset on target timestamp', () {
      const c1 = ImageItem(id: 'c1', filePath: '1.png', displayName: '1', orderIndex: 0, startMs: 0, endMs: 2000, durationMs: 2000, trackId: 'track_v1');
      const c2 = ImageItem(id: 'c2', filePath: '2.png', displayName: '2', orderIndex: 1, startMs: 2000, endMs: 5000, durationMs: 3000, trackId: 'track_v1');
      const c3 = ImageItem(id: 'c3', filePath: '3.png', displayName: '3', orderIndex: 2, startMs: 5000, endMs: 8000, durationMs: 3000, trackId: 'track_v1');

      final res = ClipEditingService.matchClipSwitchTimestamp(
        images: [c1, c2, c3],
        clipId: 'c1',
        targetStartMs: 5000,
        targetEndMs: 8000,
      );

      final outC1 = res.firstWhere((c) => c.id == 'c1');
      final outC3 = res.firstWhere((c) => c.id == 'c3');
      expect(outC1.startMs, equals(5000));
      expect(outC1.endMs, equals(8000));
      expect(outC3.startMs, equals(0));
      expect(outC3.endMs, equals(2000));
    });

    test('matchClipAlignAllAfter aligns clip and following clips and pushes excess past audio', () {
      const c1 = ImageItem(id: 'c1', filePath: '1.png', displayName: '1', orderIndex: 0, startMs: 0, endMs: 1000, durationMs: 1000, trackId: 'track_v1');
      const c2 = ImageItem(id: 'c2', filePath: '2.png', displayName: '2', orderIndex: 1, startMs: 1000, endMs: 2500, durationMs: 1500, trackId: 'track_v1');
      const c3 = ImageItem(id: 'c3', filePath: '3.png', displayName: '3', orderIndex: 2, startMs: 2500, endMs: 4000, durationMs: 1500, trackId: 'track_v1');
      const c4 = ImageItem(id: 'c4', filePath: '4.png', displayName: '4', orderIndex: 3, startMs: 4000, endMs: 6000, durationMs: 2000, trackId: 'track_v1');

      final timestamps = [
        (startMs: 0, endMs: 1000),
        (startMs: 1500, endMs: 3000),
        (startMs: 3000, endMs: 5000),
      ];

      final res = ClipEditingService.matchClipAlignAllAfter(
        images: [c1, c2, c3, c4],
        clipId: 'c2',
        timestamps: timestamps,
        startRowIndex: 1,
        audioEndMs: 6000,
      );

      expect(res[0].startMs, equals(0));
      expect(res[0].endMs, equals(1000));
      // Continuous ending-timestamp scope: c2 starts at c1.endMs (1000ms) instead of 1500ms
      expect(res[1].startMs, equals(1000));
      expect(res[1].endMs, equals(3000));
      expect(res[2].startMs, equals(3000));
      expect(res[2].endMs, equals(5000));
      // Excess c4 pushed outside audio range (starts at 6000ms)
      expect(res[3].startMs, equals(6000));
      expect(res[3].endMs, equals(8000));
    });
  });
}
