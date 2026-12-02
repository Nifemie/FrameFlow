import 'package:flutter/material.dart';
import '../providers/theme_provider.dart';

enum ThemeSurfaceMode { darkStudio, oledBlack, softLight }

enum ThemeHarmonyMode { mono, analogous, complementary }

enum ColorInputFormat { hex, rgb, hsl }

class ThemeGeneratorService {
  static double _wrapHue(double hue) {
    final m = hue % 360.0;
    return m < 0 ? m + 360.0 : m;
  }

  static Color _hsl(double hue, double sat, double light) {
    return HSLColor.fromAHSL(
      1.0,
      _wrapHue(hue),
      sat.clamp(0.0, 1.0),
      light.clamp(0.0, 1.0),
    ).toColor();
  }

  /// Generates a complete, contrast-safe [StudioThemeColors] palette and
  /// matching per-icon colors from a base [hue] (0..360) and [saturation] (0..1).
  static StudioThemeColors generate({
    required double hue,
    required double saturation,
    ThemeSurfaceMode surfaceMode = ThemeSurfaceMode.darkStudio,
    ThemeHarmonyMode harmonyMode = ThemeHarmonyMode.analogous,
    double surfaceTint = 0.5,
  }) {
    final h = _wrapHue(hue);
    final s = saturation.clamp(0.0, 1.0);
    final tint = surfaceTint.clamp(0.0, 1.0);
    final isLight = surfaceMode == ThemeSurfaceMode.softLight;

    // 1. Primary accent & selection
    final primarySat = s < 0.08 ? s : s.clamp(0.45, 0.95);
    final buttonColor = _hsl(h, primarySat, isLight ? 0.44 : 0.56);
    final selectionBorderColor = _hsl(h, primarySat, isLight ? 0.48 : 0.65);

    // 2. Surface & border hierarchy
    final tintSat = (s * 0.36 * tint).clamp(0.0, 0.34);
    late final Color viewportColor;
    late final Color timelineColor;
    late final Color panelColor;
    late final Color cardSurfaceColor;
    late final Color borderColor;

    switch (surfaceMode) {
      case ThemeSurfaceMode.darkStudio:
        viewportColor = _hsl(h, tintSat * 0.70, 0.05);
        timelineColor = _hsl(h, tintSat * 0.75, 0.058);
        panelColor = _hsl(h, tintSat * 0.90, 0.085);
        cardSurfaceColor = _hsl(h, tintSat, 0.12);
        borderColor = _hsl(h, tintSat * 1.10, 0.20);
        break;
      case ThemeSurfaceMode.oledBlack:
        viewportColor = const Color(0xFF000000);
        timelineColor = _hsl(h, tintSat * 0.50, 0.025);
        panelColor = _hsl(h, tintSat * 0.60, 0.042);
        cardSurfaceColor = _hsl(h, tintSat * 0.75, 0.072);
        borderColor = _hsl(h, tintSat * 0.90, 0.155);
        break;
      case ThemeSurfaceMode.softLight:
        viewportColor = _hsl(h, tintSat * 0.50, 0.93);
        timelineColor = _hsl(h, tintSat * 0.45, 0.92);
        panelColor = _hsl(h, tintSat * 0.60, 0.96);
        cardSurfaceColor = _hsl(h, tintSat * 0.35, 0.99);
        borderColor = _hsl(h, tintSat * 0.80, 0.83);
        break;
    }

    // 3. Automatic WCAG-aware text colors
    final cardLum = cardSurfaceColor.computeLuminance();
    final darkBg = cardLum < 0.4;
    final textColor = darkBg
        ? _hsl(h, tintSat * 0.28, 0.95)
        : _hsl(h, tintSat * 0.45, 0.12);
    final secondaryTextColor = darkBg
        ? _hsl(h, tintSat * 0.35, 0.66)
        : _hsl(h, tintSat * 0.35, 0.38);

    // 4. Harmonized timeline role colors
    final roleSat = s < 0.08 ? s : s.clamp(0.45, 0.90);
    late final Color playheadColor;
    late final Color waveformColor;
    late final Color clipColor;
    late final Color textTrackColor;
    late final Color rangeColor;
    late final Color exportColor;

    switch (harmonyMode) {
      case ThemeHarmonyMode.mono:
        playheadColor = buttonColor;
        waveformColor = _hsl(h + 8, roleSat * 0.9, isLight ? 0.45 : 0.60);
        clipColor = _hsl(h - 10, roleSat * 0.85, isLight ? 0.42 : 0.52);
        textTrackColor = _hsl(h + 18, roleSat * 0.85, isLight ? 0.42 : 0.62);
        rangeColor = _hsl(h - 22, roleSat * 0.80, isLight ? 0.46 : 0.60);
        exportColor = _hsl(h + 14, roleSat * 0.9, isLight ? 0.38 : 0.52);
        break;
      case ThemeHarmonyMode.analogous:
        playheadColor = buttonColor;
        waveformColor = _hsl(h + 30, roleSat * 0.9, isLight ? 0.44 : 0.58);
        clipColor = _hsl(h - 30, roleSat * 0.88, isLight ? 0.44 : 0.54);
        textTrackColor = _hsl(h + 55, roleSat * 0.88, isLight ? 0.42 : 0.60);
        rangeColor = _hsl(h - 55, roleSat * 0.82, isLight ? 0.46 : 0.60);
        exportColor = _hsl(155, 0.72, isLight ? 0.38 : 0.50);
        break;
      case ThemeHarmonyMode.complementary:
        playheadColor = _hsl(h + 180, primarySat, isLight ? 0.46 : 0.60);
        waveformColor = _hsl(h + 150, roleSat * 0.9, isLight ? 0.44 : 0.58);
        clipColor = buttonColor;
        textTrackColor = _hsl(h + 210, roleSat * 0.88, isLight ? 0.42 : 0.60);
        rangeColor = _hsl(h + 45, roleSat * 0.85, isLight ? 0.46 : 0.60);
        exportColor = _hsl(155, 0.72, isLight ? 0.38 : 0.50);
        break;
    }

    // 5. Auto-match all StudioIconCatalog icons
    final iconColors = <String, Color>{};
    const neutralPrimaryIcons = {
      'newProject',
      'openProject',
      'saveProject',
      'undo',
      'redo',
      'assetViewToggle',
      'prevCut',
      'playPause',
      'nextCut',
      'trackVisibility',
      'trackMute',
    };
    const neutralSecondaryIcons = {
      'workspaceFocus',
      'shortcuts',
      'collapseLeftPanel',
      'aspectRatio',
      'previewQuality',
      'zoomOutIn',
    };
    const rangeIcons = {'rangeIn', 'rangeOut', 'rangeAdd', 'rangeTimestamp'};
    const clipIcons = {'trackAddMedia', 'clipTrackBadge'};
    const audioIcons = {'audioWordCues', 'importVoiceOver'};

    final exportFg = exportColor.computeLuminance() > 0.45 ? Colors.black : Colors.white;
    final buttonFg = buttonColor.computeLuminance() > 0.45 ? Colors.black : Colors.white;
    final errorColor = isLight ? const Color(0xFFDC2626) : const Color(0xFFEF4444);
    final underlayColor = _hsl(h + 265, roleSat * 0.85, isLight ? 0.48 : 0.65);

    for (final def in StudioIconCatalog.all) {
      if (def.id == 'trackDelete') {
        iconColors[def.id] = errorColor;
      } else if (def.id == 'exportVideo') {
        iconColors[def.id] = exportFg;
      } else if (def.id == 'addMedia') {
        iconColors[def.id] = buttonFg;
      } else if (def.id == 'trackAddBg' || def.id == 'addColorMatte') {
        iconColors[def.id] = underlayColor;
      } else if (neutralPrimaryIcons.contains(def.id)) {
        iconColors[def.id] = textColor;
      } else if (neutralSecondaryIcons.contains(def.id)) {
        iconColors[def.id] = secondaryTextColor;
      } else if (rangeIcons.contains(def.id)) {
        iconColors[def.id] = rangeColor;
      } else if (clipIcons.contains(def.id)) {
        iconColors[def.id] = clipColor;
      } else if (audioIcons.contains(def.id)) {
        iconColors[def.id] = waveformColor;
      } else if (def.id == 'autoCaptions') {
        iconColors[def.id] = textTrackColor;
      } else {
        iconColors[def.id] = buttonColor;
      }
    }

    return StudioThemeColors(
      presetName: 'custom',
      topPanelColor: panelColor,
      leftPanelColor: panelColor,
      rightPanelColor: panelColor,
      viewportColor: viewportColor,
      viewportControlsColor: panelColor,
      timelineColor: timelineColor,
      textColor: textColor,
      buttonColor: buttonColor,
      playheadColor: playheadColor,
      exportColor: exportColor,
      rangeColor: rangeColor,
      waveformColor: waveformColor,
      clipColor: clipColor,
      textTrackColor: textTrackColor,
      cardSurfaceColor: cardSurfaceColor,
      borderColor: borderColor,
      secondaryTextColor: secondaryTextColor,
      selectionBorderColor: selectionBorderColor,
      buttonTextColor: buttonFg,
      errorColor: errorColor,
      underlayColor: underlayColor,
      iconColors: iconColors,
    );
  }

  static String formatColorInput(Color color, ColorInputFormat format) {
    switch (format) {
      case ColorInputFormat.hex:
        return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
      case ColorInputFormat.rgb:
        final r = (color.r * 255).round().clamp(0, 255);
        final g = (color.g * 255).round().clamp(0, 255);
        final b = (color.b * 255).round().clamp(0, 255);
        return '$r, $g, $b';
      case ColorInputFormat.hsl:
        final hsl = HSLColor.fromColor(color);
        return '${hsl.hue.round()}, ${(hsl.saturation * 100).round()}%, ${(hsl.lightness * 100).round()}%';
    }
  }

  static Color? parseColorInput(String raw, {ColorInputFormat? hint}) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    // 1. Hex (#RRGGBB or RRGGBB)
    final hexClean = s.startsWith('#') ? s.substring(1) : s;
    if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hexClean)) {
      final val = int.tryParse(hexClean, radix: 16);
      if (val != null) return Color(0xFF000000 | val);
    }

    // 2. Explicit hsl(...) or % or HSL hint
    final lower = s.toLowerCase();
    final isHsl = lower.startsWith('hsl') || s.contains('%') || hint == ColorInputFormat.hsl;
    final nums = RegExp(r'-?\d+(?:\.\d+)?')
        .allMatches(s)
        .map((m) => double.tryParse(m.group(0)!))
        .whereType<double>()
        .toList();

    if (nums.length == 3) {
      if (isHsl && !lower.startsWith('rgb')) {
        final h = _wrapHue(nums[0]);
        final sat = (nums[1] / 100.0).clamp(0.0, 1.0);
        final light = (nums[2] / 100.0).clamp(0.0, 1.0);
        return HSLColor.fromAHSL(1.0, h, sat, light).toColor();
      } else {
        final r = nums[0].round().clamp(0, 255);
        final g = nums[1].round().clamp(0, 255);
        final b = nums[2].round().clamp(0, 255);
        return Color.fromARGB(255, r, g, b);
      }
    }

    return null;
  }
}
