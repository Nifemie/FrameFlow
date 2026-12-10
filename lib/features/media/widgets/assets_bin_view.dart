import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/asset_bin_item.dart';
import '../../../providers/asset_bin_provider.dart';
import '../../../providers/manual_timeline_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/offline_timestamp_service.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

/// Project Assets Window: drop/stage images & videos, reorder/number/rename them,
/// pre-trim videos before importing, toggle vertical/grid view, and drag or
/// right-click single/multiple assets onto any timeline track or timestamp.
class AssetsBinView extends ConsumerStatefulWidget {
  const AssetsBinView({super.key});

  @override
  ConsumerState<AssetsBinView> createState() => _AssetsBinViewState();
}

class _AssetsBinViewState extends ConsumerState<AssetsBinView> {
  String? _anchorAssetId;
  Future<void> _pickAssets() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        ...AppConstants.supportedVideoExtensions,
        ...AppConstants.supportedImageExtensions,
        ...AppConstants.supportedAudioExtensions,
      ],
      allowMultiple: true,
    );
    if (result != null) {
      final paths = result.paths.whereType<String>().toList();
      ref.read(assetBinProvider.notifier).addFiles(paths);
      final hasAudio = paths.any((p) => AppConstants.supportedAudioExtensions.contains(p.split('.').last.toLowerCase()));
      final hasMedia = paths.any((p) => !AppConstants.supportedAudioExtensions.contains(p.split('.').last.toLowerCase()));
      if (hasAudio && !hasMedia) {
        ref.read(assetBinShowAudioSectionProvider.notifier).state = true;
      } else if (hasMedia && !hasAudio) {
        ref.read(assetBinShowAudioSectionProvider.notifier).state = false;
      }
    }
  }

  Future<void> _pickFolder() async {
    final dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Import Folder into Assets Window',
    );
    if (dirPath == null) return;
    final dir = Directory(dirPath);
    if (!await dir.exists()) return;

    final allowed = <String>{
      ...AppConstants.supportedVideoExtensions,
      ...AppConstants.supportedImageExtensions,
      ...AppConstants.supportedAudioExtensions,
    };
    final files = dir
        .listSync(recursive: false)
        .whereType<File>()
        .where((f) {
          final dot = f.path.lastIndexOf('.');
          if (dot < 0) return false;
          final ext = f.path.substring(dot + 1).toLowerCase();
          return allowed.contains(ext);
        })
        .map((f) => f.path)
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    if (files.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('No supported images or videos found in folder.'))),
        );
      }
      return;
    }
    ref.read(assetBinProvider.notifier).addFiles(files);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Added ${files.length} asset(s) from folder.'))),
      );
    }
  }

  List<AssetBinItem> _assetsForAction(AssetBinItem clicked) {
    final all = ref.read(assetBinProvider);
    final selected = ref.read(selectedAssetBinIdsProvider);
    if (selected.contains(clicked.id) && selected.length > 1) {
      return all.where((a) => selected.contains(a.id)).toList();
    }
    return [clicked];
  }

  void _toggleSelect(AssetBinItem item) {
    final isShift = HardwareKeyboard.instance.isShiftPressed;
    final all = ref.read(assetBinProvider);

    if (isShift) {
      final cur = Set<String>.from(ref.read(selectedAssetBinIdsProvider));
      final anchorId = _anchorAssetId;
      final anchorIdx = anchorId == null ? -1 : all.indexWhere((a) => a.id == anchorId);
      final clickedIdx = all.indexWhere((a) => a.id == item.id);

      if (anchorIdx >= 0 && clickedIdx >= 0) {
        final start = anchorIdx < clickedIdx ? anchorIdx : clickedIdx;
        final end = anchorIdx > clickedIdx ? anchorIdx : clickedIdx;
        for (int i = start; i <= end; i++) {
          cur.add(all[i].id);
        }
      } else {
        cur.add(item.id);
        _anchorAssetId ??= item.id;
      }
      ref.read(selectedAssetBinIdsProvider.notifier).state = cur;
      ref.read(previewedAssetBinIdProvider.notifier).state = item.id;
    } else {
      _anchorAssetId = item.id;
      ref.read(selectedAssetBinIdsProvider.notifier).state = {item.id};
      ref.read(previewedAssetBinIdProvider.notifier).state = item.id;
    }
  }

  Future<void> _showAssetMenu(
    BuildContext context,
    Offset globalPos,
    AssetBinItem item,
  ) async {
    final theme = ref.read(themeProvider);
    final targets = _assetsForAction(item);
    final countLabel = targets.length > 1 ? ' (${targets.length} selected)' : '';

    final choice = await showMenu<String>(
      context: context,
      color: Theme.of(context).cardColor,
      position: RelativeRect.fromLTRB(globalPos.dx, globalPos.dy, globalPos.dx, globalPos.dy),
      items: [
        if (item.isAudio) ...[
          PopupMenuItem(
            value: 'add_audio_end',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.audiotrack, size: 15, color: theme.buttonColor)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Add to Audio Track (Append)$countLabel', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
          PopupMenuItem(
            value: 'paste_playhead_audio',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.vertical_align_center, size: 15, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Add to Audio Track at Playhead$countLabel', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
          PopupMenuItem(
            value: 'trim_video',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.content_cut, size: 15, color: Theme.of(context).colorScheme.primary)),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Trim Audio (In / Out) Before Import...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        ] else ...[
          PopupMenuItem(
            value: 'add_custom',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.playlist_add, size: 15, color: theme.buttonColor)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Add to Timeline / Timestamps$countLabel...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
          PopupMenuItem(
            value: 'paste_playhead',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.vertical_align_center, size: 15, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Paste at Playhead$countLabel', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
          if (item.isVideo)
            PopupMenuItem(
              value: 'trim_video',
              child: Row(children: [
                ThemeGradientMask(role: 'button', child: Icon(Icons.movie_filter_outlined, size: 15, color: Theme.of(context).colorScheme.primary)),
                SizedBox(width: 8),
                ThemeGradientMask(role: 'text', child: Text('Trim Video (In / Out) Before Import...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
              ]),
            ),
        ],
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'replace_pc',
          child: Row(children: [
            Icon(Icons.swap_horiz, size: 15, color: AppColors.accentBlue),
            SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text('Replace Asset (Import from PC)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        PopupMenuItem(
          value: 'rename',
          child: Row(children: [
            ThemeGradientMask(role: 'text', child: Icon(Icons.edit_outlined, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))),
            SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text('Rename Asset...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        PopupMenuItem(
          value: 'renumber',
          child: Row(children: [
            ThemeGradientMask(role: 'text', child: Icon(Icons.format_list_numbered, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))),
            SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text('Set Order Number (#)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        PopupMenuItem(
          value: 'copy_path',
          child: Row(children: [
            ThemeGradientMask(role: 'text', child: Icon(Icons.content_copy, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))),
            SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text('Copy File Path', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'remove',
          child: Row(children: [
            ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 15, color: AppColors.errorRed)),
            SizedBox(width: 8),
            ThemeGradientMask(role: 'error', child: Text('Remove from Assets', style: TextStyle(fontSize: 12, color: AppColors.errorRed))),
          ]),
        ),
      ],
    );

    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 'add_audio_end':
      case 'paste_playhead_audio':
        final playhead = ref.read(playheadPositionProvider);
        int? cursor = choice == 'paste_playhead_audio' ? playhead : null;
        for (final a in targets.where((t) => t.isAudio)) {
          final dur = a.trimmedDurationMs ?? a.sourceDurationMs ?? 5000;
          ref.read(projectProvider.notifier).addAudioClip(
                a.filePath,
                a.displayName,
                dur,
                customStartMs: cursor,
              );
          if (cursor != null) cursor += dur;
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Added ${targets.length} audio asset(s) to Audio Track'))),
          );
        }
        break;
      case 'add_custom':
        _showAddToTimelineDialog(context, targets);
        break;
      case 'paste_playhead':
        final playhead = ref.read(playheadPositionProvider);
        ref.read(projectProvider.notifier).addAssetBinItems(targets, insertAtMs: playhead);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Added ${targets.length} asset(s) at ${TimeParser.formatStandard(playhead)}'))),
        );
        break;
      case 'trim_video':
        _showPreImportTrimDialog(context, item);
        break;
      case 'replace_pc':
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: item.isAudio
              ? AppConstants.supportedAudioExtensions
              : [
                  ...AppConstants.supportedVideoExtensions,
                  ...AppConstants.supportedImageExtensions,
                ],
          dialogTitle: 'Replace "${item.displayName}" from PC',
        );
        if (picked != null && picked.files.single.path != null) {
          ref.read(assetBinProvider.notifier).replaceAsset(item.id, picked.files.single.path!);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Replaced with "${picked.files.single.name}"'))),
            );
          }
        }
        break;
      case 'rename':
        _showRenameDialog(context, item);
        break;
      case 'renumber':
        _showRenumberDialog(context, item);
        break;
      case 'copy_path':
        Clipboard.setData(ClipboardData(text: item.filePath));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(duration: Duration(milliseconds: 1000), content: ThemeGradientMask(role: 'text', child: Text('Copied file path'))),
        );
        break;
      case 'remove':
        final prevId = ref.read(previewedAssetBinIdProvider);
        for (final t in targets) {
          if (t.id == prevId) {
            ref.read(previewedAssetBinIdProvider.notifier).state = null;
          }
          ref.read(assetBinProvider.notifier).removeAsset(t.id);
        }
        ref.read(selectedAssetBinIdsProvider.notifier).state = {};
        break;
    }
  }

  void _showAddToTimelineDialog(BuildContext context, List<AssetBinItem> assets) {
    final project = ref.read(projectProvider);
    final tracks = project.effectiveTracks.where((t) => t.isVideoOrBg).toList();
    if (tracks.isEmpty) return;

    final theme = ref.read(themeProvider);
    final presets = ref.read(manualTimelinesProvider);
    final lastAuto = ref.read(lastGeneratedTimestampsProvider);
    final playhead = ref.read(playheadPositionProvider);

    String trackId = tracks.first.id;
    // Default to 'custom' (End/Range timestamps) when adding multiple selected assets
    String mode = assets.length > 1 ? 'custom' : 'playhead';
    bool isRangeMode = false; // false = Ending Timestamp (00:15:00), true = Range (00:00:00 - 00:05:00)
    String? selectedPresetId = presets.isNotEmpty ? presets.first.id : null;

    // Track end cursor to pre-fill sensible sequential defaults
    final existingOnTrack = project.imagesForTrack(trackId);
    int seedCursor = existingOnTrack.isEmpty ? 0 : existingOnTrack.last.endMs;
    final startCtrls = <TextEditingController>[];
    final endCtrls = <TextEditingController>[];
    for (final a in assets) {
      final dur = a.trimmedDurationMs ?? 3000;
      startCtrls.add(TextEditingController(text: TimeParser.formatStandard(seedCursor)));
      endCtrls.add(TextEditingController(text: TimeParser.formatStandard(seedCursor + dur)));
      seedCursor += dur;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Row(
            children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.playlist_add, size: 18, color: theme.buttonColor)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text(
                'Add ${assets.length} Asset(s) to Timeline',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              )),
            ],
          ),
          content: SizedBox(
            width: assets.length > 1 ? 480 : 410,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: trackId,
                    decoration: const InputDecoration(labelText: 'Target Timeline Track', isDense: true),
                    items: tracks
                        .map((t) => DropdownMenuItem(value: t.id, child: ThemeGradientMask(role: 'text', child: Text(t.name, style: const TextStyle(fontSize: 12)))))
                        .toList(),
                    onChanged: (v) => setDlgState(() => trackId = v ?? trackId),
                  ),
                  const SizedBox(height: 12),
                  ThemeGradientMask(role: 'secondaryText', child: Text('Placement / Timing', style: TextStyle(fontSize: 11, color: AppColors.textSecondary, fontWeight: FontWeight.bold))),
                  const SizedBox(height: 6),
                  RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: 'playhead',
                    groupValue: mode,
                    title: ThemeGradientMask(role: 'text', child: Text('At Playhead (${TimeParser.formatStandard(playhead)})', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
                    onChanged: (v) => setDlgState(() => mode = v!),
                  ),
                  RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: 'custom',
                    groupValue: mode,
                    title: ThemeGradientMask(role: 'text', child: Text(
                      assets.length > 1
                          ? 'Individual Timestamps (End or Range)'
                          : 'At Specific Timestamp (End or Range)',
                      style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                    )),
                    onChanged: (v) => setDlgState(() => mode = v!),
                  ),
                  if (mode == 'custom') ...[
                    Padding(
                      padding: const EdgeInsets.only(left: 24, bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              ChoiceChip(
                                label: ThemeGradientMask(role: 'text', child: const Text('1. Ending Timestamp', style: TextStyle(fontSize: 10.5))),
                                selected: !isRangeMode,
                                selectedColor: AppColors.warningYellow.withValues(alpha: 0.22),
                                side: BorderSide(color: !isRangeMode ? AppColors.warningYellow : Theme.of(context).dividerColor),
                                labelStyle: TextStyle(
                                  color: !isRangeMode ? AppColors.warningYellow : AppColors.textSecondary,
                                  fontWeight: FontWeight.bold,
                                ),
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) => setDlgState(() => isRangeMode = false),
                              ),
                              const SizedBox(width: 6),
                              ChoiceChip(
                                label: ThemeGradientMask(role: 'text', child: const Text('2. Range (Start - End)', style: TextStyle(fontSize: 10.5))),
                                selected: isRangeMode,
                                selectedColor: theme.rangeColor.withValues(alpha: 0.25),
                                side: BorderSide(color: isRangeMode ? theme.rangeColor : Theme.of(context).dividerColor),
                                labelStyle: TextStyle(
                                  color: isRangeMode ? theme.rangeColor : AppColors.textSecondary,
                                  fontWeight: FontWeight.bold,
                                ),
                                visualDensity: VisualDensity.compact,
                                onSelected: (_) => setDlgState(() => isRangeMode = true),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 210),
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: assets.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 6),
                              itemBuilder: (_, idx) {
                                final a = assets[idx];
                                return Row(
                                  children: [
                                    SizedBox(
                                      width: 110,
                                      child: ThemeGradientMask(role: 'text', child: Text(
                                        '#${a.orderIndex + 1} ${a.displayName}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11, color: AppColors.textPrimary.withValues(alpha: 0.7)),
                                      )),
                                    ),
                                    const SizedBox(width: 6),
                                      if (isRangeMode) ...[
                                        Expanded(
                                          child: ArrowStepWrapper(
                                            controller: startCtrls[idx],
                                            isTimestamp: true,
                                            child: TextField(
                                              controller: startCtrls[idx],
                                              style: TextStyle(fontFamily: 'Consolas', fontSize: 11.5, color: AppColors.textPrimary),
                                              decoration: InputDecoration(
                                                labelText: 'Start',
                                                isDense: true,
                                                filled: true,
                                                fillColor: Theme.of(context).scaffoldBackgroundColor,
                                                enabledBorder: OutlineInputBorder(
                                                  borderSide: BorderSide(color: theme.rangeColor.withValues(alpha: 0.5)),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 4),
                                          child: ThemeGradientMask(role: 'mutedText', child: Text('-', style: TextStyle(color: AppColors.textMuted))),
                                        ),
                                      ],
                                      Expanded(
                                        child: ArrowStepWrapper(
                                          controller: endCtrls[idx],
                                          isTimestamp: true,
                                          child: TextField(
                                            controller: endCtrls[idx],
                                            style: TextStyle(fontFamily: 'Consolas', fontSize: 11.5, color: AppColors.textPrimary),
                                            decoration: InputDecoration(
                                              labelText: isRangeMode ? 'End' : 'End (e.g. 00:15:00)',
                                              isDense: true,
                                              filled: true,
                                              fillColor: Theme.of(context).scaffoldBackgroundColor,
                                              enabledBorder: OutlineInputBorder(
                                                borderSide: BorderSide(
                                                  color: (isRangeMode ? theme.rangeColor : AppColors.warningYellow).withValues(alpha: 0.5),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: 'append',
                    groupValue: mode,
                    title: ThemeGradientMask(role: 'text', child: Text('Append to End of Track', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
                    onChanged: (v) => setDlgState(() => mode = v!),
                  ),
                  if (presets.isNotEmpty) ...[
                    RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: 'manual_preset',
                      groupValue: mode,
                      title: ThemeGradientMask(role: 'text', child: Text('Use Saved Manual Timeline', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
                      onChanged: (v) => setDlgState(() => mode = v!),
                    ),
                    if (mode == 'manual_preset')
                      Padding(
                        padding: const EdgeInsets.only(left: 28, bottom: 8),
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedPresetId,
                          isDense: true,
                          decoration: const InputDecoration(labelText: 'Saved Manual Timeline', isDense: true),
                          items: presets
                              .map((pr) => DropdownMenuItem(
                                    value: pr.id,
                                    child: ThemeGradientMask(role: 'text', child: Text('${pr.name} (${pr.slots.length} slots)', style: const TextStyle(fontSize: 11.5))),
                                  ))
                              .toList(),
                          onChanged: (v) => setDlgState(() => selectedPresetId = v),
                        ),
                      ),
                  ],
                  if (lastAuto != null && lastAuto.rows.isNotEmpty)
                    RadioListTile<String>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: 'auto_ts',
                      groupValue: mode,
                      title: ThemeGradientMask(role: 'text', child: Text(
                        'Use Auto-Generated Timestamps (${lastAuto.rows.length} items)',
                        style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                      )),
                      onChanged: (v) => setDlgState(() => mode = v!),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: mode == 'custom' && isRangeMode ? theme.rangeColor : theme.buttonColor,
                foregroundColor: AppColors.on(mode == 'custom' && isRangeMode ? theme.rangeColor : theme.buttonColor),
              ),
              onPressed: () {
                final notifier = ref.read(projectProvider.notifier);
                if (mode == 'playhead') {
                  notifier.addAssetBinItems(assets, trackId: trackId, insertAtMs: playhead);
                } else if (mode == 'custom') {
                  final stamps = <String>[];
                  for (int i = 0; i < assets.length; i++) {
                    final e = endCtrls[i].text.trim();
                    if (isRangeMode) {
                      final s = startCtrls[i].text.trim();
                      stamps.add('$s - $e');
                    } else {
                      stamps.add(e);
                    }
                  }
                  notifier.addAssetBinItems(assets, trackId: trackId, timestamps: stamps);
                } else if (mode == 'append') {
                  notifier.addAssetBinItems(assets, trackId: trackId);
                } else if (mode == 'manual_preset' && selectedPresetId != null) {
                  final preset = presets.firstWhere((pr) => pr.id == selectedPresetId);
                  notifier.addAssetBinItems(assets, trackId: trackId, timestamps: preset.toTimestampList());
                } else if (mode == 'auto_ts' && lastAuto != null) {
                  final stamps = lastAuto.rows
                      .map((r) => r.formatTimestamp(lastAuto.formatMode))
                      .toList();
                  notifier.addAssetBinItems(assets, trackId: trackId, timestamps: stamps);
                }
                Navigator.of(ctx).pop();
              },
              child: ThemeGradientMask(role: 'text', child: const Text('Add to Timeline')),
            ),
          ],
        ),
      ),
    );
  }

  void _showPreImportTrimDialog(BuildContext context, AssetBinItem item) {
    final startCtrl = TextEditingController(text: TimeParser.formatStandard(item.sourceStartOffsetMs));
    final endMs = item.customEndOffsetMs ?? item.sourceDurationMs ?? 10000;
    final endCtrl = TextEditingController(text: TimeParser.formatStandard(endMs));
    String? err;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: Theme.of(context).cardColor,
          title: Row(
            children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.movie_filter_outlined, size: 18, color: Theme.of(context).colorScheme.primary)),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Trim Video Before Import', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
            ],
          ),
          content: SizedBox(
            width: 330,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ThemeGradientMask(role: 'text', child: Text(item.displayName, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary))),
                if (item.sourceDurationMs != null && item.sourceDurationMs! > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: ThemeGradientMask(role: 'secondaryText', child: Text(
                      'Total video length: ${TimeParser.formatStandard(item.sourceDurationMs!)}',
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    )),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ArrowStepWrapper(
                        controller: startCtrl,
                        isTimestamp: true,
                        child: TextField(
                          controller: startCtrl,
                          style: TextStyle(fontFamily: 'Consolas', fontSize: 13, color: AppColors.textPrimary),
                          decoration: InputDecoration(labelText: 'Start (In)', isDense: true, filled: true, fillColor: Theme.of(context).scaffoldBackgroundColor),
                        ),
                      ),
                    ),
                    Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.arrow_forward, size: 15, color: AppColors.textMuted))),
                    Expanded(
                      child: ArrowStepWrapper(
                        controller: endCtrl,
                        isTimestamp: true,
                        child: TextField(
                          controller: endCtrl,
                          style: TextStyle(fontFamily: 'Consolas', fontSize: 13, color: AppColors.textPrimary),
                          decoration: InputDecoration(labelText: 'End (Out)', isDense: true, filled: true, fillColor: Theme.of(context).scaffoldBackgroundColor),
                        ),
                      ),
                    ),
                  ],
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  ThemeGradientMask(role: 'error', child: Text(err!, style: TextStyle(fontSize: 11, color: AppColors.errorRed))),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: AppColors.on(Theme.of(context).colorScheme.primary)),
              onPressed: () {
                final s = TimeParser.parseToMs(startCtrl.text);
                final e = TimeParser.parseToMs(endCtrl.text);
                if (s == null || e == null || e <= s + 200) {
                  setDlgState(() => err = 'Enter valid In/Out times (Out > In + 0.2s)');
                  return;
                }
                if (item.sourceDurationMs != null && item.sourceDurationMs! > 0 && e > item.sourceDurationMs!) {
                  setDlgState(() => err = 'End exceeds video length');
                  return;
                }
                ref.read(assetBinProvider.notifier).setVideoTrim(item.id, s, e);
                Navigator.of(ctx).pop();
              },
              child: ThemeGradientMask(role: 'text', child: const Text('Save Trim')),
            ),
          ],
        ),
      ),
    );
  }

  void _showRenameDialog(BuildContext context, AssetBinItem item) {
    final ctrl = TextEditingController(text: item.displayName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: ThemeGradientMask(role: 'text', child: Text('Rename Asset', style: TextStyle(fontSize: 14, color: AppColors.textPrimary))),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
          decoration: InputDecoration(labelText: 'Display Name', filled: true, fillColor: Theme.of(context).scaffoldBackgroundColor),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
          ElevatedButton(
            onPressed: () {
              ref.read(assetBinProvider.notifier).renameAsset(item.id, ctrl.text);
              Navigator.of(ctx).pop();
            },
            child: ThemeGradientMask(role: 'text', child: const Text('Rename')),
          ),
        ],
      ),
    );
  }

  void _showRenumberDialog(BuildContext context, AssetBinItem item) {
    final ctrl = TextEditingController(text: '${item.orderIndex + 1}');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: ThemeGradientMask(role: 'text', child: Text('Set Asset Order Number', style: TextStyle(fontSize: 14, color: AppColors.textPrimary))),
        content: ArrowStepWrapper(
          controller: ctrl,
          minValue: 1,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
            decoration: InputDecoration(labelText: 'Position # (1-based)', filled: true, fillColor: Theme.of(context).scaffoldBackgroundColor),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
          ElevatedButton(
            onPressed: () {
              final numVal = int.tryParse(ctrl.text.trim());
              if (numVal != null && numVal >= 1) {
                ref.read(assetBinProvider.notifier).moveAssetToNumber(item.id, numVal);
              }
              Navigator.of(ctx).pop();
            },
            child: ThemeGradientMask(role: 'text', child: const Text('Move')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allAssets = ref.watch(assetBinProvider);
    final showAudio = ref.watch(assetBinShowAudioSectionProvider);
    final mediaAssets = allAssets.where((a) => !a.isAudio).toList();
    final audioAssets = allAssets.where((a) => a.isAudio).toList();
    final assets = showAudio ? audioAssets : mediaAssets;
    final selectedIds = ref.watch(selectedAssetBinIdsProvider);
    final isGrid = ref.watch(assetBinGridViewProvider);
    final theme = ref.watch(themeProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: ThemeGradientMask(role: 'text', child: Text(
                  selectedIds.isNotEmpty
                      ? 'Assets (${assets.length} • ${selectedIds.length} sel)'
                      : 'Assets (${assets.length})',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: theme.textColor),
                )),
              ),
              Tooltip(
                message: isGrid ? 'Switch to Vertical List View' : 'Switch to Grid View',
                child: IconButton(
                  icon: theme.iconWithGradient('assetViewToggle', ThemeGradientMask(iconId: 'assetViewToggle', child: Icon(
                    isGrid ? Icons.view_list : Icons.grid_view_rounded,
                    size: 16,
                    color: theme.iconColor('assetViewToggle', theme.textColor),
                  ))),
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  splashRadius: 14,
                  onPressed: () => ref.read(assetBinGridViewProvider.notifier).state = !isGrid,
                ),
              ),
              if (assets.isNotEmpty)
                Tooltip(
                  message: selectedIds.length == assets.length ? 'Clear Selection' : 'Select All Assets',
                  child: IconButton(
                    icon: theme.iconWithGradient('assetSelectAll', ThemeGradientMask(iconId: 'assetSelectAll', child: Icon(
                      selectedIds.length == assets.length ? Icons.deselect : Icons.select_all,
                      size: 16,
                      color: theme.iconColor('assetSelectAll', theme.buttonColor),
                    ))),
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                    splashRadius: 14,
                    onPressed: () {
                      ref.read(selectedAssetBinIdsProvider.notifier).state =
                          selectedIds.length == assets.length
                              ? {}
                              : assets.map((a) => a.id).toSet();
                    },
                  ),
                ),
              if (selectedIds.isNotEmpty)
                Tooltip(
                  message: 'Add Selected (${selectedIds.length}) to Timeline / Timestamps',
                  child: IconButton(
                    icon: ThemeGradientMask(role: 'button', child: Icon(Icons.playlist_add, size: 17, color: theme.buttonColor)),
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                    splashRadius: 14,
                    onPressed: () {
                      final picked = assets.where((a) => selectedIds.contains(a.id)).toList();
                      _showAddToTimelineDialog(context, picked);
                    },
                  ),
                ),
              Tooltip(
                message: 'Import a folder of images/videos into Assets Window',
                child: IconButton(
                  icon: theme.iconWithGradient('addFolder', ThemeGradientMask(iconId: 'addFolder', child: Icon(
                    Icons.create_new_folder_outlined,
                    size: 16,
                    color: theme.iconColor('addFolder', theme.rangeColor),
                  ))),
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  splashRadius: 14,
                  onPressed: _pickFolder,
                ),
              ),
              Tooltip(
                message: 'Import images or videos into Assets Window',
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.buttonColor,
                    foregroundColor: AppColors.onAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    minimumSize: const Size(0, 28),
                    textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  onPressed: _pickAssets,
                  icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.add_to_photos_outlined, size: 13)),
                  label: ThemeGradientMask(role: 'buttonText', child: const Text('Add')),
                ),
              ),
            ],
          ),
        ),
        ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => ref.read(assetBinShowAudioSectionProvider.notifier).state = false,
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                    decoration: BoxDecoration(
                      color: !showAudio ? theme.buttonColor.withValues(alpha: 0.2) : Theme.of(context).scaffoldBackgroundColor,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: !showAudio ? theme.buttonColor : Theme.of(context).dividerColor),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ThemeGradientMask(role: 'mutedText', child: Icon(Icons.perm_media_outlined, size: 12, color: !showAudio ? theme.buttonColor : AppColors.textMuted)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: ThemeGradientMask(role: 'secondaryText', child: Text(
                            'Media (${mediaAssets.length})',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: !showAudio ? AppColors.textPrimary : AppColors.textSecondary,
                            ),
                          )),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  onTap: () => ref.read(assetBinShowAudioSectionProvider.notifier).state = true,
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                    decoration: BoxDecoration(
                      color: showAudio ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.2) : Theme.of(context).scaffoldBackgroundColor,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: showAudio ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ThemeGradientMask(role: 'mutedText', child: Icon(Icons.audiotrack, size: 12, color: showAudio ? Theme.of(context).colorScheme.primary : AppColors.textMuted)),
                        const SizedBox(width: 4),
                        Flexible(
                          child: ThemeGradientMask(role: 'secondaryText', child: Text(
                            'Audio (${audioAssets.length})',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: showAudio ? AppColors.textPrimary : AppColors.textSecondary,
                            ),
                          )),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
        Expanded(
          child: assets.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ThemeGradientMask(role: 'mutedText', child: Icon(
                          showAudio ? Icons.audiotrack : Icons.inventory_2_outlined,
                          size: 32,
                          color: AppColors.textMuted.withValues(alpha: 0.55),
                        )),
                        const SizedBox(height: 8),
                        ThemeGradientMask(role: 'mutedText', child: Text(
                          showAudio ? 'Audio Assets Empty' : 'Assets Window Empty',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textMuted),
                        )),
                        const SizedBox(height: 4),
                        ThemeGradientMask(role: 'mutedText', child: Text(
                          showAudio
                              ? 'Add audio files here to organize, number, pre-trim, and drag onto the Audio Track.'
                              : 'Drop images or videos here to organize, number, pre-trim videos, and drag onto any timeline track.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                        )),
                      ],
                    ),
                  ),
                )
              : isGrid
                  ? _buildGrid(assets, selectedIds, showAudio ? Theme.of(context).colorScheme.primary : theme.buttonColor)
                  : _buildVerticalList(assets, selectedIds, showAudio ? Theme.of(context).colorScheme.primary : theme.buttonColor, showAudio),
        ),
      ],
    );
  }

  Widget _buildVerticalList(List<AssetBinItem> assets, Set<String> selectedIds, Color accent, bool isAudioSection) {
    return ReorderableListView.builder(
      padding: const EdgeInsets.all(6),
      buildDefaultDragHandles: false,
      itemCount: assets.length,
      onReorder: (oldIndex, newIndex) =>
          ref.read(assetBinProvider.notifier).reorderAssetInSection(isAudioSection, oldIndex, newIndex),
      itemBuilder: (context, index) {
        final item = assets[index];
        final isSel = selectedIds.contains(item.id);
        final dragPayload = _assetsForAction(item);

        return Padding(
          key: ValueKey(item.id),
          padding: const EdgeInsets.only(bottom: 5),
          child: Draggable<List<AssetBinItem>>(
            data: dragPayload,
            feedback: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: accent, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.isAudio
                          ? Icons.audiotrack
                          : (item.isVideo ? Icons.videocam : Icons.image),
                      size: 14,
                      color: accent,
                    ),
                    const SizedBox(width: 6),
                    ThemeGradientMask(role: 'text', child: Text(
                      dragPayload.length > 1
                          ? 'Drop ${dragPayload.length} assets on timeline'
                          : '#${item.orderIndex + 1} ${item.displayName}',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold),
                    )),
                  ],
                ),
              ),
            ),
            child: GestureDetector(
              onTap: () => _toggleSelect(item),
              onSecondaryTapUp: (d) => _showAssetMenu(context, d.globalPosition, item),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                decoration: BoxDecoration(
                  color: isSel ? accent.withValues(alpha: 0.16) : Theme.of(context).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: isSel ? accent : Theme.of(context).dividerColor),
                ),
                child: Row(
                  children: [
                    ReorderableDragStartListener(
                      index: index,
                      child: Tooltip(
                        message: 'Drag to reorder asset number',
                        child: Padding(
                          padding: EdgeInsets.only(right: 4),
                          child: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.drag_indicator, size: 15, color: AppColors.textMuted)),
                        ),
                      ),
                    ),
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${item.orderIndex + 1}',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: accent),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _buildThumb(item, 32, 24),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ThemeGradientMask(role: 'text', child: Text(
                            item.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                          )),
                          if (item.hasTrim && item.trimmedDurationMs != null)
                            ThemeGradientMask(role: 'button', child: Text(
                              'Trimmed: ${TimeParser.formatStandard(item.sourceStartOffsetMs)} → ${TimeParser.formatStandard(item.sourceStartOffsetMs + item.trimmedDurationMs!)}',
                              style: TextStyle(fontSize: 9.5, color: Theme.of(context).colorScheme.primary),
                            )),
                        ],
                      ),
                    ),
                    if (item.isVideo || item.isAudio)
                      Tooltip(
                        message: item.isAudio ? 'Trim audio (In / Out) before import' : 'Trim video (In / Out) before import',
                        child: IconButton(
                          icon: ThemeGradientMask(role: 'mutedText', child: Icon(
                            Icons.content_cut,
                            size: 13,
                            color: item.hasTrim ? Theme.of(context).colorScheme.primary : AppColors.textMuted,
                          )),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                          onPressed: () => _showPreImportTrimDialog(context, item),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGrid(List<AssetBinItem> assets, Set<String> selectedIds, Color accent) {
    return GridView.builder(
      padding: const EdgeInsets.all(6),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 1.05,
      ),
      itemCount: assets.length,
      itemBuilder: (context, index) {
        final item = assets[index];
        final isSel = selectedIds.contains(item.id);
        final dragPayload = _assetsForAction(item);

        return Draggable<List<AssetBinItem>>(
          data: dragPayload,
          feedback: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: accent, width: 1.5),
              ),
              child: ThemeGradientMask(role: 'text', child: Text(
                dragPayload.length > 1
                    ? 'Drop ${dragPayload.length} assets on timeline'
                    : '#${item.orderIndex + 1} ${item.displayName}',
                style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary, fontWeight: FontWeight.bold),
              )),
            ),
          ),
          child: GestureDetector(
            onTap: () => _toggleSelect(item),
            onSecondaryTapUp: (d) => _showAssetMenu(context, d.globalPosition, item),
            child: Container(
              decoration: BoxDecoration(
                color: isSel ? accent.withValues(alpha: 0.16) : Theme.of(context).scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: isSel ? accent : Theme.of(context).dividerColor),
              ),
              padding: const EdgeInsets.all(5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Stack(
                      children: [
                        Positioned.fill(child: _buildThumb(item, double.infinity, double.infinity)),
                        Positioned(
                          left: 3,
                          top: 3,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.75),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              '#${item.orderIndex + 1}',
                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: accent),
                            ),
                          ),
                        ),
                        if (item.isVideo)
                          Positioned(
                            right: 3,
                            top: 3,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: ThemeGradientMask(role: 'button', child: Icon(
                                Icons.videocam,
                                size: 11,
                                color: item.hasTrim ? Theme.of(context).colorScheme.primary : Colors.white,
                              )),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  ThemeGradientMask(role: 'text', child: Text(
                    item.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  )),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildThumb(AssetBinItem item, double w, double h) {
    if (item.isAudio) {
      return Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(3),
        ),
        child: Center(child: ThemeGradientMask(role: 'button', child: Icon(Icons.audiotrack, size: 16, color: Theme.of(context).colorScheme.primary))),
      );
    }
    if (item.isVideo) {
      return Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(3),
        ),
        child: Center(child: ThemeGradientMask(role: 'button', child: Icon(Icons.movie_outlined, size: 16, color: Theme.of(context).colorScheme.primary))),
      );
    }
    final file = File(item.filePath);
    if (!file.existsSync()) {
      return Container(
        width: w,
        height: h,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(child: ThemeGradientMask(role: 'mutedText', child: Icon(Icons.broken_image_outlined, size: 14, color: AppColors.textMuted))),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Image.file(file, width: w, height: h, fit: BoxFit.cover, cacheWidth: 160),
    );
  }
}
