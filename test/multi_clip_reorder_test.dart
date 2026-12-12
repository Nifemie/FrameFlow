import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/models/project.dart';
import 'package:frameflow/providers/project_provider.dart';

void main() {
  group('Selected clip group insertion', () {
    test(
      'inserts selected clips compactly before target and pushes target after',
      () {
        final a = _clip('a', 'A', 0, 1000);
        final b = _clip('b', 'B', 1000, 2000);
        final c = _clip('c', 'C', 2000, 3000);
        final d = _clip('d', 'D', 3000, 4000);
        final e = _clip('e', 'E', 4000, 5000);
        final notifier = ProjectNotifier();
        notifier.state = Project(
          id: 'project',
          name: 'Insertion test',
          images: [a, b, c, d, e],
        );

        notifier.placeClipGroupOnTrack(
          clips: [c, d],
          primaryClip: c,
          targetTrackId: c.trackId,
          startMs: b.startMs,
          groupStartMs: b.startMs,
          compact: true,
        );

        final result = notifier.state.images
          ..sort((left, right) => left.startMs.compareTo(right.startMs));
        expect(result.map((clip) => clip.displayName).toList(), [
          'A',
          'C',
          'D',
          'B',
          'E',
        ]);
        expect(result.map((clip) => clip.startMs).toList(), [
          0,
          1000,
          2000,
          3000,
          4000,
        ]);
        for (var i = 1; i < result.length; i++) {
          expect(
            result[i].startMs,
            result[i - 1].endMs,
            reason: 'Adjacent clips should have no blank space after insertion',
          );
        }
      },
    );

    test('free placement preserves the selected clips relative spacing', () {
      final a = _clip('a', 'A', 0, 1000);
      final c = _clip('c', 'C', 2000, 3000);
      final d = _clip('d', 'D', 5000, 6000);
      final notifier = ProjectNotifier();
      notifier.state = Project(
        id: 'project',
        name: 'Free move test',
        images: [a, c, d],
      );

      notifier.placeClipGroupOnTrack(
        clips: [c, d],
        primaryClip: c,
        targetTrackId: 'track_v2',
        startMs: 3000,
      );

      final moved =
          notifier.state.images
              .where((clip) => clip.id == 'c' || clip.id == 'd')
              .toList()
            ..sort((left, right) => left.startMs.compareTo(right.startMs));
      expect(moved.map((clip) => clip.startMs).toList(), [3000, 6000]);
      expect(moved[1].startMs - moved[0].startMs, 3000);
    });
  });
}

ImageItem _clip(String id, String name, int startMs, int endMs) => ImageItem(
  id: id,
  filePath: '$name.png',
  displayName: name,
  orderIndex: startMs ~/ 1000,
  startMs: startMs,
  endMs: endMs,
  durationMs: endMs - startMs,
  trackId: 'track_v1',
  userStartTimestampInput: (startMs / 1000).toStringAsFixed(2),
  userEndTimestampInput: (endMs / 1000).toStringAsFixed(2),
);
