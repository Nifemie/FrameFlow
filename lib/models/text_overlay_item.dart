import 'package:flutter/material.dart';
import 'audio_clip_item.dart';
import 'keyframe_item.dart';
import 'gradient_spec.dart';

enum TextAnimationType {
  none, fadeIn, fadeOut, fadeBoth, slideUp, slideDown, slideLeft, slideRight, zoomIn, zoomOut, bounce, typewriter, rotateIn, popScale, blurIn, flipX, flipY, skewSlide, dropBounce, swingIn, pulse, shake, float, wipeReveal, expandWidth
}

enum CaptionEffectMode {
  none('None'),
  activeWordColor('Active Word Color'),
  activeWordBox('Active Word Box'),
  wordChips('Word Chips'),
  underlineSweep('Underline Sweep'),
  progressBar('Progress Bar'),
  sideRail('Side Rail'),
  gradientText('Gradient Text'),
  extrude3d('3D Extrude'),
  rgbGlitch('RGB Glitch');

  final String label;
  const CaptionEffectMode(this.label);
}

enum CaptionLayoutMode {
  singleWord('Single Word'),
  singleLine('Single Line'),
  doubleLine('Double Line');

  final String label;
  const CaptionLayoutMode(this.label);
}

enum EmojiScaleMode {
  withSentence('Scale with Sentence'),
  withActionWord('Scale with Action Word'),
  custom('Custom Size');

  final String label;
  const EmojiScaleMode(this.label);
}

@immutable
class TextSpanStyleOverride {
  final int start;
  final int end;
  final String? fontFamily;
  final double? fontSize;
  final int? fontWeightValue;
  final bool? isItalic;
  final Color? textColor;
  final GradientSpec? textGradient;
  final Color? backgroundColor;

  const TextSpanStyleOverride({
    required this.start,
    required this.end,
    this.fontFamily,
    this.fontSize,
    this.fontWeightValue,
    this.isItalic,
    this.textColor,
    this.textGradient,
    this.backgroundColor,
  });

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        if (fontFamily != null) 'fontFamily': fontFamily,
        if (fontSize != null) 'fontSize': fontSize,
        if (fontWeightValue != null) 'fontWeightValue': fontWeightValue,
        if (isItalic != null) 'isItalic': isItalic,
        if (textColor != null) 'textColor': textColor!.toARGB32(),
        if (textGradient != null) 'textGradient': textGradient!.toJson(),
        if (backgroundColor != null) 'backgroundColor': backgroundColor!.toARGB32(),
      };

  factory TextSpanStyleOverride.fromJson(Map<String, dynamic> json) =>
      TextSpanStyleOverride(
        start: json['start'] as int? ?? 0,
        end: json['end'] as int? ?? 0,
        fontFamily: json['fontFamily'] as String?,
        fontSize: (json['fontSize'] as num?)?.toDouble(),
        fontWeightValue: json['fontWeightValue'] as int?,
        isItalic: json['isItalic'] as bool?,
        textColor: json['textColor'] != null ? Color(json['textColor'] as int) : null,
        textGradient: GradientSpec.fromJson(json['textGradient']),
        backgroundColor:
            json['backgroundColor'] != null ? Color(json['backgroundColor'] as int) : null,
      );
}

@immutable
class TextOverlayItem {
  final String id;
  /// Timeline text track that owns this overlay. Null preserves legacy projects.
  final String? trackId;
  final String text;
  final int startMs;
  final int durationMs;
  final String? fontFilePath;
  final String fontFamily;
  final double fontSize;
  final Color textColor;

  /// Optional gradient fill for the caption text. Overrides [textColor] when set.
  final GradientSpec? textGradient;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double shadowOffsetX;
  final double shadowOffsetY;
  final bool hasOutline;
  final Color outlineColor;
  final double outlineWidth;
  final bool hasBackground;
  final Color backgroundColor;

  /// Optional gradient for the background box. Overrides [backgroundColor] when set.
  final GradientSpec? backgroundGradient;
  final double backgroundOpacity;
  final double backgroundRadius;
  final double backgroundPaddingX;
  final double backgroundPaddingY;
  final bool isBold;
  final bool isItalic;
  final bool isUppercase;
  final bool isLowercase;
  final int fontWeightValue;
  final TextAlign textAlign;
  final double letterSpacing;
  final double wordSpacing;
  final double lineHeight;
  final double textOpacity;
  final bool hasGlow;
  final Color glowColor;
  final double glowBlur;
  final bool hasBackgroundBorder;
  final Color backgroundBorderColor;
  final double backgroundBorderWidth;
  final Color accentColor;
  final GradientSpec? accentGradient;
  final double accentOpacity;
  final String? accentFontFamily;
  final int? accentFontWeightValue;
  final bool? accentIsItalic;
  final double accentScale;
  final bool accentHasBackground;
  final Color accentBackgroundColor;
  /// Optional gradient fill for the active/action-word background pill.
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
  final CaptionEffectMode effectMode;
  final CaptionLayoutMode layoutMode;
  final double lineGap;
  final EmojiScaleMode emojiScaleMode;
  final double emojiScale;
  final List<AudioWordCue> wordTimings;
  final List<TextSpanStyleOverride> spanStyles;
  final double positionX; // -3.0 to 3.0 (centre-based, like image layers)
  final double positionY; // -3.0 to 3.0 (centre-based, like image layers)
  final double scale;
  final double rotation;
  final double opacity;
  final TextAnimationType animationType;
  final int animationDurationMs; // In duration
  final int animationOutDurationMs; // Out duration
  final KeyframeEasing easing;
  final bool isMarked;

  const TextOverlayItem({
    required this.id,
    this.trackId,
    required this.text,
    required this.startMs,
    this.durationMs = 3000,
    this.fontFilePath,
    this.fontFamily = 'Roboto',
    this.fontSize = 36.0,
    this.textColor = Colors.white,
    this.textGradient,
    this.hasShadow = true,
    this.shadowColor = Colors.black87,
    this.shadowBlur = 6.0,
    this.shadowOffsetX = 2.0,
    this.shadowOffsetY = 2.0,
    this.hasOutline = false,
    this.outlineColor = Colors.black,
    this.outlineWidth = 2.0,
    this.hasBackground = false,
    this.backgroundColor = Colors.black,
    this.backgroundGradient,
    this.backgroundOpacity = 0.75,
    this.backgroundRadius = 8.0,
    this.backgroundPaddingX = 14.0,
    this.backgroundPaddingY = 8.0,
    this.isBold = true,
    this.isItalic = false,
    this.isUppercase = false,
    this.isLowercase = false,
    this.fontWeightValue = 700,
    this.textAlign = TextAlign.center,
    this.letterSpacing = 0.0,
    this.wordSpacing = 8.0,
    this.lineHeight = 1.2,
    this.textOpacity = 1.0,
    this.hasGlow = false,
    this.glowColor = const Color(0xFF22D3EE),
    this.glowBlur = 14.0,
    this.hasBackgroundBorder = false,
    this.backgroundBorderColor = const Color(0x66FFFFFF),
    this.backgroundBorderWidth = 1.2,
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
    this.effectMode = CaptionEffectMode.none,
    this.layoutMode = CaptionLayoutMode.singleLine,
    this.lineGap = 6.0,
    this.emojiScaleMode = EmojiScaleMode.withSentence,
    this.emojiScale = 1.0,
    this.wordTimings = const [],
    this.spanStyles = const [],
    this.positionX = 0.0,
    this.positionY = 0.7,
    this.scale = 1.0,
    this.rotation = 0.0,
    this.opacity = 1.0,
    this.animationType = TextAnimationType.fadeIn,
    this.animationDurationMs = 350,
    this.animationOutDurationMs = 350,
    this.easing = KeyframeEasing.easeInOut,
    this.isMarked = false,
  });

  int get endMs => startMs + durationMs;

  FontWeight get effectiveFontWeight {
    if (!isBold && fontWeightValue >= 700) return FontWeight.normal;
    if (isBold && fontWeightValue < 600) return FontWeight.bold;
    switch (fontWeightValue) {
      case 100: return FontWeight.w100;
      case 200: return FontWeight.w200;
      case 300: return FontWeight.w300;
      case 400: return FontWeight.w400;
      case 500: return FontWeight.w500;
      case 600: return FontWeight.w600;
      case 700: return FontWeight.w700;
      case 800: return FontWeight.w800;
      case 900: return FontWeight.w900;
      default: return isBold ? FontWeight.bold : FontWeight.normal;
    }
  }

  TextOverlayItem copyWith({
    String? id,
    String? trackId,
    String? text,
    int? startMs,
    int? durationMs,
    String? fontFilePath,
    bool clearFontFile = false,
    String? fontFamily,
    double? fontSize,
    Color? textColor,
    GradientSpec? textGradient,
    bool clearTextGradient = false,
    bool? hasShadow,
    Color? shadowColor,
    double? shadowBlur,
    double? shadowOffsetX,
    double? shadowOffsetY,
    bool? hasOutline,
    Color? outlineColor,
    double? outlineWidth,
    bool? hasBackground,
    Color? backgroundColor,
    GradientSpec? backgroundGradient,
    bool clearBackgroundGradient = false,
    double? backgroundOpacity,
    double? backgroundRadius,
    double? backgroundPaddingX,
    double? backgroundPaddingY,
    bool? isBold,
    bool? isItalic,
    bool? isUppercase,
    bool? isLowercase,
    int? fontWeightValue,
    TextAlign? textAlign,
    double? letterSpacing,
    double? wordSpacing,
    double? lineHeight,
    double? textOpacity,
    bool? hasGlow,
    Color? glowColor,
    double? glowBlur,
    bool? hasBackgroundBorder,
    Color? backgroundBorderColor,
    double? backgroundBorderWidth,
    Color? accentColor,
    GradientSpec? accentGradient,
    bool clearAccentGradient = false,
    double? accentOpacity,
    String? accentFontFamily,
    bool clearAccentFont = false,
    int? accentFontWeightValue,
    bool? accentIsItalic,
    double? accentScale,
    bool? accentHasBackground,
    Color? accentBackgroundColor,
    GradientSpec? accentBackgroundGradient,
    bool clearAccentBackgroundGradient = false,
    double? accentBackgroundOpacity,
    double? accentBackgroundRadius,
    double? accentBackgroundPaddingX,
    double? accentBackgroundPaddingY,
    TextAnimationType? accentAnimationType,
    KeyframeEasing? accentEasing,
    int? accentAnimInMs,
    int? accentAnimOutMs,
    bool? accentOverrideOutline,
    bool? accentHasOutline,
    Color? accentOutlineColor,
    double? accentOutlineWidth,
    bool? accentOverrideShadow,
    bool? accentHasShadow,
    Color? accentShadowColor,
    double? accentShadowBlur,
    double? accentShadowOffsetX,
    double? accentShadowOffsetY,
    CaptionEffectMode? effectMode,
    CaptionLayoutMode? layoutMode,
    double? lineGap,
    EmojiScaleMode? emojiScaleMode,
    double? emojiScale,
    List<AudioWordCue>? wordTimings,
    List<TextSpanStyleOverride>? spanStyles,
    double? positionX,
    double? positionY,
    double? scale,
    double? rotation,
    double? opacity,
    TextAnimationType? animationType,
    int? animationDurationMs,
    int? animationOutDurationMs,
    KeyframeEasing? easing,
    bool? isMarked,
  }) {
    return TextOverlayItem(
      id: id ?? this.id,
      trackId: trackId ?? this.trackId,
      text: text ?? this.text,
      startMs: startMs ?? this.startMs,
      durationMs: durationMs ?? this.durationMs,
      fontFilePath: clearFontFile ? null : (fontFilePath ?? this.fontFilePath),
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      textColor: textColor ?? this.textColor,
      textGradient: clearTextGradient ? null : (textGradient ?? this.textGradient),
      hasShadow: hasShadow ?? this.hasShadow,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
      shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
      hasOutline: hasOutline ?? this.hasOutline,
      outlineColor: outlineColor ?? this.outlineColor,
      outlineWidth: outlineWidth ?? this.outlineWidth,
      hasBackground: hasBackground ?? this.hasBackground,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      backgroundGradient: clearBackgroundGradient ? null : (backgroundGradient ?? this.backgroundGradient),
      backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
      backgroundRadius: backgroundRadius ?? this.backgroundRadius,
      backgroundPaddingX: backgroundPaddingX ?? this.backgroundPaddingX,
      backgroundPaddingY: backgroundPaddingY ?? this.backgroundPaddingY,
      isBold: isBold ?? this.isBold,
      isItalic: isItalic ?? this.isItalic,
      isUppercase: isUppercase ?? this.isUppercase,
      isLowercase: isLowercase ?? this.isLowercase,
      fontWeightValue: fontWeightValue ?? this.fontWeightValue,
      textAlign: textAlign ?? this.textAlign,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      wordSpacing: wordSpacing ?? this.wordSpacing,
      lineHeight: lineHeight ?? this.lineHeight,
      textOpacity: textOpacity ?? this.textOpacity,
      hasGlow: hasGlow ?? this.hasGlow,
      glowColor: glowColor ?? this.glowColor,
      glowBlur: glowBlur ?? this.glowBlur,
      hasBackgroundBorder: hasBackgroundBorder ?? this.hasBackgroundBorder,
      backgroundBorderColor: backgroundBorderColor ?? this.backgroundBorderColor,
      backgroundBorderWidth: backgroundBorderWidth ?? this.backgroundBorderWidth,
      accentColor: accentColor ?? this.accentColor,
      accentGradient: clearAccentGradient ? null : (accentGradient ?? this.accentGradient),
      accentOpacity: accentOpacity ?? this.accentOpacity,
      accentFontFamily: clearAccentFont ? null : (accentFontFamily ?? this.accentFontFamily),
      accentFontWeightValue: accentFontWeightValue ?? this.accentFontWeightValue,
      accentIsItalic: accentIsItalic ?? this.accentIsItalic,
      accentScale: accentScale ?? this.accentScale,
      accentHasBackground: accentHasBackground ?? this.accentHasBackground,
      accentBackgroundColor: accentBackgroundColor ?? this.accentBackgroundColor,
      accentBackgroundGradient: clearAccentBackgroundGradient ? null : (accentBackgroundGradient ?? this.accentBackgroundGradient),
      accentBackgroundOpacity: accentBackgroundOpacity ?? this.accentBackgroundOpacity,
      accentBackgroundRadius: accentBackgroundRadius ?? this.accentBackgroundRadius,
      accentBackgroundPaddingX: accentBackgroundPaddingX ?? this.accentBackgroundPaddingX,
      accentBackgroundPaddingY: accentBackgroundPaddingY ?? this.accentBackgroundPaddingY,
      accentAnimationType: accentAnimationType ?? this.accentAnimationType,
      accentEasing: accentEasing ?? this.accentEasing,
      accentAnimInMs: accentAnimInMs ?? this.accentAnimInMs,
      accentAnimOutMs: accentAnimOutMs ?? this.accentAnimOutMs,
      accentOverrideOutline: accentOverrideOutline ?? this.accentOverrideOutline,
      accentHasOutline: accentHasOutline ?? this.accentHasOutline,
      accentOutlineColor: accentOutlineColor ?? this.accentOutlineColor,
      accentOutlineWidth: accentOutlineWidth ?? this.accentOutlineWidth,
      accentOverrideShadow: accentOverrideShadow ?? this.accentOverrideShadow,
      accentHasShadow: accentHasShadow ?? this.accentHasShadow,
      accentShadowColor: accentShadowColor ?? this.accentShadowColor,
      accentShadowBlur: accentShadowBlur ?? this.accentShadowBlur,
      accentShadowOffsetX: accentShadowOffsetX ?? this.accentShadowOffsetX,
      accentShadowOffsetY: accentShadowOffsetY ?? this.accentShadowOffsetY,
      effectMode: effectMode ?? this.effectMode,
      layoutMode: layoutMode ?? this.layoutMode,
      lineGap: lineGap ?? this.lineGap,
      emojiScaleMode: emojiScaleMode ?? this.emojiScaleMode,
      emojiScale: emojiScale ?? this.emojiScale,
      wordTimings: wordTimings ?? this.wordTimings,
      spanStyles: spanStyles ?? this.spanStyles,
      positionX: positionX ?? this.positionX,
      positionY: positionY ?? this.positionY,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      opacity: opacity ?? this.opacity,
      animationType: animationType ?? this.animationType,
      animationDurationMs: animationDurationMs ?? this.animationDurationMs,
      animationOutDurationMs: animationOutDurationMs ?? this.animationOutDurationMs,
      easing: easing ?? this.easing,
      isMarked: isMarked ?? this.isMarked,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    if (trackId != null) 'trackId': trackId,
    'text': text,
    'startMs': startMs,
    'durationMs': durationMs,
    'fontFilePath': fontFilePath,
    'fontFamily': fontFamily,
    'fontSize': fontSize,
    'textColor': textColor.toARGB32(),
    if (textGradient != null) 'textGradient': textGradient!.toJson(),
    'hasShadow': hasShadow,
    'shadowColor': shadowColor.toARGB32(),
    'shadowBlur': shadowBlur,
    'shadowOffsetX': shadowOffsetX,
    'shadowOffsetY': shadowOffsetY,
    'hasOutline': hasOutline,
    'outlineColor': outlineColor.toARGB32(),
    'outlineWidth': outlineWidth,
    'hasBackground': hasBackground,
    'backgroundColor': backgroundColor.toARGB32(),
    if (backgroundGradient != null) 'backgroundGradient': backgroundGradient!.toJson(),
    'backgroundOpacity': backgroundOpacity,
    'backgroundRadius': backgroundRadius,
    'backgroundPaddingX': backgroundPaddingX,
    'backgroundPaddingY': backgroundPaddingY,
    'isBold': isBold,
    'isItalic': isItalic,
    'isUppercase': isUppercase,
    'isLowercase': isLowercase,
    'fontWeightValue': fontWeightValue,
    'textAlign': textAlign.name,
    'letterSpacing': letterSpacing,
    'wordSpacing': wordSpacing,
    'lineHeight': lineHeight,
    'textOpacity': textOpacity,
    'hasGlow': hasGlow,
    'glowColor': glowColor.toARGB32(),
    'glowBlur': glowBlur,
    'hasBackgroundBorder': hasBackgroundBorder,
    'backgroundBorderColor': backgroundBorderColor.toARGB32(),
    'backgroundBorderWidth': backgroundBorderWidth,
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
    'effectMode': effectMode.name,
    'layoutMode': layoutMode.name,
    'lineGap': lineGap,
    'emojiScaleMode': emojiScaleMode.name,
    'emojiScale': emojiScale,
    if (wordTimings.isNotEmpty) 'wordTimings': wordTimings.map((w) => w.toJson()).toList(),
    if (spanStyles.isNotEmpty) 'spanStyles': spanStyles.map((s) => s.toJson()).toList(),
    'positionX': positionX,
    'positionY': positionY,
    'scale': scale,
    'rotation': rotation,
    'opacity': opacity,
    'animationType': animationType.name,
    'animationDurationMs': animationDurationMs,
    'animationOutDurationMs': animationOutDurationMs,
    'easing': easing.name,
    'isMarked': isMarked,
  };

  factory TextOverlayItem.fromJson(Map<String, dynamic> json) => TextOverlayItem(
    id: json['id'] as String,
    trackId: json['trackId'] as String?,
    text: json['text'] as String,
    startMs: json['startMs'] as int,
    durationMs: json['durationMs'] as int? ?? 3000,
    fontFilePath: json['fontFilePath'] as String?,
    fontFamily: json['fontFamily'] as String? ?? 'Roboto',
    fontSize: (json['fontSize'] as num?)?.toDouble() ?? 36.0,
    textColor: json['textColor'] != null ? Color(json['textColor'] as int) : Colors.white,
    textGradient: GradientSpec.fromJson(json['textGradient']),
    hasShadow: json['hasShadow'] as bool? ?? true,
    shadowColor: json['shadowColor'] != null ? Color(json['shadowColor'] as int) : Colors.black87,
    shadowBlur: (json['shadowBlur'] as num?)?.toDouble() ?? 6.0,
    shadowOffsetX: (json['shadowOffsetX'] as num?)?.toDouble() ?? 2.0,
    shadowOffsetY: (json['shadowOffsetY'] as num?)?.toDouble() ?? 2.0,
    hasOutline: json['hasOutline'] as bool? ?? false,
    outlineColor: json['outlineColor'] != null ? Color(json['outlineColor'] as int) : Colors.black,
    outlineWidth: (json['outlineWidth'] as num?)?.toDouble() ?? 2.0,
    hasBackground: json['hasBackground'] as bool? ?? false,
    backgroundColor: json['backgroundColor'] != null ? Color(json['backgroundColor'] as int) : Colors.black,
    backgroundGradient: GradientSpec.fromJson(json['backgroundGradient']),
    backgroundOpacity: (json['backgroundOpacity'] as num?)?.toDouble() ?? 0.75,
    backgroundRadius: (json['backgroundRadius'] as num?)?.toDouble() ?? 8.0,
    backgroundPaddingX: (json['backgroundPaddingX'] as num?)?.toDouble() ?? 14.0,
    backgroundPaddingY: (json['backgroundPaddingY'] as num?)?.toDouble() ?? 8.0,
    isBold: json['isBold'] as bool? ?? true,
    isItalic: json['isItalic'] as bool? ?? false,
    isUppercase: json['isUppercase'] as bool? ?? false,
    isLowercase: json['isLowercase'] as bool? ?? false,
    fontWeightValue: json['fontWeightValue'] as int? ?? ((json['isBold'] as bool? ?? true) ? 700 : 400),
    textAlign: TextAlign.values.firstWhere((e) => e.name == json['textAlign'], orElse: () => TextAlign.center),
    letterSpacing: (json['letterSpacing'] as num?)?.toDouble() ?? 0.0,
    wordSpacing: (json['wordSpacing'] as num?)?.toDouble() ?? 8.0,
    lineHeight: (json['lineHeight'] as num?)?.toDouble() ?? 1.2,
    textOpacity: (json['textOpacity'] as num?)?.toDouble() ?? 1.0,
    hasGlow: json['hasGlow'] as bool? ?? false,
    glowColor: json['glowColor'] != null ? Color(json['glowColor'] as int) : const Color(0xFF22D3EE),
    glowBlur: (json['glowBlur'] as num?)?.toDouble() ?? 14.0,
    hasBackgroundBorder: json['hasBackgroundBorder'] as bool? ?? false,
    backgroundBorderColor: json['backgroundBorderColor'] != null ? Color(json['backgroundBorderColor'] as int) : const Color(0x66FFFFFF),
    backgroundBorderWidth: (json['backgroundBorderWidth'] as num?)?.toDouble() ?? 1.2,
    accentColor: json['accentColor'] != null ? Color(json['accentColor'] as int) : const Color(0xFFFACC15),
    accentGradient: GradientSpec.fromJson(json['accentGradient']),
    accentOpacity: (json['accentOpacity'] as num?)?.toDouble() ?? 1.0,
    accentFontFamily: json['accentFontFamily'] as String?,
    accentFontWeightValue: json['accentFontWeightValue'] as int?,
    accentIsItalic: json['accentIsItalic'] as bool?,
    accentScale: (json['accentScale'] as num?)?.toDouble() ?? 1.0,
    accentHasBackground: json['accentHasBackground'] as bool? ?? false,
    accentBackgroundColor: json['accentBackgroundColor'] != null ? Color(json['accentBackgroundColor'] as int) : const Color(0xFF6366F1),
    accentBackgroundGradient: GradientSpec.fromJson(json['accentBackgroundGradient']),
    accentBackgroundOpacity: (json['accentBackgroundOpacity'] as num?)?.toDouble() ?? 0.9,
    accentBackgroundRadius: (json['accentBackgroundRadius'] as num?)?.toDouble() ?? 6.0,
    accentBackgroundPaddingX: (json['accentBackgroundPaddingX'] as num?)?.toDouble() ?? 6.0,
    accentBackgroundPaddingY: (json['accentBackgroundPaddingY'] as num?)?.toDouble() ?? 2.0,
    accentAnimationType: TextAnimationType.values.firstWhere((e) => e.name == json['accentAnimationType'], orElse: () => TextAnimationType.none),
    accentEasing: KeyframeEasing.values.firstWhere((e) => e.name == json['accentEasing'], orElse: () => KeyframeEasing.easeOutBack),
    accentAnimInMs: json['accentAnimInMs'] as int? ?? 140,
    accentAnimOutMs: json['accentAnimOutMs'] as int? ?? 120,
    accentOverrideOutline: json['accentOverrideOutline'] as bool? ?? false,
    accentHasOutline: json['accentHasOutline'] as bool? ?? true,
    accentOutlineColor: json['accentOutlineColor'] != null ? Color(json['accentOutlineColor'] as int) : Colors.black,
    accentOutlineWidth: (json['accentOutlineWidth'] as num?)?.toDouble() ?? 3.0,
    accentOverrideShadow: json['accentOverrideShadow'] as bool? ?? false,
    accentHasShadow: json['accentHasShadow'] as bool? ?? true,
    accentShadowColor: json['accentShadowColor'] != null ? Color(json['accentShadowColor'] as int) : Colors.black87,
    accentShadowBlur: (json['accentShadowBlur'] as num?)?.toDouble() ?? 6.0,
    accentShadowOffsetX: (json['accentShadowOffsetX'] as num?)?.toDouble() ?? 2.0,
    accentShadowOffsetY: (json['accentShadowOffsetY'] as num?)?.toDouble() ?? 2.0,
    effectMode: CaptionEffectMode.values.firstWhere((e) => e.name == json['effectMode'], orElse: () => CaptionEffectMode.none),
    layoutMode: CaptionLayoutMode.values.firstWhere((e) => e.name == json['layoutMode'], orElse: () => CaptionLayoutMode.singleLine),
    lineGap: (json['lineGap'] as num?)?.toDouble() ?? 6.0,
    emojiScaleMode: EmojiScaleMode.values.firstWhere((e) => e.name == json['emojiScaleMode'], orElse: () => EmojiScaleMode.withSentence),
    emojiScale: (json['emojiScale'] as num?)?.toDouble() ?? 1.0,
    wordTimings: (json['wordTimings'] as List?)?.map((e) => AudioWordCue.fromJson(e as Map<String, dynamic>)).toList() ?? const [],
    spanStyles: (json['spanStyles'] as List?)?.map((e) => TextSpanStyleOverride.fromJson(e as Map<String, dynamic>)).toList() ?? const [],
    positionX: (json['positionX'] as num?)?.toDouble() ?? 0.0,
    positionY: (json['positionY'] as num?)?.toDouble() ?? 0.7,
    scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
    rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
    opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
    animationType: TextAnimationType.values.firstWhere((e) => e.name == json['animationType'], orElse: () => TextAnimationType.fadeIn),
    animationDurationMs: json['animationDurationMs'] as int? ?? 350,
    animationOutDurationMs: json['animationOutDurationMs'] as int? ?? 350,
    easing: KeyframeEasing.values.firstWhere((e) => e.name == json['easing'], orElse: () => KeyframeEasing.easeInOut),
    isMarked: json['isMarked'] as bool? ?? false,
  );
}
