import 'dart:convert';

import '../models/text_overlay_item.dart';

/// Computes inspector-copy payloads from values that differ from the model's
/// defaults, and merges those values onto another compatible item.
class PropertyCopyService {
  static const Map<String, List<String>> _textFieldsBySection = {
    'Typography & Layout': [
      'fontFilePath',
      'fontFamily',
      'fontSize',
      'textColor',
      'textGradient',
      'hasShadow',
      'shadowColor',
      'shadowBlur',
      'shadowOffsetX',
      'shadowOffsetY',
      'hasOutline',
      'outlineColor',
      'outlineWidth',
      'isBold',
      'isItalic',
      'isUppercase',
      'isLowercase',
      'fontWeightValue',
      'textAlign',
      'letterSpacing',
      'wordSpacing',
      'lineHeight',
      'textOpacity',
    ],
    'Caption Style & Action Word': [
      'accentColor',
      'accentGradient',
      'accentOpacity',
      'accentFontFamily',
      'accentFontWeightValue',
      'accentIsItalic',
      'accentScale',
      'accentHasBackground',
      'accentBackgroundColor',
      'accentBackgroundGradient',
      'accentBackgroundOpacity',
      'accentBackgroundRadius',
      'accentBackgroundPaddingX',
      'accentBackgroundPaddingY',
      'accentAnimationType',
      'accentEasing',
      'accentAnimInMs',
      'accentAnimOutMs',
      'accentOverrideOutline',
      'accentHasOutline',
      'accentOutlineColor',
      'accentOutlineWidth',
      'accentOverrideShadow',
      'accentHasShadow',
      'accentShadowColor',
      'accentShadowBlur',
      'accentShadowOffsetX',
      'accentShadowOffsetY',
      'effectMode',
      'layoutMode',
      'lineGap',
      'emojiScaleMode',
      'emojiScale',
    ],
    'Background & Effects': [
      'hasBackground',
      'backgroundColor',
      'backgroundGradient',
      'backgroundOpacity',
      'backgroundRadius',
      'backgroundPaddingX',
      'backgroundPaddingY',
      'hasBackgroundBorder',
      'backgroundBorderColor',
      'backgroundBorderWidth',
      'hasGlow',
      'glowColor',
      'glowBlur',
    ],
    'Animation & Timing': [
      'positionX',
      'positionY',
      'scale',
      'rotation',
      'opacity',
      'animationType',
      'animationDurationMs',
      'animationOutDurationMs',
      'easing',
    ],
  };

  static Map<String, dynamic> changedTextFields(
    TextOverlayItem item,
    String section,
  ) {
    if (section == 'Word / Letter Overrides') {
      return item.spanStyles.isEmpty
          ? <String, dynamic>{}
          : <String, dynamic>{
              'spanStyles': item.spanStyles
                  .map((style) => style.toJson())
                  .toList(),
            };
    }
    final fields = _textFieldsBySection[section] ?? const <String>[];
    final current = item.toJson();
    final defaults = TextOverlayItem(
      id: '_default',
      text: '',
      startMs: 0,
    ).toJson();
    final result = <String, dynamic>{};
    for (final key in fields) {
      final value = current[key];
      final defaultValue = defaults[key];
      if (_canonical(value) != _canonical(defaultValue) &&
          current.containsKey(key)) {
        result[key] = value;
      }
    }
    return result;
  }

  static Map<String, dynamic> allChangedTextFields(TextOverlayItem item) {
    final result = <String, dynamic>{};
    for (final section in const [
      'Typography & Layout',
      'Caption Style & Action Word',
      'Background & Effects',
      'Animation & Timing',
      'Word / Letter Overrides',
    ]) {
      result.addAll(changedTextFields(item, section));
    }
    return result;
  }

  /// v30: a FULL settings / effects snapshot - every field's CURRENT value,
  /// not just what differs from the defaults ("apply settings/effects to all
  /// captions": a size or position set back to its default value must still
  /// propagate). Content, timing, identity and track placement stay out.
  static Map<String, dynamic> allTextFields(TextOverlayItem item) {
    final current = item.toJson();
    final result = <String, dynamic>{};
    for (final section in const [
      'Typography & Layout',
      'Caption Style & Action Word',
      'Background & Effects',
      'Animation & Timing',
    ]) {
      for (final key in _textFieldsBySection[section] ?? const <String>[]) {
        if (current.containsKey(key)) result[key] = current[key];
      }
    }
    if (item.spanStyles.isNotEmpty) {
      result['spanStyles'] =
          item.spanStyles.map((style) => style.toJson()).toList();
    }
    return result;
  }

  static TextOverlayItem applyTextFields(
    TextOverlayItem target,
    Map<String, dynamic> changedFields,
  ) {
    final json = Map<String, dynamic>.from(target.toJson())
      ..addAll(changedFields)
      // Content, timing, identity, and track placement belong to the target.
      ..['id'] = target.id
      ..['trackId'] = target.trackId
      ..['text'] = target.text
      ..['startMs'] = target.startMs
      ..['durationMs'] = target.durationMs
      ..['wordTimings'] = target.wordTimings.map((w) => w.toJson()).toList();
    if (!changedFields.containsKey('spanStyles')) {
      json['spanStyles'] = target.spanStyles.map((s) => s.toJson()).toList();
    }
    return TextOverlayItem.fromJson(json);
  }

  static String _canonical(Object? value) => jsonEncode(value);
}
