import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/providers/theme_provider.dart';
import 'package:frameflow/services/theme_generator_service.dart';

void main() {
  group('ThemeGeneratorService Tests', () {
    test('Generates dark studio theme with light text and matching icons', () {
      final generated = ThemeGeneratorService.generate(
        hue: 270.0, // Purple
        saturation: 0.85,
        surfaceMode: ThemeSurfaceMode.darkStudio,
        harmonyMode: ThemeHarmonyMode.analogous,
        surfaceTint: 0.6,
      );

      expect(generated.presetName, equals('custom'));
      expect(generated.viewportColor.computeLuminance(), lessThan(0.1));
      expect(generated.textColor.computeLuminance(), greaterThan(0.7));
      // Button companion icons are no longer separate icon-color settings;
      // they inherit the same contrast-safe foreground as the button label.
      expect(generated.iconColors.length, equals(StudioIconCatalog.all.length));
      expect(generated.iconColors['trackDelete'], equals(const Color(0xFFEF4444)));
      expect(generated.iconColors.containsKey('exportVideo'), isFalse);
      expect(
        generated.iconColor('exportVideo', generated.buttonTextColor),
        equals(generated.buttonTextColor),
      );
    });

    test('Generates OLED black theme with pure black viewport', () {
      final generated = ThemeGeneratorService.generate(
        hue: 180.0,
        saturation: 0.8,
        surfaceMode: ThemeSurfaceMode.oledBlack,
        harmonyMode: ThemeHarmonyMode.mono,
      );

      expect(generated.viewportColor, equals(const Color(0xFF000000)));
      expect(generated.textColor.computeLuminance(), greaterThan(0.7));
    });

    test('Generates soft light theme with dark text for high contrast', () {
      final generated = ThemeGeneratorService.generate(
        hue: 210.0,
        saturation: 0.75,
        surfaceMode: ThemeSurfaceMode.softLight,
        harmonyMode: ThemeHarmonyMode.complementary,
      );

      expect(generated.cardSurfaceColor.computeLuminance(), greaterThan(0.7));
      expect(generated.textColor.computeLuminance(), lessThan(0.15));
      expect(generated.iconColors['trackDelete'], equals(const Color(0xFFDC2626)));
    });

    test('Parses and formats Hex, RGB, and HSL color inputs', () {
      const sample = Color(0xFF8B5CF6);
      expect(ThemeGeneratorService.formatColorInput(sample, ColorInputFormat.hex), equals('#8B5CF6'));
      expect(ThemeGeneratorService.parseColorInput('#8B5CF6'), equals(sample));
      expect(ThemeGeneratorService.parseColorInput('139, 92, 246', hint: ColorInputFormat.rgb), equals(sample));
      final hslParsed = ThemeGeneratorService.parseColorInput('258, 90%, 66%', hint: ColorInputFormat.hsl);
      expect(hslParsed, isNotNull);
    });
  });
}
