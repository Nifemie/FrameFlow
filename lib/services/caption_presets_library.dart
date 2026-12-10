import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/audio_clip_item.dart';
import '../models/keyframe_item.dart';
import '../models/text_overlay_item.dart';
import '../models/gradient_spec.dart';

@immutable
class CaptionPreset {
  final String id;
  final String name;
  final String category;
  final String fontFamily;
  final double fontSize;
  final int fontWeightValue;
  final bool isItalic;
  final bool uppercase;
  final bool lowercase;
  final double letterSpacing;
  final double wordSpacing;
  final double lineHeight;
  final TextAlign textAlign;
  final Color textColor;
  final GradientSpec? textGradient;
  final double textOpacity;
  final Color accentColor;
  final GradientSpec? accentGradient;
  final double accentOpacity;
  final String? accentFontFamily;
  final int? accentFontWeightValue;
  final bool? accentIsItalic;
  final double accentScale;
  final bool accentHasBackground;
  final Color accentBackgroundColor;
  final GradientSpec? accentBackgroundGradient;
  final double accentBackgroundOpacity;
  final double accentBackgroundRadius;
  final double accentBackgroundPaddingX;
  final double accentBackgroundPaddingY;
  final TextAnimationType accentAnimationType;
  final KeyframeEasing accentEasing;
  final int accentAnimInMs;
  final int accentAnimOutMs;
  final bool accentOverrideOutline;
  final bool accentHasOutline;
  final Color accentOutlineColor;
  final double accentOutlineWidth;
  final bool accentOverrideShadow;
  final bool accentHasShadow;
  final Color accentShadowColor;
  final double accentShadowBlur;
  final double accentShadowOffsetX;
  final double accentShadowOffsetY;
  final bool hasOutline;
  final Color outlineColor;
  final double outlineWidth;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowOffsetX;
  final double shadowOffsetY;
  final bool hasGlow;
  final Color glowColor;
  final double glowBlur;
  final bool hasBackground;
  final Color backgroundColor;
  final GradientSpec? backgroundGradient;
  final double backgroundOpacity;
  final double backgroundRadius;
  final double backgroundPaddingX;
  final double backgroundPaddingY;
  final bool hasBackgroundBorder;
  final Color backgroundBorderColor;
  final double backgroundBorderWidth;
  final CaptionEffectMode effectMode;
  final CaptionLayoutMode layoutMode;
  final double lineGap;
  final EmojiScaleMode emojiScaleMode;
  final double emojiScale;
  final double positionX;
  final double positionY;
  final double scale;
  final TextAnimationType animationType;
  final KeyframeEasing easing;
  final int animInMs;
  final int animOutMs;
  final int wordsPerCaption;

  const CaptionPreset({
    required this.id,
    required this.name,
    required this.category,
    this.fontFamily = 'Roboto',
    this.fontSize = 38.0,
    this.fontWeightValue = 700,
    this.isItalic = false,
    this.uppercase = false,
    this.lowercase = false,
    this.letterSpacing = 0.0,
    this.wordSpacing = 8.0,
    this.lineHeight = 1.2,
    this.textAlign = TextAlign.center,
    this.textColor = Colors.white,
    this.textGradient,
    this.textOpacity = 1.0,
    this.accentColor = const Color(0xFFFACC15),
    this.accentGradient,
    this.accentOpacity = 1.0,
    this.accentFontFamily,
    this.accentFontWeightValue,
    this.accentIsItalic,
    this.accentScale = 1.0,
    this.accentHasBackground = false,
    this.accentBackgroundColor = const Color(0xFF6366F1),
    this.accentBackgroundGradient,
    this.accentBackgroundOpacity = 0.9,
    this.accentBackgroundRadius = 6.0,
    this.accentBackgroundPaddingX = 6.0,
    this.accentBackgroundPaddingY = 2.0,
    this.accentAnimationType = TextAnimationType.none,
    this.accentEasing = KeyframeEasing.easeOutBack,
    this.accentAnimInMs = 140,
    this.accentAnimOutMs = 120,
    this.accentOverrideOutline = false,
    this.accentHasOutline = true,
    this.accentOutlineColor = Colors.black,
    this.accentOutlineWidth = 3.0,
    this.accentOverrideShadow = false,
    this.accentHasShadow = true,
    this.accentShadowColor = Colors.black87,
    this.accentShadowBlur = 6.0,
    this.accentShadowOffsetX = 2.0,
    this.accentShadowOffsetY = 2.0,
    this.hasOutline = false,
    this.outlineColor = Colors.black,
    this.outlineWidth = 2.5,
    this.hasShadow = true,
    this.shadowColor = Colors.black87,
    this.shadowBlur = 6.0,
    this.shadowOffsetX = 2.0,
    this.shadowOffsetY = 2.0,
    this.hasGlow = false,
    this.glowColor = const Color(0xFF22D3EE),
    this.glowBlur = 14.0,
    this.hasBackground = false,
    this.backgroundColor = Colors.black,
    this.backgroundGradient,
    this.backgroundOpacity = 0.78,
    this.backgroundRadius = 8.0,
    this.backgroundPaddingX = 14.0,
    this.backgroundPaddingY = 8.0,
    this.hasBackgroundBorder = false,
    this.backgroundBorderColor = const Color(0x66FFFFFF),
    this.backgroundBorderWidth = 1.2,
    this.effectMode = CaptionEffectMode.none,
    this.layoutMode = CaptionLayoutMode.singleLine,
    this.lineGap = 6.0,
    this.emojiScaleMode = EmojiScaleMode.withSentence,
    this.emojiScale = 1.0,
    this.positionX = 0.0,
    this.positionY = 0.68,
    this.scale = 1.0,
    this.animationType = TextAnimationType.fadeIn,
    this.easing = KeyframeEasing.easeOut,
    this.animInMs = 200,
    this.animOutMs = 160,
    this.wordsPerCaption = 4,
  });

  TextOverlayItem toTextOverlay({
    required String id,
    required String text,
    required int startMs,
    required int durationMs,
    List<AudioWordCue> wordTimings = const [],
  }) {
    final formatted = uppercase
        ? text.toUpperCase()
        : (lowercase ? text.toLowerCase() : text);
    return TextOverlayItem(
      id: id,
      text: formatted,
      startMs: startMs,
      durationMs: durationMs.clamp(180, 600000),
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeightValue: fontWeightValue,
      isBold: fontWeightValue >= 600,
      isItalic: isItalic,
      isUppercase: uppercase,
      isLowercase: lowercase,
      letterSpacing: letterSpacing,
      wordSpacing: wordSpacing,
      lineHeight: lineHeight,
      textAlign: textAlign,
      textColor: textColor,
      textGradient: textGradient,
      textOpacity: textOpacity,
      accentColor: accentColor,
      accentGradient: accentGradient,
      accentOpacity: accentOpacity,
      accentFontFamily: accentFontFamily,
      accentFontWeightValue: accentFontWeightValue,
      accentIsItalic: accentIsItalic,
      accentScale: accentScale,
      accentHasBackground: accentHasBackground,
      accentBackgroundColor: accentBackgroundColor,
      accentBackgroundGradient: accentBackgroundGradient,
      accentBackgroundOpacity: accentBackgroundOpacity,
      accentBackgroundRadius: accentBackgroundRadius,
      accentBackgroundPaddingX: accentBackgroundPaddingX,
      accentBackgroundPaddingY: accentBackgroundPaddingY,
      accentAnimationType: accentAnimationType,
      accentEasing: accentEasing,
      accentAnimInMs: accentAnimInMs,
      accentAnimOutMs: accentAnimOutMs,
      accentOverrideOutline: accentOverrideOutline,
      accentHasOutline: accentHasOutline,
      accentOutlineColor: accentOutlineColor,
      accentOutlineWidth: accentOutlineWidth,
      accentOverrideShadow: accentOverrideShadow,
      accentHasShadow: accentHasShadow,
      accentShadowColor: accentShadowColor,
      accentShadowBlur: accentShadowBlur,
      accentShadowOffsetX: accentShadowOffsetX,
      accentShadowOffsetY: accentShadowOffsetY,
      hasOutline: hasOutline,
      outlineColor: outlineColor,
      outlineWidth: outlineWidth,
      hasShadow: hasShadow,
      shadowColor: shadowColor,
      shadowBlur: shadowBlur,
      shadowOffsetX: shadowOffsetX,
      shadowOffsetY: shadowOffsetY,
      hasGlow: hasGlow,
      glowColor: glowColor,
      glowBlur: glowBlur,
      hasBackground: hasBackground,
      backgroundColor: backgroundColor,
      backgroundGradient: backgroundGradient,
      backgroundOpacity: backgroundOpacity,
      backgroundRadius: backgroundRadius,
      backgroundPaddingX: backgroundPaddingX,
      backgroundPaddingY: backgroundPaddingY,
      hasBackgroundBorder: hasBackgroundBorder,
      backgroundBorderColor: backgroundBorderColor,
      backgroundBorderWidth: backgroundBorderWidth,
      effectMode: effectMode,
      layoutMode: layoutMode,
      lineGap: lineGap,
      emojiScaleMode: emojiScaleMode,
      emojiScale: emojiScale,
      wordTimings: wordTimings,
      positionX: positionX,
      positionY: positionY,
      scale: scale,
      animationType: animationType,
      easing: easing,
      animationDurationMs: animInMs,
      animationOutDurationMs: animOutMs,
    );
  }

  /// Applies this preset's visual, typography, effect, and animation style
  /// onto an existing [TextOverlayItem], preserving its timing and word cues.
  TextOverlayItem applyStyleTo(TextOverlayItem existing) {
    final formatted = uppercase
        ? existing.text.toUpperCase()
        : (lowercase ? existing.text.toLowerCase() : existing.text);
    return existing.copyWith(
      text: formatted,
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeightValue: fontWeightValue,
      isBold: fontWeightValue >= 600,
      isItalic: isItalic,
      isUppercase: uppercase,
      isLowercase: lowercase,
      letterSpacing: letterSpacing,
      lineHeight: lineHeight,
      textAlign: textAlign,
      textColor: textColor,
      textGradient: textGradient,
      clearTextGradient: textGradient == null,
      accentColor: accentColor,
      accentGradient: accentGradient,
      clearAccentGradient: accentGradient == null,
      accentFontFamily: accentFontFamily,
      clearAccentFont: accentFontFamily == null,
      accentFontWeightValue: accentFontWeightValue,
      accentIsItalic: accentIsItalic,
      accentScale: accentScale,
      accentHasBackground: accentHasBackground,
      accentBackgroundColor: accentBackgroundColor,
      accentBackgroundGradient: accentBackgroundGradient,
      clearAccentBackgroundGradient: accentBackgroundGradient == null,
      accentBackgroundOpacity: accentBackgroundOpacity,
      accentBackgroundRadius: accentBackgroundRadius,
      accentBackgroundPaddingX: accentBackgroundPaddingX,
      accentBackgroundPaddingY: accentBackgroundPaddingY,
      hasOutline: hasOutline,
      outlineColor: outlineColor,
      outlineWidth: outlineWidth,
      hasShadow: hasShadow,
      shadowColor: shadowColor,
      shadowBlur: shadowBlur,
      shadowOffsetX: shadowOffsetX,
      shadowOffsetY: shadowOffsetY,
      hasGlow: hasGlow,
      glowColor: glowColor,
      glowBlur: glowBlur,
      hasBackground: hasBackground,
      backgroundColor: backgroundColor,
      backgroundGradient: backgroundGradient,
      clearBackgroundGradient: backgroundGradient == null,
      backgroundOpacity: backgroundOpacity,
      backgroundRadius: backgroundRadius,
      backgroundPaddingX: backgroundPaddingX,
      backgroundPaddingY: backgroundPaddingY,
      hasBackgroundBorder: hasBackgroundBorder,
      backgroundBorderColor: backgroundBorderColor,
      backgroundBorderWidth: backgroundBorderWidth,
      effectMode: effectMode,
      layoutMode: layoutMode,
      lineGap: lineGap,
      emojiScaleMode: emojiScaleMode,
      emojiScale: emojiScale,
      positionX: positionX,
      positionY: positionY,
      scale: scale,
      animationType: animationType,
      easing: easing,
      animationDurationMs: animInMs,
      animationOutDurationMs: animOutMs,
    );
  }

  static const String shareCodePrefix = 'FFSTYLE1:';
  static const String shareFormatName = 'frameflow_caption_style';
  static const int shareFormatVersion = 1;

  Map<String, dynamic> toShareEnvelope() => {
        'format': shareFormatName,
        'version': shareFormatVersion,
        'preset': toJson(),
      };

  String toShareFileJson() => const JsonEncoder.withIndent('  ').convert(toShareEnvelope());

  String toShareCode() {
    final jsonBytes = utf8.encode(jsonEncode(toShareEnvelope()));
    return '$shareCodePrefix${base64Url.encode(jsonBytes)}';
  }

  static CaptionPreset fromShareInput(String raw, {String? overrideName}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Caption style data is empty.');
    }

    String jsonText;
    if (trimmed.startsWith(shareCodePrefix)) {
      final encoded = trimmed.substring(shareCodePrefix.length).trim();
      final padded = encoded.padRight((encoded.length + 3) ~/ 4 * 4, '=');
      try {
        jsonText = utf8.decode(base64Url.decode(padded));
      } catch (_) {
        throw const FormatException('Invalid FrameFlow caption style share code.');
      }
    } else {
      jsonText = trimmed;
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      throw const FormatException('Caption style is not valid JSON or share code.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid caption style structure.');
    }

    final Map<String, dynamic> presetMap;
    if (decoded['preset'] is Map<String, dynamic>) {
      presetMap = Map<String, dynamic>.from(decoded['preset'] as Map<String, dynamic>);
    } else {
      presetMap = Map<String, dynamic>.from(decoded);
    }

    if (presetMap['name'] == null && presetMap['fontFamily'] == null) {
      throw const FormatException('Missing caption style fields.');
    }

    final rawName = (overrideName ?? presetMap['name'] as String? ?? '').trim();
    presetMap['name'] = rawName.isEmpty ? 'Imported Caption Style' : rawName;
    presetMap['id'] = (presetMap['id'] as String?)?.trim().isNotEmpty == true
        ? presetMap['id']
        : 'custom_${DateTime.now().microsecondsSinceEpoch}';
    presetMap['category'] = CaptionPresetsLibrary.customCategory;
    return CaptionPreset.fromJson(presetMap);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'fontFamily': fontFamily,
        'fontSize': fontSize,
        'fontWeightValue': fontWeightValue,
        'isItalic': isItalic,
        'uppercase': uppercase,
        'lowercase': lowercase,
        'letterSpacing': letterSpacing,
        'wordSpacing': wordSpacing,
        'lineHeight': lineHeight,
        'textAlign': textAlign.name,
        'textColor': textColor.toARGB32(),
        if (textGradient != null) 'textGradient': textGradient!.toJson(),
        'textOpacity': textOpacity,
        'accentColor': accentColor.toARGB32(),
        if (accentGradient != null) 'accentGradient': accentGradient!.toJson(),
        'accentOpacity': accentOpacity,
        if (accentFontFamily != null) 'accentFontFamily': accentFontFamily,
        if (accentFontWeightValue != null) 'accentFontWeightValue': accentFontWeightValue,
        if (accentIsItalic != null) 'accentIsItalic': accentIsItalic,
        'accentScale': accentScale,
        'accentHasBackground': accentHasBackground,
        'accentBackgroundColor': accentBackgroundColor.toARGB32(),
        if (accentBackgroundGradient != null) 'accentBackgroundGradient': accentBackgroundGradient!.toJson(),
        'accentBackgroundOpacity': accentBackgroundOpacity,
        'accentBackgroundRadius': accentBackgroundRadius,
        'accentBackgroundPaddingX': accentBackgroundPaddingX,
        'accentBackgroundPaddingY': accentBackgroundPaddingY,
        'accentAnimationType': accentAnimationType.name,
        'accentEasing': accentEasing.name,
        'accentAnimInMs': accentAnimInMs,
        'accentAnimOutMs': accentAnimOutMs,
        'accentOverrideOutline': accentOverrideOutline,
        'accentHasOutline': accentHasOutline,
        'accentOutlineColor': accentOutlineColor.toARGB32(),
        'accentOutlineWidth': accentOutlineWidth,
        'accentOverrideShadow': accentOverrideShadow,
        'accentHasShadow': accentHasShadow,
        'accentShadowColor': accentShadowColor.toARGB32(),
        'accentShadowBlur': accentShadowBlur,
        'accentShadowOffsetX': accentShadowOffsetX,
        'accentShadowOffsetY': accentShadowOffsetY,
        'hasOutline': hasOutline,
        'outlineColor': outlineColor.toARGB32(),
        'outlineWidth': outlineWidth,
        'hasShadow': hasShadow,
        'shadowColor': shadowColor.toARGB32(),
        'shadowBlur': shadowBlur,
        'shadowOffsetX': shadowOffsetX,
        'shadowOffsetY': shadowOffsetY,
        'hasGlow': hasGlow,
        'glowColor': glowColor.toARGB32(),
        'glowBlur': glowBlur,
        'hasBackground': hasBackground,
        'backgroundColor': backgroundColor.toARGB32(),
        if (backgroundGradient != null) 'backgroundGradient': backgroundGradient!.toJson(),
        'backgroundOpacity': backgroundOpacity,
        'backgroundRadius': backgroundRadius,
        'backgroundPaddingX': backgroundPaddingX,
        'backgroundPaddingY': backgroundPaddingY,
        'hasBackgroundBorder': hasBackgroundBorder,
        'backgroundBorderColor': backgroundBorderColor.toARGB32(),
        'backgroundBorderWidth': backgroundBorderWidth,
        'effectMode': effectMode.name,
        'layoutMode': layoutMode.name,
        'lineGap': lineGap,
        'emojiScaleMode': emojiScaleMode.name,
        'emojiScale': emojiScale,
        'positionX': positionX,
        'positionY': positionY,
        'scale': scale,
        'animationType': animationType.name,
        'easing': easing.name,
        'animInMs': animInMs,
        'animOutMs': animOutMs,
        'wordsPerCaption': wordsPerCaption,
      };

  factory CaptionPreset.fromJson(Map<String, dynamic> j) => CaptionPreset(
        id: j['id'] as String,
        name: j['name'] as String,
        category: j['category'] as String? ?? 'Saved Custom',
        fontFamily: j['fontFamily'] as String? ?? 'Roboto',
        fontSize: (j['fontSize'] as num?)?.toDouble() ?? 38.0,
        fontWeightValue: j['fontWeightValue'] as int? ?? 700,
        isItalic: j['isItalic'] as bool? ?? false,
        uppercase: j['uppercase'] as bool? ?? false,
        lowercase: j['lowercase'] as bool? ?? false,
        letterSpacing: (j['letterSpacing'] as num?)?.toDouble() ?? 0.0,
        wordSpacing: (j['wordSpacing'] as num?)?.toDouble() ?? 8.0,
        lineHeight: (j['lineHeight'] as num?)?.toDouble() ?? 1.2,
        textAlign: TextAlign.values.firstWhere(
          (e) => e.name == j['textAlign'],
          orElse: () => TextAlign.center,
        ),
        textColor: j['textColor'] != null ? Color(j['textColor'] as int) : Colors.white,
        textGradient: GradientSpec.fromJson(j['textGradient']),
        textOpacity: (j['textOpacity'] as num?)?.toDouble() ?? 1.0,
        accentColor: j['accentColor'] != null ? Color(j['accentColor'] as int) : const Color(0xFFFACC15),
        accentGradient: GradientSpec.fromJson(j['accentGradient']),
        accentOpacity: (j['accentOpacity'] as num?)?.toDouble() ?? 1.0,
        accentFontFamily: j['accentFontFamily'] as String?,
        accentFontWeightValue: j['accentFontWeightValue'] as int?,
        accentIsItalic: j['accentIsItalic'] as bool?,
        accentScale: (j['accentScale'] as num?)?.toDouble() ?? 1.0,
        accentHasBackground: j['accentHasBackground'] as bool? ?? false,
        accentBackgroundColor: j['accentBackgroundColor'] != null ? Color(j['accentBackgroundColor'] as int) : const Color(0xFF6366F1),
        accentBackgroundGradient: GradientSpec.fromJson(j['accentBackgroundGradient']),
        accentBackgroundOpacity: (j['accentBackgroundOpacity'] as num?)?.toDouble() ?? 0.9,
        accentBackgroundRadius: (j['accentBackgroundRadius'] as num?)?.toDouble() ?? 6.0,
        accentBackgroundPaddingX: (j['accentBackgroundPaddingX'] as num?)?.toDouble() ?? 6.0,
        accentBackgroundPaddingY: (j['accentBackgroundPaddingY'] as num?)?.toDouble() ?? 2.0,
        accentAnimationType: TextAnimationType.values.firstWhere(
          (e) => e.name == j['accentAnimationType'],
          orElse: () => TextAnimationType.none,
        ),
        accentEasing: KeyframeEasing.values.firstWhere(
          (e) => e.name == j['accentEasing'],
          orElse: () => KeyframeEasing.easeOutBack,
        ),
        accentAnimInMs: j['accentAnimInMs'] as int? ?? 140,
        accentAnimOutMs: j['accentAnimOutMs'] as int? ?? 120,
        accentOverrideOutline: j['accentOverrideOutline'] as bool? ?? false,
        accentHasOutline: j['accentHasOutline'] as bool? ?? true,
        accentOutlineColor: j['accentOutlineColor'] != null ? Color(j['accentOutlineColor'] as int) : Colors.black,
        accentOutlineWidth: (j['accentOutlineWidth'] as num?)?.toDouble() ?? 3.0,
        accentOverrideShadow: j['accentOverrideShadow'] as bool? ?? false,
        accentHasShadow: j['accentHasShadow'] as bool? ?? true,
        accentShadowColor: j['accentShadowColor'] != null ? Color(j['accentShadowColor'] as int) : Colors.black87,
        accentShadowBlur: (j['accentShadowBlur'] as num?)?.toDouble() ?? 6.0,
        accentShadowOffsetX: (j['accentShadowOffsetX'] as num?)?.toDouble() ?? 2.0,
        accentShadowOffsetY: (j['accentShadowOffsetY'] as num?)?.toDouble() ?? 2.0,
        hasOutline: j['hasOutline'] as bool? ?? false,
        outlineColor: j['outlineColor'] != null ? Color(j['outlineColor'] as int) : Colors.black,
        outlineWidth: (j['outlineWidth'] as num?)?.toDouble() ?? 2.5,
        hasShadow: j['hasShadow'] as bool? ?? true,
        shadowColor: j['shadowColor'] != null ? Color(j['shadowColor'] as int) : Colors.black87,
        shadowBlur: (j['shadowBlur'] as num?)?.toDouble() ?? 6.0,
        shadowOffsetX: (j['shadowOffsetX'] as num?)?.toDouble() ?? 2.0,
        shadowOffsetY: (j['shadowOffsetY'] as num?)?.toDouble() ?? 2.0,
        hasGlow: j['hasGlow'] as bool? ?? false,
        glowColor: j['glowColor'] != null ? Color(j['glowColor'] as int) : const Color(0xFF22D3EE),
        glowBlur: (j['glowBlur'] as num?)?.toDouble() ?? 14.0,
        hasBackground: j['hasBackground'] as bool? ?? false,
        backgroundColor: j['backgroundColor'] != null ? Color(j['backgroundColor'] as int) : Colors.black,
        backgroundGradient: GradientSpec.fromJson(j['backgroundGradient']),
        backgroundOpacity: (j['backgroundOpacity'] as num?)?.toDouble() ?? 0.78,
        backgroundRadius: (j['backgroundRadius'] as num?)?.toDouble() ?? 8.0,
        backgroundPaddingX: (j['backgroundPaddingX'] as num?)?.toDouble() ?? 14.0,
        backgroundPaddingY: (j['backgroundPaddingY'] as num?)?.toDouble() ?? 8.0,
        hasBackgroundBorder: j['hasBackgroundBorder'] as bool? ?? false,
        backgroundBorderColor: j['backgroundBorderColor'] != null ? Color(j['backgroundBorderColor'] as int) : const Color(0x66FFFFFF),
        backgroundBorderWidth: (j['backgroundBorderWidth'] as num?)?.toDouble() ?? 1.2,
        effectMode: CaptionEffectMode.values.firstWhere(
          (e) => e.name == j['effectMode'],
          orElse: () => CaptionEffectMode.none,
        ),
        layoutMode: CaptionLayoutMode.values.firstWhere(
          (e) => e.name == j['layoutMode'],
          orElse: () => CaptionLayoutMode.singleLine,
        ),
        lineGap: (j['lineGap'] as num?)?.toDouble() ?? 6.0,
        emojiScaleMode: EmojiScaleMode.values.firstWhere(
          (e) => e.name == j['emojiScaleMode'],
          orElse: () => EmojiScaleMode.withSentence,
        ),
        emojiScale: (j['emojiScale'] as num?)?.toDouble() ?? 1.0,
        positionX: (j['positionX'] as num?)?.toDouble() ?? 0.0,
        positionY: (j['positionY'] as num?)?.toDouble() ?? 0.68,
        scale: (j['scale'] as num?)?.toDouble() ?? 1.0,
        animationType: TextAnimationType.values.firstWhere(
          (e) => e.name == j['animationType'],
          orElse: () => TextAnimationType.fadeIn,
        ),
        easing: KeyframeEasing.values.firstWhere(
          (e) => e.name == j['easing'],
          orElse: () => KeyframeEasing.easeOut,
        ),
        animInMs: j['animInMs'] as int? ?? 200,
        animOutMs: j['animOutMs'] as int? ?? 160,
        wordsPerCaption: j['wordsPerCaption'] as int? ?? 4,
      );
}

/// Curated, non-repetitive Captions.ai & CapCut signature presets (100% editable).
class CaptionPresetsLibrary {
  static const String customCategory = 'Saved Custom';
  static const String _prefsKey = 'frameflow_custom_caption_presets_v1';

  static const List<String> categories = [
    'All',
    customCategory,
    'Captions.ai · Viral & Creator',
    'Captions.ai · Clean & Editorial',
    'CapCut · Trending & Pop',
    'CapCut · Karaoke & Boxes',
    'CapCut · 3D, Glitch & Pro',
  ];

  static final List<CaptionPreset> _builtInPresets = _buildPresets();
  static final List<CaptionPreset> _customPresets = [];
  static bool _loadedCustom = false;

  static List<CaptionPreset> get customPresets => List.unmodifiable(_customPresets);
  static List<CaptionPreset> get presets => [..._customPresets, ..._builtInPresets];

  static Future<void> ensureCustomLoaded() async {
    if (_loadedCustom) return;
    _loadedCustom = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _customPresets
          ..clear()
          ..addAll(decoded.map((e) => CaptionPreset.fromJson(e as Map<String, dynamic>)));
      }
    } catch (_) {}
  }

  static Future<void> saveCustomPreset(CaptionPreset preset) async {
    await ensureCustomLoaded();
    final idx = _customPresets.indexWhere((p) => p.id == preset.id);
    final normalized = CaptionPreset.fromJson({...preset.toJson(), 'category': customCategory});
    if (idx >= 0) {
      _customPresets[idx] = normalized;
    } else {
      _customPresets.insert(0, normalized);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(_customPresets.map((p) => p.toJson()).toList()));
    } catch (_) {}
  }

  static Future<CaptionPreset> importSharedPreset(String raw, {String? overrideName}) async {
    await ensureCustomLoaded();
    final parsed = CaptionPreset.fromShareInput(raw, overrideName: overrideName);
    final existingIds = presets.map((p) => p.id).toSet();
    final uniqueId = existingIds.contains(parsed.id) || !parsed.id.startsWith('custom_')
        ? 'custom_${DateTime.now().microsecondsSinceEpoch}'
        : parsed.id;
    final toSave = CaptionPreset.fromJson({
      ...parsed.toJson(),
      'id': uniqueId,
      'category': customCategory,
    });
    await saveCustomPreset(toSave);
    return toSave;
  }

  static Future<void> deleteCustomPreset(String id) async {
    await ensureCustomLoaded();
    _customPresets.removeWhere((p) => p.id == id);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(_customPresets.map((p) => p.toJson()).toList()));
    } catch (_) {}
  }

  static List<CaptionPreset> byCategory(String category) {
    if (category == 'All') return presets;
    return presets.where((p) => p.category == category).toList();
  }

  static List<CaptionPreset> _buildPresets() => const [
        // ═══════════════════════════════════════════════════════════════════════
        // CAPTIONS.AI · VIRAL & CREATOR (1–7)
        // ═══════════════════════════════════════════════════════════════════════
        CaptionPreset(
          id: 'cai_hormozi_yellow',
          name: 'Hormozi Yellow Pop',
          category: 'Captions.ai · Viral & Creator',
          fontFamily: 'Montserrat',
          fontSize: 44,
          fontWeightValue: 900,
          uppercase: true,
          letterSpacing: 0.6,
          lineHeight: 1.08,
          textColor: Colors.white,
          accentColor: Color(0xFFFACC15),
          effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true,
          outlineColor: Colors.black,
          outlineWidth: 3.8,
          hasShadow: true,
          shadowColor: Colors.black,
          shadowBlur: 6,
          shadowOffsetX: 3,
          shadowOffsetY: 3,
          positionY: 0.66,
          animationType: TextAnimationType.popScale,
          easing: KeyframeEasing.easeOutBack,
          animInMs: 140,
          wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'cai_word_fade',
          name: 'Captions.ai Word Focus',
          category: 'Captions.ai · Viral & Creator',
          fontFamily: 'Poppins',
          fontSize: 40,
          fontWeightValue: 700,
          textColor: Color(0x88FFFFFF),
          accentColor: Colors.white,
          effectMode: CaptionEffectMode.activeWordColor,
          hasShadow: true,
          shadowColor: Colors.black87,
          shadowBlur: 8,
          positionY: 0.68,
          animationType: TextAnimationType.fadeIn,
          animInMs: 150,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cai_devin_box',
          name: 'Captions.ai Active Pill',
          category: 'Captions.ai · Viral & Creator',
          fontFamily: 'Poppins',
          fontSize: 38,
          fontWeightValue: 800,
          textColor: Colors.white,
          accentColor: Color(0xFF6366F1),
          effectMode: CaptionEffectMode.activeWordBox,
          hasOutline: true,
          outlineWidth: 2.2,
          hasShadow: true,
          shadowBlur: 6,
          positionY: 0.68,
          animationType: TextAnimationType.popScale,
          easing: KeyframeEasing.easeOutBack,
          animInMs: 150,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cai_mrbeast',
          name: 'Beast Bold Impact',
          category: 'Captions.ai · Viral & Creator',
          fontFamily: 'Impact',
          fontSize: 48,
          fontWeightValue: 900,
          uppercase: true,
          letterSpacing: 1.0,
          textColor: Colors.white,
          accentColor: Color(0xFF00F5D4),
          effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true,
          outlineColor: Colors.black,
          outlineWidth: 4.5,
          hasShadow: true,
          shadowColor: Colors.black,
          shadowBlur: 4,
          shadowOffsetX: 4,
          shadowOffsetY: 4,
          positionY: 0.64,
          animationType: TextAnimationType.bounce,
          easing: KeyframeEasing.easeOutBack,
          animInMs: 180,
          wordsPerCaption: 2,
        ),
        CaptionPreset(
          id: 'cai_ali_abdaal',
          name: 'Ali Abdaal Warm Pill',
          category: 'Captions.ai · Viral & Creator',
          fontFamily: 'Poppins',
          fontSize: 34,
          fontWeightValue: 600,
          textColor: Color(0xFF111827),
          accentColor: Color(0xFFF59E0B),
          effectMode: CaptionEffectMode.activeWordColor,
          hasBackground: true,
          backgroundColor: Color(0xFFFDFBF7),
          backgroundOpacity: 0.96,
          backgroundRadius: 16,
          backgroundPaddingX: 18,
          backgroundPaddingY: 8,
          hasShadow: true,
          shadowColor: Colors.black38,
          shadowBlur: 10,
          positionY: 0.72,
          animationType: TextAnimationType.slideUp,
          animInMs: 180,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cai_iman_gadzhi',
          name: 'Iman Luxury Serif',
          category: 'Captions.ai · Viral & Creator',
          fontFamily: 'Georgia',
          fontSize: 39,
          fontWeightValue: 700,
          isItalic: true,
          textColor: Color(0xFFF8FAFC),
          accentColor: Color(0xFFFBBF24),
          effectMode: CaptionEffectMode.activeWordColor,
          hasShadow: true,
          shadowColor: Colors.black,
          shadowBlur: 10,
          positionY: 0.70,
          animationType: TextAnimationType.fadeBoth,
          animInMs: 220,
          animOutMs: 180,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cai_cyan_glow',
          name: 'Captions.ai Cyan Glow',
          category: 'Captions.ai · Viral & Creator',
          fontFamily: 'Montserrat',
          fontSize: 40,
          fontWeightValue: 800,
          uppercase: true,
          textColor: Colors.white,
          accentColor: Color(0xFF22D3EE),
          effectMode: CaptionEffectMode.activeWordColor,
          hasGlow: true,
          glowColor: Color(0xFF22D3EE),
          glowBlur: 16,
          hasOutline: true,
          outlineWidth: 2.0,
          positionY: 0.68,
          animationType: TextAnimationType.popScale,
          animInMs: 150,
          wordsPerCaption: 3,
        ),

        // ═══════════════════════════════════════════════════════════════════════
        // CAPTIONS.AI · CLEAN & EDITORIAL (8–13)
        // ═══════════════════════════════════════════════════════════════════════
        CaptionPreset(
          id: 'cai_studio_white',
          name: 'Captions.ai Studio White',
          category: 'Captions.ai · Clean & Editorial',
          fontFamily: 'Roboto',
          fontSize: 34,
          fontWeightValue: 600,
          textColor: Colors.white,
          hasOutline: true,
          outlineWidth: 1.8,
          hasShadow: true,
          shadowBlur: 6,
          positionY: 0.76,
          animationType: TextAnimationType.fadeBoth,
          animInMs: 160,
          animOutMs: 160,
          wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'cai_soft_pill',
          name: 'Captions.ai Soft Pill',
          category: 'Captions.ai · Clean & Editorial',
          fontFamily: 'Poppins',
          fontSize: 32,
          fontWeightValue: 600,
          textColor: Colors.white,
          hasBackground: true,
          backgroundColor: Color(0xFF111318),
          backgroundOpacity: 0.82,
          backgroundRadius: 40,
          backgroundPaddingX: 20,
          backgroundPaddingY: 8,
          hasBackgroundBorder: true,
          backgroundBorderColor: Colors.white24,
          hasShadow: false,
          positionY: 0.76,
          animationType: TextAnimationType.fadeIn,
          animInMs: 160,
          wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'cai_lowercase',
          name: 'Captions.ai Lowercase',
          category: 'Captions.ai · Clean & Editorial',
          fontFamily: 'Poppins',
          fontSize: 33,
          fontWeightValue: 500,
          lowercase: true,
          letterSpacing: 0.8,
          textColor: Colors.white,
          hasShadow: true,
          shadowBlur: 8,
          positionY: 0.75,
          animationType: TextAnimationType.fadeBoth,
          animInMs: 180,
          animOutMs: 180,
          wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'cai_documentary',
          name: 'Captions.ai Documentary',
          category: 'Captions.ai · Clean & Editorial',
          fontFamily: 'Roboto',
          fontSize: 31,
          fontWeightValue: 500,
          textColor: Color(0xFFF8FAFC),
          hasBackground: true,
          backgroundColor: Colors.black,
          backgroundOpacity: 0.65,
          backgroundRadius: 6,
          backgroundPaddingX: 14,
          backgroundPaddingY: 7,
          hasShadow: false,
          positionY: 0.78,
          animationType: TextAnimationType.fadeBoth,
          wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'cai_podcast_rail',
          name: 'Captions.ai Podcast Rail',
          category: 'Captions.ai · Clean & Editorial',
          fontFamily: 'Montserrat',
          fontSize: 34,
          fontWeightValue: 700,
          textAlign: TextAlign.left,
          textColor: Colors.white,
          accentColor: Color(0xFF38BDF8),
          effectMode: CaptionEffectMode.sideRail,
          hasBackground: true,
          backgroundColor: Color(0xFF0F172A),
          backgroundOpacity: 0.85,
          backgroundRadius: 8,
          backgroundPaddingX: 16,
          backgroundPaddingY: 9,
          hasShadow: false,
          positionY: 0.74,
          animationType: TextAnimationType.slideRight,
          animInMs: 180,
          wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'cai_slate_mono',
          name: 'Captions.ai Slate Mono',
          category: 'Captions.ai · Clean & Editorial',
          fontFamily: 'Courier New',
          fontSize: 30,
          fontWeightValue: 700,
          textColor: Color(0xFFE2E8F0),
          accentColor: Color(0xFF38BDF8),
          effectMode: CaptionEffectMode.activeWordColor,
          hasBackground: true,
          backgroundColor: Color(0xFF0F172A),
          backgroundOpacity: 0.88,
          backgroundRadius: 6,
          backgroundPaddingX: 14,
          backgroundPaddingY: 7,
          hasShadow: false,
          positionY: 0.76,
          animationType: TextAnimationType.typewriter,
          animInMs: 240,
          wordsPerCaption: 5,
        ),

        // ═══════════════════════════════════════════════════════════════════════
        // CAPCUT · TRENDING & POP (14–19)
        // ═══════════════════════════════════════════════════════════════════════
        CaptionPreset(
          id: 'cc_yellow_classic',
          name: 'CapCut Yellow Classic',
          category: 'CapCut · Trending & Pop',
          fontFamily: 'Montserrat',
          fontSize: 42,
          fontWeightValue: 800,
          textColor: Color(0xFFFACC15),
          hasOutline: true,
          outlineColor: Colors.black,
          outlineWidth: 3.4,
          hasShadow: true,
          shadowColor: Colors.black,
          shadowBlur: 5,
          shadowOffsetX: 2.5,
          shadowOffsetY: 2.5,
          positionY: 0.70,
          animationType: TextAnimationType.popScale,
          easing: KeyframeEasing.easeOutBack,
          animInMs: 150,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cc_bounce_white',
          name: 'CapCut Bounce White',
          category: 'CapCut · Trending & Pop',
          fontFamily: 'Poppins',
          fontSize: 42,
          fontWeightValue: 800,
          textColor: Colors.white,
          hasOutline: true,
          outlineColor: Colors.black,
          outlineWidth: 3.2,
          hasShadow: true,
          shadowBlur: 6,
          positionY: 0.68,
          animationType: TextAnimationType.bounce,
          easing: KeyframeEasing.easeOutBack,
          animInMs: 220,
          wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'cc_red_alert',
          name: 'CapCut Red Alert',
          category: 'CapCut · Trending & Pop',
          fontFamily: 'Impact',
          fontSize: 44,
          fontWeightValue: 900,
          uppercase: true,
          textColor: Colors.white,
          hasBackground: true,
          backgroundColor: Color(0xFFDC2626),
          backgroundOpacity: 0.95,
          backgroundRadius: 6,
          backgroundPaddingX: 16,
          backgroundPaddingY: 6,
          hasShadow: true,
          shadowBlur: 8,
          positionY: 0.68,
          animationType: TextAnimationType.zoomIn,
          animInMs: 140,
          wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'cc_neon_pink',
          name: 'CapCut Neon Pink',
          category: 'CapCut · Trending & Pop',
          fontFamily: 'Poppins',
          fontSize: 40,
          fontWeightValue: 800,
          textColor: Color(0xFFF472B6),
          hasOutline: true,
          outlineColor: Color(0xFF500724),
          outlineWidth: 2.8,
          hasGlow: true,
          glowColor: Color(0xFFEC4899),
          glowBlur: 18,
          positionY: 0.68,
          animationType: TextAnimationType.bounce,
          animInMs: 180,
          wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'cc_sunset_grad',
          name: 'CapCut Sunset Gradient',
          category: 'CapCut · Trending & Pop',
          fontFamily: 'Montserrat',
          fontSize: 42,
          fontWeightValue: 900,
          uppercase: true,
          textColor: Color(0xFFFACC15),
          accentColor: Color(0xFFF43F5E),
          effectMode: CaptionEffectMode.gradientText,
          hasOutline: true,
          outlineColor: Colors.black,
          outlineWidth: 2.8,
          hasShadow: true,
          shadowBlur: 6,
          positionY: 0.68,
          animationType: TextAnimationType.popScale,
          animInMs: 150,
          wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'cc_mint_fresh',
          name: 'CapCut Mint Fresh',
          category: 'CapCut · Trending & Pop',
          fontFamily: 'Poppins',
          fontSize: 35,
          fontWeightValue: 700,
          textColor: Color(0xFF064E3B),
          hasBackground: true,
          backgroundColor: Color(0xFFA7F3D0),
          backgroundOpacity: 0.95,
          backgroundRadius: 24,
          backgroundPaddingX: 18,
          backgroundPaddingY: 7,
          hasShadow: true,
          shadowColor: Colors.black26,
          shadowBlur: 8,
          positionY: 0.72,
          animationType: TextAnimationType.popScale,
          animInMs: 150,
          wordsPerCaption: 4,
        ),

        // ═══════════════════════════════════════════════════════════════════════
        // CAPCUT · KARAOKE & BOXES (20–24)
        // ═══════════════════════════════════════════════════════════════════════
        CaptionPreset(
          id: 'cc_karaoke_yellow',
          name: 'CapCut Karaoke Yellow',
          category: 'CapCut · Karaoke & Boxes',
          fontFamily: 'Montserrat',
          fontSize: 40,
          fontWeightValue: 800,
          textColor: Colors.white,
          accentColor: Color(0xFFFACC15),
          effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true,
          outlineWidth: 3.0,
          hasShadow: true,
          shadowBlur: 6,
          positionY: 0.68,
          animationType: TextAnimationType.fadeIn,
          animInMs: 120,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cc_word_box_yellow',
          name: 'CapCut Word Box Yellow',
          category: 'CapCut · Karaoke & Boxes',
          fontFamily: 'Montserrat',
          fontSize: 38,
          fontWeightValue: 800,
          uppercase: true,
          textColor: Colors.white,
          accentColor: Color(0xFFFACC15),
          effectMode: CaptionEffectMode.activeWordBox,
          hasOutline: true,
          outlineWidth: 2.5,
          positionY: 0.68,
          animationType: TextAnimationType.popScale,
          animInMs: 140,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cc_word_chips_dark',
          name: 'CapCut Word Chips Dark',
          category: 'CapCut · Karaoke & Boxes',
          fontFamily: 'Poppins',
          fontSize: 35,
          fontWeightValue: 700,
          textColor: Colors.white,
          accentColor: Color(0xFF22C55E),
          backgroundColor: Color(0xFF18181B),
          effectMode: CaptionEffectMode.wordChips,
          hasShadow: true,
          shadowBlur: 5,
          positionY: 0.69,
          animationType: TextAnimationType.popScale,
          animInMs: 140,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cc_underline_sweep',
          name: 'CapCut Underline Sweep',
          category: 'CapCut · Karaoke & Boxes',
          fontFamily: 'Montserrat',
          fontSize: 38,
          fontWeightValue: 700,
          textColor: Colors.white,
          accentColor: Color(0xFFFACC15),
          effectMode: CaptionEffectMode.underlineSweep,
          hasOutline: true,
          outlineWidth: 2.2,
          positionY: 0.70,
          animationType: TextAnimationType.fadeIn,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cc_progress_bar',
          name: 'CapCut Progress Bar',
          category: 'CapCut · Karaoke & Boxes',
          fontFamily: 'Poppins',
          fontSize: 36,
          fontWeightValue: 700,
          textColor: Colors.white,
          accentColor: Color(0xFF38BDF8),
          effectMode: CaptionEffectMode.progressBar,
          hasBackground: true,
          backgroundColor: Color(0xFF0B0F19),
          backgroundOpacity: 0.80,
          backgroundRadius: 10,
          backgroundPaddingX: 16,
          backgroundPaddingY: 8,
          positionY: 0.72,
          animationType: TextAnimationType.fadeIn,
          wordsPerCaption: 4,
        ),

        // ═══════════════════════════════════════════════════════════════════════
        // CAPCUT · 3D, GLITCH & PRO (25–29)
        // ═══════════════════════════════════════════════════════════════════════
        CaptionPreset(
          id: 'cc_3d_comic',
          name: 'CapCut 3D Comic',
          category: 'CapCut · 3D, Glitch & Pro',
          fontFamily: 'Impact',
          fontSize: 44,
          fontWeightValue: 900,
          uppercase: true,
          textColor: Color(0xFFFACC15),
          accentColor: Color(0xFFEF4444),
          effectMode: CaptionEffectMode.extrude3d,
          hasOutline: true,
          outlineColor: Colors.black,
          outlineWidth: 3.0,
          positionY: 0.66,
          animationType: TextAnimationType.bounce,
          easing: KeyframeEasing.easeOutBack,
          animInMs: 180,
          wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'cc_rgb_glitch',
          name: 'CapCut RGB Glitch',
          category: 'CapCut · 3D, Glitch & Pro',
          fontFamily: 'Montserrat',
          fontSize: 42,
          fontWeightValue: 900,
          uppercase: true,
          textColor: Colors.white,
          effectMode: CaptionEffectMode.rgbGlitch,
          hasOutline: true,
          outlineColor: Colors.black,
          outlineWidth: 2.0,
          positionY: 0.68,
          animationType: TextAnimationType.zoomIn,
          animInMs: 120,
          wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'cc_news_ticker',
          name: 'CapCut Breaking Banner',
          category: 'CapCut · 3D, Glitch & Pro',
          fontFamily: 'Montserrat',
          fontSize: 33,
          fontWeightValue: 800,
          uppercase: true,
          letterSpacing: 0.8,
          textColor: Colors.white,
          accentColor: Color(0xFFFACC15),
          effectMode: CaptionEffectMode.sideRail,
          hasBackground: true,
          backgroundColor: Color(0xFF991B1B),
          backgroundOpacity: 0.94,
          backgroundRadius: 4,
          backgroundPaddingX: 16,
          backgroundPaddingY: 8,
          hasShadow: true,
          shadowBlur: 6,
          positionY: 0.76,
          animationType: TextAnimationType.slideRight,
          animInMs: 160,
          wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'cc_streamer_hud',
          name: 'CapCut Streamer HUD',
          category: 'CapCut · 3D, Glitch & Pro',
          fontFamily: 'Poppins',
          fontSize: 36,
          fontWeightValue: 800,
          uppercase: true,
          textColor: Color(0xFFE2E8F0),
          accentColor: Color(0xFF22D3EE),
          effectMode: CaptionEffectMode.activeWordColor,
          hasBackground: true,
          backgroundColor: Color(0xFF090D16),
          backgroundOpacity: 0.88,
          backgroundRadius: 8,
          backgroundPaddingX: 16,
          backgroundPaddingY: 8,
          hasBackgroundBorder: true,
          backgroundBorderColor: Color(0xFF22D3EE),
          hasGlow: true,
          glowColor: Color(0xFF22D3EE),
          glowBlur: 10,
          positionY: 0.73,
          animationType: TextAnimationType.slideUp,
          animInMs: 150,
          wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'cc_retro_shadow',
          name: 'CapCut Retro Shadow',
          category: 'CapCut · 3D, Glitch & Pro',
          fontFamily: 'Georgia',
          fontSize: 40,
          fontWeightValue: 800,
          textColor: Color(0xFFFDE047),
          accentColor: Color(0xFFEC4899),
          effectMode: CaptionEffectMode.extrude3d,
          hasOutline: true,
          outlineColor: Color(0xFF1E1B4B),
          outlineWidth: 2.5,
          positionY: 0.68,
          animationType: TextAnimationType.rotateIn,
          animInMs: 180,
          wordsPerCaption: 3,
        ),
      ];
}
