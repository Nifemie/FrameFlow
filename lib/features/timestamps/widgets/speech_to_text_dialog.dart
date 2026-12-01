import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/audio_clip_item.dart';
import '../../../models/image_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/caption_presets_library.dart';
import '../../../services/offline_stt_service.dart';
import '../../../services/offline_timestamp_service.dart';

/// Offline Speech-to-Text & Auto-Captions dialog (with 100 caption presets &
/// downloadable Whisper models).
class SpeechToTextDialog extends ConsumerStatefulWidget {
  final AudioClipItem? audioClip;
  final ImageItem? videoClip;

  const SpeechToTextDialog({
    super.key,
    this.audioClip,
    this.videoClip,
  });

  @override
  ConsumerState<SpeechToTextDialog> createState() => _SpeechToTextDialogState();
}

class _SpeechToTextDialogState extends ConsumerState<SpeechToTextDialog> {
  SttModelInfo _selectedModel = OfflineSttService.availableModels[2]; // small.en-q5_1 default
  final Map<String, bool> _modelInstalled = {};
  bool _isDownloading = false;
  double _downloadProgress = 0.0;

  String _selectedCategory = 'All';
  String _searchQuery = '';
  CaptionPreset _selectedPreset = CaptionPresetsLibrary.presets.first;
  int? _wordsPerCaptionOverride;
  bool _alsoAttachWordCues = true;
  bool _replaceExistingCaptions = false;

  final _vocabCtrl = TextEditingController();
  bool _isTranscribing = false;
  String _statusText = '';
  SttResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refreshModels();
  }

  @override
  void dispose() {
    _vocabCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshModels() async {
    for (final m in OfflineSttService.availableModels) {
      final path = await OfflineSttService.findModelPath(m);
      _modelInstalled[m.id] = path != null;
    }
    if (!mounted) return;
    // Prefer the highest-accuracy installed model by default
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

  String? get _targetMediaPath {
    if (widget.audioClip != null) return widget.audioClip!.filePath;
    if (widget.videoClip != null) return widget.videoClip!.filePath;
    final clips = ref.read(projectProvider).effectiveAudioClips;
    if (clips.isNotEmpty) return clips.first.filePath;
    return ref.read(projectProvider).voiceOver?.filePath;
  }

  int get _sourceStartMs {
    if (widget.audioClip != null) return widget.audioClip!.fileStartOffsetMs;
    if (widget.videoClip != null) return widget.videoClip!.sourceStartOffsetMs;
    return 0;
  }

  int? get _sourceDurMs {
    if (widget.audioClip != null) return widget.audioClip!.durationMs;
    if (widget.videoClip != null) return widget.videoClip!.durationMs;
    return null;
  }

  int get _timelineStartMs {
    if (widget.audioClip != null) return widget.audioClip!.startTimelineMs;
    if (widget.videoClip != null) return widget.videoClip!.startMs;
    return 0;
  }

  Future<void> _runTranscription({required bool addCaptions}) async {
    final path = _targetMediaPath;
    if (path == null || !File(path).existsSync()) {
      setState(() => _error = 'No audio or video file found to transcribe.');
      return;
    }
    if (_modelInstalled[_selectedModel.id] != true) {
      setState(() => _error = 'Please download ${_selectedModel.name} first.');
      return;
    }

    setState(() {
      _isTranscribing = true;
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
        onStatus: (s) {
          if (mounted) setState(() => _statusText = s);
        },
      );

      if (!mounted) return;
      setState(() => _result = res);

      if (_alsoAttachWordCues && res.wordCues.isNotEmpty && widget.audioClip != null) {
        ref.read(projectProvider.notifier).attachWordCuesForAudioPath(
              path,
              scriptText: res.transcript,
              wordCues: res.wordCues,
            );
        ref.read(showAudioWordCuesProvider.notifier).state = true;
      }

      if (addCaptions && res.wordCues.isNotEmpty) {
        final captions = OfflineSttService.buildCaptionsFromWords(
          words: res.wordCues,
          preset: _selectedPreset,
          timelineOffsetMs: _timelineStartMs,
          sourceStartOffsetMs: _sourceStartMs,
          customWordsPerCaption: _wordsPerCaptionOverride,
        );
        final notifier = ref.read(projectProvider.notifier);
        if (_replaceExistingCaptions) {
          final existing = List.of(ref.read(projectProvider).textOverlays);
          for (final t in existing) {
            notifier.deleteTextOverlay(t.id);
          }
        }
        for (final cap in captions) {
          notifier.addTextOverlay(cap);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Generated ${captions.length} "${_selectedPreset.name}" captions!')),
          );
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isTranscribing = false);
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
          Icon(Icons.subtitles_outlined, size: 20, color: theme.buttonColor),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Offline Speech-to-Text & Auto-Captions (100 Presets)',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 820,
        height: 540,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left Column: Model + Options + Transcript output
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('OFFLINE MODEL', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textSecondary)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<SttModelInfo>(
                    initialValue: _selectedModel,
                    isDense: true,
                    dropdownColor: AppColors.surface,
                    decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                    items: OfflineSttService.availableModels.map((m) {
                      final ok = _modelInstalled[m.id] == true;
                      return DropdownMenuItem(
                        value: m,
                        child: Row(
                          children: [
                            Icon(ok ? Icons.check_circle : Icons.cloud_download_outlined, size: 14, color: ok ? AppColors.exportGreen : AppColors.textMuted),
                            const SizedBox(width: 6),
                            Text('${m.name} (${m.sizeLabel})', style: const TextStyle(fontSize: 11.5, color: Colors.white)),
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
                  Text(_selectedModel.description, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                  if (!isInstalled) ...[
                    const SizedBox(height: 6),
                    if (_isDownloading)
                      LinearProgressIndicator(value: _downloadProgress, color: theme.buttonColor)
                    else
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: theme.buttonColor, foregroundColor: Colors.white),
                        onPressed: _downloadSelectedModel,
                        icon: const Icon(Icons.download, size: 15),
                        label: Text('Download ${_selectedModel.name} (${_selectedModel.sizeLabel})'),
                      ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _vocabCtrl,
                    style: const TextStyle(fontSize: 12, color: Colors.white),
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
                      const Text('Words / Caption:', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                      const SizedBox(width: 8),
                      DropdownButton<int?>(
                        value: _wordsPerCaptionOverride,
                        dropdownColor: AppColors.surface,
                        isDense: true,
                        items: [
                          DropdownMenuItem<int?>(value: null, child: Text('Preset (${_selectedPreset.wordsPerCaption})', style: const TextStyle(fontSize: 11))),
                          for (final n in [1, 2, 3, 4, 5, 6, 8, 10])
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
                    title: const Text('Also show Spoken Words above audio', style: TextStyle(fontSize: 11.5, color: Colors.white)),
                    onChanged: (v) => setState(() => _alsoAttachWordCues = v ?? true),
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _replaceExistingCaptions,
                    activeColor: theme.buttonColor,
                    title: const Text('Replace existing text overlays on track', style: TextStyle(fontSize: 11.5, color: Colors.white)),
                    onChanged: (v) => setState(() => _replaceExistingCaptions = v ?? false),
                  ),
                  if (_isTranscribing) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(color: theme.buttonColor),
                    const SizedBox(height: 4),
                    Text(_statusText, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 6),
                    Text(_error!, style: const TextStyle(fontSize: 11, color: AppColors.errorRed)),
                  ],
                  const SizedBox(height: 6),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: theme.borderColor),
                      ),
                      child: _result == null
                          ? const Center(
                              child: Text(
                                'Click "Transcribe Only" to view/copy text & export .srt,\nor "Transcribe & Add Captions" to populate the timeline.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text('Transcript (${_result!.wordCues.length} words)', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textSecondary)),
                                    const Spacer(),
                                    TextButton.icon(
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: _result!.transcript));
                                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied transcript')));
                                      },
                                      icon: const Icon(Icons.copy, size: 12),
                                      label: const Text('Copy', style: TextStyle(fontSize: 10.5)),
                                    ),
                                    TextButton.icon(
                                      onPressed: _exportSrt,
                                      icon: const Icon(Icons.subtitles, size: 12),
                                      label: const Text('.SRT', style: TextStyle(fontSize: 10.5)),
                                    ),
                                  ],
                                ),
                                Expanded(
                                  child: SingleChildScrollView(
                                    child: SelectableText(
                                      _result!.transcript,
                                      style: const TextStyle(fontSize: 11.5, color: Colors.white, height: 1.4),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            VerticalDivider(width: 1, color: theme.borderColor),
            const SizedBox(width: 14),

            // Right Column: 100 Caption Presets Picker + Preview
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('CAPTION PRESETS (100)', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textSecondary)),
                      const Spacer(),
                      SizedBox(
                        width: 180,
                        child: TextField(
                          onChanged: (v) => setState(() => _searchQuery = v),
                          style: const TextStyle(fontSize: 11.5, color: Colors.white),
                          decoration: const InputDecoration(
                            hintText: 'Search 100 presets...',
                            prefixIcon: Icon(Icons.search, size: 15),
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(vertical: 6),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 30,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: CaptionPresetsLibrary.categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (_, idx) {
                        final cat = CaptionPresetsLibrary.categories[idx];
                        final sel = cat == _selectedCategory;
                        return ChoiceChip(
                          label: Text(cat, style: TextStyle(fontSize: 10.5, color: sel ? Colors.white : AppColors.textSecondary)),
                          selected: sel,
                          selectedColor: theme.buttonColor,
                          backgroundColor: AppColors.background,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => setState(() => _selectedCategory = cat),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Live Style Preview Box
                  Container(
                    height: 64,
                    width: double.infinity,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: theme.buttonColor.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      _selectedPreset.uppercase ? 'SAMPLE CAPTION STYLE' : 'Sample Caption Style',
                      style: TextStyle(
                        fontFamily: _selectedPreset.fontFamily,
                        fontSize: (_selectedPreset.fontSize * 0.55).clamp(16.0, 30.0),
                        fontWeight: FontWeight.bold,
                        color: _selectedPreset.textColor,
                        shadows: _selectedPreset.hasShadow
                            ? [Shadow(color: _selectedPreset.shadowColor, blurRadius: _selectedPreset.shadowBlur)]
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: GridView.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 6,
                        mainAxisSpacing: 6,
                        childAspectRatio: 3.1,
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
                              color: sel ? theme.buttonColor.withValues(alpha: 0.18) : AppColors.background,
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
                                      child: Text(
                                        p.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: sel ? FontWeight.bold : FontWeight.w600,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '${p.category} • ${p.animationType.name} • ${p.easing.label}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 9, color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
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
          icon: const Icon(Icons.text_snippet_outlined, size: 15),
          label: const Text('Transcribe Only'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: theme.buttonColor, foregroundColor: Colors.white),
          onPressed: (_isTranscribing || !isInstalled) ? null : () => _runTranscription(addCaptions: true),
          icon: const Icon(Icons.subtitles, size: 15),
          label: const Text('Transcribe & Add Captions'),
        ),
      ],
    );
  }
}
