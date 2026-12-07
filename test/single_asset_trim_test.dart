import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/models/project.dart';
import 'package:frameflow/providers/project_provider.dart';

void main() {
  group('Single-Asset Trim Before ([) and After (]) Tests', () {
    Project buildTenAssetProject() {
      final images = List<ImageItem>.generate(10, (i) {
        final isVideo = i == 4; // Asset 5 is a video
        return ImageItem(
          id: 'clip_${i + 1}',
          filePath: isVideo ? 'C:/media/clip5.mp4' : 'C:/media/img_${i + 1}.png',
          displayName: isVideo ? 'clip5.mp4' : 'img_${i + 1}.png',
          orderIndex: i,
          startMs: i * 5000,
          endMs: (i + 1) * 5000,
          durationMs: 5000,
          sourceStartOffsetMs: isVideo ? 1000 : 0,
          sourceDurationMs: isVideo ? 10000 : null,
        );
      });
      return Project(id: 'p1', name: 'Test', images: images);
    }

    test('trimSingleAssetBeforePlayhead ([) trims only asset 5 and preserves all other 9 assets', () {
      final notifier = ProjectNotifier();
      notifier.loadProject(buildTenAssetProject());

      // Playhead at 22,000ms (inside Asset 5: 20,000..25,000ms)
      final ok = notifier.trimSingleAssetBeforePlayhead(22000, selectedImageId: 'clip_5');
      expect(ok, isTrue);

      final imgs = notifier.state.images;
      expect(imgs.length, 10);
      // Assets 1..4 untouched
      for (int i = 0; i < 4; i++) {
        expect(imgs[i].startMs, i * 5000);
        expect(imgs[i].endMs, (i + 1) * 5000);
      }
      // Asset 5 trimmed before 22,000ms and video sourceStartOffsetMs advanced by 2000ms
      expect(imgs[4].startMs, 22000);
      expect(imgs[4].endMs, 25000);
      expect(imgs[4].durationMs, 3000);
      expect(imgs[4].sourceStartOffsetMs, 3000);
      // Assets 6..10 untouched
      for (int i = 5; i < 10; i++) {
        expect(imgs[i].startMs, i * 5000);
        expect(imgs[i].endMs, (i + 1) * 5000);
      }
    });

    test('trimSingleAssetAfterPlayhead (]) trims only asset 5 and preserves all other 9 assets', () {
      final notifier = ProjectNotifier();
      notifier.loadProject(buildTenAssetProject());

      // Playhead at 22,000ms (inside Asset 5: 20,000..25,000ms)
      final ok = notifier.trimSingleAssetAfterPlayhead(22000, selectedImageId: 'clip_5');
      expect(ok, isTrue);

      final imgs = notifier.state.images;
      expect(imgs.length, 10);
      // Asset 5 cut at 22,000ms
      expect(imgs[4].startMs, 20000);
      expect(imgs[4].endMs, 22000);
      expect(imgs[4].durationMs, 2000);
      // Assets 6..10 remain at their exact original timestamps
      for (int i = 5; i < 10; i++) {
        expect(imgs[i].startMs, i * 5000);
        expect(imgs[i].endMs, (i + 1) * 5000);
      }
    });

    test('trimSingleAssetBeforePlayhead and AfterPlayhead work on a single audio clip', () {
      final notifier = ProjectNotifier();
      notifier.loadProject(Project(
        id: 'p2',
        name: 'AudioTest',
        audioClips: const [
          AudioClipItem(
            id: 'a1',
            filePath: 'C:/media/voice.mp3',
            fileName: 'voice.mp3',
            startTimelineMs: 1000,
            durationMs: 6000,
            orderIndex: 0,
            fileStartOffsetMs: 500,
          ),
        ],
      ));

      final okBefore = notifier.trimSingleAssetBeforePlayhead(3000, selectedAudioId: 'a1');
      expect(okBefore, isTrue);
      expect(notifier.state.audioClips.first.startTimelineMs, 3000);
      expect(notifier.state.audioClips.first.durationMs, 4000);
      expect(notifier.state.audioClips.first.fileStartOffsetMs, 2500);

      final okAfter = notifier.trimSingleAssetAfterPlayhead(5500, selectedAudioId: 'a1');
      expect(okAfter, isTrue);
      expect(notifier.state.audioClips.first.startTimelineMs, 3000);
      expect(notifier.state.audioClips.first.durationMs, 2500);
    });
  });
}
