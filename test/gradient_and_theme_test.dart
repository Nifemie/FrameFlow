import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frameflow/features/properties/widgets/inline_color_picker.dart';
import 'package:frameflow/features/shell/widgets/advanced_color_picker_dialog.dart';

import 'package:frameflow/core/theme/app_theme.dart';
import 'package:frameflow/models/gradient_spec.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/providers/theme_provider.dart';

void main() {
  group('GradientSpec', () {
    const spec = GradientSpec(
      kind: GradientKind.radial,
      stops: [GradientStop(Color(0xFFFF0000), 0), GradientStop(Color(0x8000FF00), 0.4), GradientStop(Color(0xFF0000FF), 1)],
      angle: 33,
      centerX: 0.25,
      centerY: -0.5,
      radius: 0.9,
      spread: GradientSpread.mirror,
    );

    test('round-trips through JSON', () {
      final back = GradientSpec.fromJson(spec.toJson());
      expect(back, spec);
    });

    test('fromJson rejects missing or empty data', () {
      expect(GradientSpec.fromJson(null), isNull);
      expect(GradientSpec.fromJson({'kind': 'linear', 'stops': []}), isNull);
    });

    test('sortedStops orders by position and pads a single stop', () {
      const unsorted = GradientSpec(stops: [GradientStop(Colors.white, 0.8), GradientStop(Colors.black, 0.1)]);
      expect(unsorted.positions, [0.1, 0.8]);
      const single = GradientSpec(stops: [GradientStop(Colors.red, 0.5)]);
      expect(single.positions, [0.0, 1.0]);
    });

    test('withOpacity scales every stop alpha', () {
      final half = spec.withOpacity(0.5);
      expect(half.stops[0].color.a, closeTo(0.5, 0.01));
      expect(half.stops[1].color.a, closeTo(0.25, 0.01));
    });

    test('reversed mirrors stop positions', () {
      expect(spec.reversed().stops.map((s) => s.position).toList(), [1.0, 0.6, 0.0]);
    });

    test('every kind produces a shader, including diamond', () {
      for (final kind in GradientKind.values) {
        final g = spec.copyWith(kind: kind);
        final shader = g.createShader(const Rect.fromLTWH(0, 0, 120, 60));
        expect(shader, isNotNull, reason: kind.name);
      }
    });

    test('diamond gradient paints centre and corner colours', () async {
      const diamond = GradientSpec(
        kind: GradientKind.diamond,
        stops: [GradientStop(Color(0xFFFFFFFF), 0), GradientStop(Color(0xFF000000), 1)],
        radius: 0.5,
      );
      const size = 64;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const rect = Rect.fromLTWH(0, 0, 64, 64);
      canvas.drawRect(rect, Paint()..shader = diamond.createShader(rect));
      final img = recorder.endRecording().toImageSync(size, size);
      final bytes = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      int red(int x, int y) => bytes.getUint8((y * size + x) * 4);
      expect(red(32, 32), greaterThan(200)); // centre ≈ white
      expect(red(1, 1), lessThan(40)); // corner ≈ black
    });
  });

  group('Models keep gradients', () {
    test('ImageItem copyWith sets and clears the matte gradient', () {
      const item = ImageItem(id: 'a', filePath: '', displayName: 'Matte', orderIndex: 0, backgroundColorValue: 0xFF112233);
      final g = GradientSpec.fromColor(const Color(0xFF112233));
      final withG = item.copyWith(backgroundGradient: g);
      expect(withG.backgroundGradient, g);
      expect(withG.copyWith(displayName: 'x').backgroundGradient, g);
      expect(withG.copyWith(clearBackgroundGradient: true).backgroundGradient, isNull);
      expect(withG == item, isFalse);
    });

    test('TextOverlayItem JSON keeps text and background gradients', () {
      const g1 = GradientSpec(kind: GradientKind.angular, angle: 90);
      const g2 = GradientSpec(kind: GradientKind.diamond, radius: 1.2);
      const item = TextOverlayItem(id: 't', text: 'Hello', startMs: 0, textGradient: g1, backgroundGradient: g2);
      final back = TextOverlayItem.fromJson(item.toJson());
      expect(back.textGradient, g1);
      expect(back.backgroundGradient, g2);
      final cleared = back.copyWith(clearTextGradient: true);
      expect(cleared.textGradient, isNull);
      expect(cleared.backgroundGradient, g2);
    });

    test('old project JSON without gradients still loads', () {
      const item = TextOverlayItem(id: 't', text: 'Hello', startMs: 0);
      final json = item.toJson()..remove('textGradient');
      expect(TextOverlayItem.fromJson(json).textGradient, isNull);
    });
  });

  group('Theme drives AppColors', () {
    tearDown(() => AppColors.apply(StudioThemeColors.defaultTheme));

    test('AppColors follows the applied theme', () {
      AppColors.apply(StudioThemeColors.emeraldTheme);
      expect(AppColors.textPrimary, StudioThemeColors.emeraldTheme.textColor);
      expect(AppColors.cardSurface, StudioThemeColors.emeraldTheme.cardSurfaceColor);
      expect(AppColors.accentOrange, StudioThemeColors.emeraldTheme.buttonColor);
      expect(AppColors.accentPurple, StudioThemeColors.emeraldTheme.rangeColor);
      AppColors.apply(StudioThemeColors.crimsonTheme);
      expect(AppColors.textPrimary, StudioThemeColors.crimsonTheme.textColor);
      expect(AppColors.errorRed, StudioThemeColors.crimsonTheme.errorColor);
    });

    test('new editable colours save and load', () {
      final custom = StudioThemeColors.defaultTheme.copyWith(
        accentColor: const Color(0xFF123456),
        mutedTextColor: const Color(0xFF654321),
        dialogColor: const Color(0xFF0A0B0C),
        hoverColor: const Color(0xFF1A1B1C),
        successColor: const Color(0xFF00AA00),
        warningColor: const Color(0xFFAAAA00),
      );
      final back = StudioThemeColors.fromMap(custom.toMap());
      expect(back.accentColor, const Color(0xFF123456));
      expect(back.mutedTextColor, const Color(0xFF654321));
      expect(back.dialogColor, const Color(0xFF0A0B0C));
      expect(back.hoverColor, const Color(0xFF1A1B1C));
      expect(back.successColor, const Color(0xFF00AA00));
      expect(back.warningColor, const Color(0xFFAAAA00));
    });

    test('derived colours follow the preset when not overridden', () {
      const t = StudioThemeColors.indigoTheme;
      expect(t.accentColor, t.selectionBorderColor);
      expect(t.dialogColor, t.cardSurfaceColor);
    });

    test('stock icon colours map onto theme roles', () {
      final light = StudioThemeColors.defaultTheme.copyWith(textColor: const Color(0xFF111111));
      expect(light.iconColor('undo', const Color(0xFFF3F4F6)), const Color(0xFF111111));
      expect(light.iconColor('undo', const Color(0xFF123123)), const Color(0xFF123123));
    });
  });

  group('Colour pickers in gradient mode', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Widget host(Widget child) => ProviderScope(
          child: MaterialApp(
            theme: AppTheme.fromStudioColors(StudioThemeColors.defaultTheme),
            home: Scaffold(body: SingleChildScrollView(child: SizedBox(width: 240, child: child))),
          ),
        );

    testWidgets('inline picker switches to gradient and edits it', (tester) async {
      GradientSpec? latest;
      Color? solid;
      await tester.pumpWidget(host(InlineColorPicker(
        title: 'Fill',
        currentColor: const Color(0xFF3366FF),
        onColorChanged: (c) => solid = c,
        onGradientChanged: (g) => latest = g,
      )));
      expect(find.text('Gradient'), findsOneWidget);
      await tester.tap(find.text('Gradient'));
      await tester.pumpAndSettle();
      expect(latest, isNotNull);
      expect(latest!.stops.first.color.toARGB32(), 0xFF3366FF);
      for (final kind in GradientKind.values) {
        await tester.tap(find.text(kind.label));
        await tester.pumpAndSettle();
        expect(latest!.kind, kind);
      }
      await tester.tap(find.text('Solid'));
      await tester.pumpAndSettle();
      expect(latest, isNull);
      expect(solid, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('inline picker hides gradient option when unsupported', (tester) async {
      await tester.pumpWidget(host(InlineColorPicker(
        title: 'Shadow',
        currentColor: Colors.black,
        onColorChanged: (_) {},
      )));
      expect(find.text('Gradient'), findsNothing);
    });

    testWidgets('dialog picker renders every gradient kind without errors', (tester) async {
      tester.view.physicalSize = const Size(1400, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      GradientSpec? latest;
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: AdvancedColorPickerDialog(
            title: 'Matte',
            initialColor: Colors.red,
            initialGradient: const GradientSpec(kind: GradientKind.diamond),
            onColorChanged: (_) {},
            onGradientChanged: (g) => latest = g,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Gradient'), findsOneWidget);
      await tester.tap(find.text('Radial'));
      await tester.pumpAndSettle();
      expect(latest?.kind, GradientKind.radial);
      expect(tester.takeException(), isNull);
    });
  });
}
