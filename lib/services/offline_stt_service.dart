import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/time_parser.dart';
import '../models/audio_clip_item.dart';
import '../models/text_overlay_item.dart';
import 'caption_presets_library.dart';
import 'caption_timing_helper.dart';
import 'ffmpeg_service.dart';
import 'offline_timestamp_service.dart';
import 'silence_boundary_aligner.dart';
import 'sentence_segmentation_service.dart';

/// Persists the most recently generated offline STT / captions result so the
/// user can reopen, edit, copy, or send it to timestamps anytime.
final lastGeneratedSttProvider = StateProvider<SttResult?>((ref) => null);

@immutable
class SttModelInfo {
  final String id;
  final String name;
  final String fileName;
  final String sizeLabel;
  final String description;
  final String downloadUrl;

  const SttModelInfo({
    required this.id,
    required this.name,
    required this.fileName,
    required this.sizeLabel,
    required this.description,
    required this.downloadUrl,
  });
}

@immutable
class SttLineSegment {
  final String text;
  final int startMs;
  final int endMs;
  final List<AudioWordCue> words;

  const SttLineSegment({
    required this.text,
    required this.startMs,
    required this.endMs,
    this.words = const [],
  });

  String get endTimestamp => TimeParser.formatMilliseconds(endMs);
  String get rangeTimestamp =>
      '${TimeParser.formatMilliseconds(max(0, startMs - 1))} - ${TimeParser.formatMilliseconds(endMs)}';

  SttLineSegment copyWith({
    String? text,
    int? startMs,
    int? endMs,
    List<AudioWordCue>? words,
  }) {
    return SttLineSegment(
      text: text ?? this.text,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      words: words ?? this.words,
    );
  }
}

class SttResult {
  final String transcript;
  final List<AudioWordCue> wordCues;
  final List<SttLineSegment> segments;
  final String srtText;
  final String sourcePath;
  final String modelName;
  final DateTime createdAt;

  const SttResult({
    required this.transcript,
    required this.wordCues,
    required this.segments,
    required this.srtText,
    this.sourcePath = '',
    this.modelName = '',
    required this.createdAt,
  });

  SttResult copyWith({
    String? transcript,
    List<AudioWordCue>? wordCues,
    List<SttLineSegment>? segments,
    String? srtText,
  }) {
    return SttResult(
      transcript: transcript ?? this.transcript,
      wordCues: wordCues ?? this.wordCues,
      segments: segments ?? this.segments,
      srtText: srtText ?? this.srtText,
      sourcePath: sourcePath,
      modelName: modelName,
      createdAt: createdAt,
    );
  }
}

class OfflineSttService {
  static const _uuid = Uuid();

  /// Whether a transcription request covers only a source subrange.
  static bool isRestrictedSourceRange({
    required int sourceStartOffsetMs,
    required int? sourceDurationMs,
    required int? totalSourceDurationMs,
  }) {
    return sourceStartOffsetMs > 0 ||
        (sourceDurationMs != null &&
            totalSourceDurationMs != null &&
            sourceDurationMs < totalSourceDurationMs);
  }

  static const List<SttModelInfo> availableModels = [
    SttModelInfo(
      id: 'tiny.en',
      name: 'Fast',
      fileName: 'ggml-tiny.en.bin',
      sizeLabel: '75 MB',
      description: 'Fastest on CPU. Best for quick drafts & clear speech.',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.en.bin',
    ),
    SttModelInfo(
      id: 'base.en',
      name: 'Balanced',
      fileName: 'ggml-base.en.bin',
      sizeLabel: '142 MB',
      description: 'Good punctuation and speed for everyday voice-overs.',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin',
    ),
    SttModelInfo(
      id: 'small.en-q5_1',
      name: 'High Accuracy',
      fileName: 'ggml-small.en-q5_1.bin',
      sizeLabel: '190 MB',
      description: 'Recommended: sharp accuracy for captions, names & accents.',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.en-q5_1.bin',
    ),
    SttModelInfo(
      id: 'medium.en-q5_0',
      name: 'Studio',
      fileName: 'ggml-medium.en-q5_0.bin',
      sizeLabel: '539 MB',
      description: 'Highest English accuracy for difficult audio & complex terms.',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-medium.en-q5_0.bin',
    ),
  ];

  static Future<String?> findModelPath(SttModelInfo model) async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final supportDir = await getApplicationSupportDirectory();
    final candidates = <String>[
      p.join('assets', 'bin', model.fileName),
      p.join(exeDir, 'data', 'flutter_assets', 'assets', 'bin', model.fileName),
      p.join(exeDir, 'assets', 'bin', model.fileName),
      p.join(exeDir, model.fileName),
      p.join(supportDir.path, 'whisper_models', model.fileName),
      p.join(r'D:\frameflow\FrameFlow\assets\bin', model.fileName),
    ];
    // Walk up from executable directory (e.g. build/windows/x64/runner/Debug -> repo root)
    var cur = Directory(exeDir);
    for (int i = 0; i < 6; i++) {
      candidates.add(p.join(cur.path, 'assets', 'bin', model.fileName));
      final parent = cur.parent;
      if (parent.path == cur.path) break;
      cur = parent;
    }
    for (final c in candidates) {
      final f = File(c);
      if (await f.exists() && await f.length() > 1000000) {
        return f.path;
      }
    }
    return null;
  }

  static Future<String> downloadModel(
    SttModelInfo model, {
    void Function(double progress)? onProgress,
  }) async {
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(supportDir.path, 'whisper_models'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final dest = File(p.join(dir.path, model.fileName));
    final tmp = File('${dest.path}.part');

    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(model.downloadUrl));
      final res = await req.close();
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode} downloading ${model.fileName}');
      }
      final total = res.contentLength;
      int received = 0;
      final sink = tmp.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0 && onProgress != null) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.close();
      if (await dest.exists()) await dest.delete();
      await tmp.rename(dest.path);
      return dest.path;
    } finally {
      client.close();
    }
  }

  /// Transcribes [mediaPath] using silence-based chunking + parallel Whisper
  /// workers for 3x-5x faster CPU performance, then merges all words and
  /// line segments into one unified [SttResult].
  static Future<SttResult> transcribeFile({
    required String mediaPath,
    required SttModelInfo model,
    int sourceStartOffsetMs = 0,
    int? sourceDurationMs,
    String? vocabularyPrompt,
    void Function(double progress, String status)? onProgress,
  }) async {
    final whisperPath = await OfflineTimestampService.findWhisperCli();
    if (whisperPath == null) {
      throw Exception('whisper-cli.exe not found in assets/bin.');
    }
    final modelPath = await findModelPath(model);
    if (modelPath == null) {
      throw Exception('Model ${model.name} is not downloaded yet.');
    }
    final ffmpegPath = await FFmpegService.findFFmpeg() ?? 'ffmpeg';

    final tempDir = await Directory.systemTemp.createTemp('frameflow_stt_');
    try {
      onProgress?.call(0.05, 'Extracting 16 kHz mono audio...');
      final fullWavPath = p.join(tempDir.path, 'stt_full.wav');
      final ffArgs = <String>['-y'];
      if (sourceStartOffsetMs > 0) {
        ffArgs.addAll(['-ss', (sourceStartOffsetMs / 1000.0).toStringAsFixed(3)]);
      }
      if (sourceDurationMs != null && sourceDurationMs > 0) {
        ffArgs.addAll(['-t', (sourceDurationMs / 1000.0).toStringAsFixed(3)]);
      }
      ffArgs.addAll([
        '-i', mediaPath,
        '-vn',
        '-ar', '16000',
        '-ac', '1',
        '-c:a', 'pcm_s16le',
        fullWavPath,
      ]);
      final ffRes = await Process.run(ffmpegPath, ffArgs);
      final wavFile = File(fullWavPath);
      if (ffRes.exitCode != 0 || !await wavFile.exists()) {
        throw Exception('Failed to extract audio for transcription.');
      }

      // 16kHz 16-bit mono PCM WAV = 32,000 bytes/sec (after 44-byte header)
      final wavBytes = await wavFile.length();
      final totalWavMs = max(500, ((wavBytes - 44) * 1000) ~/ 32000);

      onProgress?.call(0.12, 'Detecting natural silences for parallel splitting...');
      final silences = await _detectSilences(ffmpegPath, fullWavPath);
      final chunks = _buildSpeechChunks(totalWavMs: totalWavMs, silences: silences);

      final isHeavyModel = model.id.contains('medium') || model.id.contains('large');
      final cpuCount = max(2, Platform.numberOfProcessors);
      final maxWorkers = isHeavyModel ? 2 : min(4, cpuCount);
      final workerCount = min(maxWorkers, chunks.length);
      final threadsPerWorker = max(1, cpuCount ~/ workerCount);

      final chunkResults = List<_ChunkSttResult?>.filled(chunks.length, null);
      int nextIdx = 0;
      int completed = 0;

      Future<void> runWorker() async {
        while (true) {
          final idx = nextIdx++;
          if (idx >= chunks.length) break;
          final chunk = chunks[idx];

          String chunkWav = fullWavPath;
          if (chunks.length > 1) {
            chunkWav = p.join(tempDir.path, 'chunk_$idx.wav');
            final startSec = (chunk.startMs / 1000.0).toStringAsFixed(3);
            final durSec = ((chunk.endMs - chunk.startMs) / 1000.0).toStringAsFixed(3);
            final sliceRes = await Process.run(ffmpegPath, [
              '-y',
              '-ss', startSec,
              '-t', durSec,
              '-i', fullWavPath,
              '-c', 'copy',
              chunkWav,
            ]);
            if (sliceRes.exitCode != 0 || !await File(chunkWav).exists()) {
              chunkWav = fullWavPath;
            }
          }

          final outBase = p.join(tempDir.path, 'out_$idx');
          final wArgs = <String>[
            '-m', modelPath,
            '-f', chunkWav,
            '-t', '$threadsPerWorker',
            '-ml', '1',
            '-sow',
            '-ojf',
            '-of', outBase,
          ];
          if (vocabularyPrompt != null && vocabularyPrompt.trim().isNotEmpty) {
            wArgs.addAll(['--prompt', vocabularyPrompt.trim()]);
          }
          if (model.id.contains('large')) {
            wArgs.addAll(['-l', 'auto']);
          }

          final wRes = await Process.run(whisperPath, wArgs);
          final jsonFile = File('$outBase.json');
          if (wRes.exitCode == 0 && await jsonFile.exists()) {
            final parsed = _parseWhisperJson(
              await jsonFile.readAsString(),
              offsetMs: sourceStartOffsetMs + chunk.startMs,
            );
            chunkResults[idx] = parsed;
          } else {
            chunkResults[idx] = const _ChunkSttResult(words: [], segments: []);
          }

          completed++;
          final pct = 0.15 + (completed / chunks.length) * 0.82;
          onProgress?.call(
            pct,
            chunks.length > 1
                ? 'Transcribed chunk $completed / ${chunks.length} (${model.name})...'
                : 'Transcribed audio (${model.name})...',
          );
        }
      }

      onProgress?.call(
        0.16,
        chunks.length > 1
            ? 'Splitting into ${chunks.length} silence-bounded chunks across $workerCount workers...'
            : 'Transcribing with ${model.name}...',
      );
      await Future.wait(List.generate(workerCount, (_) => runWorker()));

      final allWords = <AudioWordCue>[];
      final allSegments = <SttLineSegment>[];
      final fullBuf = StringBuffer();

      for (final cr in chunkResults) {
        if (cr == null) continue;
        allWords.addAll(cr.words);
        allSegments.addAll(cr.segments);
        for (final seg in cr.segments) {
          if (seg.text.isNotEmpty) {
            if (fullBuf.isNotEmpty) fullBuf.write(' ');
            fullBuf.write(seg.text);
          }
        }
      }

      final snappedWords = await _snapWordsToSpeechEnergy(
        fullWavPath,
        allWords,
        sourceStartOffsetMs,
      );
      final acousticStarts = await _refineWordStartsFromPcm(
        fullWavPath,
        snappedWords,
        sourceStartOffsetMs,
        // v23: the backward search is bounded by the user's own nudge rule
        // ("word cues nudged <= ~0.1s to real sound") - 150 ms could pull a
        // caption's first word across the silence into the previous
        // sentence's tail and flash the box early.
        searchBeforeMs: 100,
        searchAfterMs: 100,
      );
      final acousticCues = await _refineWordEndsFromPcm(
        fullWavPath,
        acousticStarts,
        sourceStartOffsetMs,
      );
      final pcmSilences = await SilenceBoundaryAligner.detectSilencesFromWav(
        fullWavPath,
        minSilenceMs: 100,
        offsetMs: sourceStartOffsetMs,
      );
      final alignedWords = CaptionTimingHelper.nonOverlappingWordCues(
        CaptionTimingHelper.trimCueEndsAtSilence(
          SilenceBoundaryAligner.repairDegenerateWordCues(
            OfflineTimestampService.normalizeAudioWordCues(
              SilenceBoundaryAligner.alignWordCues(acousticCues, pcmSilences),
            ),
            pcmSilences,
          ),
          pcmSilences,
        ),
      );

      // Group word cues into clean sentence/line segments if whisper-cli -ml 1
      // emitted 1-word segments, then enforce the same timestamp boundaries at
      // sentence level so a late silence snap cannot reintroduce overlap.
      final lineSegments = _normalizeSentenceSegments(
        _groupIntoSentenceLines(alignedWords, allSegments),
      );
      final srtText = _buildSrt(lineSegments);

      onProgress?.call(1.0, 'Done!');
      return SttResult(
        transcript: fullBuf.toString().trim(),
        wordCues: alignedWords,
        segments: lineSegments,
        srtText: srtText,
        sourcePath: mediaPath,
        modelName: model.name,
        createdAt: DateTime.now(),
      );
    } finally {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Snaps Whisper word cues onto actual voiced PCM energy in [wavPath] (16kHz
  /// 16-bit mono) so trailing or silent tokens never land on flat silence.
  static Future<List<AudioWordCue>> _snapWordsToSpeechEnergy(
    String wavPath,
    List<AudioWordCue> words,
    int sourceStartOffsetMs,
  ) async {
    if (words.isEmpty) return words;
    try {
      final bytes = await File(wavPath).readAsBytes();
      if (bytes.length <= 44) return words;
      final pcm = ByteData.sublistView(bytes, 44);
      final totalSamples = pcm.lengthInBytes ~/ 2;
      const samplesPerWin = 320; // 20ms at 16kHz
      final winCount = totalSamples ~/ samplesPerWin;
      if (winCount == 0) return words;

      final peaks = List<int>.filled(winCount, 0);
      int maxPeak = 0;
      for (int w = 0; w < winCount; w++) {
        int p = 0;
        final base = w * samplesPerWin;
        for (int s = 0; s < samplesPerWin; s++) {
          final v = pcm.getInt16((base + s) * 2, Endian.little).abs();
          if (v > p) p = v;
        }
        peaks[w] = p;
        if (p > maxPeak) maxPeak = p;
      }
      if (maxPeak < 120) return words;

      final thresh = max(180, (maxPeak * 0.06).round());
      int firstActiveWin = 0;
      while (firstActiveWin < winCount && peaks[firstActiveWin] < thresh) {
        firstActiveWin++;
      }
      int lastActiveWin = winCount - 1;
      while (lastActiveWin > firstActiveWin && peaks[lastActiveWin] < thresh) {
        lastActiveWin--;
      }
      final speechStartMs = firstActiveWin * 20;
      final speechEndMs = min(winCount * 20, (lastActiveWin + 2) * 20);

      final out = List<AudioWordCue>.from(words);
      // Pull any trailing words that drifted past actual speech end back into
      // the voiced tail so the last word aligns with the waveform.
      int lastOutsideIdx = out.length;
      for (int i = out.length - 1; i >= 0; i--) {
        final relStart = out[i].startMs - sourceStartOffsetMs;
        final relEnd = out[i].endMs - sourceStartOffsetMs;
        if (relEnd > speechEndMs + 40 || relStart >= speechEndMs - 40) {
          lastOutsideIdx = i;
        } else {
          break;
        }
      }
      if (lastOutsideIdx < out.length) {
        final count = out.length - lastOutsideIdx;
        final prevEndRel = lastOutsideIdx > 0
            ? max(speechStartMs, out[lastOutsideIdx - 1].endMs - sourceStartOffsetMs)
            : max(speechStartMs, speechEndMs - count * 300);
        final spanStart = min(prevEndRel, max(speechStartMs, speechEndMs - count * 220));
        final span = max(80 * count, speechEndMs - spanStart);
        for (int k = 0; k < count; k++) {
          final idx = lastOutsideIdx + k;
          final relS = spanStart + (span * k ~/ count);
          final relE = k == count - 1 ? speechEndMs : spanStart + (span * (k + 1) ~/ count);
          out[idx] = AudioWordCue(
            text: out[idx].text,
            startMs: sourceStartOffsetMs + relS,
            endMs: sourceStartOffsetMs + max(relS + 60, relE),
          );
        }
      }

      // Snap any word whose window is silent to the nearest voiced window within ±300ms
      for (int i = 0; i < out.length; i++) {
        final relS = (out[i].startMs - sourceStartOffsetMs).clamp(0, winCount * 20 - 20);
        final relE = (out[i].endMs - sourceStartOffsetMs).clamp(relS + 20, winCount * 20);
        final wStart = relS ~/ 20;
        final wEnd = min(winCount - 1, relE ~/ 20);
        bool hasVoice = false;
        for (int w = wStart; w <= wEnd; w++) {
          if (peaks[w] >= thresh) {
            hasVoice = true;
            break;
          }
        }
        if (!hasVoice) {
          int bestW = -1;
          for (int d = 1; d <= 15; d++) {
            if (wStart - d >= 0 && peaks[wStart - d] >= thresh) {
              bestW = wStart - d;
              break;
            }
            if (wEnd + d < winCount && peaks[wEnd + d] >= thresh) {
              bestW = wEnd + d;
              break;
            }
          }
          if (bestW >= 0) {
            final dur = max(80, out[i].endMs - out[i].startMs);
            final minS = i > 0 ? out[i - 1].endMs : sourceStartOffsetMs + speechStartMs;
            final maxE = i + 1 < out.length ? out[i + 1].startMs : sourceStartOffsetMs + speechEndMs;
            final snappedS = (sourceStartOffsetMs + bestW * 20).clamp(minS, max(minS, maxE - 60)).toInt();
            final snappedE = (snappedS + dur).clamp(snappedS + 60, max(snappedS + 60, maxE)).toInt();
            out[i] = AudioWordCue(text: out[i].text, startMs: snappedS, endMs: snappedE);
          }
        }
      }
      return out;
    } catch (_) {
      return words;
    }
  }

  static Future<List<AudioWordCue>> _refineWordStartsFromPcm(
    String wavPath,
    List<AudioWordCue> words,
    int offsetMs, {
    int searchBeforeMs = 90,
    int searchAfterMs = 55,
  }) async {
    try {
      final bytes = await File(wavPath).readAsBytes();
      return SilenceBoundaryAligner.refineWordStartsFromPcmBytes(
        words,
        bytes,
        offsetMs: offsetMs,
        searchBeforeMs: searchBeforeMs,
        searchAfterMs: searchAfterMs,
      );
    } catch (_) {
      return words;
    }
  }

  static Future<List<AudioWordCue>> _refineWordEndsFromPcm(
    String wavPath,
    List<AudioWordCue> words,
    int offsetMs,
  ) async {
    try {
      final bytes = await File(wavPath).readAsBytes();
      return SilenceBoundaryAligner.refineWordEndsFromPcmBytes(
        words,
        bytes,
        offsetMs: offsetMs,
      );
    } catch (_) {
      return words;
    }
  }

  static Future<List<({int startMs, int endMs})>> _detectSilences(
    String ffmpegPath,
    String wavPath,
  ) async {
    final res = await Process.run(ffmpegPath, [
      '-i', wavPath,
      '-af', 'silencedetect=noise=-35dB:d=0.35',
      '-f', 'null',
      '-',
    ]);
    final stderr = res.stderr?.toString() ?? '';
    final list = <({int startMs, int endMs})>[];
    int? pendingStart;
    final startRe = RegExp(r'silence_start:\s*([0-9.]+)');
    final endRe = RegExp(r'silence_end:\s*([0-9.]+)');

    for (final line in stderr.split('\n')) {
      final sm = startRe.firstMatch(line);
      if (sm != null) {
        final sec = double.tryParse(sm.group(1) ?? '');
        if (sec != null) pendingStart = (sec * 1000).round();
      }
      final em = endRe.firstMatch(line);
      if (em != null && pendingStart != null) {
        final sec = double.tryParse(em.group(1) ?? '');
        if (sec != null) {
          final endMs = (sec * 1000).round();
          if (endMs > pendingStart) {
            list.add((startMs: pendingStart, endMs: endMs));
          }
          pendingStart = null;
        }
      }
    }
    return list;
  }

  /// Splits [totalWavMs] into ~25–40s chunks cut strictly at silence midpoints,
  /// skipping long dead-air stretches (> 1.5s) while keeping ~200ms padding.
  static List<({int startMs, int endMs})> _buildSpeechChunks({
    required int totalWavMs,
    required List<({int startMs, int endMs})> silences,
  }) {
    if (totalWavMs <= 35000) {
      return [(startMs: 0, endMs: totalWavMs)];
    }

    const targetChunkMs = 28000;
    const maxChunkMs = 50000;
    final chunks = <({int startMs, int endMs})>[];
    int curStart = 0;

    for (final s in silences) {
      final mid = (s.startMs + s.endMs) ~/ 2;
      final silenceLen = s.endMs - s.startMs;

      if (mid - curStart >= targetChunkMs) {
        // Cut cleanly at silence midpoint (or trim long dead air)
        final cutEnd = silenceLen > 1500 ? min(mid, s.startMs + 250) : mid;
        if (cutEnd > curStart + 400) {
          chunks.add((startMs: curStart, endMs: cutEnd));
        }
        curStart = silenceLen > 1500 ? max(mid, s.endMs - 250) : mid;
      }
    }

    // Safety fallback if a continuous speech block exceeds maxChunkMs
    while (totalWavMs - curStart > maxChunkMs) {
      chunks.add((startMs: curStart, endMs: curStart + 35000));
      curStart += 35000;
    }

    if (totalWavMs - curStart > 300) {
      chunks.add((startMs: curStart, endMs: totalWavMs));
    }

    return chunks.isEmpty ? [(startMs: 0, endMs: totalWavMs)] : chunks;
  }

  static final RegExp _attachToPrevRe = RegExp(
    r"""^([.,!?;:…]+|'(?:re|s|t|ll|ve|m|d)|n't)$""",
    caseSensitive: false,
  );

  static _ChunkSttResult _parseWhisperJson(String rawJson, {required int offsetMs}) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final transcription = decoded['transcription'] as List<dynamic>? ?? const [];
    final words = <AudioWordCue>[];
    final segments = <SttLineSegment>[];

    for (final seg in transcription) {
      if (seg is! Map<String, dynamic>) continue;
      final segText = (seg['text'] as String? ?? '')
          .trim()
          .replaceAll(RegExp(r'\s+([.,!?;:])'), r'$1');
      final segOffsets = seg['offsets'] as Map<String, dynamic>?;
      final segFrom = (segOffsets?['from'] as num?)?.toInt() ?? 0;
      final segTo = (segOffsets?['to'] as num?)?.toInt() ?? (segFrom + 200);

      final segWords = <AudioWordCue>[];
      final tokens = seg['tokens'] as List<dynamic>? ?? const [];
      for (final tok in tokens) {
        if (tok is! Map<String, dynamic>) continue;
        final rawText = (tok['text'] as String? ?? '').trim();
        if (rawText.isEmpty || rawText.startsWith('[')) continue;
        final offsets = tok['offsets'] as Map<String, dynamic>?;
        if (offsets == null) continue;
        final fromMs = (offsets['from'] as num?)?.toInt() ?? 0;
        final toMs = (offsets['to'] as num?)?.toInt() ?? (fromMs + 120);
        final absStart = offsetMs + fromMs;
        final absEnd = offsetMs + max(fromMs + 60, toMs);

        // Merge standalone punctuation or contractions ('.', ',', "'re", etc.)
        // directly onto the preceding word so a full stop never becomes its own line/word.
        if (_attachToPrevRe.hasMatch(rawText) && words.isNotEmpty) {
          final prev = words.removeLast();
          final merged = AudioWordCue(
            text: '${prev.text}$rawText',
            startMs: prev.startMs,
            endMs: max(prev.endMs, absEnd).toInt(),
          );
          words.add(merged);
          if (segWords.isNotEmpty) {
            segWords.removeLast();
            segWords.add(merged);
          }
          continue;
        }

        final cue = AudioWordCue(
          text: rawText,
          startMs: absStart.toInt(),
          endMs: absEnd.toInt(),
        );
        words.add(cue);
        segWords.add(cue);
      }

      if (segText.isNotEmpty && !segText.startsWith('[') && !RegExp(r'^[.,!?;:\s]+$').hasMatch(segText)) {
        segments.add(SttLineSegment(
          text: segText,
          startMs: offsetMs + segFrom,
          endMs: offsetMs + max(segFrom + 120, segTo),
          words: segWords,
        ));
      }
    }

    return _ChunkSttResult(words: words, segments: segments);
  }

  static List<TextOverlayItem> _normalizeCaptionBoundaries(
    List<TextOverlayItem> captions,
  ) {
    final rows = OfflineTimestampService.normalizeTimestampRows([
      for (int i = 0; i < captions.length; i++)
        GeneratedTimestampRow(
          index: i + 1,
          startMs: captions[i].startMs,
          endMs: captions[i].endMs,
          text: captions[i].text,
        ),
    ]);
    final out = <TextOverlayItem>[];
    for (int i = 0; i < captions.length; i++) {
      // v22: "places with no words should not show captions" - a caption ends
      // where its own words end (the true spoken end) and never lingers into
      // the silence before the next one. The 1 ms rule now only guards
      // against overlapping the next caption's first frame.
      final wordEnd = captions[i].wordTimings.isNotEmpty
          ? captions[i].wordTimings.last.endMs
          : captions[i].startMs + captions[i].durationMs;
      final overlapLimit =
          i + 1 < rows.length ? rows[i + 1].startMs - 1 : wordEnd;
      out.add(captions[i].copyWith(
        startMs: rows[i].startMs,
        durationMs: max(1, min(wordEnd, overlapLimit) - rows[i].startMs),
      ));
    }
    return out;
  }

  static List<SttLineSegment> _normalizeSentenceSegments(
    List<SttLineSegment> segments,
  ) {
    final normalized = OfflineTimestampService.normalizeTimestampRows([
      for (int i = 0; i < segments.length; i++)
        GeneratedTimestampRow(
          index: i + 1,
          startMs: segments[i].startMs,
          endMs: segments[i].endMs,
          text: segments[i].text,
        ),
    ]);
    return [
      for (int i = 0; i < segments.length; i++)
        segments[i].copyWith(
          startMs: normalized[i].startMs,
          endMs: normalized[i].endMs,
        ),
    ];
  }

  /// Groups word cues using the shared deterministic sentence rules. Silence
  /// gaps and arbitrary word-count caps do not split a sentence; punctuation
  /// and explicit transcript line breaks define the output boundaries.
  static List<SttLineSegment> _groupIntoSentenceLines(
    List<AudioWordCue> words,
    List<SttLineSegment> rawSegments,
  ) {
    if (words.isEmpty) return rawSegments;
    final transcript = words.map((w) => w.text).join(' ');
    final sentences = SentenceSegmentationService.splitSentences(transcript);
    final lines = <SttLineSegment>[];
    var cursor = 0;

    for (var sentenceIndex = 0; sentenceIndex < sentences.length; sentenceIndex++) {
      final expected = SentenceSegmentationService.spokenTokens(sentences[sentenceIndex]).length;
      if (expected == 0 || cursor >= words.length) continue;
      final remaining = words.length - cursor;
      final take = sentenceIndex == sentences.length - 1
          ? remaining
          : (expected < remaining ? expected : remaining);
      final end = cursor + take;
      final chunk = words.sublist(cursor, end);
      cursor = end;
      if (chunk.isEmpty) continue;
      final text = chunk
          .map((w) => w.text)
          .join(' ')
          .replaceAll(RegExp(r'\s+([.,!?;:])'), r'$1')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.isNotEmpty) {
        lines.add(SttLineSegment(
          text: text,
          startMs: chunk.first.startMs,
          endMs: max(chunk.first.startMs + 150, chunk.last.endMs),
          words: List<AudioWordCue>.from(chunk),
        ));
      }
    }
    if (cursor < words.length) {
      final remainder = words.sublist(cursor);
      if (lines.isEmpty) {
        final text = remainder.map((w) => w.text).join(' ').trim();
        if (text.isNotEmpty) {
          lines.add(SttLineSegment(
            text: text,
            startMs: remainder.first.startMs,
            endMs: max(remainder.first.startMs + 150, remainder.last.endMs),
            words: remainder,
          ));
        }
      } else {
        final last = lines.removeLast();
        final combined = [...last.words, ...remainder];
        lines.add(SttLineSegment(
          text: combined.map((w) => w.text).join(' ').replaceAll(RegExp(r'\s+([.,!?;:])'), r'$1').trim(),
          startMs: combined.first.startMs,
          endMs: max(combined.first.startMs + 150, combined.last.endMs),
          words: combined,
        ));
      }
    }
    return lines;
  }

  /// Instantly maps edited [newScript] words onto already-timed [existingWords]
  /// (e.g. changing "fine" -> "good") using LCS alignment in < 1ms without
  /// re-running Whisper.
  static List<AudioWordCue> instantSyncWords(
    List<AudioWordCue> existingWords,
    String newScript,
  ) {
    final newTokens = SentenceSegmentationService.spokenTokens(newScript);
    if (newTokens.isEmpty) return const [];
    if (existingWords.isEmpty) return const [];

    String norm(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    final n = existingWords.length;
    final m = newTokens.length;

    // Fast path: identical word count -> direct 1-to-1 slot replacement!
    if (n == m) {
      return [
        for (int i = 0; i < m; i++)
          AudioWordCue(
            text: newTokens[i],
            startMs: existingWords[i].startMs,
            endMs: existingWords[i].endMs,
          ),
      ];
    }

    // LCS DP table to anchor unchanged words and interpolate edited/replaced spans
    final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (int i = n - 1; i >= 0; i--) {
      final ni = norm(existingWords[i].text);
      for (int j = m - 1; j >= 0; j--) {
        if (ni.isNotEmpty && ni == norm(newTokens[j])) {
          dp[i][j] = 1 + dp[i + 1][j + 1];
        } else {
          dp[i][j] = max(dp[i + 1][j], dp[i][j + 1]);
        }
      }
    }

    final anchors = <({int oldIdx, int newIdx})>[];
    int i = 0, j = 0;
    while (i < n && j < m) {
      final ni = norm(existingWords[i].text);
      if (ni.isNotEmpty && ni == norm(newTokens[j])) {
        anchors.add((oldIdx: i, newIdx: j));
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }

    final result = List<AudioWordCue?>.filled(m, null);
    for (final a in anchors) {
      result[a.newIdx] = AudioWordCue(
        text: newTokens[a.newIdx],
        startMs: existingWords[a.oldIdx].startMs,
        endMs: existingWords[a.oldIdx].endMs,
      );
    }

    // Fill unmatched/replaced spans between anchors smoothly
    int prevNew = -1;
    int prevEndMs = existingWords.first.startMs;
    for (int k = 0; k <= anchors.length; k++) {
      final nextNew = k < anchors.length ? anchors[k].newIdx : m;
      final nextStartMs = k < anchors.length
          ? existingWords[anchors[k].oldIdx].startMs
          : existingWords.last.endMs;
      final gapCount = nextNew - prevNew - 1;
      if (gapCount > 0) {
        final spanMs = max(gapCount * 80, nextStartMs - prevEndMs);
        final step = spanMs / gapCount;
        for (int g = 0; g < gapCount; g++) {
          final idx = prevNew + 1 + g;
          final s = (prevEndMs + g * step).round();
          final e = (prevEndMs + (g + 1) * step).round();
          result[idx] = AudioWordCue(
            text: newTokens[idx],
            startMs: s,
            endMs: max(s + 60, e),
          );
        }
      }
      if (k < anchors.length) {
        prevNew = nextNew;
        prevEndMs = existingWords[anchors[k].oldIdx].endMs;
      }
    }

    return OfflineTimestampService.normalizeAudioWordCues(
      result.whereType<AudioWordCue>().toList(),
    );
  }

  /// Rebuilds [AudioWordCue]s from edited [segments] by distributing words across
  /// each segment's [startMs..endMs] (using LCS against existing segment words
  /// when available).
  static List<AudioWordCue> rebuildWordsFromSegments(List<SttLineSegment> segments) {
    final out = <AudioWordCue>[];
    for (final seg in segments) {
      final tokens = seg.text.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
      if (tokens.isEmpty) continue;
      if (seg.words.isNotEmpty) {
        out.addAll(instantSyncWords(seg.words, seg.text));
      } else {
        final span = max(tokens.length * 80, seg.endMs - seg.startMs);
        final step = span / tokens.length;
        for (int i = 0; i < tokens.length; i++) {
          final s = (seg.startMs + i * step).round();
          final e = (seg.startMs + (i + 1) * step).round();
          out.add(AudioWordCue(text: tokens[i], startMs: s, endMs: max(s + 60, e)));
        }
      }
    }
    return OfflineTimestampService.normalizeAudioWordCues(out);
  }

  static String _buildSrt(List<SttLineSegment> segments) {
    String fmtSrt(int ms) {
      final h = ms ~/ 3600000;
      final m = (ms % 3600000) ~/ 60000;
      final s = (ms % 60000) ~/ 1000;
      final rem = ms % 1000;
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')},${rem.toString().padLeft(3, '0')}';
    }

    final buf = StringBuffer();
    for (int i = 0; i < segments.length; i++) {
      final seg = segments[i];
      buf.writeln('${i + 1}');
      buf.writeln('${fmtSrt(max(0, seg.startMs - 1))} --> ${fmtSrt(seg.endMs)}');
      buf.writeln(seg.text);
      buf.writeln();
    }
    return buf.toString();
  }

  /// Groups word cues into timed [TextOverlayItem] captions using [preset].
  /// All timestamps and [wordTimings] are mapped into timeline coordinates and
  /// strictly clamped within `[timelineOffsetMs, timelineOffsetMs + maxDurationMs]`.
  static List<TextOverlayItem> buildCaptionsFromWords({
    required List<AudioWordCue> words,
    required CaptionPreset preset,
    required int timelineOffsetMs,
    required int sourceStartOffsetMs,
    int? maxDurationMs,
    int? customWordsPerCaption,
  }) {
    final normalizedWords = OfflineTimestampService.normalizeAudioWordCues(words);
    if (normalizedWords.isEmpty) return const [];
    final perCaption = (customWordsPerCaption ?? preset.wordsPerCaption).clamp(1, 14);
    final hasMax = maxDurationMs != null && maxDurationMs > 0;
    final usable = <AudioWordCue>[
      for (final w in normalizedWords)
        if (!(hasMax && (w.startMs - sourceStartOffsetMs) >= maxDurationMs)) w,
    ];

    final captions = <TextOverlayItem>[];
    for (final chunk in groupCaptionWords(usable, perCaption)) {
      final text = chunk.map((w) => w.text).join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      int relStart = max(0, chunk.first.startMs - sourceStartOffsetMs);
      // v22: a caption ends where its own words end - never padded into the
      // silence that follows ("places with no words should not show captions").
      int relEnd = max(relStart + 1, chunk.last.endMs - sourceStartOffsetMs);
      if (hasMax) {
        relEnd = min(maxDurationMs, relEnd);
        if (relEnd <= relStart) relEnd = min(maxDurationMs, relStart + 60);
      }
      final capStart = timelineOffsetMs + relStart;
      final capEnd = timelineOffsetMs + relEnd;
      final alignedWords = chunk.map((w) {
        final ws = (timelineOffsetMs + (w.startMs - sourceStartOffsetMs)).clamp(capStart, capEnd);
        final we = (timelineOffsetMs + (w.endMs - sourceStartOffsetMs)).clamp(ws, capEnd);
        return AudioWordCue(text: w.text, startMs: ws, endMs: we);
      }).toList();
      captions.add(preset.toTextOverlay(
        id: _uuid.v4(),
        text: text,
        startMs: capStart,
        durationMs: max(1, capEnd - capStart),
        wordTimings: alignedWords,
      ));
    }
    return _normalizeCaptionBoundaries(_mergeTinyCaptionBoxes(captions, perCaption));
  }

  /// Pure caption grouping: splits [words] into runs at pauses longer than
  /// 500 ms (the visible breaks on the audiowave) or at sentence ends, then
  /// balances each run into boxes of at most [perCaption] words. Extra words
  /// go to the earlier boxes (3+2+2, never 3+3+1) so captions do not end on
  /// a one-word leftover.
  static List<List<AudioWordCue>> groupCaptionWords(List<AudioWordCue> words, int perCaption) {
    final limit = perCaption.clamp(1, 14);
    final runs = <List<AudioWordCue>>[];
    var run = <AudioWordCue>[];
    for (final w in words) {
      if (run.isNotEmpty) {
        final pauseMs = w.startMs - run.last.endMs;
        final currentText = run.map((c) => c.text).join(' ');
        final currentSentenceCount = SentenceSegmentationService.splitSentences(currentText).length;
        final extendedSentenceCount =
            SentenceSegmentationService.splitSentences('$currentText ${w.text}').length;
        final endsSentence = extendedSentenceCount > currentSentenceCount;
        // A pause longer than half a second is a visible break on the
        // audiowave, so the next caption starts there. (The quarter-second
        // rule stuttered into one-word boxes at natural speaking gaps.)
        if (pauseMs > 500 || endsSentence) {
          runs.add(run);
          run = <AudioWordCue>[];
        }
      }
      run.add(w);
    }
    if (run.isNotEmpty) runs.add(run);

    final groups = <List<AudioWordCue>>[];
    for (final r in runs) {
      final n = r.length;
      if (n <= limit) {
        groups.add(r);
        continue;
      }
      final k = (n / limit).ceil();
      final base = n ~/ k;
      final extra = n % k;
      var cursor = 0;
      for (int g = 0; g < k; g++) {
        final size = base + (g < extra ? 1 : 0);
        groups.add(r.sublist(cursor, cursor + size));
        cursor += size;
      }
    }
    return groups;
  }

  /// A caption box that would flash for under 300 ms glues onto the box
  /// before it (staying within [perCaption] words), so short end-words like
  /// "rent." never appear as blink-and-miss boxes.
  static List<TextOverlayItem> _mergeTinyCaptionBoxes(
    List<TextOverlayItem> boxes,
    int perCaption,
  ) {
    if (boxes.length < 2) return boxes;
    final out = List<TextOverlayItem>.from(boxes);
    bool changed = true;
    while (changed) {
      changed = false;
      for (int i = 1; i < out.length; i++) {
        final prev = out[i - 1];
        final cur = out[i];
        // The duration the viewer sees: until 1 ms before the next box
        // starts (or the box's own end for the last one).
        final effDuration =
            i + 1 < out.length ? (out[i + 1].startMs - 1) - cur.startMs : cur.durationMs;
        final mergedWords = RegExp(r'\S+').allMatches('${prev.text} ${cur.text}').length;
        if (effDuration < 300 && mergedWords <= perCaption) {
          // Keep the true spoken end: the last word's cue, not the padded
          // box length, so the merged caption ends where the speech does.
          final trueEnd = cur.wordTimings.isNotEmpty
              ? cur.wordTimings.last.endMs
              : cur.startMs + cur.durationMs;
          out[i - 1] = prev.copyWith(
            text: '${prev.text} ${cur.text}'.replaceAll(RegExp(r'\s+'), ' ').trim(),
            durationMs: max(1, trueEnd - prev.startMs),
            wordTimings: [...prev.wordTimings, ...cur.wordTimings],
          );
          out.removeAt(i);
          changed = true;
          break;
        }
      }
    }
    return out;
  }

  /// Builds timed [TextOverlayItem] captions directly from edited [segments].
  static List<TextOverlayItem> buildCaptionsFromSegments({
    required List<SttLineSegment> segments,
    required CaptionPreset preset,
    required int timelineOffsetMs,
    required int sourceStartOffsetMs,
    int? maxDurationMs,
  }) {
    final normalizedSegments = _normalizeSentenceSegments(segments);
    final hasMax = maxDurationMs != null && maxDurationMs > 0;
    final captions = <TextOverlayItem>[];
    for (final seg in normalizedSegments) {
      final text = seg.text.trim();
      if (text.isEmpty) continue;
      int relStart = max(0, seg.startMs - sourceStartOffsetMs);
      // v22: end at the true spoken end (the last word's cue), never padded
      // into the following silence.
      final segTrueEndMs = seg.words.isNotEmpty ? seg.words.last.endMs : seg.endMs;
      int relEnd = max(relStart + 1, segTrueEndMs - sourceStartOffsetMs);
      if (hasMax) {
        if (relStart >= maxDurationMs) continue;
        relEnd = min(maxDurationMs, relEnd);
        if (relEnd <= relStart) relEnd = min(maxDurationMs, relStart + 60);
      }
      final capStart = timelineOffsetMs + relStart;
      final capEnd = timelineOffsetMs + relEnd;
      final alignedWords = seg.words.map((w) {
        final ws = (timelineOffsetMs + (w.startMs - sourceStartOffsetMs)).clamp(capStart, capEnd);
        final we = (timelineOffsetMs + (w.endMs - sourceStartOffsetMs)).clamp(ws, capEnd);
        return AudioWordCue(text: w.text, startMs: ws, endMs: we);
      }).toList();
      captions.add(preset.toTextOverlay(
        id: _uuid.v4(),
        text: text,
        startMs: capStart,
        durationMs: max(1, capEnd - capStart),
        wordTimings: alignedWords,
      ));
    }
    return _normalizeCaptionBoundaries(captions);
  }

  /// Reconstructs an [SttResult] from previously transcribed [wordCues] so
  /// cached or project-saved audio transcripts can be loaded into Generated Output
  /// and converted into styled captions without re-transcribing.
  static SttResult buildResultFromWordCues({
    required String sourcePath,
    required List<AudioWordCue> wordCues,
    String? transcript,
    String modelName = 'Saved Transcript',
  }) {
    final normalizedWords = OfflineTimestampService.normalizeAudioWordCues(wordCues);
    final segments = _normalizeSentenceSegments(
      _groupIntoSentenceLines(normalizedWords, const []),
    );
    final resolvedTranscript = (transcript != null && transcript.trim().isNotEmpty)
        ? transcript.trim()
        : normalizedWords.map((w) => w.text).join(' ');
    return SttResult(
      sourcePath: sourcePath,
      transcript: resolvedTranscript,
      wordCues: normalizedWords,
      segments: segments,
      srtText: '',
      modelName: modelName,
      createdAt: DateTime.now(),
    );
  }
}

class _ChunkSttResult {
  final List<AudioWordCue> words;
  final List<SttLineSegment> segments;

  const _ChunkSttResult({required this.words, required this.segments});
}
