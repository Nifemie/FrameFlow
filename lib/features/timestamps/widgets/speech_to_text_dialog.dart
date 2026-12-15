import 'dart:io';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../models/audio_clip_item.dart';
import '../../../models/image_item.dart';
import '../../../models/keyframe_item.dart';
import '../../../models/text_overlay_item.dart';
import '../../../providers/asset_bin_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/caption_presets_library.dart';
import '../../../services/caption_timing_helper.dart';
import '../../../services/emoji_text_helper.dart';
import '../../../services/offline_stt_service.dart';
import '../../../services/offline_timestamp_service.dart';
import 'caption_style_share_dialog.dart';
import 'create_caption_style_dialog.dart';
import 'highlighted_search_text.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

/// Offline Speech-to-Text & Auto-Captions dialog (with parallel silence-chunked
/// Whisper, 100 caption presets, editable line-by-line output, End/Range copy,
/// and Send-to-Timestamps by Word or Sentence).
class SpeechToTextDialog extends ConsumerStatefulWidget {
  final AudioClipItem? audioClip;
  final ImageItem? videoClip;
  final bool showLastResults;

  const SpeechToTextDialog({
    super.key,
    this.audioClip,
    this.videoClip,
    this.showLastResults = false,
  });

  @override
  ConsumerState<SpeechToTextDialog> createState() => _SpeechToTextDialogState();
}

class _SpeechToTextDialogState extends ConsumerState<SpeechToTextDialog> {
  SttModelInfo _selectedModel = OfflineSttService.availableModels[2]; // small.en-q5_1
  final Map<String, bool> _modelInstalled = {};
  bool _isDownloading = false;
  double _downloadProgress = 0.0;

  String _selectedCategory = 'All';
  bool _categoriesExpanded = false;
  String _searchQuery = '';
  bool _showOutputSearch = false;
  final TextEditingController _outputSearchCtrl = TextEditingController();
  String _outputSearchQuery = '';
  CaptionPreset _selectedPreset = CaptionPresetsLibrary.presets.first;
  int? _wordsPerCaptionOverride;
  bool _alsoAttachWordCues = true;
  bool _autoAddEmojis = false;
  bool _replaceExistingCaptions = false;

  int _rightTab = 0; // 0 = 100 Presets, 1 = Generated Output (Line-by-Line)
  String _sendMode = 'sentence'; // 'sentence' | 'word' | 'caption'
  bool _sendUseRange = true; // true = Range (00:00 - 00:05), false = End (00:05)
  String _targetTrackId = 'track_v1';
  final List<String> _createdCaptionIds = [];
  bool _forceRetranscribe = false;

  String _sourceMode = 'timeline'; // 'timeline' | 'assets' | 'import'
  String? _selectedTimelineId;
  String? _selectedAssetBinId;
  String? _importedMediaPath;

  final _vocabCtrl = TextEditingController();
  final List<TextEditingController> _lineCtrls = [];
  List<SttLineSegment> _visibleLines = const [];
  bool _isTranscribing = false;
  double _transcribeProgress = 0.0;
  String _statusText = '';
  SttResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    AppClipboardHistory.load().then((history) {
      if (mounted && ref.read(appClipboardHistoryProvider).isEmpty) {
        ref.read(appClipboardHistoryProvider.notifier).state = history;
      }
    });
    _refreshModels();
    final project = ref.read(projectProvider);
    final tracks = project.effectiveTracks.where((t) => t.isVideoOrBg).toList();
    if (tracks.isNotEmpty) _targetTrackId = tracks.first.id;

    final audioClips = project.effectiveAudioClips;
    final videoClips = project.images.where((i) => i.isVideo).toList();
    final binMedia = ref.read(assetBinProvider).where((a) => a.isAudio || a.isVideo).toList();

    if (widget.audioClip != null) {
      _sourceMode = 'timeline';
      _selectedTimelineId = widget.audioClip!.id;
    } else if (widget.videoClip != null) {
      _sourceMode = 'timeline';
      _selectedTimelineId = widget.videoClip!.id;
    } else if (audioClips.isNotEmpty) {
      _sourceMode = 'timeline';
      _selectedTimelineId = audioClips.first.id;
    } else if (videoClips.isNotEmpty) {
      _sourceMode = 'timeline';
      _selectedTimelineId = videoClips.first.id;
    } else if (binMedia.isNotEmpty) {
      _sourceMode = 'assets';
      _selectedAssetBinId = binMedia.first.id;
    } else {
      _sourceMode = 'import';
    }

    final last = ref.read(lastGeneratedSttProvider);
    if (widget.showLastResults && last != null) {
      _loadResult(last);
      _rightTab = 1;
    }
  }

  List<SttLineSegment> _computeLinesForMode() {
    final res = _result;
    if (res == null) return const [];
    if (_sendMode == 'word') {
      return res.wordCues
          .map((w) => SttLineSegment(text: w.text, startMs: w.startMs, endMs: w.endMs))
          .toList();
    }
    if (_sendMode == 'caption') {
      final overlays = List.of(ref.read(projectProvider).textOverlays)
        ..sort((a, b) => a.startMs.compareTo(b.startMs));
      if (overlays.isNotEmpty) {
        return overlays
            .map((ov) => SttLineSegment(text: ov.text, startMs: ov.startMs, endMs: ov.endMs))
            .toList();
      }
      final caps = OfflineSttService.buildCaptionsFromWords(
        words: res.wordCues,
        preset: _selectedPreset,
        timelineOffsetMs: _timelineStartMs,
        sourceStartOffsetMs: _sourceStartMs,
        maxDurationMs: _sourceDurMs,
        customWordsPerCaption: _wordsPerCaptionOverride,
      );
      return caps
          .map((c) => SttLineSegment(text: c.text, startMs: c.startMs, endMs: c.endMs))
          .toList();
    }
    return res.segments;
  }

  void _rebuildLineControllers() {
    for (final c in _lineCtrls) {
      c.dispose();
    }
    _lineCtrls.clear();
    _visibleLines = _computeLinesForMode();
    for (final seg in _visibleLines) {
      _lineCtrls.add(TextEditingController(text: seg.text));
    }
  }

  void _loadResult(SttResult res) {
    _result = res;
    _rebuildLineControllers();
  }

  @override
  void dispose() {
    _vocabCtrl.dispose();
    _outputSearchCtrl.dispose();
    for (final c in _lineCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _refreshModels() async {
    for (final m in OfflineSttService.availableModels) {
      final path = await OfflineSttService.findModelPath(m);
      _modelInstalled[m.id] = path != null;
    }
    if (!mounted) return;
    if (_modelInstalled[_selectedModel.id] != true) {
      for (final m in OfflineSttService.availableModels.reversed) {
        if (_modelInstalled[m.id] == true) {
          _selectedModel = m;
          break;
        }
      }
    }
    setState(() {});
  }

  Future<void> _downloadSelectedModel() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _error = null;
    });
    try {
      await OfflineSttService.downloadModel(
        _selectedModel,
        onProgress: (p) {
          if (mounted) setState(() => _downloadProgress = p);
        },
      );
      await _refreshModels();
    } catch (e) {
      if (mounted) setState(() => _error = 'Download failed: $e');
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  ImageItem? get _fallbackVideoClip {
    if (widget.audioClip != null || widget.videoClip != null) return null;
    final p = ref.read(projectProvider);
    if (p.effectiveAudioClips.isNotEmpty || p.voiceOver != null) return null;
    return p.images.where((i) => i.isVideo).firstOrNull;
  }

  String? get _targetMediaPath {
    if (_sourceMode == 'import') return _importedMediaPath;
    if (_sourceMode == 'assets') {
      final bin = ref.read(assetBinProvider);
      final match = bin.where((a) => a.id == _selectedAssetBinId).firstOrNull;
      return match?.filePath;
    }
    final proj = ref.read(projectProvider);
    if (_selectedTimelineId != null) {
      final audioMatch = proj.effectiveAudioClips.where((c) => c.id == _selectedTimelineId).firstOrNull;
      if (audioMatch != null) return audioMatch.filePath;
      final videoMatch = proj.images.where((i) => i.isVideo && i.id == _selectedTimelineId).firstOrNull;
      if (videoMatch != null) return videoMatch.filePath;
    }
    if (widget.audioClip != null) return widget.audioClip!.filePath;
    if (widget.videoClip != null) return widget.videoClip!.filePath;
    final clips = proj.effectiveAudioClips;
    if (clips.isNotEmpty) return clips.first.filePath;
    final vo = proj.voiceOver?.filePath;
    if (vo != null) return vo;
    return _fallbackVideoClip?.filePath;
  }

  int get _sourceStartMs {
    if (_sourceMode == 'assets') {
      final bin = ref.read(assetBinProvider);
      final match = bin.where((a) => a.id == _selectedAssetBinId).firstOrNull;
      return match?.sourceStartOffsetMs ?? 0;
    }
    if (_sourceMode == 'import') return 0;
    final proj = ref.read(projectProvider);
    if (_selectedTimelineId != null) {
      final audioMatch = proj.effectiveAudioClips.where((c) => c.id == _selectedTimelineId).firstOrNull;
      if (audioMatch != null) return audioMatch.fileStartOffsetMs;
      final videoMatch = proj.images.where((i) => i.isVideo && i.id == _selectedTimelineId).firstOrNull;
      if (videoMatch != null) return videoMatch.sourceStartOffsetMs;
    }
    if (widget.audioClip != null) return widget.audioClip!.fileStartOffsetMs;
    if (widget.videoClip != null) return widget.videoClip!.sourceStartOffsetMs;
    return _fallbackVideoClip?.sourceStartOffsetMs ?? 0;
  }

  int? get _sourceDurMs {
    if (_sourceMode == 'assets') {
      final bin = ref.read(assetBinProvider);
      final match = bin.where((a) => a.id == _selectedAssetBinId).firstOrNull;
      return match?.trimmedDurationMs ?? match?.sourceDurationMs;
    }
    if (_sourceMode == 'import') return null;
    final proj = ref.read(projectProvider);
    if (_selectedTimelineId != null) {
      final audioMatch = proj.effectiveAudioClips.where((c) => c.id == _selectedTimelineId).firstOrNull;
      if (audioMatch != null) return audioMatch.durationMs;
      final videoMatch = proj.images.where((i) => i.isVideo && i.id == _selectedTimelineId).firstOrNull;
      if (videoMatch != null) return videoMatch.durationMs;
    }
    if (widget.audioClip != null) return widget.audioClip!.durationMs;
    if (widget.videoClip != null) return widget.videoClip!.durationMs;
    return _fallbackVideoClip?.durationMs;
  }

  int? get _sourceTotalDurationMs {
    if (_sourceMode == 'assets') {
      final item = ref.read(assetBinProvider).where((a) => a.id == _selectedAssetBinId).firstOrNull;
      return item?.sourceDurationMs;
    }
    if (_sourceMode != 'timeline') return null;
    final project = ref.read(projectProvider);
    if (_selectedTimelineId != null) {
      final audio = project.effectiveAudioClips.where((clip) => clip.id == _selectedTimelineId).firstOrNull;
      if (audio != null) return audio.sourceDurationMs;
      final video = project.images.where((clip) => clip.id == _selectedTimelineId && clip.isVideo).firstOrNull;
      if (video != null) return video.sourceDurationMs;
    }
    return widget.audioClip?.sourceDurationMs ?? widget.videoClip?.sourceDurationMs;
  }

  bool get _isRestrictedSourceRange => OfflineSttService.isRestrictedSourceRange(
        sourceStartOffsetMs: _sourceStartMs,
        sourceDurationMs: _sourceDurMs,
        totalSourceDurationMs: _sourceTotalDurationMs,
      );

  void _attachWordCuesToCurrentSource({
    required String path,
    required String scriptText,
    required List<AudioWordCue> wordCues,
  }) {
    final notifier = ref.read(projectProvider.notifier);
    if (_isRestrictedSourceRange) {
      final selectedId = _selectedTimelineId ?? widget.audioClip?.id;
      final audioClip = selectedId == null
          ? null
          : ref.read(projectProvider).effectiveAudioClips.where((clip) => clip.id == selectedId).firstOrNull;
      if (audioClip != null) {
        notifier.setAudioClipWordCues(audioClip.id, scriptText: scriptText, wordCues: wordCues);
      }
      return;
    }
    notifier.attachWordCuesForAudioPath(path, scriptText: scriptText, wordCues: wordCues);
  }

  int get _timelineStartMs {
    if (_sourceMode != 'timeline') return 0;
    final proj = ref.read(projectProvider);
    if (_selectedTimelineId != null) {
      final audioMatch = proj.effectiveAudioClips.where((c) => c.id == _selectedTimelineId).firstOrNull;
      if (audioMatch != null) return audioMatch.startTimelineMs;
      final videoMatch = proj.images.where((i) => i.isVideo && i.id == _selectedTimelineId).firstOrNull;
      if (videoMatch != null) return videoMatch.startMs;
    }
    if (widget.audioClip != null) return widget.audioClip!.startTimelineMs;
    if (widget.videoClip != null) return widget.videoClip!.startMs;
    return _fallbackVideoClip?.startMs ?? 0;
  }

  Future<void> _pickImportMedia() async {
    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Select Audio or Video to Transcribe',
      type: FileType.custom,
      allowedExtensions: [
        ...AppConstants.supportedAudioExtensions,
        ...AppConstants.supportedVideoExtensions,
      ],
    );
    if (res != null && res.files.single.path != null) {
      setState(() {
        _importedMediaPath = res.files.single.path!;
        _error = null;
      });
    }
  }

  void _deleteCurrentTranscription() {
    final current = _result;
    if (current != null) {
      final key = current.sourcePath.toLowerCase();
      if (!_isRestrictedSourceRange) {
        final cache = Map<String, ({String scriptText, List<AudioWordCue> wordCues})>.from(
          ref.read(audioTranscriptCacheProvider),
        );
        cache.remove(key);
        ref.read(audioTranscriptCacheProvider.notifier).state = cache;
      }

      final lastStt = ref.read(lastGeneratedSttProvider);
      if (lastStt != null && lastStt.sourcePath.toLowerCase() == key) {
        ref.read(lastGeneratedSttProvider.notifier).state = null;
      }
      final lastTs = ref.read(lastGeneratedTimestampsProvider);
      if (lastTs != null && lastTs.audioPath.toLowerCase() == key) {
        ref.read(lastGeneratedTimestampsProvider.notifier).state = null;
      }
      _attachWordCuesToCurrentSource(
        path: current.sourcePath,
        scriptText: '',
        wordCues: const [],
      );
    }
    for (final c in _lineCtrls) {
      c.dispose();
    }
    _lineCtrls.clear();
    setState(() {
      _result = null;
      _visibleLines = const [];
      _statusText = '';
      _error = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Deleted transcription')),
    );
  }

  List<SttLineSegment> _currentEditedSegments() {
    final res = _result;
    if (res == null) return const [];
    if (_sendMode != 'sentence') return res.segments;
    final out = <SttLineSegment>[];
    for (int i = 0; i < res.segments.length; i++) {
      final edited = i < _lineCtrls.length ? _lineCtrls[i].text.trim() : res.segments[i].text;
      out.add(res.segments[i].copyWith(text: edited));
    }
    return out;
  }

  void _syncEditedToSavedProvider() {
    final res = _result;
    if (res == null) return;
    final notifier = ref.read(projectProvider.notifier);

    List<SttLineSegment> editedSegments = res.segments;
    List<AudioWordCue> finalWords = res.wordCues;
    String newTranscript = res.transcript;

    if (_sendMode == 'word') {
      final updatedWords = <AudioWordCue>[];
      for (int i = 0; i < res.wordCues.length; i++) {
        final text = i < _lineCtrls.length ? _lineCtrls[i].text.trim() : res.wordCues[i].text;
        updatedWords.add(AudioWordCue(
          text: text.isEmpty ? res.wordCues[i].text : text,
          startMs: res.wordCues[i].startMs,
          endMs: res.wordCues[i].endMs,
        ));
      }
      finalWords = updatedWords;
      newTranscript = finalWords.map((w) => w.text).where((t) => t.isNotEmpty).join(' ');
      editedSegments = OfflineSttService.buildResultFromWordCues(
        sourcePath: res.sourcePath,
        wordCues: finalWords,
        transcript: newTranscript,
        modelName: res.modelName,
      ).segments;
    } else if (_sendMode == 'caption') {
      final overlays = List.of(ref.read(projectProvider).textOverlays)
        ..sort((a, b) => a.startMs.compareTo(b.startMs));
      final editedCaps = <SttLineSegment>[];
      for (int i = 0; i < _visibleLines.length; i++) {
        final text = i < _lineCtrls.length ? _lineCtrls[i].text.trim() : _visibleLines[i].text;
        editedCaps.add(_visibleLines[i].copyWith(text: text));
        if (i < overlays.length && text.isNotEmpty && text != overlays[i].text) {
          notifier.updateTextOverlay(overlays[i].copyWith(text: text), recordUndo: false);
        }
      }
      final rebuilt = OfflineSttService.rebuildWordsFromSegments(editedCaps);
      if (rebuilt.isNotEmpty) finalWords = rebuilt;
      newTranscript = editedCaps.map((s) => s.text).where((t) => t.isNotEmpty).join(' ');
    } else {
      editedSegments = _currentEditedSegments();
      final rebuiltWords = OfflineSttService.rebuildWordsFromSegments(editedSegments);
      if (rebuiltWords.isNotEmpty) finalWords = rebuiltWords;
      newTranscript = editedSegments.map((s) => s.text).where((t) => t.isNotEmpty).join(' ');
    }

    final updated = res.copyWith(
      segments: editedSegments,
      wordCues: finalWords,
      transcript: newTranscript,
    );
    _result = updated;
    ref.read(lastGeneratedSttProvider.notifier).state = updated;

    // Update Shared Brain cache & audio word cues
    final cacheKey = res.sourcePath.toLowerCase();
    if (finalWords.isNotEmpty) {
      if (!_isRestrictedSourceRange) {
        final cache = Map<String, ({String scriptText, List<AudioWordCue> wordCues})>.from(
          ref.read(audioTranscriptCacheProvider),
        );
        cache[cacheKey] = (scriptText: newTranscript, wordCues: finalWords);
        ref.read(audioTranscriptCacheProvider.notifier).state = cache;
      }
      if (_alsoAttachWordCues) {
        _attachWordCuesToCurrentSource(
          path: res.sourcePath,
          scriptText: newTranscript,
          wordCues: finalWords,
        );
      }
    }

    // Live-update matching captions on the timeline when editing by sentence or by word
    if (_sendMode != 'caption') {
      final overlays = ref.read(projectProvider).textOverlays;
      final targetOverlays = _createdCaptionIds.isNotEmpty
          ? overlays.where((o) => _createdCaptionIds.contains(o.id)).toList()
          : overlays;

      if (targetOverlays.isNotEmpty && finalWords.isNotEmpty) {
        final offsetMs = _timelineStartMs - _sourceStartMs;
        for (final ov in targetOverlays) {
          final overlapping = finalWords.where((w) {
            final wMid = offsetMs + ((w.startMs + w.endMs) ~/ 2);
            return wMid >= ov.startMs && wMid <= ov.endMs;
          }).toList();
          if (overlapping.isNotEmpty) {
            final updatedText = overlapping.map((w) => w.text).join(' ');
            if (updatedText.isNotEmpty && updatedText != ov.text) {
              notifier.updateTextOverlay(ov.copyWith(text: updatedText), recordUndo: false);
            }
          }
        }
      }
    }
  }

  Future<void> _runTranscription({required bool addCaptions}) async {
    final path = _targetMediaPath;
    if (path == null || !File(path).existsSync()) {
      setState(() => _error = 'No audio or video file found to transcribe.');
      return;
    }

    // Shared Brain: reuse cached words instantly unless user opted to re-transcribe
    final cacheKey = path.toLowerCase();
    final cached = ref.read(audioTranscriptCacheProvider)[cacheKey];
    if (!_forceRetranscribe &&
        !_isRestrictedSourceRange &&
        cached != null &&
        cached.wordCues.isNotEmpty) {
      final prevStt = ref.read(lastGeneratedSttProvider);
      final List<SttLineSegment> segs;
      if (prevStt != null && prevStt.sourcePath.toLowerCase() == cacheKey && prevStt.segments.isNotEmpty) {
        segs = prevStt.segments;
      } else {
        // Group cached word cues into ~6-word lines
        segs = [];
        for (int i = 0; i < cached.wordCues.length; i += 6) {
          final chunk = cached.wordCues.sublist(i, (i + 6).clamp(0, cached.wordCues.length));
          segs.add(SttLineSegment(
            startMs: chunk.first.startMs,
            endMs: chunk.last.endMs,
            text: chunk.map((w) => w.text).join(' '),
          ));
        }
      }
      final reused = SttResult(
        sourcePath: path,
        transcript: cached.scriptText,
        wordCues: cached.wordCues,
        segments: segs,
        srtText: '',
        createdAt: DateTime.now(),
      );
      _loadResult(reused);
      ref.read(lastGeneratedSttProvider.notifier).state = reused;
      if (_alsoAttachWordCues) {
        ref.read(projectProvider.notifier).attachWordCuesForAudioPath(
              path,
              scriptText: reused.transcript,
              wordCues: reused.wordCues,
            );
        ref.read(showAudioWordCuesProvider.notifier).state = true;
      }
      if (addCaptions && reused.wordCues.isNotEmpty) {
        _applyCaptionsToTimeline(fromWords: true);
      } else {
        setState(() => _rightTab = 1);
      }
      return;
    }

    if (_modelInstalled[_selectedModel.id] != true) {
      setState(() => _error = 'Please download ${_selectedModel.name} first.');
      return;
    }

    setState(() {
      _isTranscribing = true;
      _transcribeProgress = 0.02;
      _error = null;
      _statusText = 'Preparing audio...';
    });

    try {
      final res = await OfflineSttService.transcribeFile(
        mediaPath: path,
        model: _selectedModel,
        sourceStartOffsetMs: _sourceStartMs,
        sourceDurationMs: _sourceDurMs,
        vocabularyPrompt: _vocabCtrl.text,
        onProgress: (pct, s) {
          if (mounted) {
            setState(() {
              _transcribeProgress = pct;
              _statusText = s;
            });
          }
        },
      );

      if (!mounted) return;
      _loadResult(res);
      ref.read(lastGeneratedSttProvider.notifier).state = res;

      // Save to Shared Brain cache
      if (res.wordCues.isNotEmpty && !_isRestrictedSourceRange) {
        final cache = Map<String, ({String scriptText, List<AudioWordCue> wordCues})>.from(
          ref.read(audioTranscriptCacheProvider),
        );
        cache[path.toLowerCase()] = (scriptText: res.transcript, wordCues: res.wordCues);
        ref.read(audioTranscriptCacheProvider.notifier).state = cache;
      }

      if (_alsoAttachWordCues && res.wordCues.isNotEmpty) {
        _attachWordCuesToCurrentSource(
          path: path,
          scriptText: res.transcript,
          wordCues: res.wordCues,
        );
        ref.read(showAudioWordCuesProvider.notifier).state = true;
      }

      if (addCaptions && res.wordCues.isNotEmpty) {
        _applyCaptionsToTimeline(fromWords: true);
      } else {
        setState(() => _rightTab = 1);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isTranscribing = false);
    }
  }

  List<({String key, String label, SttResult result, String? clipId, String? assetBinId})> _availableTranscribedAudios() {
    final proj = ref.read(projectProvider);
    final binAssets = ref.read(assetBinProvider);
    final cache = ref.read(audioTranscriptCacheProvider);
    final lastStt = ref.read(lastGeneratedSttProvider);

    final byKey = <String, ({String key, String label, SttResult result, String? clipId, String? assetBinId})>{};

    ({String? clipId, String? assetBinId}) idsFor(String path) {
      final lower = path.toLowerCase();
      final clip = proj.effectiveAudioClips.where((c) => c.filePath.toLowerCase() == lower).firstOrNull;
      final bin = binAssets.where((a) => a.filePath.toLowerCase() == lower).firstOrNull;
      return (clipId: clip?.id, assetBinId: bin?.id);
    }

    if (lastStt != null && lastStt.wordCues.isNotEmpty && lastStt.sourcePath.isNotEmpty) {
      final k = lastStt.sourcePath.toLowerCase();
      final ids = idsFor(lastStt.sourcePath);
      byKey[k] = (
        key: k,
        label: p.basename(lastStt.sourcePath),
        result: lastStt,
        clipId: ids.clipId,
        assetBinId: ids.assetBinId,
      );
    }

    for (final entry in cache.entries) {
      if (entry.value.wordCues.isEmpty) continue;
      if (byKey.containsKey(entry.key)) continue;
      final clipMatch = proj.effectiveAudioClips.where((c) => c.filePath.toLowerCase() == entry.key).firstOrNull;
      final sourcePath = clipMatch?.filePath ?? entry.key;
      final ids = idsFor(sourcePath);
      byKey[entry.key] = (
        key: entry.key,
        label: p.basename(sourcePath),
        result: OfflineSttService.buildResultFromWordCues(
          sourcePath: sourcePath,
          wordCues: entry.value.wordCues,
          transcript: entry.value.scriptText,
        ),
        clipId: ids.clipId,
        assetBinId: ids.assetBinId,
      );
    }

    for (final clip in proj.effectiveAudioClips) {
      if (clip.wordCues.isEmpty) continue;
      final k = clip.filePath.toLowerCase();
      if (byKey.containsKey(k)) continue;
      final ids = idsFor(clip.filePath);
      byKey[k] = (
        key: k,
        label: clip.fileName.isNotEmpty ? clip.fileName : p.basename(clip.filePath),
        result: OfflineSttService.buildResultFromWordCues(
          sourcePath: clip.filePath,
          wordCues: clip.wordCues,
          transcript: clip.transcriptScript,
        ),
        clipId: clip.id,
        assetBinId: ids.assetBinId,
      );
    }

    return byKey.values.toList();
  }

  void _applyCaptionsToTimeline({required bool fromWords}) {
    final res = _result;
    if (res == null) return;
    _syncEditedToSavedProvider();

    final rawCaptions = fromWords
        ? OfflineSttService.buildCaptionsFromWords(
            words: res.wordCues,
            preset: _selectedPreset,
            timelineOffsetMs: _timelineStartMs,
            sourceStartOffsetMs: _sourceStartMs,
            maxDurationMs: _sourceDurMs,
            customWordsPerCaption: _wordsPerCaptionOverride,
          )
        : OfflineSttService.buildCaptionsFromSegments(
            segments: _currentEditedSegments(),
            preset: _selectedPreset,
            timelineOffsetMs: _timelineStartMs,
            sourceStartOffsetMs: _sourceStartMs,
            maxDurationMs: _sourceDurMs,
          );
    final captions = _autoAddEmojis
        ? rawCaptions
            .map((c) => c.copyWith(text: EmojiTextHelper.autoAddEmojisToText(c.text)))
            .toList()
        : rawCaptions;

    final notifier = ref.read(projectProvider.notifier);
    if (_replaceExistingCaptions) {
      final existing = List.of(ref.read(projectProvider).textOverlays);
      for (final t in existing) {
        notifier.deleteTextOverlay(t.id);
      }
      _createdCaptionIds.clear();
    }
    for (final cap in captions) {
      notifier.addTextOverlay(cap);
      _createdCaptionIds.add(cap.id);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${captions.length} "${_selectedPreset.name}" captions to timeline!')),
      );
    }
  }

  void _rememberTimestampClipboardText(String text) => AppClipboardHistory.record(ref, text);

  void _sendToTimelineTimestamps() {
    final initialResult = _result;
    if (initialResult == null) return;
    _syncEditedToSavedProvider();
    final res = _result ?? initialResult;

    late final List<String> stamps;
    final List<GeneratedTimestampRow> tableRows = [];

    if (_sendMode == 'word') {
      for (int i = 0; i < res.wordCues.length; i++) {
        final w = res.wordCues[i];
        tableRows.add(GeneratedTimestampRow(
          index: i + 1,
          startMs: w.startMs,
          endMs: w.endMs,
          text: w.text,
        ));
      }
    } else if (_sendMode == 'caption') {
      final overlays = List.of(ref.read(projectProvider).textOverlays)
        ..sort((a, b) => a.startMs.compareTo(b.startMs));
      if (overlays.isNotEmpty) {
        for (int i = 0; i < overlays.length; i++) {
          final ov = overlays[i];
          tableRows.add(GeneratedTimestampRow(
            index: i + 1,
            startMs: ov.startMs,
            endMs: ov.endMs,
            text: ov.text,
          ));
        }
      } else {
        final caps = OfflineSttService.buildCaptionsFromWords(
          words: res.wordCues,
          preset: _selectedPreset,
          timelineOffsetMs: _timelineStartMs,
          sourceStartOffsetMs: _sourceStartMs,
          customWordsPerCaption: _wordsPerCaptionOverride,
        );
        for (int i = 0; i < caps.length; i++) {
          final c = caps[i];
          tableRows.add(GeneratedTimestampRow(
            index: i + 1,
            startMs: c.startMs,
            endMs: c.endMs,
            text: c.text,
          ));
        }
      }
    } else {
      final segs = _currentEditedSegments();
      for (int i = 0; i < segs.length; i++) {
        final seg = segs[i];
        tableRows.add(GeneratedTimestampRow(
          index: i + 1,
          startMs: seg.startMs,
          endMs: seg.endMs,
          text: seg.text,
        ));
      }
    }

    final normalizedTableRows = OfflineTimestampService.normalizeTimestampRows(tableRows);
    tableRows
      ..clear()
      ..addAll(normalizedTableRows);

    stamps = [
      for (int i = 0; i < tableRows.length; i++)
        _sendUseRange
            ? '${TimeParser.formatMilliseconds(OfflineTimestampService.rangeStartOneMillisecondBefore(tableRows[i]))} - ${TimeParser.formatMilliseconds(OfflineTimestampService.endBeforeNextRowStart(tableRows, i))}'
            : TimeParser.formatMilliseconds(OfflineTimestampService.endBeforeNextRowStart(tableRows, i)),
    ];
    if (stamps.isEmpty) return;

    // Preserve both granularities so the Last Timestamp Table can switch views.
    final wordRows = _sendMode == 'caption'
        ? null
        : [
            for (int i = 0; i < res.wordCues.length; i++)
              GeneratedTimestampRow(
                index: i + 1,
                startMs: res.wordCues[i].startMs,
                endMs: res.wordCues[i].endMs,
                text: res.wordCues[i].text,
              ),
          ];
    final sentenceRows = _sendMode == 'caption'
        ? null
        : [
            for (int i = 0; i < res.segments.length; i++)
              GeneratedTimestampRow(
                index: i + 1,
                startMs: res.segments[i].startMs,
                endMs: res.segments[i].endMs,
                text: res.segments[i].text,
              ),
          ];
    ref.read(lastGeneratedTimestampsProvider.notifier).state = LastGeneratedTimestamps(
      audioPath: res.sourcePath,
      scriptText: res.transcript,
      granularity: _sendMode == 'word' ? TimestampGranularity.word : TimestampGranularity.sentence,
      formatMode: _sendUseRange ? TimestampFormatMode.both : TimestampFormatMode.endingOnly,
      rows: tableRows,
      sentenceRows: sentenceRows == null
          ? null
          : OfflineTimestampService.normalizeTimestampRows(sentenceRows),
      wordRows: wordRows == null
          ? null
          : OfflineTimestampService.normalizeTimestampRows(wordRows),
    );

    ref.read(projectProvider.notifier).applyBulkTimestamps(
          stamps,
          trackId: _targetTrackId,
        );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Sent ${stamps.length} $_sendMode ${_sendUseRange ? "range" : "end"} timestamps to timeline!',
        ),
      ),
    );
  }

  /// Writes a timing debug report next to the source file so any remaining
  /// misalignment can be traced to the exact layer (words, rows, or stamps).
  Future<void> _saveDebugReport() async {
    final res = _result;
    if (res == null) return;
    final segs = _currentEditedSegments();
    final rows = OfflineTimestampService.normalizeTimestampRows([
      for (int i = 0; i < segs.length; i++)
        GeneratedTimestampRow(
          index: i + 1,
          startMs: segs[i].startMs,
          endMs: segs[i].endMs,
          text: segs[i].text,
        ),
    ]);
    final b = StringBuffer();
    b.write(OfflineTimestampService.buildTimingDebugReport(
      sourcePath: res.sourcePath,
      wordCues: res.wordCues,
      rows: rows,
      mode: _sendMode,
      useRange: _sendUseRange,
    ));
    // Captions: the boxes this dialog generates with the current settings,
    // each with its own words, then the overlays actually on the timeline.
    final caps = OfflineSttService.buildCaptionsFromWords(
      words: res.wordCues,
      preset: _selectedPreset,
      timelineOffsetMs: _timelineStartMs,
      sourceStartOffsetMs: _sourceStartMs,
      customWordsPerCaption: _wordsPerCaptionOverride,
    );
    b.writeln();
    b.writeln(
        'CAPTION BOXES (preset: ${_selectedPreset.name}, ${_wordsPerCaptionOverride ?? _selectedPreset.wordsPerCaption} words per box):');
    if (caps.isEmpty) {
      b.writeln('(none)');
    }
    for (int i = 0; i < caps.length; i++) {
      final c = caps[i];
      b.writeln('box ${i + 1}\t${c.startMs}\t${c.endMs}\t${c.text}');
      for (final w in c.wordTimings) {
        b.writeln('   word\t${w.startMs}\t${w.endMs}\t${w.text}');
      }
    }
    b.writeln();
    b.writeln('TIMELINE TEXT OVERLAYS (what is on the timeline now):');
    final overlays = List.of(ref.read(projectProvider).textOverlays)
      ..sort((a, x) => a.startMs.compareTo(x.startMs));
    if (overlays.isEmpty) {
      b.writeln('(none)');
    }
    for (int i = 0; i < overlays.length; i++) {
      final o = overlays[i];
      b.writeln('${i + 1}\t${o.startMs}\t${o.endMs}\t${o.text}');
    }
    final report = b.toString();
    final outPath = '${res.sourcePath}_timing_debug.txt';
    try {
      await File(outPath).writeAsString(report);
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 6),
          content: Text('Debug report saved next to your audio:\n$outPath'),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save report: $e')));
      }
    }
  }

  Future<void> _exportSrt() async {
    final srt = _result?.srtText;
    if (srt == null || srt.isEmpty) return;
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Subtitles (.srt)',
      fileName: 'captions.srt',
      allowedExtensions: ['srt'],
      type: FileType.custom,
    );
    if (path != null) {
      await File(path).writeAsString(srt);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved SRT to $path')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);
    final tracks = ref.watch(projectProvider).effectiveTracks.where((t) => t.isVideoOrBg).toList();
    final filteredPresets = CaptionPresetsLibrary.byCategory(_selectedCategory).where((p) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return p.name.toLowerCase().contains(q) || p.category.toLowerCase().contains(q);
    }).toList();

    final isInstalled = _modelInstalled[_selectedModel.id] == true;

    return AlertDialog(
      backgroundColor: theme.cardSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      title: Row(
        children: [
          ThemeGradientMask(role: 'button', child: Icon(Icons.subtitles_outlined, size: 20, color: theme.buttonColor)),
          const SizedBox(width: 8),
          Expanded(
            child: ThemeGradientMask(role: 'text', child: Text(
              'Offline Speech-to-Text & Auto-Captions (${CaptionPresetsLibrary.presets.length} Presets)',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            )),
          ),
        ],
      ),
      content: SizedBox(
        width: 900,
        height: 560,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left Column: Source + Model + Options + Progress
            Expanded(
              flex: 4,
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(right: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  ThemeGradientMask(role: 'secondaryText', child: Text('AUDIO / VIDEO SOURCE', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textSecondary))),
                  const SizedBox(height: 5),
                  Builder(
                    builder: (context) {
                      final proj = ref.watch(projectProvider);
                      final tlAudio = proj.effectiveAudioClips;
                      final tlVideo = proj.images.where((i) => i.isVideo).toList();
                      final binMedia = ref.watch(assetBinProvider).where((a) => a.isAudio || a.isVideo).toList();
                      final hasTl = tlAudio.isNotEmpty || tlVideo.isNotEmpty;
                      final hasBin = binMedia.isNotEmpty;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ChoiceChip(
                                  label: const Text('Timeline', style: TextStyle(fontSize: 10.5)),
                                  selected: _sourceMode == 'timeline',
                                  selectedColor: theme.buttonColor.withValues(alpha: 0.25),
                                  visualDensity: VisualDensity.compact,
                                  onSelected: !hasTl ? null : (_) => setState(() {
                                    _sourceMode = 'timeline';
                                    _selectedTimelineId ??= tlAudio.isNotEmpty ? tlAudio.first.id : tlVideo.first.id;
                                  }),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: ChoiceChip(
                                  label: const Text('Assets', style: TextStyle(fontSize: 10.5)),
                                  selected: _sourceMode == 'assets',
                                  selectedColor: theme.buttonColor.withValues(alpha: 0.25),
                                  visualDensity: VisualDensity.compact,
                                  onSelected: !hasBin ? null : (_) => setState(() {
                                    _sourceMode = 'assets';
                                    _selectedAssetBinId ??= binMedia.first.id;
                                  }),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: ChoiceChip(
                                  label: const Text('Import', style: TextStyle(fontSize: 10.5)),
                                  selected: _sourceMode == 'import',
                                  selectedColor: theme.buttonColor.withValues(alpha: 0.25),
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) => setState(() => _sourceMode = 'import'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          if (_sourceMode == 'timeline' && hasTl)
                            DropdownButtonFormField<String>(
                              initialValue: [
                                ...tlAudio.map((c) => c.id),
                                ...tlVideo.map((v) => v.id),
                              ].contains(_selectedTimelineId)
                                  ? _selectedTimelineId
                                  : (tlAudio.isNotEmpty ? tlAudio.first.id : tlVideo.first.id),
                              isDense: true,
                              isExpanded: true,
                              dropdownColor: Theme.of(context).cardColor,
                              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                              items: [
                                ...tlAudio.map((c) => DropdownMenuItem(
                                      value: c.id,
                                      child: ThemeGradientMask(role: 'text', child: Text('[Audio] ${c.fileName}', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
                                    )),
                                ...tlVideo.map((v) => DropdownMenuItem(
                                      value: v.id,
                                      child: ThemeGradientMask(role: 'text', child: Text('[Video] ${v.displayName}', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
                                    )),
                              ],
                              onChanged: _isTranscribing ? null : (v) => setState(() => _selectedTimelineId = v),
                            )
                          else if (_sourceMode == 'assets' && hasBin)
                            DropdownButtonFormField<String>(
                              initialValue: binMedia.any((a) => a.id == _selectedAssetBinId)
                                  ? _selectedAssetBinId
                                  : binMedia.first.id,
                              isDense: true,
                              isExpanded: true,
                              dropdownColor: Theme.of(context).cardColor,
                              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                              items: binMedia
                                  .map((a) => DropdownMenuItem(
                                        value: a.id,
                                        child: ThemeGradientMask(role: 'text', child: Text('[${a.isAudio ? 'Audio' : 'Video'}] ${a.displayName}', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
                                      ))
                                  .toList(),
                              onChanged: _isTranscribing ? null : (v) => setState(() => _selectedAssetBinId = v),
                            )
                          else
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  onPressed: _isTranscribing ? null : _pickImportMedia,
                                  icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.folder_open, size: 14)),
                                  label: ThemeGradientMask(role: 'buttonText', child: const Text('Browse...', style: TextStyle(fontSize: 11))),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ThemeGradientMask(role: 'secondaryText', child: Text(
                                    _importedMediaPath != null ? p.basename(_importedMediaPath!) : 'No file selected',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
                                  )),
                                ),
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  ThemeGradientMask(role: 'secondaryText', child: Text('OFFLINE MODEL', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textSecondary))),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<SttModelInfo>(
                    initialValue: _selectedModel,
                    isDense: true,
                    isExpanded: true,
                    dropdownColor: Theme.of(context).cardColor,
                    decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                    items: OfflineSttService.availableModels.map((m) {
                      final ok = _modelInstalled[m.id] == true;
                      return DropdownMenuItem(
                        value: m,
                        child: Row(
                          children: [
                            ThemeGradientMask(role: 'mutedText', child: Icon(ok ? Icons.check_circle : Icons.cloud_download_outlined, size: 14, color: ok ? AppColors.exportGreen : AppColors.textMuted)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: ThemeGradientMask(role: 'text', child: Text(
                                m.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: AppColors.textPrimary),
                              )),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: _isTranscribing || _isDownloading
                        ? null
                        : (m) {
                            if (m != null) setState(() => _selectedModel = m);
                          },
                  ),
                  const SizedBox(height: 4),
                  ThemeGradientMask(role: 'mutedText', child: Text(_selectedModel.description, style: TextStyle(fontSize: 10, color: AppColors.textMuted))),
                  if (!isInstalled) ...[
                    const SizedBox(height: 6),
                    if (_isDownloading)
                      ThemeGradientMask(role: 'button', child: LinearProgressIndicator(value: _downloadProgress, color: theme.buttonColor))
                    else
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: theme.buttonColor, foregroundColor: AppColors.onAccent),
                        onPressed: _downloadSelectedModel,
                        icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.download, size: 15)),
                        label: ThemeGradientMask(role: 'buttonText', child: Text('Download (${_selectedModel.sizeLabel})')),
                      ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _vocabCtrl,
                    style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Optional Vocabulary / Names Hint',
                      hintText: 'e.g. FrameFlow, Hormozi, AI, custom names...',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ThemeGradientMask(role: 'secondaryText', child: Text('Words / Caption:', style: TextStyle(fontSize: 11, color: AppColors.textSecondary))),
                      const SizedBox(width: 8),
                      DropdownButton<int?>(
                        value: _wordsPerCaptionOverride,
                        dropdownColor: Theme.of(context).cardColor,
                        isDense: true,
                        items: [
                          DropdownMenuItem<int?>(value: null, child: Text('Preset (${_selectedPreset.wordsPerCaption})', style: const TextStyle(fontSize: 11))),
                          for (final n in [1, 2, 3, 4, 5, 6, 7, 8, 9])
                            DropdownMenuItem<int?>(value: n, child: Text('$n words', style: const TextStyle(fontSize: 11))),
                        ],
                        onChanged: (v) => setState(() => _wordsPerCaptionOverride = v),
                      ),
                    ],
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _alsoAttachWordCues,
                    activeColor: theme.buttonColor,
                    title: ThemeGradientMask(role: 'text', child: Text('Also show Spoken Words above audio', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
                    onChanged: (v) => setState(() => _alsoAttachWordCues = v ?? true),
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _autoAddEmojis,
                    activeColor: theme.buttonColor,
                    title: ThemeGradientMask(role: 'text', child: Text('Auto-add contextual emojis', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
                    onChanged: (v) => setState(() => _autoAddEmojis = v ?? false),
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _replaceExistingCaptions,
                    activeColor: theme.buttonColor,
                    title: ThemeGradientMask(role: 'text', child: Text('Replace existing text overlays on track', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
                    onChanged: (v) => setState(() => _replaceExistingCaptions = v ?? false),
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _forceRetranscribe,
                    activeColor: theme.buttonColor,
                    title: ThemeGradientMask(role: 'text', child: Text('Re-transcribe from scratch (ignore cache)', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
                    onChanged: (v) => setState(() => _forceRetranscribe = v ?? false),
                  ),
                  if (_isTranscribing) ...[
                    const SizedBox(height: 8),
                    ThemeGradientMask(role: 'button', child: LinearProgressIndicator(value: _transcribeProgress, color: theme.buttonColor)),
                    const SizedBox(height: 4),
                    ThemeGradientMask(role: 'secondaryText', child: Text(_statusText, style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary))),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 6),
                    ThemeGradientMask(role: 'error', child: Text(_error!, style: TextStyle(fontSize: 11, color: AppColors.errorRed))),
                  ],
                  const SizedBox(height: 8),
                  if (_result != null)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: theme.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ThemeGradientMask(role: 'text', child: Text(
                            'Last Output: ${_result!.segments.length} lines • ${_result!.wordCues.length} words',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                          )),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () {
                                  _syncEditedToSavedProvider();
                                  _rememberTimestampClipboardText(_result!.transcript);
                                  Clipboard.setData(ClipboardData(text: _result!.transcript));
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied full transcript')));
                                },
                                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.copy, size: 12)),
                                label: ThemeGradientMask(role: 'buttonText', child: const Text('Copy Text', style: TextStyle(fontSize: 10.5))),
                              ),
                              OutlinedButton.icon(
                                onPressed: _exportSrt,
                                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.subtitles, size: 12)),
                                label: ThemeGradientMask(role: 'buttonText', child: const Text('Export .SRT', style: TextStyle(fontSize: 10.5))),
                              ),
                              OutlinedButton.icon(
                                onPressed: _isTranscribing ? null : _saveDebugReport,
                                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.bug_report_outlined, size: 12)),
                                label: ThemeGradientMask(role: 'buttonText', child: const Text('Debug Report', style: TextStyle(fontSize: 10.5))),
                              ),
                              OutlinedButton.icon(
                                onPressed: _isTranscribing
                                    ? null
                                    : () {
                                        setState(() => _forceRetranscribe = true);
                                        _runTranscription(addCaptions: false);
                                      },
                                icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.refresh, size: 12, color: theme.buttonColor)),
                                label: ThemeGradientMask(role: 'buttonText', child: Text('Re-transcribe', style: TextStyle(fontSize: 10.5, color: theme.buttonColor))),
                              ),
                              OutlinedButton.icon(
                                onPressed: _isTranscribing ? null : _deleteCurrentTranscription,
                                icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.delete_outline, size: 12, color: theme.errorColor)),
                                label: ThemeGradientMask(role: 'buttonText', child: Text('Delete', style: TextStyle(fontSize: 10.5, color: theme.errorColor))),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            ThemeGradientMask(role: 'border', child: VerticalDivider(width: 1, color: theme.borderColor)),
            const SizedBox(width: 14),

            // Right Column: Tabs for [100 Presets] vs [Generated Output Line-by-Line]
            Expanded(
              flex: 7,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: const Text('100 Caption Presets', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          selected: _rightTab == 0,
                          selectedColor: theme.buttonColor,
                          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                          labelStyle: TextStyle(color: _rightTab == 0 ? AppColors.textPrimary : AppColors.textSecondary),
                          onSelected: (_) => setState(() => _rightTab = 0),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(
                            _result == null
                                ? 'Generated Output'
                                : 'Generated Output (${_visibleLines.length} ${_sendMode == 'word' ? 'Words' : _sendMode == 'caption' ? 'Captions' : 'Lines'})',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                          selected: _rightTab == 1,
                          selectedColor: theme.rangeColor,
                          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                          labelStyle: TextStyle(color: _rightTab == 1 ? AppColors.textPrimary : AppColors.textSecondary),
                          onSelected: (_) => setState(() => _rightTab = 1),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  if (_rightTab == 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: theme.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () => setState(() => _categoriesExpanded = !_categoriesExpanded),
                            child: Row(
                              children: [
                                ThemeGradientMask(role: 'button', child: Icon(Icons.category_outlined, size: 13, color: theme.buttonColor)),
                                const SizedBox(width: 6),
                                ThemeGradientMask(role: 'text', child: Text(
                                  'Category: $_selectedCategory (${CaptionPresetsLibrary.categories.length})',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                )),
                                const Spacer(),
                                ThemeGradientMask(role: 'secondaryText', child: Text(
                                  _categoriesExpanded ? 'Collapse' : 'Show All',
                                  style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
                                )),
                                const SizedBox(width: 2),
                                ThemeGradientMask(role: 'secondaryText', child: Icon(
                                  _categoriesExpanded ? Icons.expand_less : Icons.expand_more,
                                  size: 16,
                                  color: AppColors.textSecondary,
                                )),
                              ],
                            ),
                          ),
                          if (_categoriesExpanded) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: CaptionPresetsLibrary.categories.map((cat) {
                                final sel = cat == _selectedCategory;
                                return ChoiceChip(
                                  label: ThemeGradientMask(role: 'secondaryText', child: Text(cat, style: TextStyle(fontSize: 10.5, color: sel ? AppColors.textPrimary : AppColors.textSecondary))),
                                  selected: sel,
                                  selectedColor: theme.buttonColor,
                                  backgroundColor: Theme.of(context).cardColor,
                                  visualDensity: VisualDensity.compact,
                                  onSelected: (_) => setState(() => _selectedCategory = cat),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            onChanged: (v) => setState(() => _searchQuery = v),
                            style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary),
                            decoration: const InputDecoration(
                              hintText: 'Search presets...',
                              prefixIcon: ThemeGradientMask(role: 'text', child: Icon(Icons.search, size: 15)),
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(vertical: 7),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: theme.foregroundFor(theme.cardSurfaceColor),
                            side: BorderSide(color: theme.buttonColor.withValues(alpha: 0.6)),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                          ),
                          icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.download_for_offline_outlined, size: 14)),
                          label: ThemeGradientMask(role: 'buttonText', child: const Text('Import', style: TextStyle(fontSize: 11))),
                          onPressed: () async {
                            final imported = await showImportCaptionStyleDialog(context);
                            if (imported != null && mounted) {
                              setState(() {
                                _selectedCategory = CaptionPresetsLibrary.customCategory;
                                _selectedPreset = imported;
                              });
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    AnimatedCaptionPreview(
                      preset: _wordsPerCaptionOverride == null
                          ? _selectedPreset
                          : CaptionPreset.fromJson({
                              ..._selectedPreset.toJson(),
                              'wordsPerCaption': _wordsPerCaptionOverride,
                            }),
                      borderColor: theme.buttonColor,
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: GridView.builder(
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 6,
                          mainAxisSpacing: 6,
                          childAspectRatio: 2.7,
                        ),
                        itemCount: filteredPresets.length,
                        itemBuilder: (_, idx) {
                          final p = filteredPresets[idx];
                          final sel = p.id == _selectedPreset.id;
                          return InkWell(
                            onTap: () => setState(() => _selectedPreset = p),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: sel ? theme.buttonColor.withValues(alpha: 0.18) : Theme.of(context).scaffoldBackgroundColor,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: sel ? theme.buttonColor : theme.borderColor),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: BoxDecoration(color: p.textColor, shape: BoxShape.circle),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: ThemeGradientMask(role: 'text', child: Text(
                                          p.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: sel ? FontWeight.bold : FontWeight.w600,
                                            color: AppColors.textPrimary,
                                          ),
                                        )),
                                      ),
                                      InkWell(
                                        onTap: () => showShareCaptionStyleDialog(context, p),
                                        child: Tooltip(
                                          message: 'Share Style',
                                          child: Padding(
                                            padding: EdgeInsets.only(left: 4),
                                            child: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.ios_share, size: 13, color: AppColors.textSecondary)),
                                          ),
                                        ),
                                      ),
                                      if (p.category == CaptionPresetsLibrary.customCategory)
                                        InkWell(
                                          onTap: () async {
                                            final updated = await showDialog<CaptionPreset>(
                                              context: context,
                                              builder: (_) => CreateCaptionStyleDialog(initialPreset: p),
                                            );
                                            if (updated != null && mounted) {
                                              setState(() => _selectedPreset = updated);
                                            }
                                          },
                                          child: Tooltip(
                                            message: 'Edit Custom Style',
                                            child: Padding(
                                              padding: const EdgeInsets.only(left: 4),
                                              child: ThemeGradientMask(role: 'button', child: Icon(Icons.edit_outlined, size: 13, color: theme.buttonColor)),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  ThemeGradientMask(role: 'mutedText', child: Text(
                                    '${p.category} • ${p.animationType.name} • ${p.easing.label}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 9, color: AppColors.textMuted),
                                  )),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ] else ...[
                    // Generated Output (Pick Already-Transcribed Audio + Editable Line-by-Line + Convert to Captions)
                    Builder(
                      builder: (context) {
                        final savedAudios = _availableTranscribedAudios();
                        if (savedAudios.isEmpty) return const SizedBox.shrink();
                        final currentKey = _result?.sourcePath.toLowerCase();
                        final selectedKey = savedAudios.any((a) => a.key == currentKey)
                            ? currentKey
                            : savedAudios.first.key;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: theme.borderColor),
                          ),
                          child: Row(
                            children: [
                              ThemeGradientMask(role: 'button', child: Icon(Icons.library_music_outlined, size: 15, color: theme.buttonColor)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: selectedKey,
                                  isExpanded: true,
                                  dropdownColor: Theme.of(context).cardColor,
                                  decoration: const InputDecoration(
                                    labelText: 'Transcribed Audio',
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                    border: OutlineInputBorder(),
                                  ),
                                  items: savedAudios
                                      .map((a) => DropdownMenuItem<String>(
                                            value: a.key,
                                            child: Text(
                                              '${a.label} (${a.result.wordCues.length} words • ${a.result.segments.length} lines)',
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 11),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: (k) {
                                    if (k == null) return;
                                    final picked = savedAudios.where((a) => a.key == k).firstOrNull;
                                    if (picked == null) return;
                                    setState(() {
                                      if (picked.clipId != null) {
                                        _sourceMode = 'timeline';
                                        _selectedTimelineId = picked.clipId;
                                      } else if (picked.assetBinId != null) {
                                        _sourceMode = 'assets';
                                        _selectedAssetBinId = picked.assetBinId;
                                      }
                                      _loadResult(picked.result);
                                      ref.read(lastGeneratedSttProvider.notifier).state = picked.result;
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: theme.buttonColor,
                                  foregroundColor: AppColors.onAccent,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                ),
                                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.subtitles, size: 14)),
                                label: ThemeGradientMask(role: 'buttonText', child: const Text('Convert to Captions', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                                onPressed: () {
                                  final target = _result ??
                                      savedAudios.where((a) => a.key == selectedKey).firstOrNull?.result;
                                  if (target == null) return;
                                  if (_result == null) {
                                    final picked = savedAudios.where((a) => a.key == selectedKey).first;
                                    if (picked.clipId != null) {
                                      _sourceMode = 'timeline';
                                      _selectedTimelineId = picked.clipId;
                                    } else if (picked.assetBinId != null) {
                                      _sourceMode = 'assets';
                                      _selectedAssetBinId = picked.assetBinId;
                                    }
                                    _loadResult(picked.result);
                                  }
                                  _applyCaptionsToTimeline(fromWords: _sendMode != 'sentence');
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    if (_result == null || _result!.segments.isEmpty)
                      Expanded(
                        child: Center(
                          child: ThemeGradientMask(role: 'mutedText', child: Text(
                            'No transcription generated yet.\nClick "Transcribe Only" or "Transcribe & Add Captions" to generate.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          )),
                        ),
                      )
                    else ...[
                      // Send to Timestamps bar (By Sentence vs By Word, End vs Range)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: theme.rangeColor.withValues(alpha: 0.45)),
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ChoiceChip(
                              label: const Text('By Sentence', style: TextStyle(fontSize: 10.5)),
                              selected: _sendMode == 'sentence',
                              selectedColor: theme.buttonColor,
                              backgroundColor: Theme.of(context).cardColor,
                              visualDensity: VisualDensity.compact,
                              labelStyle: TextStyle(color: _sendMode == 'sentence' ? AppColors.textPrimary : AppColors.textSecondary, fontWeight: FontWeight.bold),
                              onSelected: (_) => setState(() {
                                _sendMode = 'sentence';
                                _rebuildLineControllers();
                              }),
                            ),
                            ChoiceChip(
                              label: const Text('By Caption', style: TextStyle(fontSize: 10.5)),
                              selected: _sendMode == 'caption',
                              selectedColor: theme.buttonColor,
                              backgroundColor: Theme.of(context).cardColor,
                              visualDensity: VisualDensity.compact,
                              labelStyle: TextStyle(color: _sendMode == 'caption' ? AppColors.textPrimary : AppColors.textSecondary, fontWeight: FontWeight.bold),
                              onSelected: (_) => setState(() {
                                _sendMode = 'caption';
                                _rebuildLineControllers();
                              }),
                            ),
                            ChoiceChip(
                              label: const Text('By Word', style: TextStyle(fontSize: 10.5)),
                              selected: _sendMode == 'word',
                              selectedColor: theme.buttonColor,
                              backgroundColor: Theme.of(context).cardColor,
                              visualDensity: VisualDensity.compact,
                              labelStyle: TextStyle(color: _sendMode == 'word' ? AppColors.textPrimary : AppColors.textSecondary, fontWeight: FontWeight.bold),
                              onSelected: (_) => setState(() {
                                _sendMode = 'word';
                                _rebuildLineControllers();
                              }),
                            ),
                            ChoiceChip(
                              label: const Text('Range', style: TextStyle(fontSize: 10.5)),
                              selected: _sendUseRange,
                              selectedColor: theme.rangeColor,
                              backgroundColor: Theme.of(context).cardColor,
                              visualDensity: VisualDensity.compact,
                              labelStyle: TextStyle(color: _sendUseRange ? AppColors.textPrimary : AppColors.textSecondary, fontWeight: FontWeight.bold),
                              onSelected: (_) => setState(() => _sendUseRange = true),
                            ),
                            ChoiceChip(
                              label: const Text('End', style: TextStyle(fontSize: 10.5)),
                              selected: !_sendUseRange,
                              selectedColor: AppColors.warningYellow,
                              backgroundColor: Theme.of(context).cardColor,
                              visualDensity: VisualDensity.compact,
                              labelStyle: TextStyle(color: !_sendUseRange ? AppColors.on(AppColors.warningYellow) : AppColors.textSecondary, fontWeight: FontWeight.bold),
                              onSelected: (_) => setState(() => _sendUseRange = false),
                            ),
                            if (tracks.isNotEmpty)
                              DropdownButton<String>(
                                value: _targetTrackId,
                                dropdownColor: Theme.of(context).cardColor,
                                isDense: true,
                                items: tracks
                                    .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name, style: const TextStyle(fontSize: 11))))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _targetTrackId = v);
                                },
                              ),
                            ElevatedButton.icon(
                              style: AppTheme.withRoleGradient(
                                ElevatedButton.styleFrom(
                                  backgroundColor: theme.rangeColor,
                                  foregroundColor: theme.gradientFor('range') == null
                                      ? theme.foregroundFor(theme.rangeColor)
                                      : theme.foregroundForGradient(theme.gradientFor('range')!),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  minimumSize: const Size(0, 28),
                                ),
                                theme,
                                'range',
                              ),
                              onPressed: _sendToTimelineTimestamps,
                              icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.send, size: 13)),
                              label: ThemeGradientMask(role: 'buttonText', child: const Text('Send to Timestamps', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                            ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.buttonColor,
                                foregroundColor: AppColors.onAccent,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                minimumSize: const Size(0, 28),
                              ),
                              onPressed: () => _applyCaptionsToTimeline(fromWords: false),
                              icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.subtitles, size: 13)),
                              label: ThemeGradientMask(role: 'buttonText', child: const Text('Add Edited Captions', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                            ),
                            IconButton(
                              tooltip: 'Search generated lines or timestamps',
                              icon: ThemeGradientMask(role: 'secondaryText', child: Icon(
                                Icons.search,
                                size: 17,
                                color: _showOutputSearch || _outputSearchQuery.isNotEmpty
                                    ? theme.buttonColor
                                    : AppColors.textSecondary,
                              )),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                              onPressed: () {
                                setState(() {
                                  _showOutputSearch = !_showOutputSearch;
                                  if (!_showOutputSearch) {
                                    _outputSearchCtrl.clear();
                                    _outputSearchQuery = '';
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                      if (_showOutputSearch) ...[
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 32,
                          child: TextField(
                            controller: _outputSearchCtrl,
                            autofocus: true,
                            onChanged: (v) => setState(() => _outputSearchQuery = v),
                            style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary),
                            decoration: InputDecoration(
                              hintText: 'Search generated captions or timestamps...',
                              hintStyle: TextStyle(fontSize: 11, color: AppColors.textMuted),
                              prefixIcon: ThemeGradientMask(role: 'button', child: Icon(Icons.search, size: 15, color: theme.buttonColor)),
                              suffixIcon: _outputSearchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.clear, size: 14, color: AppColors.textMuted)),
                                      onPressed: () => setState(() {
                                        _outputSearchCtrl.clear();
                                        _outputSearchQuery = '';
                                      }),
                                    )
                                  : null,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      // Line-by-line editable table with Copy End & Copy Range buttons
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: theme.borderColor),
                          ),
                          child: Builder(
                            builder: (context) {
                              final filteredIndices = <int>[
                                for (int i = 0; i < _visibleLines.length; i++)
                                  if (matchesTimestampSearch(_lineCtrls[i].text, _visibleLines[i].rangeTimestamp, _outputSearchQuery)) i,
                              ];
                              return ListView.separated(
                                padding: const EdgeInsets.all(6),
                                itemCount: filteredIndices.length,
                                separatorBuilder: (_, _) => ThemeGradientMask(role: 'border', child: Divider(height: 8, color: theme.borderColor)),
                                itemBuilder: (_, pos) {
                                  final idx = filteredIndices[pos];
                                  final seg = _visibleLines[idx];
                                  final lineText = _lineCtrls[idx].text;
                                  return Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 28,
                                    child: ThemeGradientMask(role: 'mutedText', child: Text('#${idx + 1}', style: TextStyle(fontSize: 10.5, color: AppColors.textMuted))),
                                  ),
                                  Expanded(
                                    child: _outputSearchQuery.trim().isNotEmpty
                                        ? Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Theme.of(context).cardColor,
                                              borderRadius: BorderRadius.circular(4),
                                              border: Border.all(color: theme.buttonColor.withValues(alpha: 0.6)),
                                            ),
                                            child: HighlightedSearchText(
                                              text: lineText,
                                              query: _outputSearchQuery,
                                              style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                                              highlightBackground: theme.buttonColor,
                                              highlightForeground: theme.buttonForegroundColor,
                                            ),
                                          )
                                        : TextField(
                                            controller: _lineCtrls[idx],
                                            onChanged: (_) => _syncEditedToSavedProvider(),
                                            style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                                            decoration: const InputDecoration(
                                              isDense: true,
                                              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                              border: OutlineInputBorder(),
                                            ),
                                          ),
                                  ),
                                  const SizedBox(width: 6),
                                  // Copy End Timestamp
                                  Tooltip(
                                    message: 'Copy End Timestamp (${seg.endTimestamp})',
                                    child: InkWell(
                                      onTap: () {
                                        _rememberTimestampClipboardText(seg.endTimestamp);
                                        Clipboard.setData(ClipboardData(text: seg.endTimestamp));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(duration: const Duration(milliseconds: 900), content: Text('Copied End: ${seg.endTimestamp}')),
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(4),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context).cardColor,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: AppColors.warningYellow.withValues(alpha: 0.5)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ThemeGradientMask(role: 'warning', child: Text(seg.endTimestamp, style: TextStyle(fontFamily: 'Consolas', fontSize: 10.5, color: AppColors.warningYellow))),
                                            const SizedBox(width: 4),
                                            ThemeGradientMask(role: 'warning', child: Icon(Icons.content_copy, size: 11, color: AppColors.warningYellow)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  // Copy Range Timestamp
                                  Tooltip(
                                    message: 'Copy Range (${seg.rangeTimestamp})',
                                    child: InkWell(
                                      onTap: () {
                                        _rememberTimestampClipboardText(seg.rangeTimestamp);
                                        Clipboard.setData(ClipboardData(text: seg.rangeTimestamp));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(duration: const Duration(milliseconds: 900), content: Text('Copied Range: ${seg.rangeTimestamp}')),
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(4),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context).cardColor,
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: theme.rangeColor.withValues(alpha: 0.55)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ThemeGradientMask(role: 'range', child: Text(seg.rangeTimestamp, style: TextStyle(fontFamily: 'Consolas', fontSize: 10.5, color: theme.rangeColor))),
                                            const SizedBox(width: 4),
                                            ThemeGradientMask(role: 'range', child: Icon(Icons.content_copy, size: 11, color: theme.rangeColor)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                            },
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isTranscribing ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        OutlinedButton.icon(
          onPressed: (_isTranscribing || !isInstalled) ? null : () => _runTranscription(addCaptions: false),
          icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.text_snippet_outlined, size: 15)),
          label: ThemeGradientMask(role: 'buttonText', child: const Text('Transcribe Only')),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: theme.buttonColor, foregroundColor: AppColors.onAccent),
          onPressed: (_isTranscribing || !isInstalled) ? null : () => _runTranscription(addCaptions: true),
          icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.subtitles, size: 15)),
          label: ThemeGradientMask(role: 'buttonText', child: const Text('Transcribe & Add Captions')),
        ),
      ],
    );
  }
}

class AnimatedCaptionPreview extends StatefulWidget {
  final CaptionPreset preset;
  final Color borderColor;
  final bool showSampleEmoji;

  const AnimatedCaptionPreview({
    super.key,
    required this.preset,
    required this.borderColor,
    this.showSampleEmoji = false,
  });

  @override
  State<AnimatedCaptionPreview> createState() => _AnimatedCaptionPreviewState();
}

class _AnimatedCaptionPreviewState extends State<AnimatedCaptionPreview>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  static const int _cycleMs = 1700;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _cycleMs),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant AnimatedCaptionPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preset.id != widget.preset.id) {
      _ctrl.forward(from: 0.0);
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  static const List<String> _defaultSampleWords = [
    'The',
    'quick',
    'brown',
    'fox',
    'jumps',
    'over',
    'the',
    'lazy',
    'dog',
  ];

  @override
  Widget build(BuildContext context) {
    final p = widget.preset;
    final wordCount = p.wordsPerCaption.clamp(1, _defaultSampleWords.length);
    final baseSample = _defaultSampleWords.take(wordCount).join(' ');
    final sampleWords = widget.showSampleEmoji ? '$baseSample 🔥' : baseSample;
    final rawText = p.uppercase
        ? sampleWords.toUpperCase()
        : (p.lowercase ? sampleWords.toLowerCase() : sampleWords);

    return GestureDetector(
      onTap: () {
        _ctrl.forward(from: 0.0);
        _ctrl.repeat();
      },
      child: Container(
        height: 112,
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF141824), Color(0xFF07080C)],
          ),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: widget.borderColor.withValues(alpha: 0.55)),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 6,
              left: 8,
              child: ThemeGradientMask(role: 'mutedText', child: Text(
                'LIVE PREVIEW • ${p.animationType.name} (${p.easing.label})',
                style: TextStyle(fontSize: 9, color: AppColors.textMuted, fontWeight: FontWeight.w600),
              )),
            ),
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, _) {
                final elapsed = (_ctrl.value * _cycleMs).round();
                final remaining = _cycleMs - elapsed;
                // v23: the style's animation time-stretches to the caption it
                // is used in, so the editor preview shows the same stretched
                // choreography the real captions will play (a 10 s design in a
                // 5 s caption runs twice as fast, in 20 s twice as slow).
                final scaled = CaptionTimingHelper.stretchStyleAnim(
                  animInMs: p.animInMs,
                  animOutMs: p.animOutMs,
                  durationMs: _cycleMs,
                );
                final inMs = math.max(1, scaled.inMs);
                final outMs = math.max(1, scaled.outMs);
                final rawIn = scaled.inMs <= 0 ? 1.0 : (elapsed / inMs).clamp(0.0, 1.0);
                final rawOut = scaled.outMs <= 0 ? 1.0 : (remaining / outMs).clamp(0.0, 1.0);
                final pIn = p.easing.curve.transform(rawIn);
                final pOut = p.easing.curve.transform(rawOut);

                double opacity = 1.0;
                double scale = p.scale;
                double dx = 0.0, dy = 0.0, rot = 0.0;
                String display = rawText;

                switch (p.animationType) {
                  case TextAnimationType.fadeIn:
                    opacity *= pIn;
                    break;
                  case TextAnimationType.fadeOut:
                    opacity *= pOut;
                    break;
                  case TextAnimationType.fadeBoth:
                    opacity *= (elapsed < inMs ? pIn : pOut);
                    break;
                  case TextAnimationType.slideUp:
                    if (elapsed < inMs) { dy = (1.0 - pIn) * 26.0; opacity *= pIn; }
                    else if (remaining < outMs) { dy = -(1.0 - pOut) * 26.0; opacity *= pOut; }
                    break;
                  case TextAnimationType.slideDown:
                    if (elapsed < inMs) { dy = -(1.0 - pIn) * 26.0; opacity *= pIn; }
                    else if (remaining < outMs) { dy = (1.0 - pOut) * 26.0; opacity *= pOut; }
                    break;
                  case TextAnimationType.slideLeft:
                    if (elapsed < inMs) { dx = (1.0 - pIn) * 42.0; opacity *= pIn; }
                    else if (remaining < outMs) { dx = -(1.0 - pOut) * 42.0; opacity *= pOut; }
                    break;
                  case TextAnimationType.slideRight:
                    if (elapsed < inMs) { dx = -(1.0 - pIn) * 42.0; opacity *= pIn; }
                    else if (remaining < outMs) { dx = (1.0 - pOut) * 42.0; opacity *= pOut; }
                    break;
                  case TextAnimationType.zoomIn:
                    if (elapsed < inMs) { scale *= pIn; opacity *= pIn; }
                    else if (remaining < outMs) { scale *= pOut; opacity *= pOut; }
                    break;
                  case TextAnimationType.bounce:
                    if (elapsed < inMs) { scale *= Curves.elasticOut.transform(rawIn); opacity *= pIn; }
                    else if (remaining < outMs) { scale *= pOut; opacity *= pOut; }
                    break;
                  case TextAnimationType.typewriter:
                    if (elapsed < inMs && rawText.isNotEmpty) {
                      final count = (rawText.length * pIn).round().clamp(1, rawText.length);
                      display = rawText.substring(0, count);
                    } else if (remaining < outMs) {
                      opacity *= pOut;
                    }
                    break;
                  case TextAnimationType.rotateIn:
                    if (elapsed < inMs) { rot = (1.0 - pIn) * -0.45; opacity *= pIn; scale *= (0.5 + 0.5 * pIn); }
                    else if (remaining < outMs) { opacity *= pOut; }
                    break;
                  case TextAnimationType.popScale:
                    if (elapsed < inMs) { scale *= (0.25 + 0.75 * pIn); opacity *= pIn; }
                    else if (remaining < outMs) { scale *= pOut; opacity *= pOut; }
                    break;
                  case TextAnimationType.zoomOut:
                    if (elapsed < inMs) { scale *= (1.55 - 0.55 * pIn); opacity *= pIn; }
                    else if (remaining < outMs) { scale *= (1.0 + 0.35 * (1.0 - pOut)); opacity *= pOut; }
                    break;
                  case TextAnimationType.blurIn:
                    if (elapsed < inMs) { scale *= (1.15 - 0.15 * pIn); opacity *= pIn; }
                    else if (remaining < outMs) { opacity *= pOut; }
                    break;
                  case TextAnimationType.flipX:
                    if (elapsed < inMs) { scale *= (0.35 + 0.65 * pIn); dy = (1.0 - pIn) * 14.0; opacity *= pIn; }
                    else if (remaining < outMs) { dy = -(1.0 - pOut) * 14.0; opacity *= pOut; }
                    break;
                  case TextAnimationType.flipY:
                    if (elapsed < inMs) { scale *= (0.35 + 0.65 * pIn); dx = (1.0 - pIn) * 14.0; opacity *= pIn; }
                    else if (remaining < outMs) { dx = -(1.0 - pOut) * 14.0; opacity *= pOut; }
                    break;
                  case TextAnimationType.skewSlide:
                    if (elapsed < inMs) { dx = -(1.0 - pIn) * 34.0; rot = (1.0 - pIn) * -0.14; opacity *= pIn; }
                    else if (remaining < outMs) { dx = (1.0 - pOut) * 34.0; opacity *= pOut; }
                    break;
                  case TextAnimationType.dropBounce:
                    if (elapsed < inMs) { dy = -(1.0 - Curves.bounceOut.transform(rawIn)) * 32.0; opacity *= rawIn.clamp(0.0, 1.0); }
                    else if (remaining < outMs) { dy = (1.0 - pOut) * 20.0; opacity *= pOut; }
                    break;
                  case TextAnimationType.swingIn:
                    if (elapsed < inMs) { rot = math.sin((1.0 - rawIn) * math.pi * 2.0) * (1.0 - rawIn) * 0.32; opacity *= pIn; }
                    else if (remaining < outMs) { opacity *= pOut; }
                    break;
                  case TextAnimationType.pulse:
                    scale *= (1.0 + math.sin((elapsed / 220.0) * math.pi) * 0.08);
                    break;
                  case TextAnimationType.shake:
                    if (elapsed < inMs) { dx = math.sin(rawIn * math.pi * 6.0) * (1.0 - rawIn) * 10.0; }
                    break;
                  case TextAnimationType.float:
                    dy += math.sin((elapsed / 420.0) * math.pi) * 5.0;
                    break;
                  case TextAnimationType.wipeReveal:
                    if (elapsed < inMs && rawText.isNotEmpty) {
                      final count = (rawText.length * pIn).round().clamp(1, rawText.length);
                      display = rawText.substring(0, count);
                    } else if (remaining < outMs) { opacity *= pOut; }
                    break;
                  case TextAnimationType.expandWidth:
                    if (elapsed < inMs) { scale *= (0.4 + 0.6 * pIn); opacity *= pIn; }
                    else if (remaining < outMs) { scale *= pOut; opacity *= pOut; }
                    break;
                  case TextAnimationType.none:
                    break;
                }

                final fontSize = (p.fontSize * 0.52).clamp(15.0, 30.0);
                final shadows = <Shadow>[
                  if (p.hasGlow) Shadow(color: p.glowColor.withValues(alpha: 0.9), blurRadius: p.glowBlur * 0.7),
                  if (p.hasShadow) Shadow(color: p.shadowColor, blurRadius: p.shadowBlur, offset: Offset(p.shadowOffsetX * 0.55, p.shadowOffsetY * 0.55)),
                ];

                return Align(
                  alignment: Alignment(0.0, (p.positionY * 0.75).clamp(-0.6, 0.7)),
                  child: Transform.translate(
                    offset: Offset(dx, dy),
                    child: Transform.rotate(
                      angle: rot,
                      child: Transform.scale(
                        scale: scale.clamp(0.05, 3.0),
                        child: Opacity(
                          opacity: opacity.clamp(0.0, 1.0),
                          child: Container(
                            padding: p.hasBackground
                                ? EdgeInsets.symmetric(
                                    horizontal: (p.backgroundPaddingX * 0.55).clamp(2.0, 40.0),
                                    vertical: (p.backgroundPaddingY * 0.55).clamp(1.0, 28.0),
                                  )
                                : EdgeInsets.zero,
                            decoration: p.hasBackground
                                ? BoxDecoration(
                                    color: p.backgroundGradient == null
                                        ? p.backgroundColor.withValues(alpha: p.backgroundOpacity)
                                        : null,
                                    gradient: p.backgroundGradient
                                        ?.withOpacity(p.backgroundOpacity)
                                        .toGradient(),
                                    borderRadius: BorderRadius.circular((p.backgroundRadius * 0.5).clamp(0.0, 20.0)),
                                    border: p.hasBackgroundBorder
                                        ? Border.all(color: p.backgroundBorderColor, width: 1.0)
                                        : null,
                                  )
                                : null,
                            child: _buildEffectPreview(p, display, fontSize, shadows, _ctrl.value),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlainOrOutlinedPreview(
    CaptionPreset p,
    String text,
    TextStyle style, {
    double opacityFactor = 1.0,
    bool isActiveWord = false,
  }) {
    final op = opacityFactor.clamp(0.0, 1.0);
    if (op <= 0.001) {
      return Opacity(
        opacity: 0.0,
        child: Text(text, textAlign: TextAlign.center, style: style),
      );
    }
    var baseStyle = style;
    if (isActiveWord && p.accentOverrideShadow) {
      final actShadows = <Shadow>[
        if (p.hasGlow) Shadow(color: p.glowColor.withValues(alpha: 0.9), blurRadius: p.glowBlur * 0.7),
        if (p.accentHasShadow)
          Shadow(
            color: p.accentShadowColor,
            blurRadius: p.accentShadowBlur,
            offset: Offset(p.accentShadowOffsetX * 0.55, p.accentShadowOffsetY * 0.55),
          ),
      ];
      baseStyle = baseStyle.copyWith(shadows: actShadows.isEmpty ? const [] : actShadows);
    }
    final scaledStyle = op < 0.999 && baseStyle.shadows != null
        ? baseStyle.copyWith(
            shadows: baseStyle.shadows!
                .map((s) => Shadow(
                      color: s.color.withValues(alpha: (s.color.a * op).clamp(0.0, 1.0)),
                      blurRadius: s.blurRadius,
                      offset: s.offset,
                    ))
                .toList(),
          )
        : baseStyle;
    final useOutline = isActiveWord && p.accentOverrideOutline
        ? p.accentHasOutline
        : p.hasOutline;
    final outColor = isActiveWord && p.accentOverrideOutline
        ? p.accentOutlineColor
        : p.outlineColor;
    final outWidth = isActiveWord && p.accentOverrideOutline
        ? p.accentOutlineWidth
        : p.outlineWidth;
    final hasEmoji = EmojiTextHelper.containsEmoji(text);
    final previewSentenceSize = (p.fontSize * 0.56).clamp(14.0, 30.0);
    final emojiFontSize = EmojiTextHelper.resolveEmojiFontSize(
      sentenceFontSize: previewSentenceSize,
      mode: p.emojiScaleMode,
      accentScale: p.accentScale,
      customEmojiScale: p.emojiScale,
    );
    Widget buildPreviewText(TextStyle s, {bool isStroke = false}) {
      if (hasEmoji) {
        return Text.rich(
          EmojiTextHelper.buildScaledTextSpan(
            text: text,
            baseStyle: s,
            emojiFontSize: emojiFontSize,
            isStroke: isStroke,
          ),
          textAlign: TextAlign.center,
        );
      }
      return Text(text, textAlign: TextAlign.center, style: s);
    }
    final fillGradient = isActiveWord ? p.accentGradient : p.textGradient;
    Widget buildFill() {
      if (fillGradient == null || hasEmoji || scaledStyle.color == null) {
        return buildPreviewText(scaledStyle);
      }
      final gradientText = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => fillGradient
            .withOpacity(scaledStyle.color!.a.clamp(0.0, 1.0))
            .createShader(bounds),
        child: buildPreviewText(scaledStyle.copyWith(color: Colors.white, shadows: const [])),
      );
      final shadows = scaledStyle.shadows;
      if (shadows == null || shadows.isEmpty) return gradientText;
      return Stack(
        alignment: Alignment.center,
        children: [
          buildPreviewText(scaledStyle.copyWith(color: Colors.transparent)),
          gradientText,
        ],
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        if (useOutline)
          buildPreviewText(
            scaledStyle.copyWith(
              color: null,
              shadows: null,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = (outWidth * 1.1).clamp(1.0, 6.0)
                ..color = outColor.withValues(alpha: (outColor.a * op).clamp(0.0, 1.0)),
            ),
            isStroke: true,
          ),
        buildFill(),
      ],
    );
  }

  Widget _buildEffectPreview(
    CaptionPreset p,
    String display,
    double fontSize,
    List<Shadow> shadows,
    double progress,
  ) {
    final baseStyle = TextStyle(
      fontFamily: p.fontFamily,
      fontSize: fontSize,
      fontWeight: p.fontWeightValue >= 800
          ? FontWeight.w900
          : (p.fontWeightValue >= 600 ? FontWeight.bold : FontWeight.w500),
      fontStyle: p.isItalic ? FontStyle.italic : FontStyle.normal,
      letterSpacing: p.letterSpacing,
      color: p.textColor,
      shadows: shadows.isEmpty ? null : shadows,
    );

    final words = display.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (p.layoutMode == CaptionLayoutMode.singleWord && words.isNotEmpty) {
      final activeIdx = (progress * words.length).floor().clamp(0, words.length - 1);
      final wordProgress = ((progress * words.length) - activeIdx).clamp(0.0, 1.0);
      final isAccentMode = p.effectMode == CaptionEffectMode.activeWordColor ||
          p.effectMode == CaptionEffectMode.activeWordBox ||
          p.effectMode == CaptionEffectMode.wordChips;
      final wordOp = (isAccentMode ? p.accentOpacity : p.textOpacity).clamp(0.0, 1.0);
      final wordDurationMs = math.max(120, _cycleMs ~/ math.max(1, words.length));
      final wordElapsedMs = (wordProgress * wordDurationMs).round();
      return _wrapPreviewActionWordAnim(
        isActive: true,
        animType: p.accentAnimationType,
        easing: p.accentEasing,
        wordElapsedMs: wordElapsedMs,
        wordDurationMs: wordDurationMs,
        animInMs: p.accentAnimInMs,
        animOutMs: p.accentAnimOutMs,
        child: Container(
          padding: p.accentHasBackground
              ? EdgeInsets.symmetric(
                  horizontal: (p.accentBackgroundPaddingX * 0.65).clamp(1.0, 28.0),
                  vertical: (p.accentBackgroundPaddingY * 0.65).clamp(1.0, 20.0),
                )
              : ((p.effectMode == CaptionEffectMode.activeWordBox ||
                      p.effectMode == CaptionEffectMode.wordChips)
                  ? const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5)
                  : EdgeInsets.zero),
          decoration: p.accentHasBackground
              ? BoxDecoration(
                  color: p.accentBackgroundGradient == null ? p.accentBackgroundColor.withValues(alpha: p.accentBackgroundOpacity.clamp(0.0, 1.0)) : null,
                  gradient: p.accentBackgroundGradient?.withOpacity(p.accentBackgroundOpacity.clamp(0.0, 1.0)).toGradient(),
                  borderRadius: BorderRadius.circular(p.accentBackgroundRadius),
                )
              : ((p.effectMode == CaptionEffectMode.activeWordBox || p.effectMode == CaptionEffectMode.wordChips)
                  ? BoxDecoration(
                      color: p.accentColor,
                      borderRadius: BorderRadius.circular(5),
                    )
                  : null),
          child: _buildPlainOrOutlinedPreview(
            p,
            words[activeIdx],
            baseStyle.copyWith(
              fontSize: fontSize * p.accentScale.clamp(0.6, 2.0),
              fontFamily: p.accentFontFamily ?? baseStyle.fontFamily,
              fontWeight: p.accentFontWeightValue != null
                  ? (p.accentFontWeightValue! >= 800
                      ? FontWeight.w900
                      : (p.accentFontWeightValue! >= 600 ? FontWeight.bold : FontWeight.w500))
                  : baseStyle.fontWeight,
              fontStyle: p.accentIsItalic != null
                  ? (p.accentIsItalic! ? FontStyle.italic : FontStyle.normal)
                  : baseStyle.fontStyle,
              color: (p.effectMode == CaptionEffectMode.activeWordColor
                      ? p.accentColor
                      : ((p.effectMode == CaptionEffectMode.activeWordBox || p.effectMode == CaptionEffectMode.wordChips)
                          ? (p.accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white)
                          : p.textColor))
                  .withValues(alpha: wordOp),
            ),
            opacityFactor: wordOp,
            isActiveWord: true,
          ),
        ),
      );
    }

    switch (p.effectMode) {
      case CaptionEffectMode.activeWordColor:
      case CaptionEffectMode.activeWordBox:
      case CaptionEffectMode.wordChips:
        if (words.isEmpty) return _buildPlainOrOutlinedPreview(p, display, baseStyle, opacityFactor: p.textOpacity);
        final activeIdx = (progress * words.length).floor().clamp(0, words.length - 1);
        final wordProgress = ((progress * words.length) - activeIdx).clamp(0.0, 1.0);
        final wordDurationMs = math.max(120, _cycleMs ~/ math.max(1, words.length));
        final wordElapsedMs = (wordProgress * wordDurationMs).round();
        Widget buildWord(int i) {
          final isAct = i == activeIdx;
          final wordOp = (isAct ? p.accentOpacity : p.textOpacity).clamp(0.0, 1.0);
          return _wrapPreviewActionWordAnim(
            isActive: isAct,
            animType: p.accentAnimationType,
            easing: p.accentEasing,
            wordElapsedMs: wordElapsedMs,
            wordDurationMs: wordDurationMs,
            animInMs: p.accentAnimInMs,
            animOutMs: p.accentAnimOutMs,
            child: Container(
              padding: (p.accentHasBackground && isAct)
                  ? EdgeInsets.symmetric(
                      horizontal: (p.accentBackgroundPaddingX * 0.65).clamp(1.0, 28.0),
                      vertical: (p.accentBackgroundPaddingY * 0.65).clamp(1.0, 20.0),
                    )
                  : (p.effectMode == CaptionEffectMode.wordChips ||
                          (p.effectMode == CaptionEffectMode.activeWordBox && isAct)
                      ? const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5)
                      : EdgeInsets.zero),
              decoration: p.effectMode == CaptionEffectMode.wordChips
                  ? BoxDecoration(
                      color: (isAct ? p.accentColor : p.backgroundColor).withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(5),
                    )
                  : (isAct && p.accentHasBackground
                      ? BoxDecoration(
                          color: p.accentBackgroundGradient == null ? p.accentBackgroundColor.withValues(alpha: p.accentBackgroundOpacity.clamp(0.0, 1.0)) : null,
                          gradient: p.accentBackgroundGradient?.withOpacity(p.accentBackgroundOpacity.clamp(0.0, 1.0)).toGradient(),
                          borderRadius: BorderRadius.circular(p.accentBackgroundRadius),
                        )
                      : (p.effectMode == CaptionEffectMode.activeWordBox && isAct
                          ? BoxDecoration(
                              color: p.accentColor,
                              borderRadius: BorderRadius.circular(5),
                            )
                          : null)),
              child: _buildPlainOrOutlinedPreview(
                p,
                words[i],
                baseStyle.copyWith(
                  fontSize: fontSize * (isAct ? p.accentScale.clamp(0.6, 2.0) : 1.0),
                  fontFamily: (isAct && p.accentFontFamily != null)
                      ? p.accentFontFamily
                      : baseStyle.fontFamily,
                  fontWeight: (isAct && p.accentFontWeightValue != null)
                      ? (p.accentFontWeightValue! >= 800
                          ? FontWeight.w900
                          : (p.accentFontWeightValue! >= 600 ? FontWeight.bold : FontWeight.w500))
                      : baseStyle.fontWeight,
                  fontStyle: (isAct && p.accentIsItalic != null)
                      ? (p.accentIsItalic! ? FontStyle.italic : FontStyle.normal)
                      : baseStyle.fontStyle,
                  color: (p.effectMode == CaptionEffectMode.activeWordColor && isAct
                          ? p.accentColor
                          : ((p.effectMode == CaptionEffectMode.activeWordBox && isAct)
                              ? (p.accentColor.computeLuminance() > 0.5 ? Colors.black : Colors.white)
                              : p.textColor))
                      .withValues(alpha: wordOp),
                ),
                opacityFactor: wordOp,
                isActiveWord: isAct,
              ),
            ),
          );
        }

        final spacing = (p.wordSpacing * 0.65).clamp(0.0, 24.0);
        if (p.layoutMode == CaptionLayoutMode.doubleLine && words.length >= 2) {
          final mid = (words.length / 2).ceil();
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: spacing,
                runSpacing: 4,
                children: [for (int i = 0; i < mid; i++) buildWord(i)],
              ),
              SizedBox(height: (p.lineGap * 0.65).clamp(0.0, 28.0)),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: spacing,
                runSpacing: 4,
                children: [for (int i = mid; i < words.length; i++) buildWord(i)],
              ),
            ],
          );
        }
        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: spacing,
          runSpacing: 4,
          children: [for (int i = 0; i < words.length; i++) buildWord(i)],
        );

      case CaptionEffectMode.underlineSweep:
        return IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPlainOrOutlinedPreview(p, display, baseStyle),
              const SizedBox(height: 2),
              Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.08, 1.0),
                  child: Container(
                    height: 2.5,
                    decoration: BoxDecoration(
                      color: p.accentColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

      case CaptionEffectMode.progressBar:
        return IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPlainOrOutlinedPreview(p, display, baseStyle),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  backgroundColor: Colors.white24,
                  valueColor: AlwaysStoppedAnimation<Color>(p.accentColor),
                ),
              ),
            ],
          ),
        );

      case CaptionEffectMode.sideRail:
        return IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3,
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: p.accentColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Flexible(child: _buildPlainOrOutlinedPreview(p, display, baseStyle)),
            ],
          ),
        );

      case CaptionEffectMode.gradientText:
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            colors: [p.textColor, p.accentColor],
          ).createShader(bounds),
          child: Text(display, textAlign: TextAlign.center, style: baseStyle.copyWith(color: Colors.white)),
        );

      case CaptionEffectMode.extrude3d:
        return Stack(
          alignment: Alignment.center,
          children: [
            Transform.translate(
              offset: const Offset(2.5, 2.5),
              child: Text(display, textAlign: TextAlign.center, style: baseStyle.copyWith(color: p.accentColor, shadows: null)),
            ),
            _buildPlainOrOutlinedPreview(p, display, baseStyle),
          ],
        );

      case CaptionEffectMode.rgbGlitch:
        return Stack(
          alignment: Alignment.center,
          children: [
            Transform.translate(
              offset: const Offset(-1.8, 0),
              child: Text(display, textAlign: TextAlign.center, style: baseStyle.copyWith(color: Colors.redAccent.withValues(alpha: 0.78), shadows: null)),
            ),
            Transform.translate(
              offset: const Offset(1.8, 0),
              child: Text(display, textAlign: TextAlign.center, style: baseStyle.copyWith(color: Colors.cyanAccent.withValues(alpha: 0.78), shadows: null)),
            ),
            _buildPlainOrOutlinedPreview(p, display, baseStyle),
          ],
        );

      case CaptionEffectMode.none:
        if (p.layoutMode == CaptionLayoutMode.doubleLine && words.length >= 2) {
          final mid = (words.length / 2).ceil();
          final styled = baseStyle.copyWith(color: p.textColor.withValues(alpha: (p.textColor.a * p.textOpacity).clamp(0.0, 1.0)));
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildPlainOrOutlinedPreview(p, words.sublist(0, mid).join(' '), styled, opacityFactor: p.textOpacity),
              SizedBox(height: (p.lineGap * 0.65).clamp(0.0, 28.0)),
              _buildPlainOrOutlinedPreview(p, words.sublist(mid).join(' '), styled, opacityFactor: p.textOpacity),
            ],
          );
        }
        return _buildPlainOrOutlinedPreview(
          p,
          display,
          baseStyle.copyWith(color: p.textColor.withValues(alpha: (p.textColor.a * p.textOpacity).clamp(0.0, 1.0))),
          opacityFactor: p.textOpacity,
        );
    }
  }

  Widget _wrapPreviewActionWordAnim({
    required bool isActive,
    required TextAnimationType animType,
    required KeyframeEasing easing,
    required int wordElapsedMs,
    required int wordDurationMs,
    required int animInMs,
    required int animOutMs,
    required Widget child,
  }) {
    if (!isActive || animType == TextAnimationType.none) return child;
    final scaled = CaptionTimingHelper.resolveRelativeAnimDurations(
      animInMs: animInMs,
      animOutMs: animOutMs,
      actualDurationMs: wordDurationMs,
      maxBudgetRatio: 0.70,
    );
    final inMs = math.max(1, scaled.inMs);
    final outMs = math.max(1, scaled.outMs);
    final remainingMs = math.max(0, wordDurationMs - wordElapsedMs);
    final rawIn = scaled.inMs <= 0 ? 1.0 : (wordElapsedMs / inMs).clamp(0.0, 1.0);
    final rawOut = scaled.outMs <= 0 ? 1.0 : (remainingMs / outMs).clamp(0.0, 1.0);
    final pIn = easing.curve.transform(rawIn);
    final pOut = easing.curve.transform(rawOut);
    final safeInOp = (0.35 + 0.65 * pIn).clamp(0.0, 1.0);
    final safeOutOp = (0.35 + 0.65 * pOut).clamp(0.0, 1.0);

    switch (animType) {
      case TextAnimationType.fadeIn:
        return Opacity(opacity: safeInOp, child: child);
      case TextAnimationType.fadeOut:
        return Opacity(opacity: safeOutOp, child: child);
      case TextAnimationType.fadeBoth:
        return Opacity(
          opacity: wordElapsedMs < inMs ? safeInOp : (remainingMs < outMs ? safeOutOp : 1.0),
          child: child,
        );
      case TextAnimationType.slideUp:
        final dy = wordElapsedMs < inMs ? (1.0 - pIn) * 10 : (remainingMs < outMs ? -(1.0 - pOut) * 10 : 0.0);
        return Transform.translate(offset: Offset(0, dy), child: child);
      case TextAnimationType.slideDown:
        final dy = wordElapsedMs < inMs ? -(1.0 - pIn) * 10 : (remainingMs < outMs ? (1.0 - pOut) * 10 : 0.0);
        return Transform.translate(offset: Offset(0, dy), child: child);
      case TextAnimationType.slideLeft:
        final dx = wordElapsedMs < inMs ? (1.0 - pIn) * 12 : (remainingMs < outMs ? -(1.0 - pOut) * 12 : 0.0);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      case TextAnimationType.slideRight:
        final dx = wordElapsedMs < inMs ? -(1.0 - pIn) * 12 : (remainingMs < outMs ? (1.0 - pOut) * 12 : 0.0);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      case TextAnimationType.bounce:
        return Transform.translate(offset: Offset(0, -math.sin(rawIn * math.pi) * 6), child: child);
      case TextAnimationType.dropBounce:
        final dy = wordElapsedMs < inMs ? -(1.0 - Curves.bounceOut.transform(rawIn)) * 12 : 0.0;
        return Transform.translate(offset: Offset(0, dy), child: child);
      case TextAnimationType.rotateIn:
        return Transform.rotate(angle: (1.0 - pIn) * -0.22, child: child);
      case TextAnimationType.swingIn:
        return Transform.rotate(angle: math.sin((1.0 - rawIn) * math.pi * 2.0) * (1.0 - rawIn) * 0.25, child: child);
      case TextAnimationType.shake:
        return Transform.translate(offset: Offset(math.sin(rawIn * math.pi * 5.0) * (1.0 - rawIn) * 6, 0), child: child);
      case TextAnimationType.pulse:
        return Transform.translate(offset: Offset(0, -math.sin(rawIn * math.pi) * 4), child: child);
      case TextAnimationType.float:
        return Transform.translate(offset: Offset(0, math.sin((wordElapsedMs / 180.0) * math.pi) * 3), child: child);
      case TextAnimationType.skewSlide:
        return Transform.translate(offset: Offset(-(1.0 - pIn) * 10, 0), child: Transform.rotate(angle: (1.0 - pIn) * -0.1, child: child));
      case TextAnimationType.zoomIn:
      case TextAnimationType.zoomOut:
      case TextAnimationType.popScale:
      case TextAnimationType.blurIn:
      case TextAnimationType.flipX:
      case TextAnimationType.flipY:
      case TextAnimationType.expandWidth:
        final op = wordElapsedMs < inMs ? safeInOp : (remainingMs < outMs ? safeOutOp : 1.0);
        return Opacity(opacity: op, child: Transform.translate(offset: Offset(0, -math.sin(rawIn * math.pi) * 3), child: child));
      case TextAnimationType.typewriter:
      case TextAnimationType.wipeReveal:
      case TextAnimationType.none:
        return child;
    }
  }
}
