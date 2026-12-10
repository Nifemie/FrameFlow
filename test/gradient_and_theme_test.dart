import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frameflow/features/properties/widgets/inline_color_picker.dart';
import 'package:frameflow/features/shell/widgets/advanced_color_picker_dialog.dart';

import 'package:frameflow/core/theme/app_theme.dart';
import 'package:frameflow/core/widgets/theme_gradient_mask.dart';
import 'package:frameflow/features/timeline/widgets/playhead_needle.dart';
import 'package:frameflow/models/gradient_spec.dart';
import 'package:frameflow/models/image_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/models/timeline_track_item.dart';
import 'package:frameflow/providers/theme_provider.dart';
import 'package:frameflow/services/caption_presets_library.dart';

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
      const g3 = GradientSpec(kind: GradientKind.reflected, angle: 35);
      const item = TextOverlayItem(id: 't', text: 'Hello', startMs: 0, textGradient: g1, backgroundGradient: g2, accentGradient: g1, accentBackgroundGradient: g3);
      final back = TextOverlayItem.fromJson(item.toJson());
      expect(back.textGradient, g1);
      expect(back.backgroundGradient, g2);
      expect(back.accentGradient, g1);
      expect(back.accentBackgroundGradient, g3);
      expect(back.copyWith(clearAccentBackgroundGradient: true).accentBackgroundGradient, isNull);
      final cleared = back.copyWith(clearTextGradient: true);
      expect(cleared.textGradient, isNull);
      expect(cleared.backgroundGradient, g2);
    });

    test('timeline track gradients survive project JSON', () {
      const gradient = GradientSpec(kind: GradientKind.reflected, angle: 45);
      const track = TimelineTrackItem(id: 'track-1', name: 'Video', type: TrackType.mainVideo, orderIndex: 0, colorGradient: gradient);
      final restored = TimelineTrackItem.fromJson(track.toJson());
      expect(restored.colorGradient, gradient);
      expect(restored.copyWith(clearColorGradient: true).colorGradient, isNull);
    });

    test('caption preset gradients survive storage and transfer to overlays', () {
      const textFill = GradientSpec(kind: GradientKind.linear, angle: 80);
      const backgroundFill = GradientSpec(kind: GradientKind.radial, radius: 0.7);
      const actionBackgroundFill = GradientSpec(kind: GradientKind.reflected, angle: 35);
      const preset = CaptionPreset(id: 'gradient-style', name: 'Gradient Style', category: 'Saved Custom', textGradient: textFill, backgroundGradient: backgroundFill, accentGradient: textFill, accentBackgroundGradient: actionBackgroundFill);
      final restored = CaptionPreset.fromJson(preset.toJson());
      expect(restored.textGradient, textFill);
      expect(restored.backgroundGradient, backgroundFill);
      expect(restored.accentGradient, textFill);
      expect(restored.accentBackgroundGradient, actionBackgroundFill);
      final overlay = restored.toTextOverlay(id: 'caption-1', text: 'Gradient caption', startMs: 100, durationMs: 900);
      expect(overlay.textGradient, textFill);
      expect(overlay.backgroundGradient, backgroundFill);
      expect(overlay.accentGradient, textFill);
      expect(overlay.accentBackgroundGradient, actionBackgroundFill);
      const solidPreset = CaptionPreset(id: 'solid', name: 'Solid', category: 'Saved Custom');
      final solidOverlay = solidPreset.applyStyleTo(overlay);
      expect(solidOverlay.textGradient, isNull);
      expect(solidOverlay.backgroundGradient, isNull);
      expect(solidOverlay.accentBackgroundGradient, isNull);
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
      final customForeground = StudioThemeColors.defaultTheme.copyWith(
        buttonColor: const Color(0xFF181818),
        buttonTextColor: const Color(0xFFB9F6CA),
      );
      AppColors.apply(customForeground);
      expect(AppColors.on(customForeground.buttonColor), customForeground.buttonTextColor);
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

    test('action button colors and gradients persist independently of Button Text', () {
      const buttonTextGradient = GradientSpec(stops: [
        GradientStop(Colors.red, 0),
        GradientStop(Colors.blue, 1),
      ]);
      const shareGradient = GradientSpec(stops: [
        GradientStop(Colors.green, 0),
        GradientStop(Colors.yellow, 1),
      ]);
      final selected = StudioThemeColors.defaultTheme.copyWith(
        colorGradients: const {'buttonText': buttonTextGradient, 'captionStyleShare': shareGradient},
        actionButtonColors: const {'captionStyleImport': Color(0xFF123456)},
      );
      final restored = StudioThemeColors.fromMap(selected.toMap());
      expect(restored.gradientFor('buttonText'), buttonTextGradient);
      expect(restored.gradientFor('captionStyleShare'), shareGradient);
      expect(restored.gradientFor('captionStyleImport'), isNull);
      expect(restored.actionButtonColorFor('captionStyleImport', Colors.white), const Color(0xFF123456));
      expect(restored.actionButtonColorFor('captionStyleShare', Colors.white), Colors.white);
    });

    test('theme and icon gradients round-trip through saved-theme data', () {
      const surfaceGradient = GradientSpec(kind: GradientKind.radial);
      const iconGradient = GradientSpec(kind: GradientKind.angular, angle: 35);
      final custom = StudioThemeColors.defaultTheme.copyWith(colorGradients: {'button': surfaceGradient, 'viewport': iconGradient}, iconGradients: {'playPause': iconGradient}, iconGradientDisabled: const {'undo'});
      final back = StudioThemeColors.fromMap(custom.toMap());
      expect(back.gradientFor('button'), surfaceGradient);
      expect(back.gradientFor('viewport'), iconGradient);
      expect(back.iconGradientFor('playPause'), iconGradient);
      expect(back.iconGradientDisabled, contains('undo'));
    });

    test('derived colours follow the preset when not overridden', () {
      const t = StudioThemeColors.indigoTheme;
      expect(t.accentColor, t.selectionBorderColor);
      expect(t.dialogColor, t.cardSurfaceColor);
    });

    test('button foreground preserves the exact selected solid color', () {
      final chosenWhite = StudioThemeColors.defaultTheme.copyWith(
        buttonColor: Colors.white,
        buttonTextColor: Colors.white,
      );
      expect(chosenWhite.buttonForegroundColor, Colors.white);
      final elevatedStyle = AppTheme.fromStudioColors(chosenWhite).elevatedButtonTheme.style!;
      expect(elevatedStyle.foregroundColor!.resolve(<WidgetState>{}), Colors.white);
      expect(elevatedStyle.foregroundBuilder, isNull); // Solid mode preserves child-local colors.
      final theme = AppTheme.fromStudioColors(chosenWhite);
      expect(theme.outlinedButtonTheme.style!.foregroundBuilder, isNull);
      expect(theme.textButtonTheme.style!.foregroundBuilder, isNull);
      expect(theme.iconButtonTheme.style!.foregroundBuilder, isNull);
      expect(theme.iconButtonTheme.style!.foregroundColor, isNull);
    });

    test('readable solid button foreground honours the selected colour exactly', () {
      final selected = StudioThemeColors.defaultTheme.copyWith(
        buttonColor: const Color(0xFF101010),
        buttonTextColor: const Color(0xFFB8E0C2),
      );
      expect(selected.buttonForegroundColor, selected.buttonTextColor);
    });

    test('theme text gradients auto-adjust low-contrast stops on light surfaces', () {
      const selected = GradientSpec(stops: [
        GradientStop(Colors.white, 0),
        GradientStop(Color(0xFFF0F0F0), 1),
      ]);
      final theme = StudioThemeColors.defaultTheme.copyWith(
        topPanelColor: Colors.white,
        leftPanelColor: Colors.white,
        rightPanelColor: Colors.white,
        viewportColor: Colors.white,
        viewportControlsColor: Colors.white,
        timelineColor: Colors.white,
        cardSurfaceColor: Colors.white,
        colorGradients: const {'text': selected},
      );
      final adjusted = theme.readableGradientFor('text')!;
      for (final stop in adjusted.stops) {
        expect(stop.color.computeLuminance(), lessThan(0.2));
      }
      expect(theme.gradientFor('text'), selected); // The user's original stops are not mutated.
    });

    testWidgets('dedicated button actions do not inherit the shared Button Text gradient', (tester) async {
      const buttonTextGradient = GradientSpec(stops: [
        GradientStop(Colors.red, 0),
        GradientStop(Colors.blue, 1),
      ]);
      final colors = StudioThemeColors.defaultTheme.copyWith(
        colorGradients: const {'buttonText': buttonTextGradient},
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.fromStudioColors(colors),
        home: const Scaffold(
          body: Column(children: [
            ThemeGradientMask(role: 'captionStyleShare', child: Text('Share')),
            ThemeGradientMask(role: 'captionStyleImport', child: Text('Import')),
            ThemeGradientMask(role: 'voiceOverImport', child: Text('Import Voice-Over Audio')),
            ThemeGradientMask(role: 'timelineAddMedia', child: Text('Add Media')),
            ThemeGradientMask(role: 'timelineImportFolder', child: Text('Import Folder')),
          ]),
        ),
      ));
      expect(find.byType(ShaderMask), findsNothing);
    });

    testWidgets('theme gradient mask paints theme-controlled text', (tester) async {
      final theme = StudioThemeColors.defaultTheme.copyWith(
        colorGradients: const {
          'text': GradientSpec(stops: [GradientStop(Colors.red, 0), GradientStop(Colors.blue, 1)]),
        },
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.fromStudioColors(theme),
        home: const Scaffold(
          body: Center(child: ThemeGradientMask(role: 'text', child: Text('Gradient text'))),
        ),
      ));
      expect(find.byType(ShaderMask), findsOneWidget);
      expect(find.text('Gradient text'), findsOneWidget);
    });

    testWidgets('Icons tab override reaches any app glyph and button text stays isolated', (tester) async {
      const buttonTextGradient = GradientSpec(stops: [
        GradientStop(Colors.orange, 0),
        GradientStop(Colors.pink, 1),
      ]);
      final theme = StudioThemeColors.defaultTheme.copyWith(
        buttonTextColor: Colors.blue,
        colorGradients: const {'buttonText': buttonTextGradient},
        iconColors: const {'glyph_cloud_download_outlined': Colors.lime},
      );
      expect(StudioIconCatalog.all.any((icon) => icon.icon == Icons.cloud_download_outlined), isTrue);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.fromStudioColors(theme),
        home: const Scaffold(
          body: Column(children: [
            ThemeGradientMask(role: 'text', child: Icon(Icons.cloud_download_outlined, color: Colors.red)),
            ThemeGradientMask(role: 'text', child: Icon(Icons.play_arrow, color: Colors.white)),
          ]),
        ),
      ));
      expect(find.byType(ColorFiltered), findsOneWidget);
      expect(find.byType(ShaderMask), findsNothing); // The button-text gradient is not a standalone icon gradient.
      expect(tester.takeException(), isNull);
    });

    test('button-text gradients do not recolor standalone icons; icon gradients are individual', () {
      const buttonGradient = GradientSpec(kind: GradientKind.linear, angle: 45);
      const iconGradient = GradientSpec(kind: GradientKind.radial, radius: 0.8);
      final selected = StudioThemeColors.defaultTheme.copyWith(
        buttonTextColor: Colors.blue,
        colorGradients: const {'buttonText': buttonGradient},
      );
      expect(selected.iconGradientFor('playPause'), isNull);
      expect(selected.iconColor('playPause', Colors.white), Colors.white);
      final individuallyStyled = selected.copyWith(iconGradients: const {'undo': iconGradient});
      expect(individuallyStyled.iconGradientFor('undo'), iconGradient);
      final solidIcon = individuallyStyled.copyWith(iconColors: const {'undo': Color(0xFF33AA66)}, iconGradientDisabled: const {'undo'});
      expect(solidIcon.iconGradientFor('undo'), isNull);
      expect(solidIcon.iconColor('undo', Colors.white), const Color(0xFF33AA66));
    });

    test('elevated buttons inherit one foreground and render both button gradients', () {
      const buttonGradient = GradientSpec(kind: GradientKind.linear, angle: 45);
      const textGradient = GradientSpec(kind: GradientKind.reflected, angle: 90);
      final themeColors = StudioThemeColors.defaultTheme.copyWith(
        buttonColor: const Color(0xFF101010),
        buttonTextColor: const Color(0xFF101010),
        colorGradients: const {'button': buttonGradient, 'buttonText': textGradient},
      );
      final style = AppTheme.fromStudioColors(themeColors).elevatedButtonTheme.style!;
      expect(style.foregroundColor!.resolve(<WidgetState>{}), themeColors.buttonForegroundColor);
      expect(style.iconColor, isNull); // Flutter uses the same foreground for icons by default.
      expect(style.backgroundBuilder, isNotNull);
      expect(style.foregroundBuilder, isNull); // Gradients are scoped to explicitly wrapped button contents.
    });

    testWidgets('button text gradients paint on regular and role-gradient buttons', (tester) async {
      const textGradient = GradientSpec(stops: [
        GradientStop(Colors.red, 0),
        GradientStop(Colors.blue, 1),
      ]);
      const rangeGradient = GradientSpec(stops: [
        GradientStop(Colors.green, 0),
        GradientStop(Colors.yellow, 1),
      ]);
      final colors = StudioThemeColors.defaultTheme.copyWith(
        colorGradients: const {'buttonText': textGradient, 'range': rangeGradient},
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.fromStudioColors(colors),
        home: Scaffold(
          body: Column(children: [
            ElevatedButton.icon(
              onPressed: () {},
              icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.check)),
              label: ThemeGradientMask(role: 'buttonText', child: const Text('Standard button')),
            ),
            ElevatedButton.icon(
              style: AppTheme.withRoleGradient(
                ElevatedButton.styleFrom(backgroundColor: colors.rangeColor),
                colors,
                'range',
              ),
              onPressed: () {},
              icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.add)),
              label: ThemeGradientMask(role: 'buttonText', child: const Text('Role button')),
            ),
          ]),
        ),
      ));
      expect(find.byType(ShaderMask), findsAtLeastNWidgets(4));
      expect(tester.takeException(), isNull);
    });

    testWidgets('playhead gradient does not interfere with its drag target', (tester) async {
      const playheadGradient = GradientSpec(stops: [
        GradientStop(Colors.cyan, 0),
        GradientStop(Colors.pink, 1),
      ]);
      var dragUpdates = 0;
      final colors = StudioThemeColors.defaultTheme.copyWith(
        colorGradients: const {'playhead': playheadGradient},
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.fromStudioColors(colors),
        home: Scaffold(
          body: SizedBox(
            width: 240,
            height: 120,
            child: Stack(children: [
              PlayheadNeedle(
                positionX: 60,
                height: 120,
                onDragUpdate: (_) => dragUpdates++,
              ),
            ]),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(find.byType(PlayheadNeedle));
      await tester.dragFrom(Offset(rect.center.dx, rect.top + 5), const Offset(28, 0));
      await tester.pump();
      expect(dragUpdates, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a themed elevated button paints its background gradient and shares its foreground', (tester) async {
      const buttonGradient = GradientSpec(kind: GradientKind.linear, angle: 45);
      final colors = StudioThemeColors.defaultTheme.copyWith(
        buttonColor: const Color(0xFF181818),
        buttonTextColor: Colors.white,
        colorGradients: const {'button': buttonGradient},
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.fromStudioColors(colors),
        home: Scaffold(
          body: Center(child: ElevatedButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.check),
            label: const Text('Apply'),
          )),
        ),
      ));
      final gradientBoxes = find.byWidgetPredicate((widget) =>
          widget is DecoratedBox && widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).gradient != null);
      expect(gradientBoxes, findsOneWidget);
      final icon = tester.widget<Icon>(find.byIcon(Icons.check));
      expect(icon.color, isNull); // Gets the same foreground as the button label.
      expect(tester.takeException(), isNull);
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
