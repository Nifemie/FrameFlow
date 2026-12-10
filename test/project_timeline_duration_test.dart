import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/models/project.dart';
import 'package:frameflow/models/text_overlay_item.dart';

void main() {
  group('Project.totalDurationMs', () {
    test('includes the end of a text overlay that extends beyond media', () {
      const project = Project(
        id: 'project',
        name: 'Duration test',
        textOverlays: [
          TextOverlayItem(
            id: 'caption',
            text: 'Later caption',
            startMs: 5000,
            durationMs: 3000,
          ),
        ],
      );

      expect(project.totalDurationMs, 8000);
    });

    test('uses the latest end across image, audio, and text content', () {
      const project = Project(
        id: 'project',
        name: 'Duration test',
        images: [
          ImageItem(
            id: 'image',
            filePath: 'image.png',
            displayName: 'Image',
            orderIndex: 0,
            endMs: 10000,
          ),
        ],
        audioClips: [
          AudioClipItem(
            id: 'audio',
            filePath: 'audio.wav',
            fileName: 'Audio',
            startTimelineMs: 5000,
            durationMs: 7000,
            orderIndex: 0,
          ),
        ],
        textOverlays: [
          TextOverlayItem(
            id: 'caption',
            text: 'Caption',
            startMs: 2000,
            durationMs: 5000,
          ),
        ],
      );

      expect(project.totalDurationMs, 12000);
    });
  });
}
