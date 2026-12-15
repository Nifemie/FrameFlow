import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/audio_editing_service.dart';

AudioClipItem clip(String id, {int start = 1000, int dur = 2000}) =>
    AudioClipItem(
      id: id,
      filePath: 'C:/audio/voice.wav',
      fileName: 'voice.wav',
      startTimelineMs: start,
      durationMs: dur,
      orderIndex: 0,
    );

void main() {
  group('AudioEditingService.duplicateClips', () {

    test('the Duplicate menu copy starts where the original ends', () {
      final out = AudioEditingService.duplicateClips(
        clips: [clip('a')],
        clipIds: ['a'],
      );
      expect(out.length, 2);
      expect(out[0].id, 'a');
      expect(out[1].id, isNot('a'));
      expect(out[1].startTimelineMs, 3000);
      expect(out[1].durationMs, 2000);
      // The copy must keep the source file so cached transcripts and word
      // cues still apply to it.
      expect(out[1].filePath, 'C:/audio/voice.wav');
      expect(out[1].fileName, 'voice.wav (Copy)');
    });

    test('the Shift+drag copy starts at the original position', () {
      final out = AudioEditingService.duplicateClips(
        clips: [clip('a', start: 5000)],
        clipIds: ['a'],
        placeAfterOriginal: false,
      );
      expect(out.length, 2);
      expect(out[1].startTimelineMs, 5000);
    });

    test('unknown ids leave the list unchanged', () {
      final out = AudioEditingService.duplicateClips(
        clips: [clip('a')],
        clipIds: ['nope'],
      );
      expect(out.length, 1);
      expect(out[0].id, 'a');
    });

    test('a Duplicate-menu copy is pushed clear of clips it would cover', () {
      final out = AudioEditingService.duplicateClips(
        clips: [
          clip('a', start: 0, dur: 2000),
          clip('b', start: 2000, dur: 2000),
        ],
        clipIds: ['a'],
      );
      expect(out.length, 3);
      final copy = out.firstWhere((c) => c.id != 'a' && c.id != 'b');
      expect(copy.startTimelineMs, 4000); // sits next to b, never on top
    });

    test('pushPastOverlaps settles a dropped copy next to its neighbour', () {
      final out = AudioEditingService.pushPastOverlaps(
        [
          clip('orig', start: 0, dur: 2000),
          clip('copy', start: 500, dur: 2000),
        ],
        ['copy'],
      );
      expect(out[1].startTimelineMs, 2000);
    });
  });

  group('deleteAudioClip keeps the other clips in place (v16)', () {
    test('deleting one clip leaves the survivor where it was', () {
      final out = AudioEditingService.deleteAudioClip(
        clips: [
          clip('a', start: 5000, dur: 2000),
          clip('b', start: 7000, dur: 2000),
        ],
        clipId: 'b',
        ripple: false,
      );
      expect(out.length, 1);
      expect(out[0].id, 'a');
      expect(out[0].startTimelineMs, 5000); // never re-packed to 0
    });

    test('deleting never touches clips on other tracks', () {
      final out = AudioEditingService.deleteAudioClip(
        clips: [
          clip('a', start: 5000, dur: 2000),
          clip('b', start: 500, dur: 2000).copyWith(trackId: 'track_a2'),
        ],
        clipId: 'a',
        ripple: false,
      );
      expect(out.length, 1);
      expect(out[0].trackId, 'track_a2');
      expect(out[0].startTimelineMs, 500);
    });
  });
}
