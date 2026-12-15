import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/services/silence_boundary_aligner.dart';

void main() {
  group('repairDegenerateWordCues', () {
    AudioWordCue cue(String text, int startMs, int endMs) =>
        AudioWordCue(text: text, startMs: startMs, endMs: endMs);

    test('a 0 ms word is extended through its real speech burst (v21)', () {
      // Whisper emitted "had" with no duration; the wave says this burst of
      // speech runs 33400-33700 with the next word starting at 33620.
      final repaired = SilenceBoundaryAligner.repairDegenerateWordCues(
        [
          cue('had', 33490, 33490),
          cue('to', 33620, 33760),
        ],
        const [(startMs: 0, endMs: 33400), (startMs: 33700, endMs: 99000)],
      );
      expect(repaired[0].startMs, 33490); // onset untouched
      expect(repaired[0].endMs, 33619); // burst end capped at nextStart - 1
      expect(repaired[1].startMs, 33620);
      expect(repaired[1].endMs, 33760); // healthy word untouched
    });

    test('ultra-short words from the debug report become readable (v21)', () {
      // The 24 ms / 31 ms / 7 ms / 16 ms words as whisper reported them,
      // each sitting in its own little speech burst.
      final repaired = SilenceBoundaryAligner.repairDegenerateWordCues(
        [
          cue('of', 5792, 5816),
          cue('three', 18230, 18261),
          cue('a', 20483, 20490),
          cue('house.', 22544, 22560),
          cue('next', 23000, 23400),
        ],
        const [
          (startMs: 0, endMs: 5700),
          (startMs: 5900, endMs: 18150),
          (startMs: 18350, endMs: 20400),
          (startMs: 20560, endMs: 22460),
          (startMs: 22700, endMs: 22930),
          (startMs: 23500, endMs: 30000),
        ],
        totalMs: 30000,
      );
      // Each degenerate word now lasts exactly its speech burst.
      expect(repaired[0].endMs, 5900);
      expect(repaired[1].endMs, 18350);
      expect(repaired[2].endMs, 20560);
      expect(repaired[3].endMs, 22700);
      // Every onset is exactly as detected.
      expect(repaired.map((w) => w.startMs).toList(), [5792, 18230, 20483, 22544, 23000]);
      // The healthy word is returned untouched.
      expect(repaired[4].endMs, 23400);
    });

    test('healthy cues are returned untouched with exact detected values (v21)', () {
      final words = [
        cue('Same', 259400, 259462),
        cue('city,', 259500, 259800),
        cue('same', 259850, 260100),
      ];
      final repaired = SilenceBoundaryAligner.repairDegenerateWordCues(
        words,
        const [(startMs: 0, endMs: 259000), (startMs: 260500, endMs: 400000)],
      );
      expect(repaired, same(words)); // not even rebuilt
    });

    test('the repair never crosses the next word and never runs away (v21)', () {
      final repaired = SilenceBoundaryAligner.repairDegenerateWordCues(
        [
          cue('stay', 562694, 562694), // 0 ms, next word far away
          cue('with', 564000, 564300),
        ],
        const [(startMs: 0, endMs: 562600), (startMs: 570000, endMs: 600000)],
        totalMs: 600000,
      );
      // The wave burst runs to 570000 but the next onset bounds it first.
      expect(repaired[0].endMs, 563999);
      expect(repaired[1].endMs, 564300);
    });

    test('maxExtendMs keeps a long burst from ballooning a word (v21)', () {
      final repaired = SilenceBoundaryAligner.repairDegenerateWordCues(
        [
          cue('a', 100, 100),
          cue('long', 9000, 9400),
        ],
        const [(startMs: 0, endMs: 50), (startMs: 8500, endMs: 99000)],
        maxExtendMs: 1600,
      );
      expect(repaired[0].endMs, 1700); // 100 + 1600, well before nextStart - 1
    });

    test('a word whose next neighbour starts at once is left alone (v21)', () {
      final words = [
        cue('it', 46960, 46960),
        cue('is', 46961, 47200),
      ];
      final repaired = SilenceBoundaryAligner.repairDegenerateWordCues(
        words,
        const [(startMs: 0, endMs: 46900), (startMs: 47300, endMs: 99999)],
      );
      // nextStart - 1 == startMs: nothing sane to extend to, keep as detected.
      expect(repaired[0].endMs, 46960);
    });

    test('without wave silences the cues stay exactly as detected (v21)', () {
      final words = [
        cue('had', 33490, 33490),
        cue('to', 33620, 33760),
      ];
      final repaired = SilenceBoundaryAligner.repairDegenerateWordCues(words, const []);
      expect(repaired, same(words));
    });
  });
}
