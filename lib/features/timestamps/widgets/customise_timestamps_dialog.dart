import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/audio_clip_item.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/offline_timestamp_service.dart';
import '../../../services/timestamp_customise_service.dart';
import 'highlighted_search_text.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class CustomiseTimestampsResult {
  final List<GeneratedTimestampRow> rows;
  final TimestampFormatMode formatMode;

  const CustomiseTimestampsResult({
    required this.rows,
    required this.formatMode,
  });
}

class CustomiseTimestampsDialog extends ConsumerStatefulWidget {
  final List<AudioWordCue> wordCues;
  final List<GeneratedTimestampRow>? initialRows;
  final TimestampFormatMode initialFormatMode;

  const CustomiseTimestampsDialog({
    super.key,
    required this.wordCues,
    this.initialRows,
    this.initialFormatMode = TimestampFormatMode.both,
  });

  @override
  ConsumerState<CustomiseTimestampsDialog> createState() => _CustomiseTimestampsDialogState();
}

class _CustomiseTimestampsDialogState extends ConsumerState<CustomiseTimestampsDialog> {
  late List<CustomTimestampLine> _lines;
  late TimestampFormatMode _formatMode;
  final TextEditingController _customCountCtrl = TextEditingController(text: '3');
  bool _showSearch = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _formatMode = widget.initialFormatMode == TimestampFormatMode.beginningOnly
        ? TimestampFormatMode.endingOnly
        : widget.initialFormatMode;
    _lines = TimestampCustomiseService.buildInitialLines(
      widget.wordCues,
      existingRows: widget.initialRows,
    );
  }

  @override
  void dispose() {
    _customCountCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _applyWordCountToAll(int count) {
    setState(() {
      _lines = TimestampCustomiseService.regroupByWordCount(_lines, count);
    });
  }

  void _applyPatternFromInput() {
    final tokens = RegExp(r'\d+')
        .allMatches(_customCountCtrl.text)
        .map((m) => int.tryParse(m.group(0)!))
        .whereType<int>()
        .where((n) => n > 0)
        .toList();
    if (tokens.isEmpty) return;
    setState(() {
      _lines = TimestampCustomiseService.regroupByPattern(_lines, tokens);
    });
  }

  void _promptSplitLineCustom(int lineIdx, int maxWords, StudioThemeColors theme) {
    final ctrl = TextEditingController(text: '${(maxWords / 2).ceil().clamp(1, maxWords - 1)}');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.cardSurfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: ThemeGradientMask(role: 'text', child: Text(
          'Words in Line #${lineIdx + 1}',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: theme.textColor),
        )),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ThemeGradientMask(role: 'secondaryText', child: Text(
              'Enter how many words to keep in Line #${lineIdx + 1} (1 to ${maxWords - 1}). Remaining words will form a new line below.',
              style: TextStyle(fontSize: 11, color: theme.secondaryTextColor),
            )),
            const SizedBox(height: 10),
            ArrowStepWrapper(
              controller: ctrl,
              minValue: 1,
              maxValue: (maxWords - 1).toDouble(),
              child: TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                style: TextStyle(fontSize: 13, color: theme.textColor),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: theme.topPanelColor,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) {
                  final n = int.tryParse(ctrl.text.trim());
                  Navigator.pop(ctx);
                  if (n != null && n >= 1 && n < maxWords) {
                    setState(() {
                      _lines = TimestampCustomiseService.splitLineAfterWord(_lines, lineIdx, n - 1);
                    });
                  }
                },
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: ThemeGradientMask(role: 'secondaryText', child: Text('Cancel', style: TextStyle(color: theme.secondaryTextColor))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.buttonColor,
              foregroundColor: theme.buttonForegroundColor,
            ),
            onPressed: () {
              final n = int.tryParse(ctrl.text.trim());
              Navigator.pop(ctx);
              if (n != null && n >= 1 && n < maxWords) {
                setState(() {
                  _lines = TimestampCustomiseService.splitLineAfterWord(_lines, lineIdx, n - 1);
                });
              }
            },
            child: ThemeGradientMask(role: 'text', child: const Text('Split Line')),
          ),
        ],
      ),
    );
  }

  void _resetLines() {
    setState(() {
      _lines = TimestampCustomiseService.buildInitialLines(
        widget.wordCues,
        existingRows: widget.initialRows,
      );
    });
  }

  void _copyAll() {
    final text = _lines.map((l) => l.formatTimestamp(_formatMode)).join('\n');
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Copied ${_lines.length} customised timestamps!'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);

    return Dialog(
      backgroundColor: theme.cardSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Container(
        width: 820,
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title bar
            Row(
              children: [
                ThemeGradientMask(role: 'button', child: Icon(Icons.tune_rounded, size: 19, color: theme.buttonColor)),
                const SizedBox(width: 8),
                Expanded(
                  child: ThemeGradientMask(role: 'text', child: Text(
                    'Customise Timestamps (${_lines.length} lines)',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: theme.textColor),
                  )),
                ),
                IconButton(
                  tooltip: 'Search words or timestamps',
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
                    hintText: 'Search words or timestamps...',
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
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: theme.borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: theme.buttonColor),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 4),
            ThemeGradientMask(role: 'secondaryText', child: Text(
              'Initial lines mirror the generated sentence table. Click a word to split there, drag onto a line to join it, or drag between lines to create a new line.',
              style: TextStyle(fontSize: 11, color: theme.secondaryTextColor),
            )),
            const SizedBox(height: 12),

            // Controls bar: End Time vs Range + Word Count presets
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // End vs Range toggle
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
                      _modeChip('End Time', TimestampFormatMode.endingOnly, theme),
                      _modeChip('Range (Start - End)', TimestampFormatMode.both, theme),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.textColor,
                    side: BorderSide(color: theme.borderColor),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: const Size(0, 30),
                  ),
                  onPressed: () => _applyWordCountToAll(3),
                  child: ThemeGradientMask(role: 'text', child: const Text('3 Words / Line', style: TextStyle(fontSize: 11))),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.textColor,
                    side: BorderSide(color: theme.borderColor),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: const Size(0, 30),
                  ),
                  onPressed: () => _applyWordCountToAll(4),
                  child: ThemeGradientMask(role: 'text', child: const Text('4 Words / Line', style: TextStyle(fontSize: 11))),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'Enter a single count (e.g. 5) or line-by-line pattern (e.g. 5, 3, 4)',
                      child: SizedBox(
                        width: 82,
                        height: 30,
                        child: TextField(
                          controller: _customCountCtrl,
                          keyboardType: TextInputType.text,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11.5, color: theme.textColor),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: '5, 3, 4',
                            hintStyle: TextStyle(fontSize: 10, color: theme.secondaryTextColor.withValues(alpha: 0.6)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                            filled: true,
                            fillColor: theme.topPanelColor,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(5),
                              borderSide: BorderSide(color: theme.borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(5),
                              borderSide: BorderSide(color: theme.buttonColor),
                            ),
                          ),
                          onSubmitted: (_) => _applyPatternFromInput(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.foregroundFor(theme.cardSurfaceColor),
                        side: BorderSide(color: theme.buttonColor.withValues(alpha: 0.7)),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                        minimumSize: const Size(0, 30),
                      ),
                      onPressed: _applyPatternFromInput,
                      child: ThemeGradientMask(role: 'text', child: const Text('Words / Line', style: TextStyle(fontSize: 11))),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: _resetLines,
                  icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.refresh, size: 14, color: theme.secondaryTextColor)),
                  label: ThemeGradientMask(role: 'buttonText', child: Text('Reset', style: TextStyle(fontSize: 11, color: theme.secondaryTextColor))),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Lines list with draggable word blocks
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: Container(
                decoration: BoxDecoration(
                  color: theme.viewportColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.borderColor),
                ),
                child: Builder(
                  builder: (context) {
                    final isSearching = _searchQuery.trim().isNotEmpty;
                    final filteredEntries = isSearching
                        ? [
                            for (int i = 0; i < _lines.length; i++)
                              if (matchesTimestampSearch(_lines[i].text, _lines[i].formatTimestamp(_formatMode), _searchQuery))
                                (lineIdx: i, line: _lines[i]),
                          ]
                        : null;

                    return ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(8),
                      itemCount: isSearching ? filteredEntries!.length : (_lines.length * 2 + 1),
                      itemBuilder: (ctx, slotIdx) {
                        if (!isSearching && slotIdx.isEven) {
                          final insertBeforeIdx = slotIdx ~/ 2;
                          return _buildBetweenLineDropZone(insertBeforeIdx, theme);
                        }
                        final lineIdx = isSearching ? filteredEntries![slotIdx].lineIdx : (slotIdx ~/ 2);
                        final line = isSearching ? filteredEntries![slotIdx].line : _lines[lineIdx];
                        final tsText = line.formatTimestamp(_formatMode);

                        return Padding(
                          padding: EdgeInsets.only(bottom: isSearching ? 8 : 0),
                          child: DragTarget<({int lineIdx, int wordIdx})>(
                      onWillAcceptWithDetails: (details) => details.data.lineIdx != lineIdx,
                      onAcceptWithDetails: (details) {
                        setState(() {
                          _lines = TimestampCustomiseService.moveWordToLine(
                            _lines,
                            fromLineIdx: details.data.lineIdx,
                            wordIdx: details.data.wordIdx,
                            toLineIdx: lineIdx,
                          );
                        });
                      },
                      builder: (context, candidateData, _) {
                        final isDropHover = candidateData.isNotEmpty;
                        return Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isDropHover
                                ? theme.buttonColor.withValues(alpha: 0.14)
                                : theme.cardSurfaceColor,
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: isDropHover ? theme.buttonColor : theme.borderColor,
                              width: isDropHover ? 1.5 : 1.0,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Line header: #index, live timestamp, per-line 3w/4w split chips
                              Row(
                                children: [
                                  ThemeGradientMask(role: 'button', child: Text(
                                    '#${lineIdx + 1}',
                                    style: TextStyle(
                                      fontFamily: 'Consolas',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: theme.buttonColor,
                                    ),
                                  )),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: theme.topPanelColor,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: theme.borderColor),
                                    ),
                                    child: ThemeGradientMask(role: 'text', child: Text(
                                      tsText,
                                      style: TextStyle(
                                        fontFamily: 'Consolas',
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: theme.textColor,
                                      ),
                                    )),
                                  ),
                                  const SizedBox(width: 4),
                                  Tooltip(
                                    message: 'Copy line timestamp',
                                    child: InkWell(
                                      onTap: () {
                                        Clipboard.setData(ClipboardData(text: tsText));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            duration: const Duration(milliseconds: 900),
                                            content: ThemeGradientMask(role: 'text', child: Text('Copied $tsText')),
                                          ),
                                        );
                                      },
                                      borderRadius: BorderRadius.circular(4),
                                      child: Padding(
                                        padding: const EdgeInsets.all(3),
                                        child: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.content_copy, size: 13, color: theme.secondaryTextColor)),
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  ThemeGradientMask(role: 'secondaryText', child: Text(
                                    '${line.words.length} word${line.words.length == 1 ? '' : 's'}',
                                    style: TextStyle(fontSize: 10, color: theme.secondaryTextColor),
                                  )),
                                  if (line.words.length > 3) ...[
                                    const SizedBox(width: 6),
                                    _splitChip('Split 3w', () {
                                      setState(() {
                                        _lines = TimestampCustomiseService.splitLineAfterWord(_lines, lineIdx, 2);
                                      });
                                    }, theme),
                                  ],
                                  if (line.words.length > 4) ...[
                                    const SizedBox(width: 4),
                                    _splitChip('Split 4w', () {
                                      setState(() {
                                        _lines = TimestampCustomiseService.splitLineAfterWord(_lines, lineIdx, 3);
                                      });
                                    }, theme),
                                  ],
                                  if (line.words.length > 1) ...[
                                    const SizedBox(width: 4),
                                    _splitChip('Split N...', () => _promptSplitLineCustom(lineIdx, line.words.length, theme), theme),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              SelectableText(
                                line.text,
                                style: TextStyle(fontSize: 12, color: theme.textColor),
                              ),
                              const SizedBox(height: 7),
                              // Draggable & clickable word blocks
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (int wordIdx = 0; wordIdx < line.words.length; wordIdx++)
                                    _buildWordBlock(lineIdx, wordIdx, line.words[wordIdx], line.words.length, theme),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),

            const SizedBox(height: 14),
            Row(
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.textColor,
                    side: BorderSide(color: theme.borderColor),
                  ),
                  onPressed: _copyAll,
                  icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.copy, size: 14, color: theme.buttonColor)),
                  label: ThemeGradientMask(role: 'buttonText', child: const Text('Copy Timestamps', style: TextStyle(fontSize: 11.5))),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: ThemeGradientMask(role: 'secondaryText', child: Text('Cancel', style: TextStyle(color: theme.secondaryTextColor))),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.buttonColor,
                    foregroundColor: theme.buttonForegroundColor,
                  ),
                  onPressed: () {
                    Navigator.of(context).pop(
                      CustomiseTimestampsResult(
                        rows: TimestampCustomiseService.toGeneratedRows(_lines),
                        formatMode: _formatMode,
                      ),
                    );
                  },
                  icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.check, size: 15)),
                  label: ThemeGradientMask(role: 'buttonText', child: const Text('Apply to Table', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5))),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWordBlock(
    int lineIdx,
    int wordIdx,
    AudioWordCue word,
    int lineWordCount,
    StudioThemeColors theme,
  ) {
    final canSplitAfter = wordIdx < lineWordCount - 1;
    final payload = (lineIdx: lineIdx, wordIdx: wordIdx);
    final qTerms = _searchQuery
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final isMatch = qTerms.isNotEmpty &&
        qTerms.any((t) => word.text.toLowerCase().contains(t));

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: isMatch ? theme.buttonColor.withValues(alpha: 0.28) : theme.topPanelColor,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: isMatch ? theme.buttonColor : theme.borderColor,
          width: isMatch ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.drag_indicator, size: 12, color: isMatch ? theme.buttonColor : theme.secondaryTextColor)),
          const SizedBox(width: 3),
          HighlightedSearchText(
            text: word.text,
            query: _searchQuery,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isMatch ? FontWeight.bold : FontWeight.w500,
              color: theme.textColor,
            ),
            highlightBackground: theme.buttonColor,
            highlightForeground: theme.buttonForegroundColor,
          ),
        ],
      ),
    );

    return Draggable<({int lineIdx, int wordIdx})>(
      data: payload,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: theme.buttonColor,
            borderRadius: BorderRadius.circular(5),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 2))],
          ),
          child: ThemeGradientMask(role: 'buttonText', child: Text(
            word.text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: theme.buttonForegroundColor,
            ),
          )),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: chip),
      child: Tooltip(
        message: canSplitAfter
            ? 'Click to end line at "${word.text}", or drag to another line'
            : 'Drag to move "${word.text}" to another line',
        child: InkWell(
          onTap: canSplitAfter
              ? () {
                  setState(() {
                    _lines = TimestampCustomiseService.splitLineAfterWord(_lines, lineIdx, wordIdx);
                  });
                }
              : null,
          borderRadius: BorderRadius.circular(5),
          child: chip,
        ),
      ),
    );
  }

  Widget _modeChip(String label, TimestampFormatMode mode, StudioThemeColors theme) {
    final active = _formatMode == mode;
    return InkWell(
      onTap: () => setState(() => _formatMode = mode),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: active ? theme.buttonColor : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: ThemeGradientMask(role: 'secondaryText', child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active ? theme.buttonForegroundColor : theme.secondaryTextColor,
          ),
        )),
      ),
    );
  }

  Widget _buildBetweenLineDropZone(int insertBeforeIdx, StudioThemeColors theme) {
    return DragTarget<({int lineIdx, int wordIdx})>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) {
        setState(() {
          _lines = TimestampCustomiseService.insertWordAsNewLine(
            _lines,
            fromLineIdx: details.data.lineIdx,
            wordIdx: details.data.wordIdx,
            insertBeforeLineIdx: insertBeforeIdx,
          );
        });
      },
      builder: (context, candidateData, _) {
        final hovered = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: hovered ? 28 : 10,
          margin: const EdgeInsets.symmetric(vertical: 1),
          decoration: hovered
              ? BoxDecoration(
                  color: theme.buttonColor.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: theme.buttonColor, width: 1.4),
                )
              : null,
          child: hovered
              ? Center(
                  child: ThemeGradientMask(role: 'button', child: Text(
                    '+ Drop here to create new line',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: theme.buttonColor,
                    ),
                  )),
                )
              : null,
        );
      },
    );
  }

  Widget _splitChip(String label, VoidCallback onTap, StudioThemeColors theme) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
        decoration: BoxDecoration(
          color: theme.buttonColor.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: theme.buttonColor.withValues(alpha: 0.6), width: 0.8),
        ),
        child: ThemeGradientMask(role: 'button', child: Text(
          label,
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: theme.buttonColor),
        )),
      ),
    );
  }
}
