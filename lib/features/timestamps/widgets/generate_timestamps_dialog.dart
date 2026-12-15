import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../models/audio_clip_item.dart';
import '../../../models/image_item.dart';
import '../../../models/text_overlay_item.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/project_provider.dart';
import '../../../services/audio_probe_service.dart';
import '../../../services/offline_stt_service.dart';
import '../../../services/offline_timestamp_service.dart';
import 'customise_timestamps_dialog.dart';
import 'highlighted_search_text.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class GenerateTimestampsDialog extends ConsumerStatefulWidget {
  final bool showLastResults;
  final ImageItem? initialVideoClip;

  const GenerateTimestampsDialog({
    super.key,
    this.showLastResults = false,
    this.initialVideoClip,
  });

  @override
  ConsumerState<GenerateTimestampsDialog> createState() => _GenerateTimestampsDialogState();
}

class _GenerateTimestampsDialogState extends ConsumerState<GenerateTimestampsDialog> {
  bool _useTimelineAudio = true;
  String? _selectedTimelineAudioId;
  String? _uploadedAudioPath;

  final TextEditingController _scriptCtrl = TextEditingController();
  String? _sharedCacheScriptText;
  TimestampGranularity _granularity = TimestampGranularity.sentence;
  TimestampFormatMode _formatMode = TimestampFormatMode.both;
  bool _highAccuracy = false;

  bool _isGenerating = false;
  String _status = '';
  String? _error;

  List<GeneratedTimestampRow>? _rows;
  List<GeneratedTimestampRow>? _sentenceRows;
  List<GeneratedTimestampRow>? _wordRows;
  TimestampGranularity _tableGranularity = TimestampGranularity.sentence;
  String? _activeAudioPath;
  int? _activeAudioDurationMs;
  int _activeAudioTimelineStartMs = 0;
  String? _selectedTargetTrackId;

  final AudioPlayer _slicePlayer = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _sliceTimer;
  String? _openedAudioPath;
  int? _playingRowIndex;

  bool _showSearch = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    AppClipboardHistory.load().then((history) {
      if (mounted && ref.read(appClipboardHistoryProvider).isEmpty) {
        ref.read(appClipboardHistoryProvider.notifier).state = history;
      }
    });
    final project = ref.read(projectProvider);
    final audioClips = project.effectiveAudioClips;
    final videoClips = project.images.where((i) => i.isVideo).toList();
    if (widget.initialVideoClip != null) {
      _selectedTimelineAudioId = widget.initialVideoClip!.id;
      _useTimelineAudio = true;
    } else if (audioClips.isNotEmpty) {
      _selectedTimelineAudioId = audioClips.first.id;
      _useTimelineAudio = true;
      final cached = ref.read(audioTranscriptCacheProvider)[audioClips.first.filePath.toLowerCase()];
      final firstClip = audioClips.first;
      final firstClipIsFullSource = firstClip.fileStartOffsetMs == 0 &&
          firstClip.sourceDurationMs != null &&
          firstClip.durationMs >= firstClip.sourceDurationMs!;
      if (_scriptCtrl.text.isEmpty &&
          cached != null &&
          cached.scriptText.isNotEmpty &&
          firstClipIsFullSource) {
        _scriptCtrl.text = cached.scriptText;
        _sharedCacheScriptText = cached.scriptText;
      }
    } else if (videoClips.isNotEmpty) {
      _selectedTimelineAudioId = videoClips.first.id;
      _useTimelineAudio = true;
    } else {
      _useTimelineAudio = false;
    }
    final tracks = project.effectiveTracks.where((t) => t.isVideoOrBg || t.type == TrackType.text).toList();
    if (tracks.isNotEmpty) {
      _selectedTargetTrackId = tracks.first.id;
    }

    if (widget.showLastResults) {
      final last = ref.read(lastGeneratedTimestampsProvider);
      if (last != null && last.rows.isNotEmpty) {
        _rows = last.rows;
        _sentenceRows = last.sentenceRows ??
            (last.granularity == TimestampGranularity.sentence ? last.rows : null);
        _wordRows = last.wordRows ??
            (last.granularity == TimestampGranularity.word ? last.rows : null);
        _tableGranularity = last.granularity;
        _activeAudioPath = last.audioPath;
        _activeAudioDurationMs = last.audioDurationMs;
        _activeAudioTimelineStartMs = last.audioTimelineStartMs;
        _scriptCtrl.text = last.scriptText;
        _granularity = last.granularity;
        _formatMode = last.formatMode;
      }
    }

    _stateSub = _slicePlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        if (mounted) setState(() => _playingRowIndex = null);
      }
    });
  }

  @override
  void dispose() {
    _sliceTimer?.cancel();
    _stateSub?.cancel();
    _slicePlayer.dispose();
    _scriptCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAudioFile() async {
    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Select Audio or Video File',
      type: FileType.custom,
      allowedExtensions: [
        ...AppConstants.supportedAudioExtensions,
        ...AppConstants.supportedVideoExtensions,
      ],
    );
    if (res != null && res.files.single.path != null) {
      setState(() {
        _uploadedAudioPath = res.files.single.path!;
        _useTimelineAudio = false;
        _error = null;
      });
    }
  }

  Future<void> _pickScriptFile() async {
    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Upload Script (.txt)',
      type: FileType.custom,
      allowedExtensions: ['txt', 'md', 'srt'],
    );
    if (res != null && res.files.single.path != null) {
      final text = await File(res.files.single.path!).readAsString();
      setState(() {
        _scriptCtrl.text = text;
        _sharedCacheScriptText = null;
        _error = null;
      });
    }
  }

  String? _resolveAudioPath() {
    if (!_useTimelineAudio) return _uploadedAudioPath;
    final project = ref.read(projectProvider);
    final audioMatch = project.effectiveAudioClips.where((c) => c.id == _selectedTimelineAudioId).firstOrNull;
    if (audioMatch != null) return audioMatch.filePath;
    final videoMatch = project.images.where((i) => i.isVideo && i.id == _selectedTimelineAudioId).firstOrNull;
    if (videoMatch != null) return videoMatch.filePath;
    return null;
  }

  ({int startMs, int? durationMs, int? totalDurationMs, int timelineStartMs})? get _selectedTimelineSourceRange {
    if (!_useTimelineAudio) return null;
    final project = ref.read(projectProvider);
    final audio = project.effectiveAudioClips
        .where((clip) => clip.id == _selectedTimelineAudioId)
        .firstOrNull;
    if (audio != null) {
      return (
        startMs: audio.fileStartOffsetMs,
        durationMs: audio.durationMs,
        totalDurationMs: audio.sourceDurationMs,
        timelineStartMs: audio.startTimelineMs,
      );
    }
    final video = project.images
        .where((clip) => clip.isVideo && clip.id == _selectedTimelineAudioId)
        .firstOrNull ?? widget.initialVideoClip;
    if (video != null) {
      return (
        startMs: video.sourceStartOffsetMs,
        durationMs: video.durationMs,
        totalDurationMs: video.sourceDurationMs,
        timelineStartMs: video.startMs,
      );
    }
    return null;
  }

  bool get _selectedTimelineRangeIsRestricted {
    final range = _selectedTimelineSourceRange;
    if (range == null) return false;
    if (range.totalDurationMs == null) return true;
    return OfflineSttService.isRestrictedSourceRange(
      sourceStartOffsetMs: range.startMs,
      sourceDurationMs: range.durationMs,
      totalSourceDurationMs: range.totalDurationMs,
    );
  }

  bool _hasMemoryForAudio(String? audioPath) {
    if (audioPath == null || audioPath.isEmpty) return false;
    if (_selectedTimelineRangeIsRestricted) {
      final id = _selectedTimelineAudioId;
      if (id == null) return false;
      final selectedClip = ref
          .read(projectProvider)
          .effectiveAudioClips
          .where((clip) => clip.id == id)
          .firstOrNull;
      return selectedClip?.wordCues.isNotEmpty ?? false;
    }
    final key = audioPath.toLowerCase();
    final cached = ref.read(audioTranscriptCacheProvider)[key];
    if (cached != null && cached.wordCues.isNotEmpty) return true;
    final clips = ref.read(projectProvider).effectiveAudioClips;
    return clips.any((c) => c.filePath.toLowerCase() == key && c.wordCues.isNotEmpty);
  }

  void _clearMemoryForAudio(String audioPath) {
    final key = audioPath.toLowerCase();
    final cache = Map<String, ({String scriptText, List<AudioWordCue> wordCues})>.from(
      ref.read(audioTranscriptCacheProvider),
    );
    cache.remove(key);
    ref.read(audioTranscriptCacheProvider.notifier).state = cache;

    final lastTs = ref.read(lastGeneratedTimestampsProvider);
    if (lastTs != null && lastTs.audioPath.toLowerCase() == key) {
      ref.read(lastGeneratedTimestampsProvider.notifier).state = null;
    }
    final lastStt = ref.read(lastGeneratedSttProvider);
    if (lastStt != null && lastStt.sourcePath.toLowerCase() == key) {
      ref.read(lastGeneratedSttProvider.notifier).state = null;
    }
    ref.read(projectProvider.notifier).attachWordCuesForAudioPath(
          audioPath,
          scriptText: '',
          wordCues: const [],
        );
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Cleared cached memory for "${p.basename(audioPath)}"'))),
    );
  }

  void _saveWordCuesForSelectedSource({
    required String audioPath,
    required String scriptText,
    required List<AudioWordCue> wordCues,
  }) {
    final notifier = ref.read(projectProvider.notifier);
    if (_selectedTimelineRangeIsRestricted) {
      final id = _selectedTimelineAudioId;
      final clip = id == null
          ? null
          : ref.read(projectProvider).effectiveAudioClips.where((item) => item.id == id).firstOrNull;
      if (clip != null) {
        final sourceOffsetMs = _selectedTimelineSourceRange?.startMs ?? 0;
        final sourceCues = wordCues
            .map((cue) => AudioWordCue(
                  text: cue.text,
                  startMs: cue.startMs + sourceOffsetMs,
                  endMs: cue.endMs + sourceOffsetMs,
                ))
            .toList();
        notifier.setAudioClipWordCues(clip.id, scriptText: scriptText, wordCues: sourceCues);
      }
      return;
    }

    final cache = Map<String, ({String scriptText, List<AudioWordCue> wordCues})>.from(
      ref.read(audioTranscriptCacheProvider),
    );
    cache[audioPath.toLowerCase()] = (scriptText: scriptText, wordCues: wordCues);
    ref.read(audioTranscriptCacheProvider.notifier).state = cache;
    notifier.attachWordCuesForAudioPath(audioPath, scriptText: scriptText, wordCues: wordCues);
  }

  List<AudioWordCue> _resolveWordCuesForCustomise(String? audioPath) {
    if (_selectedTimelineRangeIsRestricted) {
      final id = _selectedTimelineAudioId;
      final selectedClip = id == null
          ? null
          : ref.read(projectProvider).effectiveAudioClips.where((clip) => clip.id == id).firstOrNull;
      if (selectedClip != null && selectedClip.wordCues.isNotEmpty) {
        final sourceOffsetMs = _selectedTimelineSourceRange?.startMs ?? 0;
        return selectedClip.wordCues
            .map((cue) => AudioWordCue(
                  text: cue.text,
                  startMs: cue.startMs - sourceOffsetMs,
                  endMs: cue.endMs - sourceOffsetMs,
                ))
            .toList();
      }
    } else if (audioPath != null) {
      final cached = ref.read(audioTranscriptCacheProvider)[audioPath.toLowerCase()];
      if (cached != null && cached.wordCues.isNotEmpty) {
        return cached.wordCues;
      }
      final clips = ref.read(projectProvider).effectiveAudioClips;
      final match = clips.where((c) => c.filePath.toLowerCase() == audioPath.toLowerCase()).firstOrNull;
      if (match != null && match.wordCues.isNotEmpty) {
        return match.wordCues;
      }
    }
    if (_rows != null && _rows!.isNotEmpty) {
      final cues = <AudioWordCue>[];
      for (final r in _rows!) {
        final tokens = r.text.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
        if (tokens.isEmpty) continue;
        final totalDur = (r.endMs - r.startMs).clamp(100, 600000);
        final step = totalDur / tokens.length;
        for (int i = 0; i < tokens.length; i++) {
          final s = r.startMs + (i * step).round();
          final e = (i == tokens.length - 1) ? r.endMs : (r.startMs + ((i + 1) * step).round());
          cues.add(AudioWordCue(text: tokens[i], startMs: s, endMs: e > s ? e : s + 50));
        }
      }
      return cues;
    }
    return const [];
  }

  Future<void> _openCustomise() async {
    final audioPath = _activeAudioPath ?? _resolveAudioPath();
    var cues = _resolveWordCuesForCustomise(audioPath);
    if ((_rows == null || cues.isEmpty) && _scriptCtrl.text.trim().isNotEmpty && audioPath != null) {
      await _runGeneration();
      if (!mounted) return;
      cues = _resolveWordCuesForCustomise(_activeAudioPath ?? audioPath);
    }
    if (cues.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Paste your script and generate timestamps first to customise word blocks.'))),
        );
      }
      return;
    }
    if (!mounted) return;
    final res = await showDialog<CustomiseTimestampsResult>(
      context: context,
      builder: (_) => CustomiseTimestampsDialog(
        wordCues: cues,
        initialRows: _sentenceRows ?? _rows,
        initialFormatMode: _formatMode,
      ),
    );
    if (res != null && mounted) {
      final activePath = _activeAudioPath ?? audioPath ?? '';
      setState(() {
        _rows = res.rows;
        _sentenceRows = res.rows;
        _tableGranularity = TimestampGranularity.sentence;
        _formatMode = res.formatMode;
        _activeAudioPath = activePath;
      });
      ref.read(lastGeneratedTimestampsProvider.notifier).state = LastGeneratedTimestamps(
        audioPath: activePath,
        scriptText: _scriptCtrl.text.trim(),
        granularity: TimestampGranularity.sentence,
        formatMode: res.formatMode,
        rows: res.rows,
        sentenceRows: res.rows,
        wordRows: _wordRows,
        audioDurationMs: _activeAudioDurationMs,
        audioTimelineStartMs: _activeAudioTimelineStartMs,
      );
    }
  }

  Future<void> _runGeneration() async {
    final audioPath = _resolveAudioPath();
    if (audioPath == null || audioPath.isEmpty) {
      setState(() => _error = 'Please upload an audio file or select one from the timeline.');
      return;
    }
    final script = _scriptCtrl.text.trim();
    if (script.isEmpty) {
      setState(() => _error = 'Please upload or paste your script.');
      return;
    }

    final selectedRange = _selectedTimelineSourceRange;
    final measuredAudioDurationMs = selectedRange?.durationMs ??
        await AudioProbeService.getAudioDurationMs(audioPath);
    final audioDurationMs = measuredAudioDurationMs > 0 ? measuredAudioDurationMs : null;
    final audioTimelineStartMs = selectedRange?.timelineStartMs ?? 0;

    final cached = ref.read(audioTranscriptCacheProvider)[audioPath.toLowerCase()];
    if (!_selectedTimelineRangeIsRestricted && cached != null && cached.wordCues.isNotEmpty) {
      final synced = OfflineSttService.instantSyncWords(cached.wordCues, script);
      if (synced.isNotEmpty) {
        final wordRows = [
          for (int i = 0; i < synced.length; i++)
            GeneratedTimestampRow(
              index: i + 1,
              startMs: synced[i].startMs,
              endMs: synced[i].endMs,
              text: synced[i].text,
            ),
        ];
        final sentenceRows = OfflineTimestampService.sentenceRowsFromWordCues(
          scriptText: script,
          wordCues: synced,
        );
        final instantRows = _granularity == TimestampGranularity.word ? wordRows : sentenceRows;
        final cache = Map<String, ({String scriptText, List<AudioWordCue> wordCues})>.from(
          ref.read(audioTranscriptCacheProvider),
        );
        cache[audioPath.toLowerCase()] = (scriptText: script, wordCues: synced);
        ref.read(audioTranscriptCacheProvider.notifier).state = cache;
        ref.read(projectProvider.notifier).attachWordCuesForAudioPath(
              audioPath,
              scriptText: script,
              wordCues: synced,
            );
        ref.read(lastGeneratedTimestampsProvider.notifier).state = LastGeneratedTimestamps(
          audioPath: audioPath,
          scriptText: script,
          granularity: _granularity,
          formatMode: _formatMode,
          rows: instantRows,
          sentenceRows: sentenceRows,
          wordRows: wordRows,
          audioDurationMs: audioDurationMs,
          audioTimelineStartMs: audioTimelineStartMs,
        );
        setState(() {
          _isGenerating = false;
          _activeAudioDurationMs = audioDurationMs;
          _activeAudioTimelineStartMs = audioTimelineStartMs;
          _rows = instantRows;
          _sentenceRows = sentenceRows;
          _wordRows = wordRows;
          _tableGranularity = _granularity;
          _activeAudioPath = audioPath;
        });
        return;
      }
    }

    setState(() {
      _isGenerating = true;
      _error = null;
      _status = 'Starting offline alignment...';
    });

    try {
      final result = await OfflineTimestampService.generateTimestampsAndWords(
        audioPath: audioPath,
        scriptText: script,
        granularity: _granularity,
        highAccuracy: _highAccuracy,
        sourceStartOffsetMs: selectedRange?.startMs ?? 0,
        sourceDurationMs: selectedRange?.durationMs,
        onStatus: (s) {
          if (mounted) setState(() => _status = s);
        },
      );
      if (mounted) {
        final wordRows = [
          for (int i = 0; i < result.wordCues.length; i++)
            GeneratedTimestampRow(
              index: i + 1,
              startMs: result.wordCues[i].startMs,
              endMs: result.wordCues[i].endMs,
              text: result.wordCues[i].text,
            ),
        ];
        final sentenceRows = OfflineTimestampService.sentenceRowsFromWordCues(
          scriptText: script,
          wordCues: result.wordCues,
        );
        _saveWordCuesForSelectedSource(
          audioPath: audioPath,
          scriptText: script,
          wordCues: result.wordCues,
        );
        ref.read(lastGeneratedTimestampsProvider.notifier).state = LastGeneratedTimestamps(
          audioPath: audioPath,
          scriptText: script,
          granularity: _granularity,
          formatMode: _formatMode,
          rows: result.rows,
          sentenceRows: sentenceRows,
          wordRows: wordRows,
          audioDurationMs: audioDurationMs,
          audioTimelineStartMs: audioTimelineStartMs,
        );
        setState(() {
          _isGenerating = false;
          _activeAudioDurationMs = audioDurationMs;
          _activeAudioTimelineStartMs = audioTimelineStartMs;
          _rows = result.rows;
          _sentenceRows = sentenceRows;
          _wordRows = wordRows;
          _tableGranularity = _granularity;
          _activeAudioPath = audioPath;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isGenerating = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  Future<void> _playAudioSlice(GeneratedTimestampRow row) async {
    if (_activeAudioPath == null) return;
    if (_playingRowIndex == row.index) {
      await _stopAudioSlice();
      return;
    }
    _sliceTimer?.cancel();
    try {
      if (_openedAudioPath != null) {
        await _slicePlayer.pause();
      }
      if (_openedAudioPath != _activeAudioPath) {
        await _slicePlayer.setFilePath(_activeAudioPath!);
        _openedAudioPath = _activeAudioPath;
      }
      await _slicePlayer.setVolume(1.0);
      await _slicePlayer.seek(Duration(milliseconds: row.startMs));
      if (!mounted) return;
      setState(() {
        _playingRowIndex = row.index;
      });
      _slicePlayer.play();
      final sliceMs = (row.endMs - row.startMs).clamp(150, 600000);
      _sliceTimer = Timer(Duration(milliseconds: sliceMs), () {
        if (mounted && _playingRowIndex == row.index) {
          _stopAudioSlice();
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _playingRowIndex = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Audio slice playback error: $e'))),
        );
      }
    }
  }

  Future<void> _stopAudioSlice() async {
    _sliceTimer?.cancel();
    _sliceTimer = null;
    try {
      if (_openedAudioPath != null) {
        await _slicePlayer.pause();
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _playingRowIndex = null);
    }
  }

  int _startTimestampForRow(GeneratedTimestampRow row) =>
      OfflineTimestampService.rangeStartOneMillisecondBefore(row);

  int _endTimestampForRow(GeneratedTimestampRow row, [List<GeneratedTimestampRow>? rows]) {
    final sourceRows = rows ?? _rows;
    if (sourceRows == null) return row.endMs;
    final index = sourceRows.indexOf(row);
    if (index < 0) return row.endMs;
    return OfflineTimestampService.endBeforeNextRowStart(
      sourceRows,
      index,
      audioDurationMs: _activeAudioDurationMs,
    );
  }

  String _formatRowTimestamp(GeneratedTimestampRow row, [List<GeneratedTimestampRow>? rows]) {
    switch (_formatMode) {
      case TimestampFormatMode.beginningOnly:
        return TimeParser.formatMilliseconds(_startTimestampForRow(row));
      case TimestampFormatMode.endingOnly:
        return TimeParser.formatMilliseconds(_endTimestampForRow(row, rows));
      case TimestampFormatMode.both:
        return '${TimeParser.formatMilliseconds(_startTimestampForRow(row))} - '
            '${TimeParser.formatMilliseconds(_endTimestampForRow(row, rows))}';
    }
  }

  void _rememberCopiedText(String text) => AppClipboardHistory.record(ref, text);

  Future<void> _pasteClipboardToScript() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty || !mounted) return;
    setState(() {
      _scriptCtrl.text = text;
      _sharedCacheScriptText = null;
      _error = null;
    });
    _rememberCopiedText(text);
  }

  void _showClipboardHistory() {
    final history = ref.read(appClipboardHistoryProvider);
    if (history.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No in-app clipboard history yet. Copy a timestamp or paste text first.')),
      );
      return;
    }
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clipboard History'),
        content: SizedBox(
          width: 480,
          height: 360,
          child: ListView.separated(
            itemCount: history.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final text = history[index];
              return ListTile(
                dense: true,
                title: Text(text.replaceAll('\n', '  ·  '), maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: text));
                  setState(() {
                    _scriptCtrl.text = text;
                    _sharedCacheScriptText = null;
                  });
                  Navigator.of(dialogContext).pop();
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              AppClipboardHistory.clear(ref);
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Clear History'),
          ),
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Close')),
        ],
      ),
    );
  }

  void _copySingleRowTimestamp(GeneratedTimestampRow r) {
    final tsStr = _formatRowTimestamp(r);
    _rememberCopiedText(tsStr);
    Clipboard.setData(ClipboardData(text: tsStr));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(duration: const Duration(milliseconds: 1000), content: ThemeGradientMask(role: 'text', child: Text('Copied "$tsStr"'))),
    );
  }

  void _showAlignToAssetDialog(GeneratedTimestampRow row) {
    final project = ref.read(projectProvider);
    final tracks = project.effectiveTracks.where((t) => t.isVideoOrBg).toList();
    if (tracks.isEmpty || project.images.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Add at least one image or video to the timeline first.'))),
      );
      return;
    }

    String selectedTrackId = tracks.any((t) => t.id == _selectedTargetTrackId)
        ? _selectedTargetTrackId!
        : tracks.first.id;
    var trackAssets = project.images.where((i) => i.trackId == selectedTrackId).toList();
    String? selectedAssetId = trackAssets.isNotEmpty ? trackAssets.first.id : null;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          trackAssets = project.images.where((i) => i.trackId == selectedTrackId).toList();
          if (selectedAssetId == null || !trackAssets.any((a) => a.id == selectedAssetId)) {
            selectedAssetId = trackAssets.isNotEmpty ? trackAssets.first.id : null;
          }
          return AlertDialog(
            backgroundColor: Theme.of(context).cardColor,
            title: Row(
              children: [
                ThemeGradientMask(role: 'button', child: Icon(Icons.vertical_align_center, size: 18, color: Theme.of(context).colorScheme.primary)),
                SizedBox(width: 8),
                ThemeGradientMask(role: 'text', child: Text('Align Timestamp to Asset', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
              ],
            ),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ThemeGradientMask(role: 'button', child: Text(
                    'Timestamp #${row.index}: ${_formatRowTimestamp(row)}',
                    style: TextStyle(fontFamily: 'Consolas', fontSize: 12, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
                  )),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedTrackId,
                    decoration: const InputDecoration(labelText: 'Select Timeline Track', isDense: true),
                    items: tracks
                        .map((t) => DropdownMenuItem(value: t.id, child: ThemeGradientMask(role: 'text', child: Text(t.name, style: const TextStyle(fontSize: 12)))))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setDlgState(() {
                        selectedTrackId = v;
                        selectedAssetId = null;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  if (trackAssets.isEmpty)
                    ThemeGradientMask(role: 'mutedText', child: Text('No assets on this track.', style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)))
                  else
                    DropdownButtonFormField<String>(
                      initialValue: selectedAssetId,
                      decoration: const InputDecoration(labelText: 'Select Asset to Align', isDense: true),
                      items: trackAssets
                          .map((a) => DropdownMenuItem(
                                value: a.id,
                                child: ThemeGradientMask(role: 'text', child: Text(
                                  '#${a.orderIndex + 1} ${a.displayName}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                )),
                              ))
                          .toList(),
                      onChanged: (v) => setDlgState(() => selectedAssetId = v),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: AppColors.on(Theme.of(context).colorScheme.primary)),
                onPressed: selectedAssetId == null
                    ? null
                    : () {
                        final target = trackAssets.firstWhere((a) => a.id == selectedAssetId);
                        final notifier = ref.read(projectProvider.notifier);
                        final timelineStartMs = _activeAudioTimelineStartMs;
                        if (_formatMode == TimestampFormatMode.beginningOnly) {
                          // The asset takes exactly its timestamp window - from
                          // this row's start to one millisecond before the next
                          // row starts - never the asset's old duration.
                          final alignRows = _rows ?? const <GeneratedTimestampRow>[];
                          final alignIdx = alignRows.indexOf(row);
                          final startMs = timelineStartMs + _startTimestampForRow(row);
                          final endMs = timelineStartMs +
                              (alignIdx >= 0 && alignIdx + 1 < alignRows.length
                                  ? _startTimestampForRow(alignRows[alignIdx + 1])
                                  : _endTimestampForRow(row, alignRows));
                          notifier.updateStartTimestamp(target.id, TimeParser.formatMilliseconds(startMs));
                          notifier.updateTimestamp(
                            target.id,
                            TimeParser.formatMilliseconds(endMs),
                            recordUndo: false,
                          );
                        } else if (_formatMode == TimestampFormatMode.endingOnly) {
                          // Ending mode: the asset spans from the previous
                          // row's end boundary to this row's end boundary, so
                          // it ends exactly one millisecond before the next
                          // word or sentence starts (the 1 ms condition).
                          final alignRows = _rows ?? const <GeneratedTimestampRow>[];
                          final alignIdx = alignRows.indexOf(row);
                          final startMs = timelineStartMs +
                              (alignIdx > 0 ? _endTimestampForRow(alignRows[alignIdx - 1], alignRows) : 0);
                          notifier.updateStartTimestamp(target.id, TimeParser.formatMilliseconds(startMs));
                          notifier.updateTimestamp(
                            target.id,
                            TimeParser.formatMilliseconds(timelineStartMs + _endTimestampForRow(row, alignRows)),
                            recordUndo: false,
                          );
                        } else {
                          notifier.updateStartTimestamp(
                            target.id,
                            TimeParser.formatMilliseconds(timelineStartMs + _startTimestampForRow(row)),
                          );
                          notifier.updateTimestamp(
                            target.id,
                            TimeParser.formatMilliseconds(timelineStartMs + _endTimestampForRow(row)),
                            recordUndo: false,
                          );
                        }
                        Navigator.of(ctx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Aligned "${target.displayName}" to ${_formatRowTimestamp(row)}'))),
                        );
                      },
                child: ThemeGradientMask(role: 'text', child: const Text('Align Asset')),
              ),
            ],
          );
        },
      ),
    );
  }

  void _setFormatMode(TimestampFormatMode mode) {
    if (_formatMode == mode) return;
    setState(() => _formatMode = mode);
    final previous = ref.read(lastGeneratedTimestampsProvider);
    if (previous != null) {
      ref.read(lastGeneratedTimestampsProvider.notifier).state = LastGeneratedTimestamps(
        audioPath: previous.audioPath,
        scriptText: previous.scriptText,
        granularity: previous.granularity,
        formatMode: mode,
        rows: previous.rows,
        sentenceRows: previous.sentenceRows,
        wordRows: previous.wordRows,
        audioDurationMs: previous.audioDurationMs,
        audioTimelineStartMs: previous.audioTimelineStartMs,
      );
    }
  }

  void _setTableGranularity(TimestampGranularity granularity) {
    final nextRows = granularity == TimestampGranularity.word ? _wordRows : _sentenceRows;
    if (nextRows == null) return;
    setState(() {
      _tableGranularity = granularity;
      _granularity = granularity;
      _rows = nextRows;
    });
    final previous = ref.read(lastGeneratedTimestampsProvider);
    if (previous != null) {
      ref.read(lastGeneratedTimestampsProvider.notifier).state = LastGeneratedTimestamps(
        audioPath: previous.audioPath,
        scriptText: previous.scriptText,
        granularity: granularity,
        formatMode: _formatMode,
        rows: nextRows,
        sentenceRows: _sentenceRows,
        wordRows: _wordRows,
        audioDurationMs: previous.audioDurationMs,
        audioTimelineStartMs: previous.audioTimelineStartMs,
      );
    }
  }

  void _copyTimestamps() {
    final rows = _rows;
    if (rows == null || rows.isEmpty) return;
    final text = rows.map((r) => _formatRowTimestamp(r, rows)).join('\n');
    _rememberCopiedText(text);
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Copied ${rows.length} timestamp(s) to clipboard!'))),
    );
  }

  /// Saves a timing debug report (word/row times and the exact stamp text the
  /// Copy button produces) next to the audio file, so any misalignment can be
  /// traced to the exact layer on a real recording.
  Future<void> _saveDebugReport() async {
    final rows = _rows;
    if (rows == null || rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Generate timestamps first, then click Debug Report.')),
      );
      return;
    }
    final last = ref.read(lastGeneratedTimestampsProvider);
    final audioPath = _resolveAudioPath() ?? last?.audioPath ?? 'audio';
    final b = StringBuffer();
    b.writeln('FrameFlow timing debug report');
    b.writeln('source: $audioPath');
    b.writeln('generated: ${DateTime.now().toIso8601String()}');
    b.writeln('format: $_formatMode');
    b.writeln('');
    final wordRows = last?.wordRows ?? const <GeneratedTimestampRow>[];
    if (wordRows.isNotEmpty) {
      b.writeln('WORD TIMES (startMs<TAB>endMs<TAB>text):');
      for (final w in wordRows) {
        b.writeln('${w.startMs}\t${w.endMs}\t${w.text}');
      }
      b.writeln('');
    }
    b.writeln('ROWS (startMs<TAB>endMs<TAB>text):');
    for (final r in rows) {
      b.writeln('${r.startMs}\t${r.endMs}\t${r.text}');
    }
    b.writeln('');
    b.writeln('STAMP TEXT (exactly what Copy Timestamps produces):');
    for (final r in rows) {
      b.writeln('${r.index}\t${_formatRowTimestamp(r, rows)}\t${r.text}');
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
    final outPath = '${audioPath}_timing_debug.txt';
    try {
      await File(outPath).writeAsString(b.toString());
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

  void _applyToTimeline() {
    final rows = _rows;
    final trackId = _selectedTargetTrackId;
    if (rows == null || rows.isEmpty || trackId == null) return;

    final project = ref.read(projectProvider);
    final notifier = ref.read(projectProvider.notifier);
    final track = project.effectiveTracks.where((t) => t.id == trackId).firstOrNull;
    if (track == null) return;

    if (track.type == TrackType.text) {
      for (final r in rows) {
        final startMs = _activeAudioTimelineStartMs + _startTimestampForRow(r);
        final endMs = _activeAudioTimelineStartMs + _endTimestampForRow(r, rows);
        notifier.addTextOverlay(TextOverlayItem(
          id: '${DateTime.now().microsecondsSinceEpoch}_${r.index}',
          text: r.text,
          startMs: startMs,
          durationMs: (endMs - startMs).clamp(1, 600000),
        ));
      }
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Added ${rows.length} text title(s) to "${track.name}"'))),
      );
      return;
    }

    final timelineOffsetMs = _activeAudioTimelineStartMs;
    final List<String> lines;
    if (_formatMode == TimestampFormatMode.endingOnly) {
      // Keep clips sequential and make the final asset end at the selected audio clip's end.
      lines = [
        for (int i = 0; i < rows.length; i++)
          if (i == 0)
            '${TimeParser.formatMilliseconds(timelineOffsetMs)} - '
                '${TimeParser.formatMilliseconds(timelineOffsetMs + _endTimestampForRow(rows[i], rows))}'
          else
            TimeParser.formatMilliseconds(timelineOffsetMs + _endTimestampForRow(rows[i], rows)),
      ];
    } else if (_formatMode == TimestampFormatMode.beginningOnly) {
      lines = [
        for (int i = 0; i < rows.length; i++)
          '${TimeParser.formatMilliseconds(timelineOffsetMs + _startTimestampForRow(rows[i]))} - '
              '${TimeParser.formatMilliseconds(timelineOffsetMs +
                  (i + 1 < rows.length ? _startTimestampForRow(rows[i + 1]) : _endTimestampForRow(rows[i], rows)))}',
      ];
    } else {
      lines = [
        for (final row in rows)
          '${TimeParser.formatMilliseconds(timelineOffsetMs + _startTimestampForRow(row))} - '
              '${TimeParser.formatMilliseconds(timelineOffsetMs + _endTimestampForRow(row, rows))}',
      ];
    }
    notifier.applyBulkTimestamps(
      lines,
      trackId: trackId,
      snapFinalImageToAudio: false,
    );
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Applied timestamps to "${track.name}"'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final project = ref.watch(projectProvider);
    final audioClips = project.effectiveAudioClips;
    final videoClips = project.images.where((i) => i.isVideo).toList();
    final targetTracks = project.effectiveTracks.where((t) => t.isVideoOrBg || t.type == TrackType.text).toList();

    return Dialog(
      backgroundColor: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Container(
        width: _rows != null ? 880 : 540,
        padding: const EdgeInsets.all(20),
        child: _rows == null
            ? _buildSetupView(audioClips, videoClips)
            : _buildResultsView(targetTracks),
      ),
    );
  }

  Widget _themedChoiceLabel(String label, bool selected) {
    final foreground = Theme.of(context).colorScheme.onSurface;
    return ThemeGradientMask(
      role: 'text',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected) ...[
            Icon(Icons.check, size: 14, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(label, style: TextStyle(fontSize: 11, color: foreground)),
        ],
      ),
    );
  }

  Widget _buildSetupView(List<AudioClipItem> audioClips, List<ImageItem> videoClips) {
    final hasTimelineMedia = audioClips.isNotEmpty || videoClips.isNotEmpty;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.record_voice_over_outlined, color: Theme.of(context).colorScheme.primary, size: 20)),
              const SizedBox(width: 8),
              Expanded(
                child: ThemeGradientMask(role: 'text', child: Text('Generate Offline Timestamps', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
              ),
              IconButton(
                icon: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.close, size: 18, color: AppColors.textMuted)),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),

          ThemeGradientMask(role: 'secondaryText', child: Text('1. Choose Audio / Video Source', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary))),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: _themedChoiceLabel('Pick from Timeline', _useTimelineAudio),
                  selected: _useTimelineAudio,
                  showCheckmark: false,
                  selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                  onSelected: !hasTimelineMedia ? null : (_) => setState(() => _useTimelineAudio = true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: _themedChoiceLabel('Upload Audio / Video', !_useTimelineAudio),
                  selected: !_useTimelineAudio,
                  showCheckmark: false,
                  selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                  onSelected: (_) => setState(() => _useTimelineAudio = false),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (_useTimelineAudio && hasTimelineMedia)
            DropdownButtonFormField<String>(
              initialValue: _selectedTimelineAudioId,
              decoration: const InputDecoration(labelText: 'Timeline Audio / Video Clip', isDense: true),
              items: [
                ...audioClips.map((c) => DropdownMenuItem(
                      value: c.id,
                      child: ThemeGradientMask(role: 'text', child: Text('[Audio] ${c.fileName} (${TimeParser.formatStandard(c.durationMs)})', style: const TextStyle(fontSize: 11.5))),
                    )),
                ...videoClips.map((v) => DropdownMenuItem(
                      value: v.id,
                      child: ThemeGradientMask(role: 'text', child: Text('[Video] ${v.displayName} (${TimeParser.formatStandard(v.durationMs)})', style: const TextStyle(fontSize: 11.5))),
                    )),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  _selectedTimelineAudioId = v;
                  if (_sharedCacheScriptText != null &&
                      _scriptCtrl.text.trim() == _sharedCacheScriptText!.trim() &&
                      _selectedTimelineRangeIsRestricted) {
                    _scriptCtrl.clear();
                    _sharedCacheScriptText = null;
                  }
                });
              },
            )
          else
            Row(
              children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  ),
                  onPressed: _pickAudioFile,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.audio_file_outlined, size: 15),
                      const SizedBox(width: 6),
                      const Text('Browse Media...', style: TextStyle(fontSize: 11.5)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ThemeGradientMask(role: 'secondaryText', child: Text(
                    _uploadedAudioPath != null ? p.basename(_uploadedAudioPath!) : 'No audio or video selected',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  )),
                ),
              ],
            ),
          Builder(
            builder: (context) {
              final currentPath = _resolveAudioPath();
              final hasMem = _hasMemoryForAudio(currentPath);
              if (!hasMem || currentPath == null) return const SizedBox.shrink();
              final wordCount = _selectedTimelineRangeIsRestricted
                  ? ref.watch(projectProvider).effectiveAudioClips
                      .where((clip) => clip.id == _selectedTimelineAudioId)
                      .firstOrNull
                      ?.wordCues.length ?? 0
                  : ref.watch(audioTranscriptCacheProvider)[currentPath.toLowerCase()]?.wordCues.length ?? 0;
              return Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.warningYellow.withValues(alpha: 0.45)),
                ),
                child: Row(
                  children: [
                    ThemeGradientMask(role: 'warning', child: Icon(Icons.memory, size: 14, color: AppColors.warningYellow)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ThemeGradientMask(role: 'secondaryText', child: Text(
                        wordCount > 0
                            ? 'Cached memory found ($wordCount words) for this audio'
                            : 'Cached memory found for this audio',
                        style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      )),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.errorRed,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _isGenerating ? null : () => _clearMemoryForAudio(currentPath),
                      icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.delete_sweep_outlined, size: 14)),
                      label: ThemeGradientMask(role: 'buttonText', child: const Text('Clear Memory', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ThemeGradientMask(role: 'secondaryText', child: Text('2. Script (Every Spoken Word)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary))),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Paste current clipboard (Ctrl+V or Windows+V)',
                    visualDensity: VisualDensity.compact,
                    onPressed: _pasteClipboardToScript,
                    icon: const Icon(Icons.content_paste, size: 16),
                  ),
                  IconButton(
                    tooltip: 'In-app clipboard history',
                    visualDensity: VisualDensity.compact,
                    onPressed: _showClipboardHistory,
                    icon: const Icon(Icons.history, size: 17),
                  ),
                  TextButton.icon(
                    onPressed: _pickScriptFile,
                    icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.upload_file, size: 14, color: Theme.of(context).colorScheme.primary)),
                    label: ThemeGradientMask(role: 'buttonText', child: Text('Upload .txt', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.primary))),
                  ),
                ],
              ),
            ],
          ),
          TextField(
            controller: _scriptCtrl,
            maxLines: 5,
            style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
            decoration: const InputDecoration(
              hintText: 'Paste or upload the exact script spoken in the audio...',
              border: OutlineInputBorder(),
            ),
          ),

          const SizedBox(height: 12),
          ThemeGradientMask(role: 'secondaryText', child: Text('3. Timestamp Options', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary))),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<TimestampGranularity>(
                  initialValue: _granularity,
                  decoration: const InputDecoration(labelText: 'Split By', isDense: true),
                  items: const [
                    DropdownMenuItem(value: TimestampGranularity.sentence, child: ThemeGradientMask(role: 'text', child: Text('Every Sentence', style: TextStyle(fontSize: 11.5)))),
                    DropdownMenuItem(value: TimestampGranularity.word, child: ThemeGradientMask(role: 'text', child: Text('Every Word', style: TextStyle(fontSize: 11.5)))),
                  ],
                  onChanged: (v) { if (v != null) setState(() => _granularity = v); },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<TimestampFormatMode>(
                  initialValue: _formatMode,
                  decoration: const InputDecoration(labelText: 'Timestamp Type', isDense: true),
                  items: TimestampFormatMode.values
                      .map((m) => DropdownMenuItem(value: m, child: ThemeGradientMask(role: 'text', child: Text(m.label, style: const TextStyle(fontSize: 11.5)))))
                      .toList(),
                  onChanged: (v) { if (v != null) setState(() => _formatMode = v); },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: _themedChoiceLabel('Fast', !_highAccuracy),
                  selected: !_highAccuracy,
                  showCheckmark: false,
                  selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                  onSelected: (_) => setState(() => _highAccuracy = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: _themedChoiceLabel('High Accuracy', _highAccuracy),
                  selected: _highAccuracy,
                  showCheckmark: false,
                  selectedColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                  onSelected: (_) => setState(() => _highAccuracy = true),
                ),
              ),
            ],
          ),

          if (_error != null) ...[
            const SizedBox(height: 10),
            ThemeGradientMask(role: 'error', child: Text(_error!, style: TextStyle(fontSize: 11.5, color: AppColors.errorRed))),
          ],
          if (_isGenerating) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).colorScheme.primary)),
                const SizedBox(width: 10),
                Expanded(child: ThemeGradientMask(role: 'button', child: Text(_status, style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.primary)))),
              ],
            ),
          ],

          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: _isGenerating ? null : () => Navigator.of(context).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _isGenerating ? null : _openCustomise,
                icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.tune_rounded, size: 15, color: Theme.of(context).colorScheme.primary)),
                label: ThemeGradientMask(role: 'buttonText', child: const Text('Customise', style: TextStyle(fontSize: 12))),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: AppColors.on(Theme.of(context).colorScheme.primary)),
                onPressed: _isGenerating ? null : _runGeneration,
                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.auto_awesome, size: 15)),
                label: ThemeGradientMask(role: 'buttonText', child: const Text('Generate Timestamps', style: TextStyle(fontWeight: FontWeight.bold))),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResultsView(List<TimelineTrackItem> targetTracks) {
    final rows = _rows!;
    final filteredRows = _searchQuery.trim().isEmpty
        ? rows
        : rows.where((r) => matchesTimestampSearch(r.text, _formatRowTimestamp(r, rows), _searchQuery)).toList();
    final tsColWidth = _formatMode == TimestampFormatMode.both ? 150.0 : 90.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ThemeGradientMask(role: 'button', child: Icon(Icons.table_chart_outlined, color: Theme.of(context).colorScheme.primary, size: 18)),
            const SizedBox(width: 8),
            Expanded(
              child: ThemeGradientMask(role: 'text', child: Text(
                'Generated Timestamps (${rows.length})',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              )),
            ),
            IconButton(
              tooltip: 'Search timestamps or words',
              icon: ThemeGradientMask(role: 'secondaryText', child: Icon(
                Icons.search,
                size: 18,
                color: _showSearch || _searchQuery.isNotEmpty
                    ? Theme.of(context).colorScheme.primary
                    : AppColors.textSecondary,
              )),
              onPressed: () {
                setState(() {
                  _showSearch = !_showSearch;
                  if (!_showSearch) {
                    _searchCtrl.clear();
                    _searchQuery = '';
                  }
                });
              },
            ),
            IconButton(
              tooltip: 'Clipboard history',
              onPressed: _showClipboardHistory,
              icon: const Icon(Icons.history, size: 17),
            ),
            OutlinedButton.icon(
              onPressed: _openCustomise,
              icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.tune_rounded, size: 14, color: Theme.of(context).colorScheme.primary)),
              label: ThemeGradientMask(role: 'buttonText', child: const Text('Customise', style: TextStyle(fontSize: 12))),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () {
                _stopAudioSlice();
                setState(() => _rows = null);
              },
              icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.arrow_back, size: 14)),
              label: ThemeGradientMask(role: 'buttonText', child: const Text('Back', style: TextStyle(fontSize: 12))),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Range'),
              selected: _formatMode == TimestampFormatMode.both,
              onSelected: (_) => _setFormatMode(TimestampFormatMode.both),
              visualDensity: VisualDensity.compact,
            ),
            ChoiceChip(
              label: const Text('Beginning'),
              selected: _formatMode == TimestampFormatMode.beginningOnly,
              onSelected: (_) => _setFormatMode(TimestampFormatMode.beginningOnly),
              visualDensity: VisualDensity.compact,
            ),
            ChoiceChip(
              label: const Text('Ending'),
              selected: _formatMode == TimestampFormatMode.endingOnly,
              onSelected: (_) => _setFormatMode(TimestampFormatMode.endingOnly),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        if (_sentenceRows != null && _wordRows != null) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: ThemeGradientMask(role: 'text', child: Text('Sentences (${_sentenceRows!.length})', style: const TextStyle(fontSize: 10.5))),
                selected: _tableGranularity == TimestampGranularity.sentence,
                onSelected: (_) => _setTableGranularity(TimestampGranularity.sentence),
                visualDensity: VisualDensity.compact,
              ),
              ChoiceChip(
                label: ThemeGradientMask(role: 'text', child: Text('Words (${_wordRows!.length})', style: const TextStyle(fontSize: 10.5))),
                selected: _tableGranularity == TimestampGranularity.word,
                onSelected: (_) => _setTableGranularity(TimestampGranularity.word),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        if (_showSearch) ...[
          SizedBox(
            height: 34,
            child: TextField(
              controller: _searchCtrl,
              autofocus: true,
              onChanged: (v) => setState(() => _searchQuery = v),
              style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search words or timestamps...',
                hintStyle: TextStyle(fontSize: 11, color: AppColors.textMuted),
                prefixIcon: ThemeGradientMask(role: 'button', child: Icon(Icons.search, size: 15, color: Theme.of(context).colorScheme.primary)),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.clear, size: 14, color: AppColors.textMuted)),
                        onPressed: () => setState(() {
                          _searchCtrl.clear();
                          _searchQuery = '';
                        }),
                      )
                    : null,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],

        // Table Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Row(
            children: [
              SizedBox(width: 32, child: ThemeGradientMask(role: 'secondaryText', child: Text('#', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary)))),
              SizedBox(width: tsColWidth, child: ThemeGradientMask(role: 'secondaryText', child: Text('Timestamp', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary)))),
              const SizedBox(width: 10),
              Expanded(child: ThemeGradientMask(role: 'secondaryText', child: Text('Word / Sentence', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary)))),
              const SizedBox(width: 10),
              SizedBox(width: 80, child: ThemeGradientMask(role: 'secondaryText', child: Text('Audio', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textSecondary)))),
            ],
          ),
        ),

        Flexible(
          child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 460),
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              border: Border(
                left: BorderSide(color: Theme.of(context).dividerColor),
                right: BorderSide(color: Theme.of(context).dividerColor),
                bottom: BorderSide(color: Theme.of(context).dividerColor),
              ),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: filteredRows.length,
              separatorBuilder: (_, _) => ThemeGradientMask(role: 'border', child: Divider(height: 1, color: AppColors.surfaceBorderSubtle)),
              itemBuilder: (ctx, idx) {
                final r = filteredRows[idx];
                final isPlayingThis = _playingRowIndex == r.index;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 32,
                        child: ThemeGradientMask(role: 'button', child: Text('${r.index}', style: TextStyle(fontFamily: 'Consolas', fontSize: 11.5, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold))),
                      ),
                      SizedBox(
                        width: tsColWidth,
                        child: TextFormField(
                          key: ValueKey('ts_${r.index}_${r.startMs}_${r.endMs}_${_formatMode.name}'),
                          initialValue: _formatRowTimestamp(r, rows),
                          style: TextStyle(fontFamily: 'Consolas', fontSize: 11.5, color: AppColors.textPrimary),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide.none),
                          ),
                          onChanged: (val) {
                            final parts = val.split(RegExp(r'\s*[-–→]\s*'));
                            if (_formatMode == TimestampFormatMode.both && parts.length == 2) {
                              final s = TimeParser.parseToMs(parts[0]);
                              final e = TimeParser.parseToMs(parts[1]);
                              if (s != null && e != null && e > s) {
                                r.startMs = s;
                                r.endMs = e;
                              }
                            } else if (_formatMode == TimestampFormatMode.beginningOnly) {
                              final s = TimeParser.parseToMs(val);
                              if (s != null) r.startMs = s;
                            } else if (_formatMode == TimestampFormatMode.endingOnly) {
                              final e = TimeParser.parseToMs(val);
                              if (e != null) r.endMs = e;
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        message: 'Copy this timestamp',
                        child: IconButton(
                          icon: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.content_copy, size: 14, color: AppColors.textSecondary)),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          splashRadius: 14,
                          onPressed: () => _copySingleRowTimestamp(r),
                        ),
                      ),
                      Tooltip(
                        message: 'Align a timeline asset to this timestamp',
                        child: IconButton(
                          icon: ThemeGradientMask(role: 'button', child: Icon(Icons.vertical_align_center, size: 15, color: Theme.of(context).colorScheme.primary)),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                          splashRadius: 14,
                          onPressed: () => _showAlignToAssetDialog(r),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _searchQuery.trim().isNotEmpty
                            ? Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: HighlightedSearchText(
                                  text: r.text,
                                  query: _searchQuery,
                                  style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                                  highlightBackground: Theme.of(context).colorScheme.primary,
                                  highlightForeground: Theme.of(context).colorScheme.onPrimary,
                                ),
                              )
                            : TextFormField(
                                key: ValueKey('txt_${r.index}_${r.text}'),
                                initialValue: r.text,
                                style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                                decoration: InputDecoration(
                                  isDense: true,
                                  filled: true,
                                  fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide.none),
                                ),
                                onChanged: (val) => r.text = val,
                              ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 80,
                        child: ElevatedButton.icon(
                          onPressed: () => _playAudioSlice(r),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isPlayingThis ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.surfaceContainerHighest,
                            foregroundColor: AppColors.on(isPlayingThis ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.surfaceContainerHighest),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                          ),
                          icon: ThemeGradientMask(role: 'buttonText', child: Icon(isPlayingThis ? Icons.stop : Icons.play_arrow, size: 14)),
                          label: ThemeGradientMask(role: 'buttonText', child: Text(isPlayingThis ? 'Stop' : 'Play', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          ),
        ),

        const SizedBox(height: 12),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _copyTimestamps,
              icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.copy, size: 14, color: Theme.of(context).colorScheme.primary)),
              label: ThemeGradientMask(role: 'buttonText', child: Text('Copy Timestamps', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: _saveDebugReport,
              icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.bug_report_outlined, size: 14, color: Theme.of(context).colorScheme.primary)),
              label: ThemeGradientMask(role: 'buttonText', child: Text('Debug Report', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _selectedTargetTrackId,
                decoration: const InputDecoration(labelText: 'Match Timeline', isDense: true),
                items: targetTracks
                    .map((t) => DropdownMenuItem(value: t.id, child: ThemeGradientMask(role: 'text', child: Text(t.name, style: const TextStyle(fontSize: 11.5)))))
                    .toList(),
                onChanged: (v) => setState(() => _selectedTargetTrackId = v),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              style: AppTheme.withRoleGradient(
                ElevatedButton.styleFrom(
                  backgroundColor: AppColors.current.gradientFor('success') == null ? AppColors.exportGreen : Colors.transparent,
                  foregroundColor: AppColors.current.gradientFor('success') == null
                      ? AppColors.on(AppColors.exportGreen)
                      : AppColors.current.foregroundForGradient(AppColors.current.gradientFor('success')!),
                ),
                AppColors.current,
                'success',
              ),
              onPressed: _applyToTimeline,
              icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.check, size: 15)),
              label: ThemeGradientMask(role: 'buttonText', child: const Text('Apply to Timeline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5))),
            ),
          ],
        ),
      ],
    );
  }
}
