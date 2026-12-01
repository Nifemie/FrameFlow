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
