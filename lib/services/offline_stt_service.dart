import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/audio_clip_item.dart';
import '../models/text_overlay_item.dart';
import 'caption_presets_library.dart';
import 'ffmpeg_service.dart';
import 'offline_timestamp_service.dart';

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

class SttResult {
  final String transcript;
  final List<AudioWordCue> wordCues;
  final String srtText;

  const SttResult({
    required this.transcript,
    required this.wordCues,
    required this.srtText,
  });
}

class OfflineSttService {
  static const _uuid = Uuid();

  static const List<SttModelInfo> availableModels = [
    SttModelInfo(
      id: 'tiny.en',
      name: 'Whisper Tiny (Fast)',
      fileName: 'ggml-tiny.en.bin',
      sizeLabel: '75 MB',
      description: 'Fastest on CPU. Best for quick drafts & clear speech.',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.en.bin',
    ),
    SttModelInfo(
      id: 'base.en',
      name: 'Whisper Base (Balanced)',
      fileName: 'ggml-base.en.bin',
      sizeLabel: '142 MB',
      description: 'Good punctuation and speed for everyday voice-overs.',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin',
    ),
    SttModelInfo(
      id: 'small.en-q5_1',
      name: 'Whisper Small Q5 (High Accuracy)',
      fileName: 'ggml-small.en-q5_1.bin',
      sizeLabel: '190 MB',
      description: 'Recommended: sharp accuracy for captions, names & accents.',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.en-q5_1.bin',
    ),
    SttModelInfo(
      id: 'medium.en-q5_0',
      name: 'Whisper Medium Q5 (Studio)',
      fileName: 'ggml-medium.en-q5_0.bin',
      sizeLabel: '539 MB',
      description: 'Highest English accuracy for difficult audio & complex terms.',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-medium.en-q5_0.bin',
    ),
    SttModelInfo(
      id: 'large-v3-turbo-q5_0',
      name: 'Whisper Large v3 Turbo (Multilingual)',
      fileName: 'ggml-large-v3-turbo-q5_0.bin',
      sizeLabel: '574 MB',
      description: 'Best multilingual & non-English model (auto-detects 99 languages).',
      downloadUrl: 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin',
    ),
  ];

  static Future<String?> findModelPath(SttModelInfo model) async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final supportDir = await getApplicationSupportDirectory();
    final candidates = [
      p.join('assets', 'bin', model.fileName),
      p.join(exeDir, 'data', 'flutter_assets', 'assets', 'bin', model.fileName),
      p.join(exeDir, model.fileName),
      p.join(supportDir.path, 'whisper_models', model.fileName),
    ];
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

  static Future<SttResult> transcribeFile({
    required String mediaPath,
    required SttModelInfo model,
    int sourceStartOffsetMs = 0,
    int? sourceDurationMs,
    String? vocabularyPrompt,
    void Function(String status)? onStatus,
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
      onStatus?.call('Extracting 16 kHz audio...');
      final wavPath = p.join(tempDir.path, 'stt_input.wav');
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
        wavPath,
      ]);
      final ffRes = await Process.run(ffmpegPath, ffArgs);
      if (ffRes.exitCode != 0 || !await File(wavPath).exists()) {
        throw Exception('Failed to extract audio for transcription.');
      }

      onStatus?.call('Transcribing with ${model.name}...');
      final outBase = p.join(tempDir.path, 'stt_out');
      final threads = max(2, Platform.numberOfProcessors.clamp(2, 8));
      final wArgs = <String>[
        '-m', modelPath,
        '-f', wavPath,
        '-t', '$threads',
        '-ml', '1',
        '-sow',
        '-ojf',
        '-osrt',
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
      final srtFile = File('$outBase.srt');
      if (wRes.exitCode != 0 || !await jsonFile.exists()) {
        throw Exception('Whisper transcription failed: ${wRes.stderr}');
      }

      final decoded = jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
      final transcription = decoded['transcription'] as List<dynamic>? ?? const [];

      final words = <AudioWordCue>[];
      final fullBuf = StringBuffer();

      for (final seg in transcription) {
        if (seg is! Map<String, dynamic>) continue;
        final segText = (seg['text'] as String? ?? '').trim();
        if (segText.isNotEmpty) {
          if (fullBuf.isNotEmpty) fullBuf.write(' ');
          fullBuf.write(segText);
        }
        final tokens = seg['tokens'] as List<dynamic>? ?? const [];
        for (final tok in tokens) {
          if (tok is! Map<String, dynamic>) continue;
          final rawText = (tok['text'] as String? ?? '').trim();
          if (rawText.isEmpty || rawText.startsWith('[')) continue;
          final offsets = tok['offsets'] as Map<String, dynamic>?;
          if (offsets == null) continue;
          final fromMs = (offsets['from'] as num?)?.toInt() ?? 0;
          final toMs = (offsets['to'] as num?)?.toInt() ?? (fromMs + 120);
          words.add(AudioWordCue(
            text: rawText,
            startMs: sourceStartOffsetMs + fromMs,
            endMs: sourceStartOffsetMs + max(fromMs + 60, toMs),
          ));
        }
      }

      final srtText = await srtFile.exists() ? await srtFile.readAsString() : '';
      return SttResult(
        transcript: fullBuf.toString().trim(),
        wordCues: words,
        srtText: srtText,
      );
    } finally {
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Groups word cues into timed [TextOverlayItem] captions using [preset].
  static List<TextOverlayItem> buildCaptionsFromWords({
    required List<AudioWordCue> words,
    required CaptionPreset preset,
    required int timelineOffsetMs,
    required int sourceStartOffsetMs,
    int? customWordsPerCaption,
  }) {
    if (words.isEmpty) return const [];
    final perCaption = (customWordsPerCaption ?? preset.wordsPerCaption).clamp(1, 14);
    final captions = <TextOverlayItem>[];

    final chunk = <AudioWordCue>[];
    void flush() {
      if (chunk.isEmpty) return;
      final text = chunk.map((w) => w.text).join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isNotEmpty) {
        final relStart = max(0, chunk.first.startMs - sourceStartOffsetMs);
        final relEnd = max(relStart + 180, chunk.last.endMs - sourceStartOffsetMs);
        captions.add(preset.toTextOverlay(
          id: _uuid.v4(),
          text: text,
          startMs: timelineOffsetMs + relStart,
          durationMs: relEnd - relStart,
        ));
      }
      chunk.clear();
    }

    for (final w in words) {
      if (chunk.isNotEmpty) {
        final pauseMs = w.startMs - chunk.last.endMs;
        final endsSentence = RegExp(r'[.!?]$').hasMatch(chunk.last.text);
        if (chunk.length >= perCaption || pauseMs > 600 || endsSentence) {
          flush();
        }
      }
      chunk.add(w);
    }
    flush();
    return captions;
  }
}
