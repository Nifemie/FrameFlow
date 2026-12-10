import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/playback_controller.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class TimecodeDisplay extends ConsumerStatefulWidget {
  final int currentMs;
  final int totalMs;

  const TimecodeDisplay({
    super.key,
    required this.currentMs,
    required this.totalMs,
  });

  @override
  ConsumerState<TimecodeDisplay> createState() => _TimecodeDisplayState();
}

class _TimecodeDisplayState extends ConsumerState<TimecodeDisplay> {
  bool _isEditing = false;
  late final TextEditingController _ctrl = TextEditingController();
  late final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus && _isEditing) {
        _commitEdit();
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startEditing() {
    final text = TimeParser.formatDetailed(widget.currentMs);
    _ctrl.text = text;
    _ctrl.selection = TextSelection(baseOffset: 0, extentOffset: text.length);
    setState(() => _isEditing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _seekFromText(String text) {
    final parsed = TimeParser.parseToMs(text);
    if (parsed != null) {
      final maxMs = widget.totalMs > 0 ? widget.totalMs : parsed;
      final clamped = parsed.clamp(0, maxMs);
      ref.read(playbackControllerProvider).seek(clamped, syncAudioImmediately: true);
    }
  }

  void _commitEdit() {
    _seekFromText(_ctrl.text);
    setState(() => _isEditing = false);
  }

  void _cancelEdit() {
    setState(() => _isEditing = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.timelineColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _isEditing ? theme.playheadColor : theme.borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isEditing)
            SizedBox(
              width: 82,
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): _cancelEdit,
                },
                child: ArrowStepWrapper(
                  controller: _ctrl,
                  isTimestamp: true,
                  minValue: 0,
                  maxValue: widget.totalMs > 0 ? widget.totalMs.toDouble() : null,
                  onStepApplied: _seekFromText,
                  child: TextField(
                    controller: _ctrl,
                    focusNode: _focusNode,
                    autofocus: true,
                    style: TextStyle(
                      fontFamily: 'Consolas',
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: theme.playheadColor,
                      letterSpacing: 0.5,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                    ),
                    onSubmitted: (_) => _commitEdit(),
                  ),
                ),
              ),
            )
          else
            Tooltip(
              message: 'Click to jump to a specific time',
              child: InkWell(
                onTap: _startEditing,
                borderRadius: BorderRadius.circular(2),
                child: Text(
                  TimeParser.formatDetailed(widget.currentMs),
                  style: TextStyle(
                    fontFamily: 'Consolas',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: theme.playheadColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ThemeGradientMask(role: 'secondaryText', child: Text(
            ' / ',
            style: TextStyle(color: theme.secondaryTextColor, fontSize: 12),
          )),
          ThemeGradientMask(role: 'secondaryText', child: Text(
            TimeParser.formatDetailed(widget.totalMs),
            style: TextStyle(
              fontFamily: 'Consolas',
              fontSize: 12,
              color: theme.secondaryTextColor,
              letterSpacing: 0.5,
            ),
          )),
        ],
      ),
    );
  }
}
