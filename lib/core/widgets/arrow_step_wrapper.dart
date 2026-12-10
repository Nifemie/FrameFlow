import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/time_parser.dart';
import '../theme/app_theme.dart';
import 'theme_gradient_mask.dart';

/// Wraps any numeric or timestamp [TextField] so pressing Arrow Up / Arrow Down
/// increments or decrements its value by 1 (or 10 when holding Shift).
/// For timestamps, 1 step = 1 second (10s with Shift).
class ArrowStepWrapper extends StatelessWidget {
  final TextEditingController controller;
  final bool isTimestamp;
  final bool isDecimal;
  final int decimalPlaces;
  final double stepUnit;
  final double? minValue;
  final double? maxValue;
  final ValueChanged<String>? onStepApplied;
  final Widget child;

  const ArrowStepWrapper({
    super.key,
    required this.controller,
    required this.child,
    this.isTimestamp = false,
    this.isDecimal = false,
    this.decimalPlaces = 1,
    this.stepUnit = 1.0,
    this.minValue,
    this.maxValue,
    this.onStepApplied,
  });

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final isUp = event.logicalKey == LogicalKeyboardKey.arrowUp;
    final isDown = event.logicalKey == LogicalKeyboardKey.arrowDown;
    if (!isUp && !isDown) return KeyEventResult.ignored;

    final dir = isUp ? 1 : -1;
    final mult = HardwareKeyboard.instance.isShiftPressed ? 10 : 1;

    if (isTimestamp) {
      final curMs = TimeParser.parseToMs(controller.text) ?? 0;
      final minMs = (minValue ?? 0).round();
      final maxMs = (maxValue ?? 36000000).round();
      final nextMs = (curMs + dir * mult * 1000).clamp(minMs, maxMs);
      final formatted = TimeParser.formatStandard(nextMs);
      controller.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
      onStepApplied?.call(formatted);
      return KeyEventResult.handled;
    }

    final curVal = double.tryParse(controller.text.trim()) ?? 0.0;
    double nextVal = curVal + dir * mult * stepUnit;
    if (minValue != null && nextVal < minValue!) nextVal = minValue!;
    if (maxValue != null && nextVal > maxValue!) nextVal = maxValue!;

    final formatted = isDecimal
        ? nextVal.toStringAsFixed(decimalPlaces)
        : nextVal.round().toString();
    controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    onStepApplied?.call(formatted);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: _handleKey,
      child: child,
    );
  }
}

/// A [Slider] that supports Arrow Up / Arrow Down to increase or decrease
/// [value] by [stepUnit] (1 by default for integer-scale sliders, or 10x when
/// holding Shift). Clicking or dragging the slider focuses it for arrow keys.
class ArrowStepSlider extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final double? stepUnit;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;
  final Color? activeColor;
  final Color? inactiveColor;
  final String? label;

  const ArrowStepSlider({
    super.key,
    required this.value,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.stepUnit,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
    this.activeColor,
    this.inactiveColor,
    this.label,
  });

  /// Computes the next slider value for a given [direction] (`+1` or `-1`)
  /// and [shiftPressed] (`10x` multiplier when `true`).
  static double computeSteppedValue({
    required double value,
    required double min,
    required double max,
    int? divisions,
    double? stepUnit,
    required int direction,
    required bool shiftPressed,
  }) {
    final span = (max - min).abs();
    final baseStep = stepUnit ??
        (span > 5.0
            ? 1.0
            : (divisions != null && divisions > 0 ? span / divisions : 0.01));
    final mult = shiftPressed ? 10.0 : 1.0;
    final next = (value + direction * mult * baseStep).clamp(min, max);
    return next.toDouble();
  }

  @override
  State<ArrowStepSlider> createState() => _ArrowStepSliderState();
}

class _ArrowStepSliderState extends State<ArrowStepSlider> {
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (widget.onChanged == null) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final isUp = event.logicalKey == LogicalKeyboardKey.arrowUp;
    final isDown = event.logicalKey == LogicalKeyboardKey.arrowDown;
    if (!isUp && !isDown) return KeyEventResult.ignored;

    final next = ArrowStepSlider.computeSteppedValue(
      value: widget.value,
      min: widget.min,
      max: widget.max,
      divisions: widget.divisions,
      stepUnit: widget.stepUnit,
      direction: isUp ? 1 : -1,
      shiftPressed: HardwareKeyboard.instance.isShiftPressed,
    );
    widget.onChanged!(next);
    widget.onChangeEnd?.call(next);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _handleKey,
      child: Listener(
        onPointerDown: (_) {
          if (!_focusNode.hasFocus) {
            _focusNode.requestFocus();
          }
        },
        child: Slider(
          value: widget.value.clamp(widget.min, widget.max),
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          activeColor: widget.activeColor,
          inactiveColor: widget.inactiveColor,
          label: widget.label,
          onChanged: widget.onChanged,
          onChangeStart: (v) {
            if (!_focusNode.hasFocus) _focusNode.requestFocus();
            widget.onChangeStart?.call(v);
          },
          onChangeEnd: widget.onChangeEnd,
        ),
      ),
    );
  }
}

/// Clickable numeric readout for slider rows. Clicking turns it into an inline
/// numeric input supporting custom typing and Arrow Up / Arrow Down stepping.
class SliderNumericInput extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final String display;
  final Color accent;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeStart;
  final ValueChanged<double>? onChangeEnd;

  const SliderNumericInput({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    required this.accent,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
  });

  @override
  State<SliderNumericInput> createState() => _SliderNumericInputState();
}

class _SliderNumericInputState extends State<SliderNumericInput> {
  bool _editing = false;
  bool _hovered = false;
  late final TextEditingController _ctrl = TextEditingController();
  late final FocusNode _focusNode = FocusNode();

  double get _displayScale {
    if (widget.display.endsWith('%') && widget.max <= 5.0) return 100.0;
    if (widget.display.endsWith('s') &&
        !widget.display.endsWith('ms') &&
        widget.max >= 100) {
      return 0.001;
    }
    return 1.0;
  }

  int get _decimalPlaces {
    final d = widget.display;
    final dotIdx = d.indexOf('.');
    if (dotIdx != -1) {
      int count = 0;
      for (int i = dotIdx + 1; i < d.length; i++) {
        final code = d.codeUnitAt(i);
        if (code >= 48 && code <= 57) {
          count++;
        } else {
          break;
        }
      }
      if (count > 0) return count;
    }
    if (_displayScale == 0.001) return 2;
    return 0;
  }

  double get _stepUnit {
    final decimals = _decimalPlaces;
    if (decimals >= 2) return 0.05;
    if (decimals == 1) return 0.5;
    return 1.0;
  }

  String _formatDisplayNumber(double rawValue) {
    final scaled = rawValue.clamp(widget.min, widget.max) * _displayScale;
    final decimals = _decimalPlaces;
    return decimals > 0
        ? scaled.toStringAsFixed(decimals)
        : scaled.round().toString();
  }

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus && _editing) {
        _commitAndClose();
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
    final text = _formatDisplayNumber(widget.value);
    _ctrl.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _applyText(String text, {bool recordEnd = false}) {
    final cleaned = text.trim().replaceAll(RegExp(r'[^0-9.\-]'), '');
    final parsed = double.tryParse(cleaned);
    if (parsed == null) return;
    final raw = (parsed / _displayScale).clamp(widget.min, widget.max);
    if (recordEnd) {
      widget.onChangeStart?.call(widget.value);
    }
    widget.onChanged(raw);
    if (recordEnd) {
      widget.onChangeEnd?.call(raw);
    }
  }

  void _commitAndClose() {
    _applyText(_ctrl.text, recordEnd: true);
    if (mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_editing) {
      final decimals = _decimalPlaces;
      return SizedBox(
        width: 52,
        height: 22,
        child: Focus(
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.escape) {
              setState(() => _editing = false);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: ArrowStepWrapper(
            controller: _ctrl,
            isDecimal: decimals > 0,
            decimalPlaces: decimals,
            stepUnit: _stepUnit,
            minValue: widget.min * _displayScale,
            maxValue: widget.max * _displayScale,
            onStepApplied: (txt) => _applyText(txt, recordEnd: false),
            child: TextField(
              controller: _ctrl,
              focusNode: _focusNode,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: 'Consolas',
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Theme.of(context).cardColor,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 4,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: widget.accent, width: 1.2),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(color: widget.accent, width: 1.4),
                ),
              ),
              onSubmitted: (_) => _commitAndClose(),
            ),
          ),
        ),
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: _startEditing,
        child: Tooltip(
          message: 'Click to type or use ↑/↓ arrows',
          waitDuration: const Duration(milliseconds: 500),
          child: Container(
            width: 52,
            height: 22,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              color: _hovered
                  ? widget.accent.withValues(alpha: 0.14)
                  : Theme.of(context).cardColor.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: _hovered
                    ? widget.accent.withValues(alpha: 0.7)
                    : Theme.of(context).dividerColor.withValues(alpha: 0.7),
              ),
            ),
            child: ThemeGradientMask(role: 'text', child: Text(
              widget.display,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: 'Consolas',
                fontSize: 10,
                color: _hovered ? AppColors.textPrimary : AppColors.textPrimary.withValues(alpha: 0.7),
              ),
            )),
          ),
        ),
      ),
    );
  }
}
