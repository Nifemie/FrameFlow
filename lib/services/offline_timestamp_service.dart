import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/time_parser.dart';
import '../models/audio_clip_item.dart';
import 'audio_probe_service.dart';
import 'ffmpeg_service.dart';
import 'silence_boundary_aligner.dart';
import 'sentence_segmentation_service.dart';

enum TimestampGranularity { sentence, word }

enum TimestampFormatMode {
  beginningOnly('Beginning Only'),
  endingOnly('Ending Only'),
  both('Both (Start - End)');

  final String label;
  const TimestampFormatMode(this.label);
}

class RecognizedWordToken {
  final String text;
  final int startMs;
  final int endMs;

  const RecognizedWordToken({
    required this.text,
    required this.startMs,
    required this.endMs,
  });
}

class GeneratedTimestampRow {
  final int index;
  int startMs;
  int endMs;
  String text;

  GeneratedTimestampRow({
    required this.index,
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  String formatTimestamp(TimestampFormatMode mode) {
    final beginningMs = max(0, startMs - 1);
    switch (mode) {
      case TimestampFormatMode.beginningOnly:
        return TimeParser.formatMilliseconds(beginningMs);
      case TimestampFormatMode.endingOnly:
        return TimeParser.formatMilliseconds(endMs);
      case TimestampFormatMode.both:
        return '${TimeParser.formatMilliseconds(beginningMs)} - ${TimeParser.formatMilliseconds(endMs)}';
    }
  }
}

class LastGeneratedTimestamps {
  final String audioPath;
  final String scriptText;
  final TimestampGranularity granularity;
  final TimestampFormatMode formatMode;
  /// Rows for the currently selected granularity.
  final List<GeneratedTimestampRow> rows;
  /// Optional alternate views retained so the result table can switch modes.
  final List<GeneratedTimestampRow>? sentenceRows;
  final List<GeneratedTimestampRow>? wordRows;
  final int? audioDurationMs;
  final int audioTimelineStartMs;

  const LastGeneratedTimestamps({
    required this.audioPath,
    required this.scriptText,
    required this.granularity,
    required this.formatMode,
    required this.rows,
    this.sentenceRows,
    this.wordRows,
    this.audioDurationMs,
    this.audioTimelineStartMs = 0,
  });
}

final lastGeneratedTimestampsProvider = StateProvider<LastGeneratedTimestamps?>((ref) => null);

/// Global toggle for showing spoken-word cues above audio clips on the timeline.
final showAudioWordCuesProvider = StateProvider<bool>((ref) => true);

enum AudioWordCueDisplayMode {
  allWords('All Words'),
  beginningOnly('Beginning Word Only'),
  endingOnly('Ending Word Only'),
  beginningAndEnding('Beginning & Ending Words');

  final String label;
  const AudioWordCueDisplayMode(this.label);
}

/// Controls which spoken words are rendered above the audio waveform.
final audioWordCueDisplayModeProvider =
    StateProvider<AudioWordCueDisplayMode>((ref) => AudioWordCueDisplayMode.allWords);

/// Caches the most recent aligned script & word cues per audio file path (lowercase),
/// so users who already generated timestamps don't need to re-paste the script.
final audioTranscriptCacheProvider = StateProvider<
    Map<String, ({String scriptText, List<AudioWordCue> wordCues})>>((ref) => const {});

/// Recent text copied within timestamp tools, available for quick in-app paste.
final appClipboardHistoryProvider = StateProvider<List<String>>((ref) => const []);

class AppClipboardHistory {
  static const _preferenceKey = 'frameflow_timestamp_clipboard_history';
  static const _maxEntries = 30;

  static Future<List<String>> load() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getStringList(_preferenceKey) ?? const [];
  }

  static void record(WidgetRef ref, String text) {
    if (text.trim().isEmpty) return;
    final previous = ref.read(appClipboardHistoryProvider);
    final next = [text, ...previous.where((entry) => entry != text)].take(_maxEntries).toList();
    ref.read(appClipboardHistoryProvider.notifier).state = next;
    SharedPreferences.getInstance().then((preferences) {
      preferences.setStringList(_preferenceKey, next);
    });
  }

  static void clear(WidgetRef ref) {
    ref.read(appClipboardHistoryProvider.notifier).state = const [];
    SharedPreferences.getInstance().then((preferences) => preferences.remove(_preferenceKey));
  }
}

class OfflineTimestampService {
  /// Normalizes generated rows in transcript order so late alignment/silence
  /// adjustments cannot move a later word or sentence back over an earlier one.
  /// Each non-final row extends through silence, ending 1 ms before the next row.
  static List<GeneratedTimestampRow> normalizeTimestampRows(
    List<GeneratedTimestampRow> rows,
  ) {
    if (rows.isEmpty) return const [];

    final starts = <int>[];
    var previousStart = -1;
    for (final row in rows) {
      var start = max(0, row.startMs);
      if (start <= previousStart) start = previousStart + 1;
      starts.add(start);
      previousStart = start;
    }

    return [
      for (int i = 0; i < rows.length; i++)
        GeneratedTimestampRow(
          index: rows[i].index,
          startMs: starts[i],
          endMs: i + 1 < rows.length
              ? max(starts[i], starts[i + 1] - 1)
              : max(starts[i] + 1, rows[i].endMs),
          text: rows[i].text,
        ),
    ];
  }

  /// Applies the same ordered-boundary rule to word cues before captions,
  /// exports, or generated timestamps consume transcription results.
  static List<AudioWordCue> normalizeAudioWordCues(List<AudioWordCue> cues) {
    if (cues.isEmpty) return const [];
    final starts = <int>[];
    var previousStart = -1;
    for (final cue in cues) {
      var start = max(0, cue.startMs);
      if (start <= previousStart) start = previousStart + 1;
      starts.add(start);
      previousStart = start;
    }
    return [
      for (int i = 0; i < cues.length; i++)
        AudioWordCue(
          text: cues[i].text,
          startMs: starts[i],
          // Preserve natural pauses for caption grouping, but clip any tail
          // overlap at the next word's boundary.
          endMs: i + 1 < cues.length
              ? min(max(starts[i], cues[i].endMs), starts[i + 1] - 1)
              : max(starts[i] + 1, cues[i].endMs),
        ),
    ];
  }

  /// Returns an inclusive end timestamp one millisecond before the next row
  /// starts, so silence between rows remains assigned to this row without
  /// overlapping the next one. The final row keeps its detected end.
  static int rangeStartOneMillisecondBefore(GeneratedTimestampRow row) =>
      max(0, row.startMs - 1);

  static int endBeforeNextRowStart(
    List<GeneratedTimestampRow> rows,
    int index, {
    int? audioDurationMs,
  }) {
    final row = rows[index];
    if (index + 1 < rows.length) {
      return max(row.startMs, rows[index + 1].startMs - 1);
    }
    if (audioDurationMs != null && audioDurationMs > row.startMs) {
      return audioDurationMs;
    }
    return row.endMs;
  }

  /// Detects contiguous silence intervals directly from normalized waveform [peaks].
  static List<SilenceInterval> detectSilenceIntervalsFromPeaks(
    List<double> peaks, {
    int binsPerSecond = AudioProbeService.waveformBinsPerSecond,
    int minSilenceMs = 150,
  }) {
    if (peaks.length < 4 || binsPerSecond <= 0) return const [];

    final sorted = List<double>.from(peaks)..sort();
    final noiseFloor = sorted[(peaks.length * 0.15).floor().clamp(0, peaks.length - 1)];
    final speech95 = sorted[(peaks.length * 0.95).floor().clamp(0, peaks.length - 1)];
    if (speech95 < 0.02) return const [];

    final silenceThresh = max(0.03, noiseFloor * 2.0).clamp(0.03, speech95 * 0.25);
    final msPerBin = 1000.0 / binsPerSecond;
    final minBins = max(1, (minSilenceMs / msPerBin).ceil());

    final silences = <SilenceInterval>[];
    int? runStart;
    for (int i = 0; i < peaks.length; i++) {
      if (peaks[i] <= silenceThresh) {
        runStart ??= i;
      } else if (runStart != null) {
        if (i - runStart >= minBins) {
          silences.add((
            startMs: (runStart * msPerBin).round(),
            endMs: (i * msPerBin).round(),
          ));
        }
        runStart = null;
      }
    }
    if (runStart != null && peaks.length - runStart >= minBins) {
      silences.add((
        startMs: (runStart * msPerBin).round(),
        endMs: (peaks.length * msPerBin).round(),
      ));
    }
    return silences;
  }

  /// Filters [cues] into waves separated by actual detected silence on the
  /// waveform (when [waveformPeaks] are available, or falling back to
  /// [silenceGapMs] between consecutive word cues) and keeps all words, only
  /// the beginning word, only the ending word, or both beginning and ending
  /// words of each wave.
  static List<AudioWordCue> filterWordCuesForDisplay(
    List<AudioWordCue> cues,
    AudioWordCueDisplayMode mode, {
    int silenceGapMs = 250,
    List<double>? waveformPeaks,
    int binsPerSecond = AudioProbeService.waveformBinsPerSecond,
    int minSilenceMs = 150,
  }) {
    if (mode == AudioWordCueDisplayMode.allWords || cues.isEmpty) return cues;

    final silences = (waveformPeaks != null && waveformPeaks.isNotEmpty)
        ? detectSilenceIntervalsFromPeaks(
            waveformPeaks,
            binsPerSecond: binsPerSecond,
            minSilenceMs: minSilenceMs,
          )
        : const <SilenceInterval>[];

    bool hasSilenceBetween(AudioWordCue prev, AudioWordCue next) {
      if (silences.isNotEmpty) {
        final prevCenter = (prev.startMs + prev.endMs) ~/ 2;
        final nextCenter = (next.startMs + next.endMs) ~/ 2;
        for (final s in silences) {
          final sMid = (s.startMs + s.endMs) ~/ 2;
          if (sMid > prevCenter && sMid < nextCenter) {
            return true;
          }
        }
        return false;
      }
      return next.startMs - prev.endMs >= silenceGapMs;
    }

    final waves = <List<AudioWordCue>>[];
    var currentWave = <AudioWordCue>[cues.first];
    for (int i = 1; i < cues.length; i++) {
      final prev = cues[i - 1];
      final next = cues[i];
      if (hasSilenceBetween(prev, next)) {
        waves.add(currentWave);
        currentWave = <AudioWordCue>[next];
      } else {
        currentWave.add(next);
      }
    }
    waves.add(currentWave);

    final filtered = <AudioWordCue>[];
    for (final wave in waves) {
      if (wave.isEmpty) continue;
      switch (mode) {
        case AudioWordCueDisplayMode.allWords:
          filtered.addAll(wave);
          break;
        case AudioWordCueDisplayMode.beginningOnly:
          filtered.add(wave.first);
          break;
        case AudioWordCueDisplayMode.endingOnly:
          filtered.add(wave.last);
          break;
        case AudioWordCueDisplayMode.beginningAndEnding:
          filtered.add(wave.first);
          if (wave.length > 1) {
            filtered.add(wave.last);
          }
          break;
      }
    }
    return filtered;
  }

  static Future<String?> findWhisperCli() async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final searchDirs = <String>[
      p.join('assets', 'bin'),
      p.join('data', 'flutter_assets', 'assets', 'bin'),
      'windows/runner',
      p.join(exeDir, 'data', 'flutter_assets', 'assets', 'bin'),
      p.join(exeDir, 'assets', 'bin'),
      exeDir,
      r'D:\frameflow\FrameFlow\assets\bin',
    ];
    var cur = Directory(exeDir);
    for (int i = 0; i < 6; i++) {
      searchDirs.add(p.join(cur.path, 'assets', 'bin'));
      final parent = cur.parent;
      if (parent.path == cur.path) break;
      cur = parent;
    }
    for (final dir in searchDirs) {
      for (final name in ['whisper-cli.exe', 'main.exe']) {
        final candidate = p.join(dir, name);
        if (File(candidate).existsSync()) return candidate;
      }
    }
    return null;
  }

  static Future<String?> findWhisperModel({bool highAccuracy = false}) async {
    final names = highAccuracy
        ? ['ggml-base.en.bin', 'ggml-tiny.en.bin', 'ggml-base.bin', 'ggml-tiny.bin']
        : ['ggml-tiny.en.bin', 'ggml-base.en.bin', 'ggml-tiny.bin', 'ggml-base.bin'];
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final searchDirs = <String>[
      p.join('assets', 'bin'),
      p.join('data', 'flutter_assets', 'assets', 'bin'),
      p.join(exeDir, 'data', 'flutter_assets', 'assets', 'bin'),
      p.join(exeDir, 'assets', 'bin'),
      exeDir,
      r'D:\frameflow\FrameFlow\assets\bin',
    ];
    try {
      final supportDir = await getApplicationSupportDirectory();
      searchDirs.add(p.join(supportDir.path, 'whisper_models'));
    } catch (_) {}
    var cur = Directory(exeDir);
    for (int i = 0; i < 6; i++) {
      searchDirs.add(p.join(cur.path, 'assets', 'bin'));
      final parent = cur.parent;
      if (parent.path == cur.path) break;
      cur = parent;
    }
    for (final dir in searchDirs) {
      for (final name in names) {
        final candidate = p.join(dir, name);
        if (File(candidate).existsSync()) return candidate;
      }
    }
    return null;
  }

  static Future<List<GeneratedTimestampRow>> generateTimestamps({
    required String audioPath,
    required String scriptText,
    required TimestampGranularity granularity,
    bool highAccuracy = false,
    int sourceStartOffsetMs = 0,
    int? sourceDurationMs,
    void Function(String status)? onStatus,
  }) async {
    final res = await generateTimestampsAndWords(
      audioPath: audioPath,
      scriptText: scriptText,
      granularity: granularity,
      highAccuracy: highAccuracy,
      sourceStartOffsetMs: sourceStartOffsetMs,
      sourceDurationMs: sourceDurationMs,
      onStatus: onStatus,
    );
    return res.rows;
  }

  /// Generates both the requested [granularity] timestamp rows and word-level
  /// [AudioWordCue]s using the proven Fast DTW engine (`tiny.en` + `-dtw tiny.en`),
  /// upgrading High Accuracy with beam-search decoding (`-bs 5 -bo 5`) and finer
  /// acoustic silence-boundary detection.
  static Future<({List<GeneratedTimestampRow> rows, List<AudioWordCue> wordCues})>
      generateTimestampsAndWords({
    required String audioPath,
    required String scriptText,
    required TimestampGranularity granularity,
    bool highAccuracy = false,
    int sourceStartOffsetMs = 0,
    int? sourceDurationMs,
    void Function(String status)? onStatus,
  }) async {
    final ffmpeg = await FFmpegService.findFFmpeg();
    if (ffmpeg == null) throw Exception('FFmpeg executable not found.');

    final whisperCli = await findWhisperCli();
    if (whisperCli == null) {
      throw Exception('Offline speech engine (whisper-cli.exe) not found in assets/bin/.');
    }

    // Use the proven tiny.en + DTW mechanics for both Fast and High Accuracy
    // so audio slices always align reliably.
    final modelPath = await findWhisperModel(highAccuracy: false);
    if (modelPath == null) {
      throw Exception('Offline speech model (ggml-tiny.en.bin) not found in assets/bin/.');
    }

    if (!File(audioPath).existsSync()) {
      throw Exception('Audio file not found: $audioPath');
    }

    final tempDir = Directory.systemTemp.createTempSync('frameflow_ts_');
    try {
      onStatus?.call('Preparing audio (16kHz WAV)...');
      final wavPath = '${tempDir.path}\\audio_16k.wav';
      final ffArgs = <String>['-y', '-i', audioPath];
      if (sourceStartOffsetMs > 0) {
        ffArgs.addAll(['-ss', (sourceStartOffsetMs / 1000.0).toStringAsFixed(3)]);
      }
      if (sourceDurationMs != null && sourceDurationMs > 0) {
        ffArgs.addAll(['-t', (sourceDurationMs / 1000.0).toStringAsFixed(3)]);
      }
      ffArgs.addAll([
        '-ar', '16000',
        '-ac', '1',
        '-c:a', 'pcm_s16le',
        wavPath,
      ]);
      final ffRes = await Process.run(ffmpeg, ffArgs);
      if (ffRes.exitCode != 0 || !File(wavPath).existsSync()) {
        throw Exception('Failed to decode audio for alignment.');
      }

      final audioDurationMs = await AudioProbeService.getAudioDurationMs(wavPath);

      onStatus?.call(highAccuracy
          ? 'Aligning script with audio (High Accuracy DTW)...'
          : 'Aligning script with audio offline (DTW)...');
      final outBase = '${tempDir.path}\\aligned';
      final promptSnippet = scriptText.trim().replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      final prompt = promptSnippet.length > 220 ? promptSnippet.substring(0, 220) : promptSnippet;
      final modelName = modelPath.toLowerCase();
      final dtwModel = modelName.contains('base.en')
          ? 'base.en'
          : (modelName.contains('tiny.en')
              ? 'tiny.en'
              : (modelName.contains('base') ? 'base' : 'tiny'));

      final threads = Platform.numberOfProcessors.clamp(2, 8);
      final whisperFuture = Process.run(whisperCli, [
        '-m', modelPath,
        '-f', wavPath,
        '-t', '$threads',
        '-ojf',
        '-of', outBase,
        '-ml', '1',
        '-sow',
        '-dtw', dtwModel,
        if (highAccuracy) ...['-bs', '5', '-bo', '5'],
        if (prompt.isNotEmpty) ...['--prompt', prompt],
      ]);
      final silenceFuture = _detectSilences(
        ffmpeg,
        wavPath,
        noiseDb: highAccuracy ? -35 : -32,
        minSilenceSec: highAccuracy ? 0.10 : 0.16,
      );

      final wRes = await whisperFuture;
      final ffmpegSilences = await silenceFuture;
      final pcmSilences = await SilenceBoundaryAligner.detectSilencesFromWav(
        wavPath,
        minSilenceMs: highAccuracy ? 80 : 120,
      );
      final silences = SilenceBoundaryAligner.mergeSilences(pcmSilences, ffmpegSilences);

      final jsonFile = File('$outBase.json');
      if (wRes.exitCode != 0 || !jsonFile.existsSync()) {
        throw Exception('Offline alignment failed (code ${wRes.exitCode}).');
      }

      final decoded = jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
      final recognized = parseWhisperJsonTokens(decoded);
      final totalMs = audioDurationMs > 0
          ? audioDurationMs
          : (sourceDurationMs != null && sourceDurationMs > 0 ? sourceDurationMs : 10000);

      final alignedBase = alignScriptToTokens(
        scriptText: scriptText,
        recognizedTokens: recognized,
        granularity: granularity,
        totalAudioMs: totalMs,
      );

      final wordRowsBase = granularity == TimestampGranularity.word
          ? alignedBase
          : alignScriptToTokens(
              scriptText: scriptText,
              recognizedTokens: recognized,
              granularity: TimestampGranularity.word,
              totalAudioMs: totalMs,
            );
      // A light onset snap keeps word cues (and any rows rebuilt from them
      // during instant re-generation) on the waveform without pulling
      // mid-speech words off place.
      final anchoredWordRows = SilenceBoundaryAligner.anchorRowStartsToOnsets(
        snapToSpeechBoundaries(wordRowsBase, silences),
        silences,
        snapWindowMs: 80,
        maxWindowMs: 80,
      );

      // Wave-confirmation pass: after the sentences are identified and placed,
      // the audio wave itself is consulted. The point where the wave starts
      // picking up signal after a silence IS the confirmed onset: the previous
      // sentence ends exactly 1 ms before it and the next sentence picks up
      // there. Starts land on that sample so assets that inherit the
      // timestamps align perfectly with the audio wave.
      final wavBytes = await File(wavPath).readAsBytes();
      final confirmedWordRows = SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(
        anchoredWordRows,
        wavBytes,
      );

      final wordCues = normalizeAudioWordCues(
        confirmedWordRows
            .map((r) => AudioWordCue(text: r.text, startMs: r.startMs, endMs: r.endMs))
            .toList(),
      );

      // Sentence rows are anchored straight to the detected speech onsets with
      // drift tracking, so every applied image start lands exactly on the
      // waveform onset even when the upstream estimates drift progressively
      // late in a long recording, then confirmed against the wave itself by
      // confirmRowStartsToWaveOnsets. The 1 ms rule is applied on top of these
      // confirmed starts by rangeStartOneMillisecondBefore.
      final alignedRows = normalizeTimestampRows(
        granularity == TimestampGranularity.word
            ? confirmedWordRows
            : SilenceBoundaryAligner.confirmRowStartsToWaveOnsets(
                SilenceBoundaryAligner.anchorRowStartsToOnsets(alignedBase, silences),
                wavBytes,
              ),
      );

      // Keep generated rows and cues relative to the selected clip. The source
      // offset is used only to extract the segment, not added to its timestamps.
      return (rows: alignedRows, wordCues: wordCues);
    } finally {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  /// Parses `whisper-cli -ojf` JSON output into word-level [RecognizedWordToken]s.
  static List<RecognizedWordToken> parseWhisperJsonTokens(Map<String, dynamic> json) {
    final segments = json['transcription'] as List<dynamic>? ?? const [];
    final tokens = <RecognizedWordToken>[];

    for (final seg in segments) {
      if (seg is! Map<String, dynamic>) continue;
      final segTokens = seg['tokens'] as List<dynamic>?;
      if (segTokens != null && segTokens.isNotEmpty) {
        String wordBuf = '';
        int? wordStart;
        int? wordEnd;

        void flushWord() {
          final clean = wordBuf.trim();
          if (clean.isNotEmpty && wordStart != null && wordEnd != null) {
            tokens.add(RecognizedWordToken(
              text: clean,
              startMs: wordStart!,
              endMs: max(wordStart! + 40, wordEnd!),
            ));
          }
          wordBuf = '';
          wordStart = null;
          wordEnd = null;
        }

        for (final tok in segTokens) {
          if (tok is! Map<String, dynamic>) continue;
          final rawText = tok['text'] as String? ?? '';
          if (rawText.startsWith('[') && rawText.endsWith(']')) continue;
          final offsets = tok['offsets'] as Map<String, dynamic>?;
          if (offsets == null) continue;
          int fromMs = offsets['from'] as int? ?? 0;
          int toMs = offsets['to'] as int? ?? fromMs;
          final tDtw = tok['t_dtw'] as int? ?? -1;
          if (tDtw > 0) {
            // whisper.cpp DTW moments arrive in 10 ms units and are anchored
            // to the audio itself, while the heuristic offsets above drift
            // progressively over long files. Whenever the two disagree the
            // token span is re-anchored on the DTW moment instead of being
            // left on the drifted offsets - the old in-range-only guard threw
            // the correction away exactly when it was needed most.
            final dtwMs = tDtw * 10;
            if (dtwMs >= fromMs - 5000 && dtwMs <= toMs + 5000) {
              if (dtwMs < fromMs || dtwMs > toMs + 150) {
                final spanMs = max(40, toMs - fromMs);
                fromMs = dtwMs;
                toMs = dtwMs + spanMs;
              } else {
                fromMs = min(fromMs, dtwMs);
                toMs = max(toMs, dtwMs);
              }
            }
          }

          // Subword pieces in Whisper start with a leading space when a new word begins
          if (rawText.startsWith(' ') && wordBuf.isNotEmpty) {
            flushWord();
          }
          wordBuf += rawText;
          wordStart ??= fromMs;
          wordEnd = toMs;
        }
        flushWord();
      } else {
        // Fallback: split segment text evenly across segment offsets
        final segOffsets = seg['offsets'] as Map<String, dynamic>?;
        final segText = (seg['text'] as String? ?? '').trim();
        if (segOffsets != null && segText.isNotEmpty) {
          final sMs = segOffsets['from'] as int? ?? 0;
          final eMs = segOffsets['to'] as int? ?? (sMs + 1000);
          final words = segText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
          if (words.isNotEmpty) {
            final step = (eMs - sMs) / words.length;
            for (int i = 0; i < words.length; i++) {
              tokens.add(RecognizedWordToken(
                text: words[i],
                startMs: (sMs + i * step).round(),
                endMs: (sMs + (i + 1) * step).round(),
              ));
            }
          }
        }
      }
    }
    return tokens;
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Rebuilds sentence rows from aligned word cues using the same deterministic
  /// sentence boundaries used by script alignment. No pause or word-count rule
  /// is allowed to split a scripted sentence.
  static List<GeneratedTimestampRow> sentenceRowsFromWordCues({
    required String scriptText,
    required List<AudioWordCue> wordCues,
  }) {
    final sentences = SentenceSegmentationService.splitSentences(scriptText);
    if (sentences.isEmpty || wordCues.isEmpty) return const [];

    final rows = <GeneratedTimestampRow>[];
    var cursor = 0;
    for (var sentenceIndex = 0; sentenceIndex < sentences.length; sentenceIndex++) {
      final sentence = sentences[sentenceIndex];
      final tokenCount = SentenceSegmentationService.spokenTokens(sentence).length;
      if (tokenCount == 0 || cursor >= wordCues.length) continue;
      final remaining = wordCues.length - cursor;
      final count = sentenceIndex == sentences.length - 1
          ? remaining
          : (tokenCount < remaining ? tokenCount : remaining);
      final first = cursor;
      cursor += count;
      rows.add(GeneratedTimestampRow(
        index: rows.length + 1,
        startMs: wordCues[first].startMs,
        endMs: wordCues[cursor - 1].endMs,
        text: sentence,
      ));
    }
    if (cursor < wordCues.length && rows.isNotEmpty) {
      rows.last.endMs = wordCues.last.endMs;
    }
    return normalizeTimestampRows(rows);
  }

  /// Aligns the user's exact [scriptText] onto [recognizedTokens] using dynamic
  /// programming, interpolating any unmatched words smoothly so every word and
  /// sentence keeps the user's exact wording with monotonic timestamps.
  static List<GeneratedTimestampRow> alignScriptToTokens({
    required String scriptText,
    required List<RecognizedWordToken> recognizedTokens,
    required TimestampGranularity granularity,
    required int totalAudioMs,
  }) {
    final sentences = _splitIntoSentences(scriptText);
    if (sentences.isEmpty) return const [];

    // Flatten spoken script words while remembering which sentence each word belongs to.
    // Ignore non-spoken stage/pause annotations like <chuckle> or <short pause> during alignment.
    final scriptWords = <({String raw, String norm, int sentenceIdx})>[];
    for (int sIdx = 0; sIdx < sentences.length; sIdx++) {
      for (final w in SentenceSegmentationService.spokenTokens(sentences[sIdx])) {
        final norm = _norm(w);
        if (norm.isEmpty) continue;
        scriptWords.add((raw: w, norm: norm, sentenceIdx: sIdx));
      }
    }
    if (scriptWords.isEmpty) return const [];

    final n = scriptWords.length;
    final m = recognizedTokens.length;
    final matchedStart = List<int?>.filled(n, null);
    final matchedEnd = List<int?>.filled(n, null);

    if (m > 0) {
      // Needleman-Wunsch alignment between scriptWords (n) and recognizedTokens (m)
      final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
      for (int i = 0; i <= n; i++) {
        dp[i][0] = -i;
      }
      for (int j = 0; j <= m; j++) {
        dp[0][j] = -j;
      }
      for (int i = 1; i <= n; i++) {
        final sw = scriptWords[i - 1].norm;
        for (int j = 1; j <= m; j++) {
          final rw = _norm(recognizedTokens[j - 1].text);
          final score = (sw.isNotEmpty && sw == rw) ? 2 : -1;
          dp[i][j] = max(
            dp[i - 1][j - 1] + score,
            max(dp[i - 1][j] - 1, dp[i][j - 1] - 1),
          );
        }
      }

      int i = n;
      int j = m;
      while (i > 0 && j > 0) {
        final sw = scriptWords[i - 1].norm;
        final rw = _norm(recognizedTokens[j - 1].text);
        final score = (sw.isNotEmpty && sw == rw) ? 2 : -1;
        if (dp[i][j] == dp[i - 1][j - 1] + score) {
          if (sw.isNotEmpty && sw == rw) {
            matchedStart[i - 1] = recognizedTokens[j - 1].startMs;
            matchedEnd[i - 1] = recognizedTokens[j - 1].endMs;
          }
          i--;
          j--;
        } else if (dp[i][j] == dp[i - 1][j] - 1) {
          i--;
        } else {
          j--;
        }
      }
    }

    // Interpolate any unmatched words between nearest matched anchors
    final wordStarts = List<int>.filled(n, 0);
    final wordEnds = List<int>.filled(n, 0);
    int idx = 0;
    while (idx < n) {
      if (matchedStart[idx] != null) {
        wordStarts[idx] = matchedStart[idx]!;
        wordEnds[idx] = max(wordStarts[idx] + 40, matchedEnd[idx]!);
        idx++;
        continue;
      }
      int nextMatch = idx + 1;
      while (nextMatch < n && matchedStart[nextMatch] == null) {
        nextMatch++;
      }
      final prevEnd = idx > 0 ? wordEnds[idx - 1] : 0;
      final nextStart = nextMatch < n ? matchedStart[nextMatch]! : totalAudioMs;
      final span = max(100, nextStart - prevEnd);
      final count = nextMatch - idx;
      final step = span / count;
      for (int k = 0; k < count; k++) {
        wordStarts[idx + k] = (prevEnd + k * step).round();
        wordEnds[idx + k] = max(wordStarts[idx + k] + 40, (prevEnd + (k + 1) * step).round());
      }
      idx = nextMatch;
    }

    if (granularity == TimestampGranularity.word) {
      return List.generate(
        n,
        (k) => GeneratedTimestampRow(
          index: k + 1,
          startMs: wordStarts[k],
          endMs: wordEnds[k],
          text: scriptWords[k].raw,
        ),
      );
    }

    // Group into sentences
    final rows = <GeneratedTimestampRow>[];
    for (int sIdx = 0; sIdx < sentences.length; sIdx++) {
      int? first;
      int? last;
      for (int k = 0; k < n; k++) {
        if (scriptWords[k].sentenceIdx == sIdx) {
          first ??= k;
          last = k;
        }
      }
      if (first != null && last != null) {
        rows.add(GeneratedTimestampRow(
          index: rows.length + 1,
          startMs: wordStarts[first],
          endMs: wordEnds[last],
          text: sentences[sIdx],
        ));
      }
    }
    return rows;
  }

  static List<String> _splitIntoSentences(String scriptText) =>
      SentenceSegmentationService.splitSentences(scriptText);

  static Future<List<({int startMs, int endMs})>> _detectSilences(
    String ffmpeg,
    String wavPath, {
    int noiseDb = -32,
    double minSilenceSec = 0.16,
  }) async {
    try {
      final res = await Process.run(ffmpeg, [
        '-i', wavPath,
        '-af', 'silencedetect=noise=${noiseDb}dB:d=${minSilenceSec.toStringAsFixed(2)}',
        '-f', 'null',
        '-',
      ]);
      final stderrStr = res.stderr?.toString() ?? '';
      final silences = <({int startMs, int endMs})>[];
      int? currentStart;
      for (final line in const LineSplitter().convert(stderrStr)) {
        final sMatch = RegExp(r'silence_start:\s*([0-9.]+)').firstMatch(line);
        if (sMatch != null) {
          currentStart = ((double.tryParse(sMatch.group(1)!) ?? 0) * 1000).round();
        }
        final eMatch = RegExp(r'silence_end:\s*([0-9.]+)').firstMatch(line);
        if (eMatch != null && currentStart != null) {
          final endMs = ((double.tryParse(eMatch.group(1)!) ?? 0) * 1000).round();
          if (endMs > currentStart) {
            silences.add((startMs: currentStart, endMs: endMs));
          }
          currentStart = null;
        }
      }
      return silences;
    } catch (_) {
      return const [];
    }
  }

  /// Snaps sentence/word start & end times to real acoustic speech boundaries
  /// detected by FFmpeg `silencedetect`, eliminating trailing silence or early cutoffs.
  /// Also ensures no word/cue sits inside a flat silent region.
  static List<GeneratedTimestampRow> snapToSpeechBoundaries(
    List<GeneratedTimestampRow> rows,
    List<({int startMs, int endMs})> silences,
  ) {
    return SilenceBoundaryAligner.snapRowsToSilences(rows, silences);
  }
}
