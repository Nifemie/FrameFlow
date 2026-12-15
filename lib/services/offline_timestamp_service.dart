import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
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
import 'wave_vad_service.dart';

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
              ? max(starts[i], min(rows[i].endMs, starts[i + 1] - 1))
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

  /// Builds a plain-text timing report (word cues, rows, and the exact stamps
  /// that would be sent) so a misalignment on a real recording can be traced
  /// to the exact layer instead of guessed at.
  static String buildTimingDebugReport({
    required String sourcePath,
    required List<AudioWordCue> wordCues,
    required List<GeneratedTimestampRow> rows,
    String mode = 'sentence',
    bool useRange = false,
  }) {
    final b = StringBuffer();
    b.writeln('FrameFlow timing debug report');
    b.writeln('source: $sourcePath');
    b.writeln('generated: ${DateTime.now().toIso8601String()}');
    b.writeln('mode: $mode  range: $useRange');
    b.writeln('');
    b.writeln('WORD CUES (startMs<TAB>endMs<TAB>text):');
    for (final w in wordCues) {
      b.writeln('${w.startMs}\t${w.endMs}\t${w.text}');
    }
    b.writeln('');
    b.writeln('ROWS (startMs<TAB>endMs<TAB>text):');
    for (final r in rows) {
      b.writeln('${r.startMs}\t${r.endMs}\t${r.text}');
    }
    b.writeln('');
    b.writeln('SENT STAMPS (exactly what goes to the timeline):');
    for (int i = 0; i < rows.length; i++) {
      final stamp = useRange
          ? '${rangeStartOneMillisecondBefore(rows[i])} - ${endBeforeNextRowStart(rows, i)}'
          : '${endBeforeNextRowStart(rows, i)}';
      b.writeln('$i\t$stamp\t${rows[i].text}');
    }
    return b.toString();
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

      final promptSnippet = scriptText.trim().replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      final modelName = modelPath.toLowerCase();
      final dtwModel = modelName.contains('base.en')
          ? 'base.en'
          : (modelName.contains('tiny.en')
              ? 'tiny.en'
              : (modelName.contains('base') ? 'base' : 'tiny'));

      final threads = Platform.numberOfProcessors.clamp(2, 8);
      final totalMs = audioDurationMs > 0
          ? audioDurationMs
          : (sourceDurationMs != null && sourceDurationMs > 0 ? sourceDurationMs : 10000);

      onStatus?.call('Detecting speech pauses...');
      final ffmpegSilences = await _detectSilences(
        ffmpeg,
        wavPath,
        noiseDb: highAccuracy ? -35 : -32,
        minSilenceSec: highAccuracy ? 0.10 : 0.16,
      );
      final pcmSilences = await SilenceBoundaryAligner.detectSilencesFromWav(
        wavPath,
        minSilenceMs: highAccuracy ? 80 : 120,
      );
      final vadSilences = await WaveVadService.detectSilenceIntervals(
        await File(wavPath).readAsBytes(),
      );
      var silences = SilenceBoundaryAligner.mergeSilences(
        pcmSilences,
        ffmpegSilences,
      );
      if (vadSilences != null && vadSilences.isNotEmpty) {
        silences = SilenceBoundaryAligner.mergeSilences(silences, vadSilences);
      }

      // Transcribe in background chunks of about ten seconds of speech.
      // Whisper's DTW stays accurate on short windows (it drifts within long
      // ones), so the recognized word times that feed the alignment are much
      // tighter than one pass over the whole file. Chunks are cut only at
      // silence midpoints, stitched back into one token stream, and if any
      // chunk fails the whole file is transcribed in a single pass instead.
      final chunks = SilenceBoundaryAligner.buildAnalysisChunks(
        silences,
        totalMs,
        targetSpeechMs: 30000,
      );
      var recognized = chunks.length > 1
          ? await _transcribeInChunks(
              whisperCli: whisperCli,
              wavPath: wavPath,
              tempDirPath: tempDir.path,
              modelPath: modelPath,
              dtwModel: dtwModel,
              threads: threads,
              highAccuracy: highAccuracy,
              promptSnippet: promptSnippet,
              chunks: chunks,
              totalMs: totalMs,
              onStatus: onStatus,
            )
          : null;
      if (recognized == null) {
        onStatus?.call('Retrying as a single analysis pass...');
      }
      recognized ??= await _transcribeWholeFile(
        whisperCli: whisperCli,
        wavPath: wavPath,
        tempDirPath: tempDir.path,
        modelPath: modelPath,
        dtwModel: dtwModel,
        threads: threads,
        highAccuracy: highAccuracy,
        promptSnippet: promptSnippet,
      );

      final alignedBase = alignScriptToTokens(
        scriptText: scriptText,
        recognizedTokens: recognized,
        granularity: granularity,
        totalAudioMs: totalMs,
        silences: silences,
      );

      final wordRowsBase = granularity == TimestampGranularity.word
          ? alignedBase
          : alignScriptToTokens(
              scriptText: scriptText,
              recognizedTokens: recognized,
              granularity: TimestampGranularity.word,
              totalAudioMs: totalMs,
              silences: silences,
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
        searchBeforeMs: 450,
        searchAfterMs: 220,
      );

      // Degenerate cues (0-30 ms words whisper could not time) are repaired
      // from the wave here - only them; every other word keeps its exact
      // detected values. Rows are built from the unrepaired words above and
      // stay byte-identical to before.
      final wordCues = SilenceBoundaryAligner.repairDegenerateWordCues(
        normalizeAudioWordCues(
          confirmedWordRows
              .map((r) => AudioWordCue(text: r.text, startMs: r.startMs, endMs: r.endMs))
              .toList(),
        ),
        silences,
        totalMs: totalMs,
      );

      // Sentence rows keep the span of their own words: each row starts at its
      // first word's confirmed onset and ends at its last word, so a breath
      // inside a sentence can never split it or hand its tail word's time to
      // the next row. The 1 ms rule is applied on top of these spans by the
      // normalization below and rangeStartOneMillisecondBefore.
      final alignedRows = normalizeTimestampRows(
        granularity == TimestampGranularity.word
            ? confirmedWordRows
            : sentenceRowsFromWordCues(
                scriptText: scriptText,
                wordCues: [
                  for (final w in confirmedWordRows)
                    AudioWordCue(
                      text: w.text,
                      startMs: w.startMs,
                      endMs: w.endMs,
                    ),
                ],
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

  /// Speech milliseconds elapsed before wall-clock [t]: [t] minus the
  /// silence that lies before it.
  static int _speechMsBefore(List<SilenceInterval> silences, int t, int totalMs) {
    final tt = t.clamp(0, totalMs);
    var lost = 0;
    for (final s in silences) {
      if (s.startMs >= tt) break;
      lost += min(s.endMs, tt) - max(s.startMs, 0);
    }
    return tt - lost;
  }

  /// The inverse of [_speechMsBefore]: the wall-clock position where [s]
  /// milliseconds of speech have elapsed. The position always lands on
  /// speech, never inside a pause.
  static int _wallMsAtSpeech(
    List<SilenceInterval> silences,
    int s,
    int totalMs,
  ) {
    var target = max(0, s);
    var wall = 0;
    for (final gap in silences) {
      if (gap.endMs <= wall) continue;
      final gapStart = max(gap.startMs, wall);
      final run = gapStart - wall;
      if (target <= run) return min(wall + target, totalMs);
      target -= run;
      wall = max(wall, gap.endMs);
    }
    return min(wall + target, totalMs);
  }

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
      // Count words exactly as alignment does (annotation/punctuation-only
      // tokens produce no cue), so rows never drift from the cue list.
      final tokenCount = SentenceSegmentationService.spokenTokens(sentence)
          .where((t) => _norm(t).isNotEmpty)
          .length;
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
    List<SilenceInterval> silences = const [],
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

    // Interpolate any unmatched words between nearest matched anchors.
    // When the wave's silence map is provided, the guesses are spread over the
    // SPEECH inside the gap instead of over wall-clock time: words never land
    // inside a pause, and a trailing run fills only the speech that actually
    // remains instead of smearing across the rest of the file (which made the
    // last sentences drift many seconds late).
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
      final count = nextMatch - idx;
      if (silences.isNotEmpty) {
        final s0 = _speechMsBefore(silences, prevEnd, totalAudioMs);
        final s1 = _speechMsBefore(silences, nextStart, totalAudioMs);
        final speechSpan = s1 - s0;
        if (speechSpan >= count * 30) {
          // A trailing run has no anchor ahead of it: pack the words at a
          // natural speaking rate right after the previous anchor instead of
          // stretching them across everything that remains (which left the
          // last sentences drifting seconds late toward the end of a video).
          final span =
              nextMatch < n ? speechSpan : min(speechSpan, count * 400);
          final step = span / count;
          var floor = prevEnd;
          for (int k = 0; k < count; k++) {
            var ws = _wallMsAtSpeech(
              silences,
              (s0 + (k + 0.5) * step).round(),
              totalAudioMs,
            );
            if (ws <= floor) ws = floor + 1;
            floor = ws;
            wordStarts[idx + k] = ws;
          }
          for (int k = 0; k < count; k++) {
            final rawEnd = k + 1 < count
                ? wordStarts[idx + k + 1]
                : _wallMsAtSpeech(silences, (s0 + span).round(), totalAudioMs);
            wordEnds[idx + k] = max(wordStarts[idx + k] + 40, rawEnd);
          }
          idx = nextMatch;
          continue;
        }
        // Not enough speech is left for these words (the script is longer
        // than the speech): keep them together right after the previous word
        // instead of inventing time inside pauses.
        for (int k = 0; k < count; k++) {
          wordStarts[idx + k] = prevEnd + k * 150;
          wordEnds[idx + k] = wordStarts[idx + k] + 150;
        }
        idx = nextMatch;
        continue;
      }
      final span = max(100, nextStart - prevEnd);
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

  /// Transcribes the whole [wavPath] in a single whisper pass. Used as the
  /// fallback when chunked transcription cannot complete.
  static Future<List<RecognizedWordToken>> _transcribeWholeFile({
    required String whisperCli,
    required String wavPath,
    required String tempDirPath,
    required String modelPath,
    required String dtwModel,
    required int threads,
    required bool highAccuracy,
    required String promptSnippet,
  }) async {
    final outBase = '$tempDirPath\\aligned';
    final prompt = promptSnippet.length > 220 ? promptSnippet.substring(0, 220) : promptSnippet;
    final wRes = await Process.run(whisperCli, [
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
    final jsonFile = File('$outBase.json');
    if (wRes.exitCode != 0 || !jsonFile.existsSync()) {
      throw Exception('Offline alignment failed (code ${wRes.exitCode}).');
    }
    final decoded = jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
    return parseWhisperJsonTokens(decoded);
  }

  /// Builds a standalone 16 kHz mono s16le WAV covering the [startMs, endMs]
  /// slice of [wavBytes] (a full decoded WAV: 44-byte header + PCM). The
  /// returned bytes carry RIFF/data sizes that describe the slice itself, so
  /// the WAV parser inside whisper-cli accepts every chunk regardless of its
  /// length. Returns an empty list when the slice carries no usable audio.
  static Uint8List buildChunkWav(List<int> wavBytes, int startMs, int endMs) {
    const headerLen = 44;
    final pcmAvail = wavBytes.length - headerLen;
    if (pcmAvail <= 320) return Uint8List(0);
    final startByte = headerLen + (startMs * 32).clamp(0, pcmAvail);
    final endByte = headerLen + (endMs * 32).clamp(0, pcmAvail);
    final pcmLen = endByte - startByte;
    if (pcmLen < 320) return Uint8List(0);
    final out = Uint8List(headerLen + pcmLen);
    out.setRange(0, headerLen, wavBytes);
    _writeUint32LE(out, 4, 36 + pcmLen); // RIFF chunk size
    _writeUint32LE(out, 40, pcmLen); // data chunk size
    out.setRange(
      headerLen,
      headerLen + pcmLen,
      wavBytes.sublist(startByte, endByte),
    );
    return out;
  }

  static void _writeUint32LE(Uint8List bytes, int offset, int value) {
    bytes[offset] = value & 0xff;
    bytes[offset + 1] = (value >> 8) & 0xff;
    bytes[offset + 2] = (value >> 16) & 0xff;
    bytes[offset + 3] = (value >> 24) & 0xff;
  }

  /// Returns the prompt slice near the chunk's expected script position,
  /// capped at 220 characters like the whole-file prompt. Priming whisper
  /// with nearby script text keeps spelling consistent without revealing the
  /// whole script.
  static String chunkPrompt(
    String promptSnippet,
    int startMs,
    int endMs,
    int totalMs,
  ) {
    final fracStart = totalMs > 0 ? (startMs / totalMs).clamp(0.0, 1.0) : 0.0;
    final fracEnd = totalMs > 0 ? (endMs / totalMs).clamp(0.0, 1.0) : 1.0;
    final pStart = (promptSnippet.length * fracStart).floor();
    final pEnd = (promptSnippet.length * fracEnd).ceil();
    final raw = promptSnippet
        .substring(pStart, min(promptSnippet.length, max(pStart, pEnd)))
        .trim();
    return raw.length > 220 ? raw.substring(0, 220) : raw;
  }

  /// Transcribes the audio in background chunks (cut only at silence
  /// midpoints, see [SilenceBoundaryAligner.buildAnalysisChunks]) across
  /// several parallel workers and stitches the recognized tokens back into
  /// one stream with absolute times. Every chunk is retried up to three times
  /// before it is skipped (a transient file lock must not discard the whole
  /// chunked pass), and failed chunk numbers are surfaced on [onStatus] and
  /// the debug console instead of silently degrading. Returns null only when
  /// nothing could be transcribed, so the caller can fall back to a single
  /// whole-file pass.
  static Future<List<RecognizedWordToken>?> _transcribeInChunks({
    required String whisperCli,
    required String wavPath,
    required String tempDirPath,
    required String modelPath,
    required String dtwModel,
    required int threads,
    required bool highAccuracy,
    required String promptSnippet,
    required List<({int startMs, int endMs})> chunks,
    required int totalMs,
    void Function(String status)? onStatus,
  }) async {
    try {
      final wavBytes = await File(wavPath).readAsBytes();
      if (wavBytes.length <= 44 + 320) return null;

      final cpuCount = Platform.numberOfProcessors;
      final workerCount = min(min(4, max(2, cpuCount)), max(1, chunks.length));
      final threadsPerWorker = max(1, min(threads, cpuCount ~/ workerCount));

      final results = List<List<RecognizedWordToken>?>.filled(
        chunks.length,
        null,
      );
      final failedChunks = <int>[];
      var nextIdx = 0;
      var completed = 0;

      Future<void> processChunk(int i) async {
        final chunk = chunks[i];
        onStatus?.call(
          'Analyzing audio in background: chunk ${i + 1}/${chunks.length}...',
        );
        final chunkWav = buildChunkWav(wavBytes, chunk.startMs, chunk.endMs);
        if (chunkWav.isEmpty) {
          completed++;
          return;
        }
        final chunkWavPath = '$tempDirPath\\chunk_$i.wav';
        final outBase = '$tempDirPath\\chunk_$i';
        final prompt = chunkPrompt(
          promptSnippet,
          chunk.startMs,
          chunk.endMs,
          totalMs,
        );
        List<RecognizedWordToken>? tokens;
        var lastError = 'unknown';
        for (var attempt = 0; attempt < 3 && tokens == null; attempt++) {
          try {
            if (attempt > 0) {
              // Progressive backoff: a virus scanner or another worker can
              // hold the model file just long enough to break a quick retry.
              await Future<void>.delayed(
                Duration(milliseconds: attempt == 1 ? 1200 : 3000),
              );
            }
            await File(chunkWavPath).writeAsBytes(chunkWav, flush: true);
            final jsonFile = File('$outBase.json');
            if (jsonFile.existsSync()) jsonFile.deleteSync();
            final wRes = await Process.run(whisperCli, [
              '-m', modelPath,
              '-f', chunkWavPath,
              '-t', '$threadsPerWorker',
              '-ojf',
              '-of', outBase,
              '-ml', '1',
              '-sow',
              '-dtw', dtwModel,
              if (highAccuracy) ...['-bs', '5', '-bo', '5'],
              if (prompt.isNotEmpty) ...['--prompt', prompt],
            ]);
            if (wRes.exitCode == 0 && jsonFile.existsSync()) {
              final decoded =
                  jsonDecode(await jsonFile.readAsString())
                      as Map<String, dynamic>;
              tokens = [
                for (final t in parseWhisperJsonTokens(decoded))
                  RecognizedWordToken(
                    text: t.text,
                    startMs: t.startMs + chunk.startMs,
                    endMs: t.endMs + chunk.startMs,
                  ),
              ];
            } else {
              final errLines =
                  (wRes.stderr?.toString() ?? '')
                      .trim()
                      .split('\n')
                      .where((l) => l.trim().isNotEmpty)
                      .toList();
              // The first stderr line is whisper's benign "loading model"
              // banner; the real failure reason sits at the end.
              lastError =
                  'exit ${wRes.exitCode}${errLines.isEmpty ? '' : ': ${errLines.last}'}';
            }
          } catch (e) {
            lastError = '$e';
          }
        }
        if (tokens == null) {
          failedChunks.add(i + 1);
          debugPrint(
            'FrameFlow: timestamp chunk ${i + 1}/${chunks.length} failed after retries ($lastError)',
          );
        } else {
          results[i] = tokens;
        }
        completed++;
        onStatus?.call(
          'Analyzing audio in background: chunk $completed/${chunks.length}...',
        );
      }

      Future<void> runWorker() async {
        while (true) {
          final i = nextIdx++;
          if (i >= chunks.length) break;
          await processChunk(i);
        }
      }

      await Future.wait(List.generate(workerCount, (_) => runWorker()));

      // Second chance: re-run failures one at a time so a transient file
      // lock cannot discard a chunk.
      if (failedChunks.isNotEmpty) {
        onStatus?.call(
          'Retrying ${failedChunks.length} unfinished segment(s) one at a time...',
        );
        for (final chunkNo in List<int>.from(failedChunks)) {
          failedChunks.remove(chunkNo);
          await processChunk(chunkNo - 1);
        }
      }

      if (failedChunks.isNotEmpty) {
        debugPrint('FrameFlow: failed timestamp chunks: $failedChunks');
        // A hole in the stitched transcript misplaces whole sentences and
        // drops caption words. Fall back to one whole-file pass instead, so
        // every word is still recognized (its times are wave-corrected
        // downstream).
        return null;
      }

      final stitched = <RecognizedWordToken>[
        for (final r in results) ...?r,
      ];
      stitched.sort((a, b) => a.startMs.compareTo(b.startMs));
      return stitched.isEmpty ? null : stitched;
    } catch (e) {
      debugPrint('FrameFlow: chunked transcription error: $e');
      return null;
    }
  }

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
