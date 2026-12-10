import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frameflow/models/gradient_spec.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_png_renderer.dart';

void main() {
  test('PNG export paints the action-word gradient over the caption effect gradient', () async {
    const textGradient = GradientSpec(stops: [
      GradientStop(Colors.red, 0),
      GradientStop(Colors.blue, 1),
    ]);
    const backgroundGradient = GradientSpec(stops: [
      GradientStop(Colors.green, 0),
      GradientStop(Colors.yellow, 1),
    ]);
    const item = TextOverlayItem(
      id: 'action-gradient-export',
      text: 'Spoken word',
      startMs: 0,
      durationMs: 3000,
      effectMode: CaptionEffectMode.gradientText,
      layoutMode: CaptionLayoutMode.singleWord,
      textColor: Colors.white,
      accentColor: Colors.black,
      accentGradient: textGradient,
      accentHasBackground: true,
      accentBackgroundGradient: backgroundGradient,
      spanStyles: [TextSpanStyleOverride(start: 0, end: 6, textColor: Colors.white)],
      hasShadow: false,
      opacity: 1,
    );
    final tempDir = await Directory.systemTemp.createTemp('frameflow-action-gradient-');
    final generatedPaths = <String>[];
    try {
      final slices = await CaptionPngRenderer.renderAll(
        overlays: const [item],
        videoWidth: 640,
        videoHeight: 360,
        tempDir: tempDir,
      );
      expect(slices, isNotEmpty);
      generatedPaths.addAll(slices.map((slice) => slice.pngPath));
      final bytes = await File(slices.first.pngPath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final rgba = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      expect(rgba, isNotNull);
      var redBlueGlyphPixels = 0;
      for (var i = 0; i < rgba!.lengthInBytes; i += 4) {
        final red = rgba.getUint8(i);
        final green = rgba.getUint8(i + 1);
        final blue = rgba.getUint8(i + 2);
        final alpha = rgba.getUint8(i + 3);
        if (alpha > 100 && red > 100 && blue > 100 && green < 100) {
          redBlueGlyphPixels++;
        }
      }
      expect(redBlueGlyphPixels, greaterThan(0));
      frame.image.dispose();
      codec.dispose();
    } finally {
      for (final path in generatedPaths) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    }
  });
}
