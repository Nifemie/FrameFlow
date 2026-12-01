import 'package:flutter/material.dart';
import '../models/keyframe_item.dart';
import '../models/text_overlay_item.dart';

@immutable
class CaptionPreset {
  final String id;
  final String name;
  final String category;
  final String fontFamily;
  final double fontSize;
  final Color textColor;
  final bool hasOutline;
  final Color outlineColor;
  final double outlineWidth;
  final bool hasShadow;
  final Color shadowColor;
  final double shadowBlur;
  final double positionY;
  final double scale;
  final TextAnimationType animationType;
  final KeyframeEasing easing;
  final int animInMs;
  final int animOutMs;
  final int wordsPerCaption;
  final bool uppercase;

  const CaptionPreset({
    required this.id,
    required this.name,
    required this.category,
    this.fontFamily = 'Roboto',
    this.fontSize = 40.0,
    this.textColor = Colors.white,
    this.hasOutline = true,
    this.outlineColor = Colors.black,
    this.outlineWidth = 3.0,
    this.hasShadow = true,
    this.shadowColor = Colors.black87,
    this.shadowBlur = 6.0,
    this.positionY = 0.65,
    this.scale = 1.0,
    this.animationType = TextAnimationType.popScale,
    this.easing = KeyframeEasing.easeOutBack,
    this.animInMs = 180,
    this.animOutMs = 140,
    this.wordsPerCaption = 3,
    this.uppercase = false,
  });

  TextOverlayItem toTextOverlay({
    required String id,
    required String text,
    required int startMs,
    required int durationMs,
  }) {
    return TextOverlayItem(
      id: id,
      text: uppercase ? text.toUpperCase() : text,
      startMs: startMs,
      durationMs: durationMs.clamp(180, 600000),
      fontFamily: fontFamily,
      fontSize: fontSize,
      textColor: textColor,
      hasOutline: hasOutline,
      outlineColor: outlineColor,
      outlineWidth: outlineWidth,
      hasShadow: hasShadow,
      shadowColor: shadowColor,
      shadowBlur: shadowBlur,
      positionX: 0.0,
      positionY: positionY,
      scale: scale,
      animationType: animationType,
      animationDurationMs: animInMs,
      animationOutDurationMs: animOutMs,
      easing: easing,
    );
  }
}

/// 100 popular online caption presets across 10 creator categories.
class CaptionPresetsLibrary {
  static const List<String> categories = [
    'All',
    'Bold & Viral',
    'Minimal & Clean',
    'Podcast & Talking Head',
    'Documentary & Cinema',
    'Neon & Gaming',
    'Kinetic & Pop',
    'Luxury & Editorial',
    'Tech & HUD',
    'Warm & Lifestyle',
    'High-Contrast Shorts',
  ];

  static final List<CaptionPreset> presets = _build100Presets();

  static List<CaptionPreset> byCategory(String category) {
    if (category == 'All') return presets;
    return presets.where((p) => p.category == category).toList();
  }

  static List<CaptionPreset> _build100Presets() {
    const fonts = ['Roboto', 'Segoe UI', 'Arial', 'Georgia', 'Consolas', 'Impact', 'Verdana'];
    const viralColors = [
      Color(0xFFFFFFFF),
      Color(0xFFFACC15),
      Color(0xFF22C55E),
      Color(0xFF38BDF8),
      Color(0xFFF97316),
      Color(0xFFEF4444),
      Color(0xFFA855F7),
      Color(0xFFEC4899),
      Color(0xFF2DD4BF),
      Color(0xFFFDE047),
    ];
    const neonColors = [
      Color(0xFF00FFAA),
      Color(0xFF00E5FF),
      Color(0xFFFF00FF),
      Color(0xFFFF3366),
      Color(0xFF39FF14),
      Color(0xFF7C3AED),
      Color(0xFFF59E0B),
      Color(0xFF06B6D4),
      Color(0xFFF43F5E),
      Color(0xFF3B82F6),
    ];
    const luxuryColors = [
      Color(0xFFF5F5F4),
      Color(0xFFE7D3B0),
      Color(0xFFD4AF37),
      Color(0xFFE2E8F0),
      Color(0xFFFDE68A),
      Color(0xFFD6D3D1),
      Color(0xFFFCA5A5),
      Color(0xFFCBD5E1),
      Color(0xFFF3E8FF),
      Color(0xFFFEF3C7),
    ];

    final list = <CaptionPreset>[];

    // 1. Bold & Viral (10) — Hormozi / MrBeast / TikTok style
    const viralNames = [
      'Hormozi Yellow Pop',
      'MrBeast Punch White',
      'Viral Green Impact',
      'Shorts Electric Blue',
      'Reels Fire Orange',
      'Hook Red Alert',
      'Creator Purple Slam',
      'TikTok Pink Pop',
      'Mint Punchy Caps',
      'Gold Rush Bold',
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'viral_$i',
        name: viralNames[i],
        category: 'Bold & Viral',
        fontFamily: i.isEven ? 'Impact' : 'Arial',
        fontSize: 48.0 + (i % 3) * 4,
        textColor: viralColors[i],
        hasOutline: true,
        outlineColor: Colors.black,
        outlineWidth: 4.5,
        hasShadow: true,
        shadowColor: Colors.black,
        shadowBlur: 10.0,
        positionY: i % 2 == 0 ? 0.55 : 0.0,
        animationType: i % 3 == 0 ? TextAnimationType.popScale : (i % 3 == 1 ? TextAnimationType.bounce : TextAnimationType.zoomIn),
        easing: KeyframeEasing.easeOutBack,
        animInMs: 160,
        animOutMs: 120,
        wordsPerCaption: (i % 2) + 2,
        uppercase: true,
      ));
    }

    // 2. Minimal & Clean (10) — Ali Abdaal / Matt D'Avella style
    const minimalNames = [
      'Abdaal Soft White',
      'Clean Lower Third',
      'Studio Subtle Sans',
      'Feather Fade',
      'Apple Keynote Clean',
      'Soft Gray Whisper',
      'Pure Centered Minimal',
      'Airy Subtitle',
      'Crisp Ivory',
      'Ultra Clean Micro',
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'minimal_$i',
        name: minimalNames[i],
        category: 'Minimal & Clean',
        fontFamily: 'Segoe UI',
        fontSize: 30.0 + (i % 3) * 3,
        textColor: i == 5 ? const Color(0xFFE5E7EB) : Colors.white,
        hasOutline: false,
        hasShadow: true,
        shadowColor: Colors.black54,
        shadowBlur: 8.0,
        positionY: i == 6 ? 0.0 : 0.74,
        animationType: TextAnimationType.fadeBoth,
        easing: KeyframeEasing.easeInOut,
        animInMs: 220,
        animOutMs: 180,
        wordsPerCaption: 5 + (i % 3),
        uppercase: false,
      ));
    }

    // 3. Podcast & Talking Head (10) — Diary of a CEO / Joe Rogan / Huberman
    const podcastNames = [
      'DOAC Bold White',
      'Podcast Amber Accent',
      'Interview Crisp',
      'Studio Debate Gold',
      'Clipped Highlight Cyan',
      'Deep Dive Subtitle',
      'Host & Guest Clean',
      'Mic Drop Contrast',
      'Conversational Soft',
      'YouTube Essay Classic',
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'podcast_$i',
        name: podcastNames[i],
        category: 'Podcast & Talking Head',
        fontFamily: 'Roboto',
        fontSize: 36.0 + (i % 2) * 4,
        textColor: i % 3 == 1 ? const Color(0xFFFBBF24) : (i % 3 == 2 ? const Color(0xFF38BDF8) : Colors.white),
        hasOutline: true,
        outlineColor: Colors.black,
        outlineWidth: 2.5,
        hasShadow: true,
        shadowColor: Colors.black87,
        shadowBlur: 7.0,
        positionY: 0.68,
        animationType: i.isEven ? TextAnimationType.slideUp : TextAnimationType.fadeIn,
        easing: KeyframeEasing.easeOutCubic,
        animInMs: 200,
        animOutMs: 150,
        wordsPerCaption: 4 + (i % 3),
        uppercase: i % 4 == 0,
      ));
    }

    // 4. Documentary & Cinema (10) — Vox / MagnatesMedia / Netflix
    const docNames = [
      'Netflix Classic Sub',
      'Vox Explainer Serif',
      'Magnates Gold Serif',
      'Cinema Letterbox',
      'Noir Dramatic',
      'Archive Storyteller',
      'Feature Film Cream',
      'Investigative Crisp',
      'History Channel Bold',
      'Widescreen Subtitle',
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'doc_$i',
        name: docNames[i],
        category: 'Documentary & Cinema',
        fontFamily: i % 2 == 0 ? 'Georgia' : 'Segoe UI',
        fontSize: 32.0 + (i % 3) * 2,
        textColor: i == 2 ? const Color(0xFFFDE68A) : const Color(0xFFF8FAFC),
        hasOutline: i % 3 == 0,
        outlineColor: Colors.black,
        outlineWidth: 1.8,
        hasShadow: true,
        shadowColor: Colors.black,
        shadowBlur: 10.0,
        positionY: 0.78,
        animationType: TextAnimationType.fadeBoth,
        easing: KeyframeEasing.easeInOutCubic,
        animInMs: 280,
        animOutMs: 220,
        wordsPerCaption: 6 + (i % 3),
        uppercase: false,
      ));
    }

    // 5. Neon & Gaming (10) — Iman / Gaming / Cyberpunk
    const neonNames = [
      'Cyber Mint Glow',
      'Electric Cyan Pulse',
      'Synthwave Magenta',
      'Crimson Esports',
      'Toxic Lime Pop',
      'Ultraviolet Twitch',
      'Arcade Amber',
      'Laser Teal',
      'Valorant Rose',
      'Cobalt Streamer',
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'neon_$i',
        name: neonNames[i],
        category: 'Neon & Gaming',
        fontFamily: 'Impact',
        fontSize: 44.0 + (i % 3) * 3,
        textColor: neonColors[i],
        hasOutline: true,
        outlineColor: Colors.black,
        outlineWidth: 3.5,
        hasShadow: true,
        shadowColor: neonColors[i].withValues(alpha: 0.75),
        shadowBlur: 14.0,
        positionY: 0.60,
        animationType: i.isEven ? TextAnimationType.popScale : TextAnimationType.zoomIn,
        easing: KeyframeEasing.elasticOut,
        animInMs: 220,
        animOutMs: 140,
        wordsPerCaption: 2 + (i % 2),
        uppercase: true,
      ));
    }

    // 6. Kinetic & Pop (10) — Dynamic motion captions
    const kineticNames = [
      'Slide Up Snap',
      'Slide Down Drop',
      'Whip Left Kinetic',
      'Whip Right Kinetic',
      'Rotate In Punch',
      'Bounce Spring',
      'Zoom Snap Center',
      'Elastic Pop Upper',
      'Fast Out Slow In',
      'Back Out Energy',
    ];
    const kineticAnims = [
      TextAnimationType.slideUp,
      TextAnimationType.slideDown,
      TextAnimationType.slideLeft,
      TextAnimationType.slideRight,
      TextAnimationType.rotateIn,
      TextAnimationType.bounce,
      TextAnimationType.zoomIn,
      TextAnimationType.popScale,
      TextAnimationType.slideUp,
      TextAnimationType.popScale,
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'kinetic_$i',
        name: kineticNames[i],
        category: 'Kinetic & Pop',
        fontFamily: fonts[i % 3],
        fontSize: 42.0,
        textColor: viralColors[i],
        hasOutline: true,
        outlineColor: Colors.black,
        outlineWidth: 3.2,
        hasShadow: true,
        shadowColor: Colors.black87,
        shadowBlur: 8.0,
        positionY: i == 6 ? 0.0 : (i == 7 ? -0.55 : 0.62),
        animationType: kineticAnims[i],
        easing: i % 2 == 0 ? KeyframeEasing.easeOutExpo : KeyframeEasing.easeOutBack,
        animInMs: 240,
        animOutMs: 160,
        wordsPerCaption: 2 + (i % 3),
        uppercase: i.isEven,
      ));
    }

    // 7. Luxury & Editorial (10) — Iman Gadzhi / Fashion / Brand
    const luxuryNames = [
      'Gadzhi Ivory Serif',
      'Champagne Gold',
      '24K Luxury Serif',
      'Vogue Platinum',
      'Warm Sand Editorial',
      'Stone Minimal Serif',
      'Rose Quartz Vogue',
      'Slate Couture',
      'Royal Lilac Serif',
      'Cream Atelier',
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'luxury_$i',
        name: luxuryNames[i],
        category: 'Luxury & Editorial',
        fontFamily: 'Georgia',
        fontSize: 34.0 + (i % 3) * 2,
        textColor: luxuryColors[i],
        hasOutline: false,
        hasShadow: true,
        shadowColor: Colors.black87,
        shadowBlur: 9.0,
        positionY: 0.66,
        animationType: TextAnimationType.fadeBoth,
        easing: KeyframeEasing.easeInOutQuart,
        animInMs: 260,
        animOutMs: 200,
        wordsPerCaption: 3 + (i % 3),
        uppercase: i % 3 == 0,
      ));
    }

    // 8. Tech & HUD (10) — MKBHD / Dev / Terminal / AI
    const techNames = [
      'Terminal Green Mono',
      'HUD Cyan Typewriter',
      'Code Amber Mono',
      'Matrix Code',
      'Dev Console White',
      'AI Blueprint Blue',
      'Glitch Red Mono',
      'System Alert Yellow',
      'Silicon Slate',
      'Cyber Terminal',
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'tech_$i',
        name: techNames[i],
        category: 'Tech & HUD',
        fontFamily: 'Consolas',
        fontSize: 32.0 + (i % 2) * 4,
        textColor: i == 0 || i == 3 ? const Color(0xFF4ADE80) : neonColors[i],
        hasOutline: true,
        outlineColor: Colors.black,
        outlineWidth: 2.0,
        hasShadow: true,
        shadowColor: Colors.black,
        shadowBlur: 6.0,
        positionY: 0.70,
        animationType: i % 2 == 1 ? TextAnimationType.typewriter : TextAnimationType.fadeIn,
        easing: KeyframeEasing.linear,
        animInMs: 260,
        animOutMs: 120,
        wordsPerCaption: 4 + (i % 3),
        uppercase: i % 3 == 0,
      ));
    }

    // 9. Warm & Lifestyle (10) — Vlogs / Travel / Aesthetic
    const warmNames = [
      'Golden Hour Vlog',
      'Sunset Peach',
      'Espresso Cream',
      'Coastal Breeze',
      'Soft Terracotta',
      'Morning Matcha',
      'Honey Glow',
      'Autumn Amber',
      'Blush Aesthetic',
      'Warm Linen',
    ];
    const warmPalette = [
      Color(0xFFFEF08A),
      Color(0xFFFDBA74),
      Color(0xFFFEF3C7),
      Color(0xFFBAE6FD),
      Color(0xFFFCA5A5),
      Color(0xFFBBF7D0),
      Color(0xFFFDE047),
      Color(0xFFF59E0B),
      Color(0xFFFBCFE8),
      Color(0xFFF5F5F4),
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'warm_$i',
        name: warmNames[i],
        category: 'Warm & Lifestyle',
        fontFamily: 'Verdana',
        fontSize: 33.0,
        textColor: warmPalette[i],
        hasOutline: false,
        hasShadow: true,
        shadowColor: Colors.black54,
        shadowBlur: 8.0,
        positionY: 0.72,
        animationType: TextAnimationType.slideUp,
        easing: KeyframeEasing.easeOutCubic,
        animInMs: 230,
        animOutMs: 180,
        wordsPerCaption: 4 + (i % 2),
        uppercase: false,
      ));
    }

    // 10. High-Contrast Shorts (10) — 1-word / 2-word punchy vertical captions
    const shortsNames = [
      '1-Word White Slam',
      '1-Word Yellow Hook',
      '1-Word Red Shock',
      '1-Word Green Win',
      '1-Word Cyan Tech',
      '2-Word Top Banner',
      '2-Word Center Punch',
      '2-Word Bold Outline',
      '2-Word Bounce Cap',
      '2-Word Flash Scale',
    ];
    for (int i = 0; i < 10; i++) {
      list.add(CaptionPreset(
        id: 'shorts_$i',
        name: shortsNames[i],
        category: 'High-Contrast Shorts',
        fontFamily: 'Impact',
        fontSize: i < 5 ? 56.0 : 48.0,
        textColor: viralColors[i],
        hasOutline: true,
        outlineColor: Colors.black,
        outlineWidth: 5.0,
        hasShadow: true,
        shadowColor: Colors.black,
        shadowBlur: 12.0,
        positionY: i == 5 ? -0.55 : (i < 5 ? 0.0 : 0.45),
        animationType: i % 2 == 0 ? TextAnimationType.popScale : TextAnimationType.bounce,
        easing: KeyframeEasing.easeOutBack,
        animInMs: 140,
        animOutMs: 100,
        wordsPerCaption: i < 5 ? 1 : 2,
        uppercase: true,
      ));
    }

    return list;
  }
}
