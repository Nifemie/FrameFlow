import 'package:flutter/material.dart';
import '../models/audio_clip_item.dart';
import '../models/keyframe_item.dart';
import '../models/text_overlay_item.dart';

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
  final double lineHeight;
  final TextAlign textAlign;
  final Color textColor;
  final Color accentColor;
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
  final double backgroundOpacity;
  final double backgroundRadius;
  final double backgroundPaddingX;
  final double backgroundPaddingY;
  final bool hasBackgroundBorder;
  final Color backgroundBorderColor;
  final double backgroundBorderWidth;
  final CaptionEffectMode effectMode;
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
    this.lineHeight = 1.2,
    this.textAlign = TextAlign.center,
    this.textColor = Colors.white,
    this.accentColor = const Color(0xFFFACC15),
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
    this.backgroundOpacity = 0.78,
    this.backgroundRadius = 8.0,
    this.backgroundPaddingX = 14.0,
    this.backgroundPaddingY = 8.0,
    this.hasBackgroundBorder = false,
    this.backgroundBorderColor = const Color(0x66FFFFFF),
    this.backgroundBorderWidth = 1.2,
    this.effectMode = CaptionEffectMode.none,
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
      lineHeight: lineHeight,
      textAlign: textAlign,
      textColor: textColor,
      accentColor: accentColor,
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
      backgroundOpacity: backgroundOpacity,
      backgroundRadius: backgroundRadius,
      backgroundPaddingX: backgroundPaddingX,
      backgroundPaddingY: backgroundPaddingY,
      hasBackgroundBorder: hasBackgroundBorder,
      backgroundBorderColor: backgroundBorderColor,
      backgroundBorderWidth: backgroundBorderWidth,
      effectMode: effectMode,
      wordTimings: wordTimings,
      positionX: positionX,
      positionY: positionY,
      scale: scale,
      animationType: animationType,
      animationDurationMs: animInMs,
      animationOutDurationMs: animOutMs,
      easing: easing,
    );
  }
}

/// 100 fully-editable video caption styles across Categories A–J.
class CaptionPresetsLibrary {
  static const List<String> categories = [
    'All',
    'A · Clean & Minimal',
    'B · Word Highlight',
    'C · Karaoke & Sync',
    'D · Viral & Creator',
    'E · Kinetic & Animated',
    'F · Boxed & Labels',
    'G · Editorial & Story',
    'H · Neon & Futuristic',
    'I · Comic & Playful',
    'J · TV, News & Gaming',
  ];

  static final List<CaptionPreset> presets = _build100Presets();

  static List<CaptionPreset> byCategory(String category) {
    if (category == 'All') return presets;
    return presets.where((p) => p.category == category).toList();
  }

  static List<CaptionPreset> _build100Presets() => const [
        // CATEGORY A – CLEAN, MINIMALIST AND PROFESSIONAL CAPTIONS (1–10)
        CaptionPreset(
          id: 'a01', name: '1. Classic White Subtitle', category: 'A · Clean & Minimal',
          fontFamily: 'Roboto', fontSize: 32, fontWeightValue: 500, positionY: 0.78,
          hasShadow: true, shadowBlur: 4, hasOutline: true, outlineWidth: 1.5,
          animationType: TextAnimationType.fadeBoth, animInMs: 180, animOutMs: 180, wordsPerCaption: 7,
        ),
        CaptionPreset(
          id: 'a02', name: '2. Classic Bold Subtitle', category: 'A · Clean & Minimal',
          fontFamily: 'Montserrat', fontSize: 38, fontWeightValue: 700, positionY: 0.74,
          hasOutline: true, outlineWidth: 2.5, hasShadow: true, shadowBlur: 6,
          animationType: TextAnimationType.fadeIn, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'a03', name: '3. Transparent Black Background', category: 'A · Clean & Minimal',
          fontFamily: 'Roboto', fontSize: 32, fontWeightValue: 500, positionY: 0.78,
          hasBackground: true, backgroundColor: Colors.black, backgroundOpacity: 0.65, backgroundRadius: 4,
          backgroundPaddingX: 16, backgroundPaddingY: 8, hasShadow: false,
          animationType: TextAnimationType.fadeBoth, wordsPerCaption: 7,
        ),
        CaptionPreset(
          id: 'a04', name: '4. Rounded Black Caption Pill', category: 'A · Clean & Minimal',
          fontFamily: 'Poppins', fontSize: 33, fontWeightValue: 600, positionY: 0.75,
          hasBackground: true, backgroundColor: Color(0xFF111318), backgroundOpacity: 0.88, backgroundRadius: 40,
          backgroundPaddingX: 20, backgroundPaddingY: 9, hasBackgroundBorder: true, backgroundBorderColor: Colors.white24,
          animationType: TextAnimationType.popScale, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'a05', name: '5. Clean Cut Caption', category: 'A · Clean & Minimal',
          fontFamily: 'Montserrat', fontSize: 33, fontWeightValue: 500, positionY: 0.75,
          textColor: Color(0xFF1F2937), hasBackground: true, backgroundColor: Color(0xFFF3EFE6),
          backgroundOpacity: 0.92, backgroundRadius: 8, backgroundPaddingX: 16, backgroundPaddingY: 8,
          hasShadow: false, animationType: TextAnimationType.fadeIn, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'a06', name: '6. Minimal Lowercase Captions', category: 'A · Clean & Minimal',
          fontFamily: 'Roboto', fontSize: 31, fontWeightValue: 400, lowercase: true, letterSpacing: 1.0,
          positionY: 0.76, hasShadow: true, shadowBlur: 5, animationType: TextAnimationType.fadeBoth, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'a07', name: '7. Thin Elegant Captions', category: 'A · Clean & Minimal',
          fontFamily: 'Montserrat', fontSize: 30, fontWeightValue: 300, letterSpacing: 1.6,
          textColor: Color(0xFFFAF7F0), positionY: 0.76, hasShadow: true, shadowBlur: 4,
          animationType: TextAnimationType.fadeBoth, animInMs: 280, animOutMs: 280, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'a08', name: '8. Editorial Minimalist', category: 'A · Clean & Minimal',
          fontFamily: 'Playfair Display', fontSize: 34, fontWeightValue: 500, textColor: Color(0xFFFAF5EA),
          positionY: 0.74, hasBackground: true, backgroundColor: Color(0xFF141210), backgroundOpacity: 0.55,
          backgroundRadius: 4, animationType: TextAnimationType.slideUp, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'a09', name: '9. Hush Captions', category: 'A · Clean & Minimal',
          fontFamily: 'Roboto', fontSize: 31, fontWeightValue: 400, lowercase: true,
          textColor: Color(0x99E5E7EB), accentColor: Colors.white, effectMode: CaptionEffectMode.activeWordColor,
          positionY: 0.75, hasShadow: true, shadowBlur: 4, animationType: TextAnimationType.fadeIn, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'a10', name: '10. Scrolling Line Rise', category: 'A · Clean & Minimal',
          fontFamily: 'Montserrat', fontSize: 34, fontWeightValue: 600, positionY: 0.72,
          hasShadow: true, shadowBlur: 6, animationType: TextAnimationType.slideUp, animInMs: 220, wordsPerCaption: 5,
        ),

        // CATEGORY B – WORD HIGHLIGHT AND EMPHASIS CAPTIONS (11–20)
        CaptionPreset(
          id: 'b11', name: '11. Active Word Colour Highlight', category: 'B · Word Highlight',
          fontFamily: 'Montserrat', fontSize: 40, fontWeightValue: 800, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 3, positionY: 0.66, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'b12', name: '12. Highlight Box Captions', category: 'B · Word Highlight',
          fontFamily: 'Poppins', fontSize: 38, fontWeightValue: 800, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.activeWordBox,
          hasShadow: true, positionY: 0.68, animationType: TextAnimationType.fadeIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'b13', name: '13. Underline Sweep Captions', category: 'B · Word Highlight',
          fontFamily: 'Montserrat', fontSize: 36, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.underlineSweep,
          hasOutline: true, outlineWidth: 2, positionY: 0.70, animationType: TextAnimationType.fadeIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'b14', name: '14. Active Word Glow', category: 'B · Word Highlight',
          fontFamily: 'Poppins', fontSize: 39, fontWeightValue: 800, textColor: Colors.white,
          accentColor: Color(0xFF22D3EE), effectMode: CaptionEffectMode.activeWordColor,
          hasGlow: true, glowColor: Color(0xFF22D3EE), glowBlur: 14, hasOutline: true, outlineWidth: 2,
          positionY: 0.66, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'b15', name: '15. Zooming Keyword', category: 'B · Word Highlight',
          fontFamily: 'Montserrat', fontSize: 42, fontWeightValue: 900, textColor: Colors.white,
          accentColor: Color(0xFF38BDF8), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 3.5, positionY: 0.64,
          animationType: TextAnimationType.popScale, easing: KeyframeEasing.easeOutBack, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'b16', name: '16. Alternating Colour Captions', category: 'B · Word Highlight',
          fontFamily: 'Poppins', fontSize: 38, fontWeightValue: 800, textColor: Color(0xFFFEF08A),
          accentColor: Color(0xFFFF6600), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 3, positionY: 0.66, animationType: TextAnimationType.fadeIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'b17', name: '17. Inverted Highlight Captions', category: 'B · Word Highlight',
          fontFamily: 'Roboto', fontSize: 36, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Colors.white, effectMode: CaptionEffectMode.activeWordBox,
          hasBackground: true, backgroundColor: Colors.black, backgroundOpacity: 0.8, backgroundRadius: 6,
          positionY: 0.70, animationType: TextAnimationType.fadeIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'b18', name: '18. Dimmed Upcoming Word', category: 'B · Word Highlight',
          fontFamily: 'Montserrat', fontSize: 36, fontWeightValue: 700, textColor: Color(0x88FFFFFF),
          accentColor: Colors.white, effectMode: CaptionEffectMode.activeWordColor,
          hasShadow: true, positionY: 0.70, animationType: TextAnimationType.fadeIn, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'b19', name: '19. Gradient Sweep Highlight', category: 'B · Word Highlight',
          fontFamily: 'Poppins', fontSize: 40, fontWeightValue: 800, textColor: Color(0xFFFDE047),
          accentColor: Color(0xFFF97316), effectMode: CaptionEffectMode.gradientText,
          hasShadow: true, shadowBlur: 8, positionY: 0.66, animationType: TextAnimationType.fadeIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'b20', name: '20. Supersize Keyword Captions', category: 'B · Word Highlight',
          fontFamily: 'Bebas Neue', fontSize: 52, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFF22C55E), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 4, positionY: 0.56, animationType: TextAnimationType.zoomIn, wordsPerCaption: 2,
        ),

        // CATEGORY C – KARAOKE AND WORD-BY-WORD CAPTIONS (21–30)
        CaptionPreset(
          id: 'c21', name: '21. Classic Karaoke Fill', category: 'C · Karaoke & Sync',
          fontFamily: 'Montserrat', fontSize: 38, fontWeightValue: 800, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 3, positionY: 0.68, animationType: TextAnimationType.none, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'c22', name: '22. Karaoke Highlight Box', category: 'C · Karaoke & Sync',
          fontFamily: 'Poppins', fontSize: 37, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFF8B5CF6), effectMode: CaptionEffectMode.activeWordBox,
          hasShadow: true, positionY: 0.68, animationType: TextAnimationType.none, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'c23', name: '23. Neon Karaoke', category: 'C · Karaoke & Sync',
          fontFamily: 'Oswald', fontSize: 40, fontWeightValue: 800, uppercase: true, textColor: Color(0xCCFFFFFF),
          accentColor: Color(0xFF00F5D4), effectMode: CaptionEffectMode.activeWordColor,
          hasGlow: true, glowColor: Color(0xFF00F5D4), glowBlur: 18, positionY: 0.66,
          animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'c24', name: '24. Gold Karaoke', category: 'C · Karaoke & Sync',
          fontFamily: 'Playfair Display', fontSize: 38, fontWeightValue: 700, textColor: Color(0xFFFEF3C7),
          accentColor: Color(0xFFF59E0B), effectMode: CaptionEffectMode.gradientText,
          hasGlow: true, glowColor: Color(0xFFD97706), glowBlur: 10, hasOutline: true, outlineWidth: 2,
          positionY: 0.68, animationType: TextAnimationType.fadeIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'c25', name: '25. Gradient Karaoke', category: 'C · Karaoke & Sync',
          fontFamily: 'Poppins', fontSize: 39, fontWeightValue: 800, textColor: Color(0xFFEC4899),
          accentColor: Color(0xFF22D3EE), effectMode: CaptionEffectMode.gradientText,
          hasOutline: true, outlineWidth: 2.5, positionY: 0.66, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'c26', name: '26. Underline Karaoke', category: 'C · Karaoke & Sync',
          fontFamily: 'Montserrat', fontSize: 36, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFF38BDF8), effectMode: CaptionEffectMode.underlineSweep,
          hasOutline: true, outlineWidth: 2, positionY: 0.70, animationType: TextAnimationType.none, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'c27', name: '27. Syllable-by-Syllable Karaoke', category: 'C · Karaoke & Sync',
          fontFamily: 'Roboto', fontSize: 38, fontWeightValue: 800, letterSpacing: 0.6,
          textColor: Colors.white, accentColor: Color(0xFF4ADE80), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 3, positionY: 0.68, animationType: TextAnimationType.fadeIn, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'c28', name: '28. Karaoke Progress Bar', category: 'C · Karaoke & Sync',
          fontFamily: 'Roboto', fontSize: 35, fontWeightValue: 600, textColor: Colors.white,
          accentColor: Color(0xFFFF6600), effectMode: CaptionEffectMode.progressBar,
          hasBackground: true, backgroundColor: Color(0xFF0F172A), backgroundOpacity: 0.75, backgroundRadius: 8,
          positionY: 0.72, animationType: TextAnimationType.fadeIn, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'c29', name: '29. Phrase-by-Phrase Karaoke', category: 'C · Karaoke & Sync',
          fontFamily: 'Montserrat', fontSize: 36, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 2.5, positionY: 0.70, animationType: TextAnimationType.fadeBoth, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'c30', name: '30. Beat-Synchronised Karaoke', category: 'C · Karaoke & Sync',
          fontFamily: 'Poppins', fontSize: 42, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFFF43F5E), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 3.5, hasGlow: true, glowColor: Color(0xFFF43F5E), glowBlur: 12,
          positionY: 0.62, animationType: TextAnimationType.bounce, wordsPerCaption: 3,
        ),

        // CATEGORY D – VIRAL, BOLD AND CREATOR-STYLE CAPTIONS (31–40)
        CaptionPreset(
          id: 'd31', name: '31. Hormozi-Style Captions', category: 'D · Viral & Creator',
          fontFamily: 'Montserrat', fontSize: 44, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFF22C55E), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 4.5, hasShadow: true, shadowBlur: 8,
          positionY: 0.62, animationType: TextAnimationType.popScale, easing: KeyframeEasing.easeOutBack, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'd32', name: '32. MrBeast-Inspired Captions', category: 'D · Viral & Creator',
          fontFamily: 'Poppins', fontSize: 48, fontWeightValue: 900, uppercase: true,
          textColor: Color(0xFFFACC15), accentColor: Color(0xFFEF4444), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 5.5, hasShadow: true, shadowBlur: 10, shadowOffsetX: 3, shadowOffsetY: 3,
          positionY: 0.56, animationType: TextAnimationType.bounce, easing: KeyframeEasing.easeOutBack, wordsPerCaption: 2,
        ),
        CaptionPreset(
          id: 'd33', name: '33. Impact Caption Style', category: 'D · Viral & Creator',
          fontFamily: 'Oswald', fontSize: 46, fontWeightValue: 900, uppercase: true, letterSpacing: -0.5,
          textColor: Colors.white, accentColor: Color(0xFFFF6600), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 4.5, positionY: 0.60, animationType: TextAnimationType.zoomIn, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'd34', name: '34. One-Word Hammer Captions', category: 'D · Viral & Creator',
          fontFamily: 'Bebas Neue', fontSize: 58, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFFFACC15),
          hasOutline: true, outlineWidth: 5.0, hasShadow: true, shadowBlur: 12,
          positionY: 0.50, animationType: TextAnimationType.popScale, wordsPerCaption: 1,
        ),
        CaptionPreset(
          id: 'd35', name: '35. Punchline Stack Captions', category: 'D · Viral & Creator',
          fontFamily: 'Montserrat', fontSize: 46, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFFEF4444), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 4, positionY: 0.56, animationType: TextAnimationType.zoomIn, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'd36', name: '36. Double-Line All-Caps', category: 'D · Viral & Creator',
          fontFamily: 'Montserrat', fontSize: 40, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, hasOutline: true, outlineWidth: 4, positionY: 0.64,
          animationType: TextAnimationType.slideUp, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'd37', name: '37. Rotating Emphasis Captions', category: 'D · Viral & Creator',
          fontFamily: 'Poppins', fontSize: 42, fontWeightValue: 800, textColor: Colors.white,
          accentColor: Color(0xFF4ADE80), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 4, positionY: 0.64, animationType: TextAnimationType.popScale, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'd38', name: '38. Number Pop Captions', category: 'D · Viral & Creator',
          fontFamily: 'Bebas Neue', fontSize: 50, fontWeightValue: 900, uppercase: true,
          textColor: Color(0xFFFDE047), accentColor: Color(0xFF22C55E), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 4.5, positionY: 0.60, animationType: TextAnimationType.popScale, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'd39', name: '39. Emotional Reaction Captions', category: 'D · Viral & Creator',
          fontFamily: 'Montserrat', fontSize: 42, fontWeightValue: 800, textColor: Colors.white,
          accentColor: Color(0xFFEF4444), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 3.5, positionY: 0.64, animationType: TextAnimationType.bounce, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'd40', name: '40. Beast Glow Captions', category: 'D · Viral & Creator',
          fontFamily: 'Poppins', fontSize: 44, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFF22C55E), effectMode: CaptionEffectMode.activeWordColor,
          hasGlow: true, glowColor: Color(0xFF22C55E), glowBlur: 18, hasOutline: true, outlineWidth: 4,
          positionY: 0.60, animationType: TextAnimationType.popScale, wordsPerCaption: 3,
        ),

        // CATEGORY E – ANIMATED AND KINETIC CAPTIONS (41–50)
        CaptionPreset(
          id: 'e41', name: '41. Pop-Up Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Poppins', fontSize: 40, fontWeightValue: 800, hasOutline: true, outlineWidth: 3.5,
          positionY: 0.65, animationType: TextAnimationType.popScale, easing: KeyframeEasing.easeOutBack,
          animInMs: 160, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'e42', name: '42. Bounce-In Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Montserrat', fontSize: 40, fontWeightValue: 800, hasOutline: true, outlineWidth: 3.5,
          positionY: 0.65, animationType: TextAnimationType.bounce, easing: KeyframeEasing.easeOutBack,
          animInMs: 280, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'e43', name: '43. Jelly Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Poppins', fontSize: 42, fontWeightValue: 900, textColor: Color(0xFFFEF08A),
          hasOutline: true, outlineWidth: 4, positionY: 0.64,
          animationType: TextAnimationType.bounce, easing: KeyframeEasing.easeOutBack, animInMs: 320, wordsPerCaption: 2,
        ),
        CaptionPreset(
          id: 'e44', name: '44. Stamp Slam Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Oswald', fontSize: 48, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, hasOutline: true, outlineWidth: 4.5, shadowOffsetX: 4, shadowOffsetY: 4,
          positionY: 0.58, animationType: TextAnimationType.zoomIn, animInMs: 120, wordsPerCaption: 2,
        ),
        CaptionPreset(
          id: 'e45', name: '45. Zoom Punch Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Montserrat', fontSize: 46, fontWeightValue: 900, uppercase: true,
          hasOutline: true, outlineWidth: 4, positionY: 0.60,
          animationType: TextAnimationType.zoomIn, easing: KeyframeEasing.easeOut, animInMs: 140, wordsPerCaption: 2,
        ),
        CaptionPreset(
          id: 'e46', name: '46. Shake Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Oswald', fontSize: 44, fontWeightValue: 900, uppercase: true,
          textColor: Color(0xFFFCA5A5), hasOutline: true, outlineWidth: 4,
          positionY: 0.62, animationType: TextAnimationType.rotateIn, animInMs: 180, wordsPerCaption: 2,
        ),
        CaptionPreset(
          id: 'e47', name: '47. Slide-Up Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Roboto', fontSize: 36, fontWeightValue: 600, hasOutline: true, outlineWidth: 2,
          positionY: 0.72, animationType: TextAnimationType.slideUp, animInMs: 220, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'e48', name: '48. Typewriter Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Courier New', fontSize: 32, fontWeightValue: 700, textColor: Color(0xFF4ADE80),
          hasBackground: true, backgroundColor: Color(0xFF090D0A), backgroundOpacity: 0.85, backgroundRadius: 6,
          positionY: 0.72, animationType: TextAnimationType.typewriter, animInMs: 420, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'e49', name: '49. Wave Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Poppins', fontSize: 38, fontWeightValue: 700, textColor: Color(0xFF7DD3FC),
          hasOutline: true, outlineWidth: 2.5, positionY: 0.66,
          animationType: TextAnimationType.slideDown, animInMs: 260, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'e50', name: '50. Blur-to-Clear Captions', category: 'E · Kinetic & Animated',
          fontFamily: 'Montserrat', fontSize: 36, fontWeightValue: 700, textColor: Colors.white,
          hasGlow: true, glowColor: Colors.white54, glowBlur: 8, positionY: 0.70,
          animationType: TextAnimationType.fadeBoth, animInMs: 320, wordsPerCaption: 5,
        ),

        // CATEGORY F – BOXED, BLOCKED AND LABEL-BASED CAPTIONS (51–60)
        CaptionPreset(
          id: 'f51', name: '51. Classic Highlight Pill', category: 'F · Boxed & Labels',
          fontFamily: 'Poppins', fontSize: 36, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.activeWordBox,
          positionY: 0.70, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'f52', name: '52. Individual Word Chips', category: 'F · Boxed & Labels',
          fontFamily: 'Poppins', fontSize: 34, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFFFF6600), backgroundColor: Color(0xFF1E293B),
          effectMode: CaptionEffectMode.wordChips, positionY: 0.68,
          animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'f53', name: '53. Lower-Third Caption Labels', category: 'F · Boxed & Labels',
          fontFamily: 'Roboto', fontSize: 30, fontWeightValue: 600, textAlign: TextAlign.left,
          positionX: -0.6, positionY: 0.80, accentColor: Color(0xFF3B82F6),
          effectMode: CaptionEffectMode.sideRail, hasBackground: true, backgroundColor: Color(0xFF0F172A),
          backgroundOpacity: 0.88, backgroundRadius: 4, animationType: TextAnimationType.slideLeft, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'f54', name: '54. Stacked Contrast Blocks', category: 'F · Boxed & Labels',
          fontFamily: 'Montserrat', fontSize: 36, fontWeightValue: 900, uppercase: true,
          textColor: Colors.black, hasBackground: true, backgroundColor: Color(0xFFFACC15),
          backgroundOpacity: 0.96, backgroundRadius: 2, backgroundPaddingX: 16, backgroundPaddingY: 6,
          hasShadow: false, positionY: 0.68, animationType: TextAnimationType.slideUp, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'f55', name: '55. Speech Bubble Captions', category: 'F · Boxed & Labels',
          fontFamily: 'Poppins', fontSize: 34, fontWeightValue: 700, textColor: Color(0xFF111827),
          hasBackground: true, backgroundColor: Colors.white, backgroundOpacity: 0.98, backgroundRadius: 24,
          backgroundPaddingX: 20, backgroundPaddingY: 12, hasBackgroundBorder: true,
          backgroundBorderColor: Colors.black, backgroundBorderWidth: 2.5, hasShadow: false,
          positionY: 0.68, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'f56', name: '56. Quote Card Captions', category: 'F · Boxed & Labels',
          fontFamily: 'Playfair Display', fontSize: 33, fontWeightValue: 600, isItalic: true,
          textColor: Color(0xFFFAF5EA), hasBackground: true, backgroundColor: Color(0xFF1C1917),
          backgroundOpacity: 0.90, backgroundRadius: 12, backgroundPaddingX: 22, backgroundPaddingY: 14,
          hasBackgroundBorder: true, backgroundBorderColor: Color(0x88D4AF37),
          positionY: 0.68, animationType: TextAnimationType.fadeIn, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'f57', name: '57. Vertical Ribbon Captions', category: 'F · Boxed & Labels',
          fontFamily: 'Montserrat', fontSize: 34, fontWeightValue: 700, textAlign: TextAlign.left,
          accentColor: Color(0xFFEC4899), effectMode: CaptionEffectMode.sideRail,
          hasBackground: true, backgroundColor: Color(0xFF18181B), backgroundOpacity: 0.82, backgroundRadius: 4,
          positionY: 0.72, animationType: TextAnimationType.slideLeft, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'f58', name: '58. Dual-Bar Captions', category: 'F · Boxed & Labels',
          fontFamily: 'Montserrat', fontSize: 35, fontWeightValue: 800, uppercase: true,
          textColor: Colors.white, hasBackground: true, backgroundColor: Color(0xFFDC2626),
          backgroundOpacity: 0.92, backgroundRadius: 4, backgroundPaddingX: 18, backgroundPaddingY: 8,
          hasBackgroundBorder: true, backgroundBorderColor: Colors.white, backgroundBorderWidth: 1.5,
          positionY: 0.70, animationType: TextAnimationType.slideRight, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'f59', name: '59. Tape Label Captions', category: 'F · Boxed & Labels',
          fontFamily: 'Courier New', fontSize: 33, fontWeightValue: 700, textColor: Color(0xFF1E293B),
          hasBackground: true, backgroundColor: Color(0xFFFDE68A), backgroundOpacity: 0.95, backgroundRadius: 2,
          backgroundPaddingX: 16, backgroundPaddingY: 6, hasShadow: true, shadowBlur: 4,
          positionY: 0.70, animationType: TextAnimationType.rotateIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'f60', name: '60. Newspaper Headline Banner', category: 'F · Boxed & Labels',
          fontFamily: 'Georgia', fontSize: 34, fontWeightValue: 700, textColor: Color(0xFF111827),
          hasBackground: true, backgroundColor: Color(0xFFF9FAFB), backgroundOpacity: 0.96, backgroundRadius: 2,
          backgroundPaddingX: 20, backgroundPaddingY: 10, hasBackgroundBorder: true,
          backgroundBorderColor: Color(0xFF111827), backgroundBorderWidth: 1.5, hasShadow: false,
          positionY: 0.74, animationType: TextAnimationType.slideUp, wordsPerCaption: 6,
        ),

        // CATEGORY G – EDITORIAL, ELEGANT AND STORYTELLING CAPTIONS (61–70)
        CaptionPreset(
          id: 'g61', name: '61. Magazine Serif Captions', category: 'G · Editorial & Story',
          fontFamily: 'Playfair Display', fontSize: 36, fontWeightValue: 600, textColor: Color(0xFFFAF7F0),
          positionY: 0.72, hasShadow: true, shadowBlur: 6, animationType: TextAnimationType.fadeBoth, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'g62', name: '62. Editorial Quote Captions', category: 'G · Editorial & Story',
          fontFamily: 'Playfair Display', fontSize: 35, fontWeightValue: 500, isItalic: true,
          textColor: Color(0xFFFEF3C7), hasBackground: true, backgroundColor: Colors.black, backgroundOpacity: 0.55,
          backgroundRadius: 10, positionY: 0.68, animationType: TextAnimationType.fadeIn, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'g63', name: '63. Storybook Captions', category: 'G · Editorial & Story',
          fontFamily: 'Georgia', fontSize: 33, fontWeightValue: 400, textColor: Color(0xFF292524),
          hasBackground: true, backgroundColor: Color(0xFFFEF6E4), backgroundOpacity: 0.92, backgroundRadius: 8,
          backgroundPaddingX: 18, backgroundPaddingY: 10, hasShadow: false,
          positionY: 0.74, animationType: TextAnimationType.fadeBoth, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'g64', name: '64. Quiet Luxury Captions', category: 'G · Editorial & Story',
          fontFamily: 'Montserrat', fontSize: 30, fontWeightValue: 300, letterSpacing: 2.2,
          textColor: Color(0xFFE7E5E4), positionY: 0.76, hasShadow: true, shadowBlur: 4,
          animationType: TextAnimationType.fadeBoth, animInMs: 320, animOutMs: 320, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'g65', name: '65. Headline & Supporting-Line', category: 'G · Editorial & Story',
          fontFamily: 'Oswald', fontSize: 40, fontWeightValue: 700, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFFF59E0B), effectMode: CaptionEffectMode.underlineSweep,
          positionY: 0.68, animationType: TextAnimationType.slideUp, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'g66', name: '66. Serif Keyword Pop', category: 'G · Editorial & Story',
          fontFamily: 'Playfair Display', fontSize: 38, fontWeightValue: 700, isItalic: true,
          textColor: Colors.white, accentColor: Color(0xFFFDE047), effectMode: CaptionEffectMode.activeWordColor,
          hasShadow: true, positionY: 0.68, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'g67', name: '67. Handwritten Underline', category: 'G · Editorial & Story',
          fontFamily: 'Poppins', fontSize: 36, fontWeightValue: 600, textColor: Colors.white,
          accentColor: Color(0xFFEF4444), effectMode: CaptionEffectMode.underlineSweep,
          hasShadow: true, positionY: 0.70, animationType: TextAnimationType.fadeIn, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'g68', name: '68. Chalkboard Captions', category: 'G · Editorial & Story',
          fontFamily: 'Georgia', fontSize: 35, fontWeightValue: 600, textColor: Color(0xFFF8FAFC),
          hasBackground: true, backgroundColor: Color(0xFF14241B), backgroundOpacity: 0.90, backgroundRadius: 6,
          hasBackgroundBorder: true, backgroundBorderColor: Color(0xFF78350F), backgroundBorderWidth: 2.0,
          positionY: 0.70, animationType: TextAnimationType.typewriter, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'g69', name: '69. Marker-Note Captions', category: 'G · Editorial & Story',
          fontFamily: 'Poppins', fontSize: 36, fontWeightValue: 800, textColor: Color(0xFF111827),
          hasBackground: true, backgroundColor: Color(0xFFFEF08A), backgroundOpacity: 0.92, backgroundRadius: 4,
          backgroundPaddingX: 14, backgroundPaddingY: 6, hasShadow: false,
          positionY: 0.68, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'g70', name: '70. Doodle Captions', category: 'G · Editorial & Story',
          fontFamily: 'Poppins', fontSize: 37, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFFF472B6), effectMode: CaptionEffectMode.underlineSweep,
          hasOutline: true, outlineWidth: 2.5, positionY: 0.68, animationType: TextAnimationType.bounce, wordsPerCaption: 4,
        ),

        // CATEGORY H – NEON, GRADIENT, CHROME AND FUTURISTIC CAPTIONS (71–80)
        CaptionPreset(
          id: 'h71', name: '71. Neon Tube Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Poppins', fontSize: 40, fontWeightValue: 700, textColor: Color(0xFFECFEFF),
          hasGlow: true, glowColor: Color(0xFF06B6D4), glowBlur: 18, hasOutline: true, outlineColor: Color(0xFF0891B2), outlineWidth: 1.8,
          positionY: 0.66, animationType: TextAnimationType.fadeIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'h72', name: '72. Pink Glow Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Poppins', fontSize: 40, fontWeightValue: 700, textColor: Color(0xFFFDF2F8),
          hasGlow: true, glowColor: Color(0xFFEC4899), glowBlur: 18, hasOutline: true, outlineColor: Color(0xFFDB2777), outlineWidth: 1.5,
          positionY: 0.66, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'h73', name: '73. Cyberpunk Cyan Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Oswald', fontSize: 40, fontWeightValue: 700, uppercase: true, letterSpacing: 1.5,
          textColor: Color(0xFF22D3EE), hasGlow: true, glowColor: Color(0xFF06B6D4), glowBlur: 14,
          hasBackground: true, backgroundColor: Color(0xFF090D16), backgroundOpacity: 0.85, backgroundRadius: 2,
          hasBackgroundBorder: true, backgroundBorderColor: Color(0xFF22D3EE), backgroundBorderWidth: 1.2,
          positionY: 0.68, animationType: TextAnimationType.slideLeft, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'h74', name: '74. Sunset Gradient Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Montserrat', fontSize: 42, fontWeightValue: 900, textColor: Color(0xFFFDE047),
          accentColor: Color(0xFFEC4899), effectMode: CaptionEffectMode.gradientText,
          hasShadow: true, shadowBlur: 8, positionY: 0.66, animationType: TextAnimationType.fadeIn, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'h75', name: '75. Chrome Y2K Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Montserrat', fontSize: 44, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFF64748B), effectMode: CaptionEffectMode.gradientText,
          hasOutline: true, outlineColor: Color(0xFF0F172A), outlineWidth: 3.0, hasShadow: true, shadowBlur: 10,
          positionY: 0.62, animationType: TextAnimationType.zoomIn, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'h76', name: '76. 3D Extruded Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Oswald', fontSize: 48, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFFDC2626), effectMode: CaptionEffectMode.extrude3d,
          hasOutline: true, outlineWidth: 3, positionY: 0.60, animationType: TextAnimationType.popScale, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'h77', name: '77. Long Shadow Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Montserrat', fontSize: 44, fontWeightValue: 900, uppercase: true,
          textColor: Color(0xFFFACC15), accentColor: Colors.black, effectMode: CaptionEffectMode.extrude3d,
          hasShadow: true, shadowBlur: 0, shadowOffsetX: 5, shadowOffsetY: 5,
          positionY: 0.62, animationType: TextAnimationType.slideUp, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'h78', name: '78. RGB Glitch Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Courier New', fontSize: 40, fontWeightValue: 800, uppercase: true,
          textColor: Colors.white, effectMode: CaptionEffectMode.rgbGlitch,
          hasBackground: true, backgroundColor: Colors.black, backgroundOpacity: 0.65, backgroundRadius: 4,
          positionY: 0.66, animationType: TextAnimationType.zoomIn, animInMs: 120, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'h79', name: '79. VHS Retro Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Courier New', fontSize: 34, fontWeightValue: 700, uppercase: true, letterSpacing: 1.2,
          textColor: Color(0xFFE2E8F0), effectMode: CaptionEffectMode.rgbGlitch,
          hasBackground: true, backgroundColor: Color(0xFF0A0A0A), backgroundOpacity: 0.78, backgroundRadius: 2,
          positionY: 0.74, animationType: TextAnimationType.fadeIn, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'h80', name: '80. Arcade Pixel Captions', category: 'H · Neon & Futuristic',
          fontFamily: 'Courier New', fontSize: 34, fontWeightValue: 800, uppercase: true, letterSpacing: 1.5,
          textColor: Color(0xFF4ADE80), hasBackground: true, backgroundColor: Colors.black, backgroundOpacity: 0.90,
          backgroundRadius: 0, hasBackgroundBorder: true, backgroundBorderColor: Color(0xFF4ADE80), backgroundBorderWidth: 2,
          positionY: 0.72, animationType: TextAnimationType.typewriter, wordsPerCaption: 4,
        ),

        // CATEGORY I – COMIC, MEME, STICKER AND PLAYFUL CAPTIONS (81–90)
        CaptionPreset(
          id: 'i81', name: '81. Classic Meme Captions', category: 'I · Comic & Playful',
          fontFamily: 'Oswald', fontSize: 44, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, hasOutline: true, outlineColor: Colors.black, outlineWidth: 5.0,
          positionY: 0.72, animationType: TextAnimationType.none, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'i82', name: '82. Comic POW Captions', category: 'I · Comic & Playful',
          fontFamily: 'Poppins', fontSize: 48, fontWeightValue: 900, uppercase: true,
          textColor: Color(0xFFFACC15), accentColor: Color(0xFFEF4444), effectMode: CaptionEffectMode.extrude3d,
          hasOutline: true, outlineWidth: 5.0, positionY: 0.58, animationType: TextAnimationType.rotateIn, wordsPerCaption: 2,
        ),
        CaptionPreset(
          id: 'i83', name: '83. Sticker Pop Captions', category: 'I · Comic & Playful',
          fontFamily: 'Poppins', fontSize: 40, fontWeightValue: 900, textColor: Color(0xFF111827),
          hasOutline: true, outlineColor: Colors.white, outlineWidth: 6.0, hasShadow: true, shadowBlur: 8,
          positionY: 0.64, animationType: TextAnimationType.popScale, easing: KeyframeEasing.easeOutBack, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'i84', name: '84. Scattered Comic Captions', category: 'I · Comic & Playful',
          fontFamily: 'Poppins', fontSize: 38, fontWeightValue: 800, textColor: Colors.white,
          accentColor: Color(0xFFF97316), backgroundColor: Color(0xFF1D4ED8),
          effectMode: CaptionEffectMode.wordChips, hasOutline: true, outlineWidth: 2,
          positionY: 0.64, animationType: TextAnimationType.bounce, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'i85', name: '85. Emoji-Integrated Captions', category: 'I · Comic & Playful',
          fontFamily: 'Poppins', fontSize: 37, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 3, positionY: 0.68, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'i86', name: '86. Emoji Reaction Captions', category: 'I · Comic & Playful',
          fontFamily: 'Montserrat', fontSize: 38, fontWeightValue: 800, textColor: Colors.white,
          hasBackground: true, backgroundColor: Color(0xFF18181B), backgroundOpacity: 0.85, backgroundRadius: 16,
          positionY: 0.68, animationType: TextAnimationType.bounce, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'i87', name: '87. Handwritten Comic Captions', category: 'I · Comic & Playful',
          fontFamily: 'Poppins', fontSize: 38, fontWeightValue: 700, isItalic: true,
          textColor: Color(0xFFFEF08A), hasOutline: true, outlineWidth: 3.5,
          positionY: 0.68, animationType: TextAnimationType.popScale, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'i88', name: '88. Multiple Speech Bubbles', category: 'I · Comic & Playful',
          fontFamily: 'Roboto', fontSize: 33, fontWeightValue: 700, textColor: Colors.black,
          hasBackground: true, backgroundColor: Color(0xFFFEF08A), backgroundOpacity: 0.96, backgroundRadius: 20,
          backgroundPaddingX: 18, backgroundPaddingY: 10, hasBackgroundBorder: true, backgroundBorderColor: Colors.black, backgroundBorderWidth: 2,
          positionY: 0.70, animationType: TextAnimationType.popScale, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'i89', name: '89. Social Chat Bubble Captions', category: 'I · Comic & Playful',
          fontFamily: 'Roboto', fontSize: 32, fontWeightValue: 600, textColor: Colors.white,
          hasBackground: true, backgroundColor: Color(0xFF2563EB), backgroundOpacity: 0.95, backgroundRadius: 18,
          backgroundPaddingX: 16, backgroundPaddingY: 10, hasShadow: true,
          positionY: 0.72, animationType: TextAnimationType.slideRight, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'i90', name: '90. Colour-Coded Speaker', category: 'I · Comic & Playful',
          fontFamily: 'Montserrat', fontSize: 35, fontWeightValue: 700, textColor: Color(0xFF22D3EE),
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.activeWordColor,
          hasOutline: true, outlineWidth: 2.5, positionY: 0.72, animationType: TextAnimationType.fadeIn, wordsPerCaption: 5,
        ),

        // CATEGORY J – TELEVISION, NEWS, GAMING AND CINEMATIC CAPTIONS (91–100)
        CaptionPreset(
          id: 'j91', name: '91. Traditional Closed-Caption TV', category: 'J · TV, News & Gaming',
          fontFamily: 'Arial', fontSize: 31, fontWeightValue: 500, textColor: Colors.white,
          hasBackground: true, backgroundColor: Colors.black, backgroundOpacity: 0.92, backgroundRadius: 0,
          backgroundPaddingX: 14, backgroundPaddingY: 6, hasShadow: false,
          positionY: 0.82, animationType: TextAnimationType.none, wordsPerCaption: 8,
        ),
        CaptionPreset(
          id: 'j92', name: '92. Streaming-Series Subtitle', category: 'J · TV, News & Gaming',
          fontFamily: 'Roboto', fontSize: 33, fontWeightValue: 500, textColor: Color(0xFFF8FAFC),
          hasOutline: true, outlineWidth: 1.5, hasShadow: true, shadowBlur: 5,
          positionY: 0.80, animationType: TextAnimationType.fadeBoth, animInMs: 120, animOutMs: 120, wordsPerCaption: 7,
        ),
        CaptionPreset(
          id: 'j93', name: '93. Broadcast Active-Word', category: 'J · TV, News & Gaming',
          fontFamily: 'Roboto', fontSize: 35, fontWeightValue: 700, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.activeWordColor,
          hasBackground: true, backgroundColor: Colors.black, backgroundOpacity: 0.72, backgroundRadius: 4,
          positionY: 0.78, animationType: TextAnimationType.none, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'j94', name: '94. Breaking News Captions', category: 'J · TV, News & Gaming',
          fontFamily: 'Oswald', fontSize: 36, fontWeightValue: 800, uppercase: true, textColor: Colors.white,
          accentColor: Color(0xFFFACC15), hasBackground: true, backgroundColor: Color(0xFFB91C1C),
          backgroundOpacity: 0.95, backgroundRadius: 2, backgroundPaddingX: 20, backgroundPaddingY: 8,
          hasBackgroundBorder: true, backgroundBorderColor: Colors.white, backgroundBorderWidth: 1.5,
          positionY: 0.80, animationType: TextAnimationType.slideLeft, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'j95', name: '95. Documentary Side-Rail', category: 'J · TV, News & Gaming',
          fontFamily: 'Oswald', fontSize: 34, fontWeightValue: 600, textAlign: TextAlign.left,
          textColor: Colors.white, accentColor: Color(0xFFFACC15), effectMode: CaptionEffectMode.sideRail,
          hasBackground: true, backgroundColor: Color(0xFF0F172A), backgroundOpacity: 0.78, backgroundRadius: 4,
          positionX: -0.5, positionY: 0.76, animationType: TextAnimationType.slideLeft, wordsPerCaption: 6,
        ),
        CaptionPreset(
          id: 'j96', name: '96. Podcast Transcript Card', category: 'J · TV, News & Gaming',
          fontFamily: 'Poppins', fontSize: 33, fontWeightValue: 600, textColor: Colors.white,
          accentColor: Color(0xFF38BDF8), effectMode: CaptionEffectMode.activeWordColor,
          hasBackground: true, backgroundColor: Color(0xFF18181B), backgroundOpacity: 0.90, backgroundRadius: 12,
          backgroundPaddingX: 18, backgroundPaddingY: 12, hasBackgroundBorder: true, backgroundBorderColor: Colors.white24,
          positionY: 0.72, animationType: TextAnimationType.fadeIn, wordsPerCaption: 5,
        ),
        CaptionPreset(
          id: 'j97', name: '97. Gaming HUD Captions', category: 'J · TV, News & Gaming',
          fontFamily: 'Courier New', fontSize: 34, fontWeightValue: 700, uppercase: true, letterSpacing: 1.0,
          textColor: Color(0xFFECFEFF), hasGlow: true, glowColor: Color(0xFF06B6D4), glowBlur: 10,
          hasBackground: true, backgroundColor: Color(0xFF082F49), backgroundOpacity: 0.82, backgroundRadius: 4,
          hasBackgroundBorder: true, backgroundBorderColor: Color(0xFF22D3EE), backgroundBorderWidth: 1.5,
          positionY: 0.74, animationType: TextAnimationType.slideUp, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'j98', name: '98. Esports Tournament Captions', category: 'J · TV, News & Gaming',
          fontFamily: 'Oswald', fontSize: 48, fontWeightValue: 900, uppercase: true,
          textColor: Colors.white, accentColor: Color(0xFFFF6600), effectMode: CaptionEffectMode.extrude3d,
          hasOutline: true, outlineWidth: 4.5, positionY: 0.58, animationType: TextAnimationType.zoomIn, wordsPerCaption: 3,
        ),
        CaptionPreset(
          id: 'j99', name: '99. Military Stencil Captions', category: 'J · TV, News & Gaming',
          fontFamily: 'Oswald', fontSize: 38, fontWeightValue: 800, uppercase: true, letterSpacing: 2.0,
          textColor: Color(0xFFECFCCB), hasBackground: true, backgroundColor: Color(0xFF27301E),
          backgroundOpacity: 0.90, backgroundRadius: 2, hasBackgroundBorder: true,
          backgroundBorderColor: Color(0xFF65A30D), backgroundBorderWidth: 1.5,
          positionY: 0.72, animationType: TextAnimationType.zoomIn, animInMs: 130, wordsPerCaption: 4,
        ),
        CaptionPreset(
          id: 'j100', name: '100. Text-Behind-the-Person', category: 'J · TV, News & Gaming',
          fontFamily: 'Bebas Neue', fontSize: 64, fontWeightValue: 900, uppercase: true, letterSpacing: 2.0,
          textColor: Color(0xFFFAF5EA), hasShadow: true, shadowBlur: 14,
          positionY: 0.35, animationType: TextAnimationType.fadeIn, wordsPerCaption: 2,
        ),
      ];
}
