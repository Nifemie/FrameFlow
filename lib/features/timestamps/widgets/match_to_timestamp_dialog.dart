import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/time_parser.dart';
import '../../../models/image_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/offline_timestamp_service.dart';
import 'highlighted_search_text.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class MatchToTimestampDialog extends ConsumerStatefulWidget {
  final ImageItem item;

  const MatchToTimestampDialog({super.key, required this.item});

  @override
  ConsumerState<MatchToTimestampDialog> createState() => _MatchToTimestampDialogState();
}

class _MatchToTimestampDialogState extends ConsumerState<MatchToTimestampDialog> {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _currentMatchKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();
  bool _showSearch = false;
  String _searchQuery = '';

  late List<GeneratedTimestampRow> _rows;
  bool _useEndingOnly = true;
  int? _currentMatchIdx;

  @override
  void initState() {
    super.initState();
    final last = ref.read(lastGeneratedTimestampsProvider);
    if (last != null && last.rows.isNotEmpty) {
      _rows = last.rows;
      _useEndingOnly = last.formatMode != TimestampFormatMode.both;
    } else {
      _useEndingOnly = true;
      _rows = _buildFallbackRowsFromAudioCues();
    }

    // Highlight only the single best-matching timestamp row for this asset.
    int bestOverlap = -1;
    int? bestIdx;
    for (int i = 0; i < _rows.length; i++) {
      final slotStart = i == 0 ? 0 : _rows[i - 1].endMs;
      final slotEnd = _rows[i].endMs;
      final ovStart = slotStart > widget.item.startMs ? slotStart : widget.item.startMs;
      final ovEnd = slotEnd < widget.item.endMs ? slotEnd : widget.item.endMs;
      final overlap = ovEnd - ovStart;
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        bestIdx = i;
      }
    }
    if (bestOverlap <= 0 && _rows.isNotEmpty) {
      int bestDist = 1 << 30;
      for (int i = 0; i < _rows.length; i++) {
        final d = (_rows[i].endMs - widget.item.endMs).abs();
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
    }
    _currentMatchIdx = bestIdx;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _currentMatchKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.35,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  List<GeneratedTimestampRow> _buildFallbackRowsFromAudioCues() {
    final clips = ref.read(projectProvider).effectiveAudioClips;
    final cues = clips.expand((c) => c.wordCues).toList();
    if (cues.isEmpty) return const [];
    final transcript = cues.map((cue) => cue.text).join(' ');
    return OfflineTimestampService.sentenceRowsFromWordCues(
      scriptText: transcript,
      wordCues: cues,
    );
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  (int startMs, int endMs) _slotForRow(int idx) {
    if (_useEndingOnly) {
      final s = idx == 0 ? 0 : _rows[idx - 1].endMs;
      final e = _rows[idx].endMs > s + 200 ? _rows[idx].endMs : s + 200;
      return (s, e);
    }
    return (_rows[idx].startMs, _rows[idx].endMs);
  }

  String _displayTimestamp(int idx, GeneratedTimestampRow r) {
    if (_useEndingOnly) {
      return TimeParser.formatStandard(r.endMs);
    }
    return '${TimeParser.formatStandard(r.startMs)} - ${TimeParser.formatStandard(r.endMs)}';
  }

  Future<void> _onRowTapped(int rowIdx, GeneratedTimestampRow row) async {
    final theme = ref.read(themeProvider);
    final (slotStart, slotEnd) = _slotForRow(rowIdx);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.cardSurfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: ThemeGradientMask(role: 'text', child: Text(
          'Match "${widget.item.displayName}" to #${row.index}',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: theme.textColor),
        )),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.topPanelColor,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: theme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ThemeGradientMask(role: 'button', child: Text(
                    _displayTimestamp(rowIdx, row),
                    style: TextStyle(fontFamily: 'Consolas', fontSize: 11, fontWeight: FontWeight.bold, color: theme.buttonColor),
                  )),
                  const SizedBox(height: 3),
                  ThemeGradientMask(role: 'text', child: Text(row.text, style: TextStyle(fontSize: 12, color: theme.textColor))),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              dense: true,
              leading: ThemeGradientMask(role: 'button', child: Icon(Icons.swap_horiz, color: theme.buttonColor, size: 20)),
              title: ThemeGradientMask(role: 'text', child: Text('Switch Places', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: theme.textColor))),
              subtitle: ThemeGradientMask(role: 'secondaryText', child: Text(
                'Move this asset to #${row.index} and switch with any asset currently on that timestamp.',
                style: TextStyle(fontSize: 10.5, color: theme.secondaryTextColor),
              )),
              onTap: () => Navigator.pop(ctx, 'switch'),
            ),
            ListTile(
              dense: true,
              leading: ThemeGradientMask(role: 'range', child: Icon(Icons.playlist_play_rounded, color: theme.rangeColor, size: 20)),
              title: ThemeGradientMask(role: 'text', child: Text('Align All After', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: theme.textColor))),
              subtitle: ThemeGradientMask(role: 'secondaryText', child: Text(
                'Align this asset to #${row.index} and every following asset to the timestamps after it (excess assets pushed past audio).',
                style: TextStyle(fontSize: 10.5, color: theme.secondaryTextColor),
              )),
              onTap: () => Navigator.pop(ctx, 'align_after'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: ThemeGradientMask(role: 'secondaryText', child: Text('Cancel', style: TextStyle(color: theme.secondaryTextColor))),
          ),
        ],
      ),
    );

    if (action == null || !mounted) return;
    final notifier = ref.read(projectProvider.notifier);

    if (action == 'switch') {
      notifier.matchClipSwitchTimestamp(
        clipId: widget.item.id,
        targetStartMs: slotStart,
        targetEndMs: slotEnd,
      );
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Switched "${widget.item.displayName}" to #${row.index}'))),
      );
    } else if (action == 'align_after') {
      notifier.matchClipAlignAllAfter(
        clipId: widget.item.id,
        timestamps: [for (final r in _rows) (startMs: r.startMs, endMs: r.endMs)],
        startRowIndex: rowIdx,
        continuousEndingScope: _useEndingOnly,
      );
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Aligned "${widget.item.displayName}" and following assets from #${row.index}'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);

    return Dialog(
      backgroundColor: theme.cardSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Container(
        width: 680,
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ThemeGradientMask(role: 'button', child: Icon(Icons.vertical_align_center, size: 18, color: theme.buttonColor)),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ThemeGradientMask(role: 'text', child: Text(
                        'Match "${widget.item.displayName}" to Timestamp',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: theme.textColor),
                      )),
                      ThemeGradientMask(role: 'secondaryText', child: Text(
                        'Current: ${TimeParser.formatStandard(widget.item.startMs)} - ${TimeParser.formatStandard(widget.item.endMs)} • Highlighted row shows where this asset sits',
                        style: TextStyle(fontSize: 10.5, color: theme.secondaryTextColor),
                      )),
                    ],
                  ),
                ),
                if (_rows.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: theme.topPanelColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: theme.borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _scopeChip('Ending', true, theme),
                        _scopeChip('Start & End', false, theme),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Search timestamps or words',
                    icon: ThemeGradientMask(role: 'secondaryText', child: Icon(
                      Icons.search,
                      size: 18,
                      color: _showSearch || _searchQuery.isNotEmpty ? theme.buttonColor : theme.secondaryTextColor,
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
                ],
                IconButton(
                  icon: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.close, size: 18, color: theme.secondaryTextColor)),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            if (_showSearch) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 32,
                child: TextField(
                  controller: _searchCtrl,
                  autofocus: true,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: TextStyle(fontSize: 12, color: theme.textColor),
                  decoration: InputDecoration(
                    hintText: 'Search sentences, words, or timestamps...',
                    hintStyle: TextStyle(fontSize: 11, color: theme.secondaryTextColor),
                    prefixIcon: ThemeGradientMask(role: 'button', child: Icon(Icons.search, size: 15, color: theme.buttonColor)),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.clear, size: 14, color: theme.secondaryTextColor)),
                            onPressed: () => setState(() {
                              _searchCtrl.clear();
                              _searchQuery = '';
                            }),
                          )
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    filled: true,
                    fillColor: theme.topPanelColor,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_rows.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: ThemeGradientMask(role: 'secondaryText', child: Text(
                    'No generated timestamps found yet.\nRun "Generate Timestamps" or "Auto-Captions" first.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: theme.secondaryTextColor),
                  )),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: Container(
                  decoration: BoxDecoration(
                    color: theme.viewportColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: theme.borderColor),
                  ),
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      children: [
                        for (int i = 0; i < _rows.length; i++)
                          if (matchesTimestampSearch(_rows[i].text, _displayTimestamp(i, _rows[i]), _searchQuery))
                            _buildRowTile(i, _rows[i], theme),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: ThemeGradientMask(role: 'secondaryText', child: Text('Close', style: TextStyle(color: theme.secondaryTextColor))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scopeChip(String label, bool endingOnly, StudioThemeColors theme) {
    final active = _useEndingOnly == endingOnly;
    return InkWell(
      onTap: () => setState(() => _useEndingOnly = endingOnly),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? theme.buttonColor : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: ThemeGradientMask(role: 'secondaryText', child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active ? theme.buttonForegroundColor : theme.secondaryTextColor,
          ),
        )),
      ),
    );
  }

  Widget _buildRowTile(int idx, GeneratedTimestampRow row, StudioThemeColors theme) {
    final isCurrent = idx == _currentMatchIdx;
    final tsText = _displayTimestamp(idx, row);

    return Container(
      key: isCurrent ? _currentMatchKey : null,
      margin: const EdgeInsets.symmetric(vertical: 2.5),
      decoration: BoxDecoration(
        color: isCurrent ? theme.buttonColor.withValues(alpha: 0.20) : theme.cardSurfaceColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isCurrent ? theme.buttonColor : theme.borderColor,
          width: isCurrent ? 1.5 : 0.8,
        ),
      ),
      child: InkWell(
        onTap: () => _onRowTapped(idx, row),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: ThemeGradientMask(role: 'secondaryText', child: Text(
                  '#${row.index}',
                  style: TextStyle(
                    fontFamily: 'Consolas',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isCurrent ? theme.buttonColor : theme.secondaryTextColor,
                  ),
                )),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.topPanelColor,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: isCurrent ? theme.buttonColor.withValues(alpha: 0.6) : theme.borderColor),
                ),
                child: ThemeGradientMask(role: 'text', child: Text(
                  tsText,
                  style: TextStyle(
                    fontFamily: 'Consolas',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.textColor,
                  ),
                )),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: HighlightedSearchText(
                  text: row.text,
                  query: _searchQuery,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                    color: theme.textColor,
                  ),
                  highlightBackground: theme.buttonColor,
                  highlightForeground: theme.buttonForegroundColor,
                ),
              ),
              if (isCurrent) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.buttonColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: ThemeGradientMask(role: 'buttonText', child: Text(
                    'CURRENT',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: theme.buttonForegroundColor),
                  )),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
