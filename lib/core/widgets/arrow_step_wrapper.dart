import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/time_parser.dart';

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
