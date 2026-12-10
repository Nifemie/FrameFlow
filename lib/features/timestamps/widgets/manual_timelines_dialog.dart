import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/manual_timeline_preset.dart';
import '../../../providers/manual_timeline_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/theme_provider.dart';
import '../services/csv_service.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

/// Dialog to create, name, save, edit, and apply Manual Timeline presets.
class ManualTimelinesDialog extends ConsumerStatefulWidget {
  const ManualTimelinesDialog({super.key});

  @override
  ConsumerState<ManualTimelinesDialog> createState() =>
      _ManualTimelinesDialogState();
}

class _ManualTimelinesDialogState extends ConsumerState<ManualTimelinesDialog> {
  final _nameCtrl = TextEditingController();
  final _slotsCtrl = TextEditingController();
  final _quickStartCtrl = TextEditingController(text: '00:00:00');
  final _quickEndCtrl = TextEditingController(text: '00:05:00');
  bool _isRangeMode = true; // true = Range (00:00:00 - 00:05:00), false = End (00:15:00)
  String? _editingId;
  String? _selectedTrackId;
  String? _error;

  @override
  void initState() {
    super.initState();
    final tracks = ref.read(projectProvider).effectiveTracks.where((t) => t.isVideoOrBg).toList();
    if (tracks.isNotEmpty) _selectedTrackId = tracks.first.id;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _slotsCtrl.dispose();
    _quickStartCtrl.dispose();
    _quickEndCtrl.dispose();
    super.dispose();
  }

  void _appendQuickSlot() {
    final endText = _quickEndCtrl.text.trim();
    if (endText.isEmpty) return;
    final line = _isRangeMode
        ? '${_quickStartCtrl.text.trim()} - $endText'
        : endText;
    final cur = _slotsCtrl.text.trim();
    _slotsCtrl.text = cur.isEmpty ? line : '$cur\n$line';
    // Advance quick-start to the previous end for convenience
    if (_isRangeMode) {
      _quickStartCtrl.text = endText;
    }
    _quickEndCtrl.clear();
    setState(() => _error = null);
  }

  List<ManualTimelineSlot> _parseSlots(String raw) {
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final slots = <ManualTimelineSlot>[];
    int prevEnd = 0;

    for (final line in lines) {
      final range = CsvService.splitRange(line);
      if (range != null) {
        final s = TimeParser.parseToMs(range[0]);
        final e = TimeParser.parseToMs(range[1]);
        if (s != null && e != null && e > s) {
          slots.add(ManualTimelineSlot(startMs: s, endMs: e));
          prevEnd = e;
          continue;
        }
      }
      final single = TimeParser.parseToMs(line);
      if (single != null && single > prevEnd) {
        slots.add(ManualTimelineSlot(startMs: prevEnd, endMs: single));
        prevEnd = single;
      }
    }
    return slots;
  }

  void _captureFromTrack() {
    final project = ref.read(projectProvider);
    final trackId = _selectedTrackId ?? 'track_v1';
    final clips = project.images.where((i) => i.trackId == trackId).toList()
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    if (clips.isEmpty) {
      setState(() => _error = 'Selected track has no clips to capture.');
      return;
    }
    _slotsCtrl.text = clips
        .map((c) => '${TimeParser.formatStandard(c.startMs)} - ${TimeParser.formatStandard(c.endMs)}')
        .join('\n');
    if (_nameCtrl.text.trim().isEmpty) {
      final trackName = project.effectiveTracks.where((t) => t.id == trackId).firstOrNull?.name ?? 'Timeline';
      _nameCtrl.text = '$trackName Preset';
    }
    setState(() => _error = null);
  }

  Future<void> _savePreset() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter a name for this manual timeline.');
      return;
    }
    final slots = _parseSlots(_slotsCtrl.text);
    if (slots.isEmpty) {
      setState(() => _error = 'Enter at least one valid timestamp range (e.g. 00:00.00 - 00:04.00) or ending time.');
      return;
    }

    final notifier = ref.read(manualTimelinesProvider.notifier);
    if (_editingId != null) {
      await notifier.updatePreset(ManualTimelinePreset(
        id: _editingId!,
        name: name,
        slots: slots,
        createdAt: DateTime.now(),
      ));
    } else {
      await notifier.addPreset(name: name, slots: slots);
    }

    if (!mounted) return;
    setState(() {
      _editingId = null;
      _nameCtrl.clear();
      _slotsCtrl.clear();
      _error = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Saved manual timeline "$name" (${slots.length} slots).'))),
    );
  }

  void _applyPreset(ManualTimelinePreset preset) {
    final trackId = _selectedTrackId ?? 'track_v1';
    ref.read(projectProvider.notifier).applyBulkTimestamps(
          preset.toTimestampList(),
          trackId: trackId,
        );
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Applied "${preset.name}" to timeline!'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final presets = ref.watch(manualTimelinesProvider);
    final theme = ref.watch(themeProvider);
    final tracks = ref.watch(projectProvider).effectiveTracks.where((t) => t.isVideoOrBg).toList();

    return AlertDialog(
      backgroundColor: theme.leftPanelColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      title: Row(
        children: [
          ThemeGradientMask(role: 'button', child: Icon(Icons.playlist_add_check_circle_outlined, size: 20, color: theme.buttonColor)),
          const SizedBox(width: 8),
          ThemeGradientMask(role: 'text', child: Text('Manual Timelines (Save & Reuse)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
        ],
      ),
      content: SizedBox(
        width: 720,
        height: 460,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left: Saved Presets List
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ThemeGradientMask(role: 'secondaryText', child: Text('SAVED TIMELINES', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textSecondary, letterSpacing: 0.7))),
                      const Spacer(),
                      if (tracks.isNotEmpty)
                        SizedBox(
                          width: 135,
                          child: DropdownButtonFormField<String>(
                            initialValue: _selectedTrackId,
                            isDense: true,
                            decoration: const InputDecoration(
                              labelText: 'Target Track',
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            ),
                            items: tracks
                                .map((t) => DropdownMenuItem(value: t.id, child: ThemeGradientMask(role: 'text', child: Text(t.name, style: const TextStyle(fontSize: 11)))))
                                .toList(),
                            onChanged: (v) => setState(() => _selectedTrackId = v),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: presets.isEmpty
                        ? Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Theme.of(context).scaffoldBackgroundColor,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Theme.of(context).dividerColor),
                            ),
                            child: ThemeGradientMask(role: 'mutedText', child: Text(
                              'No saved manual timelines yet.\nCreate one on the right or capture from an existing track.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                            )),
                          )
                        : ListView.separated(
                            itemCount: presets.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (ctx, idx) {
                              final p = presets[idx];
                              return Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).scaffoldBackgroundColor,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: _editingId == p.id ? theme.buttonColor : Theme.of(context).dividerColor,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          ThemeGradientMask(role: 'text', child: Text(p.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
                                          const SizedBox(height: 2),
                                          ThemeGradientMask(role: 'secondaryText', child: Text(
                                            '${p.slots.length} slot(s) • Total ${TimeParser.formatStandard(p.totalDurationMs)}',
                                            style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
                                          )),
                                        ],
                                      ),
                                    ),
                                    Tooltip(
                                      message: 'Apply to selected timeline track',
                                      child: IconButton(
                                        icon: ThemeGradientMask(role: 'success', child: Icon(Icons.play_for_work, size: 17, color: AppColors.exportGreen)),
                                        onPressed: () => _applyPreset(p),
                                      ),
                                    ),
                                    Tooltip(
                                      message: 'Edit manual timeline',
                                      child: IconButton(
                                        icon: ThemeGradientMask(role: 'text', child: Icon(Icons.edit_outlined, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))),
                                        onPressed: () {
                                          setState(() {
                                            _editingId = p.id;
                                            _nameCtrl.text = p.name;
                                            _slotsCtrl.text = p.toTimestampList().join('\n');
                                            _error = null;
                                          });
                                        },
                                      ),
                                    ),
                                    Tooltip(
                                      message: 'Delete manual timeline',
                                      child: IconButton(
                                        icon: ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 15, color: AppColors.errorRed)),
                                        onPressed: () => ref.read(manualTimelinesProvider.notifier).deletePreset(p.id),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            ThemeGradientMask(role: 'border', child: VerticalDivider(width: 1, color: Theme.of(context).dividerColor)),
            const SizedBox(width: 14),

            // Right: Create / Edit Form
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ThemeGradientMask(role: 'secondaryText', child: Text(
                        _editingId == null ? 'CREATE MANUAL TIMELINE' : 'EDIT MANUAL TIMELINE',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textSecondary, letterSpacing: 0.7),
                      )),
                      const Spacer(),
                      Tooltip(
                        message: 'Copy all clip start/end timings from the selected track',
                        child: TextButton.icon(
                          onPressed: _captureFromTrack,
                          icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.download_outlined, size: 14, color: theme.buttonColor)),
                          label: ThemeGradientMask(role: 'buttonText', child: Text('Capture Track', style: TextStyle(fontSize: 11, color: theme.buttonColor))),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _nameCtrl,
                    onChanged: (_) => setState(() => _error = null),
                    style: TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Timeline Name',
                      hintText: 'e.g. YouTube Intro Pace',
                      filled: true,
                      fillColor: Theme.of(context).scaffoldBackgroundColor,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ChoiceChip(
                        label: ThemeGradientMask(role: 'text', child: const Text('Range (Start - End)', style: TextStyle(fontSize: 10.5))),
                        selected: _isRangeMode,
                        selectedColor: theme.rangeColor.withValues(alpha: 0.25),
                        side: BorderSide(color: _isRangeMode ? theme.rangeColor : Theme.of(context).dividerColor),
                        labelStyle: TextStyle(color: _isRangeMode ? theme.rangeColor : AppColors.textSecondary, fontWeight: FontWeight.bold),
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _isRangeMode = true),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: ThemeGradientMask(role: 'text', child: const Text('End Only', style: TextStyle(fontSize: 10.5))),
                        selected: !_isRangeMode,
                        selectedColor: AppColors.warningYellow.withValues(alpha: 0.22),
                        side: BorderSide(color: !_isRangeMode ? AppColors.warningYellow : Theme.of(context).dividerColor),
                        labelStyle: TextStyle(color: !_isRangeMode ? AppColors.warningYellow : AppColors.textSecondary, fontWeight: FontWeight.bold),
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _isRangeMode = false),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (_isRangeMode) ...[
                        Expanded(
                          child: ArrowStepWrapper(
                            controller: _quickStartCtrl,
                            isTimestamp: true,
                            child: TextField(
                              controller: _quickStartCtrl,
                              style: TextStyle(fontFamily: 'Consolas', fontSize: 11.5, color: AppColors.textPrimary),
                              decoration: InputDecoration(
                                labelText: 'Start',
                                hintText: '00:00:00',
                                isDense: true,
                                filled: true,
                                fillColor: Theme.of(context).scaffoldBackgroundColor,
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
                          controller: _quickEndCtrl,
                          isTimestamp: true,
                          child: TextField(
                            controller: _quickEndCtrl,
                            style: TextStyle(fontFamily: 'Consolas', fontSize: 11.5, color: AppColors.textPrimary),
                            decoration: InputDecoration(
                              labelText: _isRangeMode ? 'End' : 'End Timestamp',
                              hintText: _isRangeMode ? '00:05:00' : '00:15:00',
                              isDense: true,
                              filled: true,
                              fillColor: Theme.of(context).scaffoldBackgroundColor,
                            ),
                            onSubmitted: (_) => _appendQuickSlot(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isRangeMode ? theme.rangeColor : AppColors.warningYellow,
                          foregroundColor: AppColors.on(_isRangeMode ? theme.rangeColor : AppColors.warningYellow),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          minimumSize: const Size(0, 32),
                        ),
                        onPressed: _appendQuickSlot,
                        child: ThemeGradientMask(role: 'text', child: const Text('+ Add', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: TextField(
                      controller: _slotsCtrl,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      onChanged: (_) => setState(() => _error = null),
                      style: TextStyle(fontFamily: 'Consolas', fontSize: 12, color: AppColors.textPrimary, height: 1.45),
                      decoration: InputDecoration(
                        labelText: _isRangeMode
                            ? 'Ranges (e.g. 00:00:00 - 00:05:00)'
                            : 'Ending Timestamps (e.g. 00:15:00)',
                        alignLabelWithHint: true,
                        hintText: _isRangeMode
                            ? '00:00:00 - 00:05:00\n00:05:00 - 00:10:00\n00:10:00 - 00:15:00'
                            : '00:05:00\n00:10:00\n00:15:00',
                        hintStyle: TextStyle(color: AppColors.textMuted),
                        filled: true,
                        fillColor: Theme.of(context).scaffoldBackgroundColor,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 6),
                    ThemeGradientMask(role: 'error', child: Text(_error!, style: TextStyle(fontSize: 11, color: AppColors.errorRed))),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (_editingId != null)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _editingId = null;
                              _nameCtrl.clear();
                              _slotsCtrl.clear();
                              _error = null;
                            });
                          },
                          child: ThemeGradientMask(role: 'text', child: const Text('Cancel Edit')),
                        ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: theme.buttonColor, foregroundColor: AppColors.onAccent),
                        onPressed: _savePreset,
                        icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.save_outlined, size: 15)),
                        label: ThemeGradientMask(role: 'buttonText', child: Text(_editingId == null ? 'Save Timeline' : 'Update Timeline', style: const TextStyle(fontWeight: FontWeight.bold))),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Close'))),
      ],
    );
  }
}
