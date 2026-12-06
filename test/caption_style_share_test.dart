import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frameflow/models/keyframe_item.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_presets_library.dart';

void main() {
  group('CaptionPreset share & import', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('round-trips via FFSTYLE1 share code', () {
      const original = CaptionPreset(
        id: 'custom_test_1',
        name: 'Creator Gold Pop',
        category: CaptionPresetsLibrary.customCategory,
        fontFamily: 'Montserrat',
        fontSize: 46,
        fontWeightValue: 900,
        uppercase: true,
        textColor: Color(0xFFFFFFFF),
        accentColor: Color(0xFFFACC15),
        effectMode: CaptionEffectMode.activeWordColor,
        hasOutline: true,
        outlineColor: Colors.black,
        outlineWidth: 3.5,
        animationType: TextAnimationType.popScale,
        easing: KeyframeEasing.easeOutBack,
        wordsPerCaption: 3,
      );

      final code = original.toShareCode();
      expect(code.startsWith(CaptionPreset.shareCodePrefix), isTrue);

      final parsed = CaptionPreset.fromShareInput(code);
      expect(parsed.name, 'Creator Gold Pop');
      expect(parsed.category, CaptionPresetsLibrary.customCategory);
      expect(parsed.fontFamily, 'Montserrat');
      expect(parsed.fontSize, 46);
      expect(parsed.fontWeightValue, 900);
      expect(parsed.uppercase, isTrue);
      expect(parsed.accentColor.toARGB32(), const Color(0xFFFACC15).toARGB32());
      expect(parsed.effectMode, CaptionEffectMode.activeWordColor);
      expect(parsed.hasOutline, isTrue);
      expect(parsed.outlineWidth, 3.5);
      expect(parsed.animationType, TextAnimationType.popScale);
      expect(parsed.wordsPerCaption, 3);
    });

    test('round-trips via .ffstyle JSON and supports name override', () {
      final preset = CaptionPresetsLibrary.presets.first;
      final fileJson = preset.toShareFileJson();

      final parsed = CaptionPreset.fromShareInput(
        fileJson,
        overrideName: 'Friend Remix',
      );
      expect(parsed.name, 'Friend Remix');
      expect(parsed.category, CaptionPresetsLibrary.customCategory);
      expect(parsed.fontFamily, preset.fontFamily);
      expect(parsed.fontSize, preset.fontSize);
    });

    test('importSharedPreset saves to Saved Custom with unique id', () async {
      final builtIn = CaptionPresetsLibrary.presets.first;
      final imported = await CaptionPresetsLibrary.importSharedPreset(
        builtIn.toShareCode(),
        overrideName: 'Shared Viral Style',
      );

      expect(imported.name, 'Shared Viral Style');
      expect(imported.category, CaptionPresetsLibrary.customCategory);
      expect(imported.id, isNot(builtIn.id));
      expect(
        CaptionPresetsLibrary.customPresets.any((p) => p.id == imported.id),
        isTrue,
      );
    });

    test('rejects empty or invalid share inputs', () {
      expect(() => CaptionPreset.fromShareInput(''), throwsFormatException);
      expect(
        () => CaptionPreset.fromShareInput('FFSTYLE1:not_valid_base64!!!'),
        throwsFormatException,
      );
      expect(
        () => CaptionPreset.fromShareInput('{"hello": "world"}'),
        throwsFormatException,
      );
    });
  });
}
