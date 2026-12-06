import '../models/audio_clip_item.dart';
import 'offline_timestamp_service.dart';

class CustomTimestampLine {
  final List<AudioWordCue> words;

  const CustomTimestampLine({required this.words});

  int get startMs => words.isEmpty ? 0 : words.first.startMs;
  int get endMs => words.isEmpty ? 0 : words.last.endMs;

  String get text => words
      .map((w) => w.text)
      .join(' ')
      .replaceAll(RegExp(r'\s+([.,!?;:])'), r'$1')
      .trim();

  String formatTimestamp(TimestampFormatMode mode) {
    return GeneratedTimestampRow(
      index: 1,
      startMs: startMs,
      endMs: endMs,
      text: text,
    ).formatTimestamp(mode);
  }
}

class TimestampCustomiseService {
  /// Builds initial [CustomTimestampLine]s from [wordCues], preserving
  /// [existingRows] boundaries when available.
  static List<CustomTimestampLine> buildInitialLines(
    List<AudioWordCue> wordCues, {
    List<GeneratedTimestampRow>? existingRows,
  }) {
    if (wordCues.isEmpty) return const [];

    if (existingRows != null && existingRows.isNotEmpty) {
      final lines = <CustomTimestampLine>[];
      int cursor = 0;
      for (int rIdx = 0; rIdx < existingRows.length; rIdx++) {
        final row = existingRows[rIdx];
        final isLastRow = rIdx == existingRows.length - 1;
        final bucket = <AudioWordCue>[];
        while (cursor < wordCues.length) {
          final w = wordCues[cursor];
          if (!isLastRow && w.startMs > row.endMs + 40 && bucket.isNotEmpty) {
            break;
          }
          bucket.add(w);
          cursor++;
        }
        if (bucket.isNotEmpty) {
          lines.add(CustomTimestampLine(words: bucket));
        }
      }
      if (cursor < wordCues.length) {
        lines.add(CustomTimestampLine(words: wordCues.sublist(cursor)));
      }
      if (lines.isNotEmpty) return lines;
    }

    // Fallback: sentence grouping by punctuation / pause
    final lines = <CustomTimestampLine>[];
    var buf = <AudioWordCue>[];
    for (final w in wordCues) {
      if (buf.isNotEmpty) {
        final pause = w.startMs - buf.last.endMs;
        if (RegExp(r'[.!?]$').hasMatch(buf.last.text) || pause > 650 || buf.length >= 12) {
          lines.add(CustomTimestampLine(words: buf));
          buf = <AudioWordCue>[];
        }
      }
      buf.add(w);
    }
    if (buf.isNotEmpty) {
      lines.add(CustomTimestampLine(words: buf));
    }
    return lines;
  }

  /// Splits [lineIdx] so it ends at [wordIdx] (inclusive), placing the
  /// remaining words into a new line immediately underneath.
  static List<CustomTimestampLine> splitLineAfterWord(
    List<CustomTimestampLine> lines,
    int lineIdx,
    int wordIdx,
  ) {
    if (lineIdx < 0 || lineIdx >= lines.length) return lines;
    final target = lines[lineIdx];
    if (wordIdx < 0 || wordIdx >= target.words.length - 1) return lines;

    final firstHalf = target.words.sublist(0, wordIdx + 1);
    final secondHalf = target.words.sublist(wordIdx + 1);

    final next = <CustomTimestampLine>[];
    for (int i = 0; i < lines.length; i++) {
      if (i == lineIdx) {
        next.add(CustomTimestampLine(words: firstHalf));
        next.add(CustomTimestampLine(words: secondHalf));
      } else {
        next.add(lines[i]);
      }
    }
    return next;
  }

  /// Regroups all words across [lines] into lines of [wordsPerLine] words each.
  static List<CustomTimestampLine> regroupByWordCount(
    List<CustomTimestampLine> lines,
    int wordsPerLine,
  ) {
    return regroupByPattern(lines, [wordsPerLine]);
  }

  /// Regroups all words across [lines] using a per-line [pattern] of word counts
  /// (e.g. `[5, 3, 4]` makes line 1 have 5 words, line 2 have 3 words, line 3 have 4 words,
  /// repeating the last count for any remaining words).
  static List<CustomTimestampLine> regroupByPattern(
    List<CustomTimestampLine> lines,
    List<int> pattern,
  ) {
    final cleanPattern = pattern.map((n) => n.clamp(1, 50)).toList();
    if (cleanPattern.isEmpty) return lines;
    final allWords = [for (final l in lines) ...l.words];
    if (allWords.isEmpty) return const [];

    final result = <CustomTimestampLine>[];
    int cursor = 0;
    int patIdx = 0;
    while (cursor < allWords.length) {
      final count = cleanPattern[patIdx < cleanPattern.length ? patIdx : cleanPattern.length - 1];
      final end = (cursor + count < allWords.length) ? cursor + count : allWords.length;
      result.add(CustomTimestampLine(words: allWords.sublist(cursor, end)));
      cursor = end;
      patIdx++;
    }
    return result;
  }

  /// Inserts a dragged word block ([fromLineIdx], [wordIdx]) into the gap
  /// before [insertBeforeLineIdx] as a brand-new line, preserving chronological
  /// word order:
  /// - If [insertBeforeLineIdx] <= [fromLineIdx] (dragging up/above):
  ///   moves `0..wordIdx` from [fromLineIdx] (and any intermediate lines) into a new line before [insertBeforeLineIdx].
  /// - If [insertBeforeLineIdx] > [fromLineIdx] (dragging down/below):
  ///   moves `wordIdx..end` from [fromLineIdx] (and any intermediate lines) into a new line at [insertBeforeLineIdx].
  static List<CustomTimestampLine> insertWordAsNewLine(
    List<CustomTimestampLine> lines, {
    required int fromLineIdx,
    required int wordIdx,
    required int insertBeforeLineIdx,
  }) {
    if (fromLineIdx < 0 ||
        fromLineIdx >= lines.length ||
        insertBeforeLineIdx < 0 ||
        insertBeforeLineIdx > lines.length) {
      return lines;
    }
    final fromLine = lines[fromLineIdx];
    if (wordIdx < 0 || wordIdx >= fromLine.words.length) return lines;

    final result = <CustomTimestampLine>[];

    if (insertBeforeLineIdx <= fromLineIdx) {
      final moved = <AudioWordCue>[
        for (int k = insertBeforeLineIdx; k < fromLineIdx; k++) ...lines[k].words,
        ...fromLine.words.sublist(0, wordIdx + 1),
      ];
      final keepOnFrom = fromLine.words.sublist(wordIdx + 1);
      if (keepOnFrom.isEmpty && insertBeforeLineIdx == fromLineIdx) {
        return lines;
      }
      for (int i = 0; i < lines.length; i++) {
        if (i == insertBeforeLineIdx) {
          result.add(CustomTimestampLine(words: moved));
        }
        if (i >= insertBeforeLineIdx && i < fromLineIdx) {
          continue;
        }
        if (i == fromLineIdx) {
          if (keepOnFrom.isNotEmpty) {
            result.add(CustomTimestampLine(words: keepOnFrom));
          }
        } else {
          result.add(lines[i]);
        }
      }
    } else {
      final keepOnFrom = fromLine.words.sublist(0, wordIdx);
      final moved = <AudioWordCue>[
        ...fromLine.words.sublist(wordIdx),
        for (int k = fromLineIdx + 1; k < insertBeforeLineIdx; k++) ...lines[k].words,
      ];
      if (keepOnFrom.isEmpty && insertBeforeLineIdx == fromLineIdx + 1) {
        return lines;
      }
      for (int i = 0; i < lines.length; i++) {
        if (i == fromLineIdx) {
          if (keepOnFrom.isNotEmpty) {
            result.add(CustomTimestampLine(words: keepOnFrom));
          }
        } else if (i > fromLineIdx && i < insertBeforeLineIdx) {
          continue;
        } else {
          result.add(lines[i]);
        }
        if (i == insertBeforeLineIdx - 1) {
          result.add(CustomTimestampLine(words: moved));
        }
      }
    }

    return result;
  }

  /// Moves a dragged word block ([fromLineIdx], [wordIdx]) to [toLineIdx],
  /// preserving chronological word order:
  /// - Dragging forward (`fromLineIdx < toLineIdx`): moves from [wordIdx] to
  ///   the end of [fromLineIdx] (and any intermediate lines) to the start of [toLineIdx].
  /// - Dragging backward (`fromLineIdx > toLineIdx`): moves from the start of
  ///   [fromLineIdx] through [wordIdx] (and any intermediate lines) to the end of [toLineIdx].
  static List<CustomTimestampLine> moveWordToLine(
    List<CustomTimestampLine> lines, {
    required int fromLineIdx,
    required int wordIdx,
    required int toLineIdx,
  }) {
    if (fromLineIdx < 0 ||
        fromLineIdx >= lines.length ||
        toLineIdx < 0 ||
        toLineIdx >= lines.length ||
        fromLineIdx == toLineIdx) {
      return lines;
    }
    final fromLine = lines[fromLineIdx];
    if (wordIdx < 0 || wordIdx >= fromLine.words.length) return lines;

    final result = <CustomTimestampLine>[];

    if (fromLineIdx < toLineIdx) {
      final keepOnFrom = fromLine.words.sublist(0, wordIdx);
      final moved = <AudioWordCue>[
        ...fromLine.words.sublist(wordIdx),
        for (int k = fromLineIdx + 1; k < toLineIdx; k++) ...lines[k].words,
      ];
      for (int i = 0; i < lines.length; i++) {
        if (i == fromLineIdx) {
          if (keepOnFrom.isNotEmpty) {
            result.add(CustomTimestampLine(words: keepOnFrom));
          }
        } else if (i > fromLineIdx && i < toLineIdx) {
          continue;
        } else if (i == toLineIdx) {
          result.add(CustomTimestampLine(words: [...moved, ...lines[i].words]));
        } else {
          result.add(lines[i]);
        }
      }
    } else {
      final moved = <AudioWordCue>[
        for (int k = toLineIdx + 1; k < fromLineIdx; k++) ...lines[k].words,
        ...fromLine.words.sublist(0, wordIdx + 1),
      ];
      final keepOnFrom = fromLine.words.sublist(wordIdx + 1);
      for (int i = 0; i < lines.length; i++) {
        if (i == toLineIdx) {
          result.add(CustomTimestampLine(words: [...lines[i].words, ...moved]));
        } else if (i > toLineIdx && i < fromLineIdx) {
          continue;
        } else if (i == fromLineIdx) {
          if (keepOnFrom.isNotEmpty) {
            result.add(CustomTimestampLine(words: keepOnFrom));
          }
        } else {
          result.add(lines[i]);
        }
      }
    }

    return result;
  }

  /// Converts [CustomTimestampLine]s back into [GeneratedTimestampRow]s.
  static List<GeneratedTimestampRow> toGeneratedRows(List<CustomTimestampLine> lines) {
    return [
      for (int i = 0; i < lines.length; i++)
        GeneratedTimestampRow(
          index: i + 1,
          startMs: lines[i].startMs,
          endMs: lines[i].endMs,
          text: lines[i].text,
        ),
    ];
  }
}
