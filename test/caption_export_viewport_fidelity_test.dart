import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/audio_clip_item.dart';
import 'package:frameflow/models/gradient_spec.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_png_renderer.dart';
import 'package:frameflow/services/project_slice_service.dart';
import 'package:frameflow/models/project.dart';

void main() {
  test(
    'range slicing preserves caption position, scale, colors and background gradients',
    () {
      const textGradient = GradientSpec(
        stops: [GradientStop(Colors.red, 0), GradientStop(Colors.blue, 1)],
      );
      const backgroundGradient = GradientSpec(
        stops: [GradientStop(Colors.green, 0), GradientStop(Colors.yellow, 1)],
      );
      const caption = TextOverlayItem(
        id: 'viewport-fidelity',
        text: 'Range caption',
        startMs: 500,
        durationMs: 3000,
        positionX: -0.7,
        positionY: 0.45,
        scale: 1.4,
        textGradient: textGradient,
        hasBackground: true,
        backgroundGradient: backgroundGradient,
        backgroundOpacity: 0.75,
        wordTimings: [
          AudioWordCue(text: 'Range', startMs: 700, endMs: 1200),
          AudioWordCue(text: 'caption', startMs: 1600, endMs: 1800),
        ],
      );
      const project = Project(id: 'p', name: 'p', textOverlays: [caption]);

      final sliced = ProjectSliceService.sliceProject(project, 1000, 2500);
      final result = sliced.textOverlays.single;
      expect(result.startMs, 0);
      expect(result.durationMs, 1500);
      expect(result.positionX, caption.positionX);
      expect(result.positionY, caption.positionY);
      expect(result.scale, caption.scale);
      expect(result.textGradient, textGradient);
      expect(result.backgroundGradient, backgroundGradient);
      expect(result.backgroundOpacity, caption.backgroundOpacity);
      expect(result.wordTimings, hasLength(2));
      expect(result.wordTimings[0].startMs, 0);
      expect(result.wordTimings[0].endMs, 200);
      expect(result.wordTimings[1].startMs, 600);
      expect(result.wordTimings[1].endMs, 800);
    },
  );

  test('PNG renderer paints Word / Letter Override gradients', () async {
    const gradient = GradientSpec(
      stops: [GradientStop(Colors.red, 0), GradientStop(Colors.blue, 1)],
    );
    const caption = TextOverlayItem(
      id: 'span-gradient',
      text: 'Gradient',
      startMs: 0,
      durationMs: 1000,
      textColor: Colors.white,
      spanStyles: [
        TextSpanStyleOverride(start: 0, end: 8, textGradient: gradient),
      ],
      hasShadow: false,
      hasOutline: false,
    );
    final tempDir = await Directory.systemTemp.createTemp(
      'frameflow-span-gradient-',
    );
    final paths = <String>[];
    try {
      final slices = await CaptionPngRenderer.renderAll(
        overlays: const [caption],
        videoWidth: 640,
        videoHeight: 360,
        tempDir: tempDir,
      );
      paths.addAll(slices.map((slice) => slice.pngPath));
      expect(slices, hasLength(1));
      final file = File(slices.single.pngPath);
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      var gradientPixels = 0;
      for (var i = 0; i < data!.lengthInBytes; i += 4) {
        final r = data.getUint8(i);
        final g = data.getUint8(i + 1);
        final b = data.getUint8(i + 2);
        if (data.getUint8(i + 3) > 100 && r > 80 && b > 80 && g < 100) {
          gradientPixels++; }
      }
      expect(gradientPixels, greaterThan(0));
      image.dispose();
      codec.dispose();
    } finally {
      for (final path in paths) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    }
  });

  test(
    'caption PNG placement keeps viewport centre instead of clamping to frame',
    () async {
      const caption = TextOverlayItem(
        id: 'edge-caption',
        text: 'Edge',
        startMs: 0,
        durationMs: 1000,
        positionX: -1,
        positionY: -1,
        scale: 1,
        hasBackground: true,
        backgroundColor: Colors.red,
        backgroundPaddingX: 18,
        backgroundPaddingY: 12,
      );
      final tempDir = await Directory.systemTemp.createTemp(
        'frameflow-caption-fidelity-',
      );
      final paths = <String>[];
      try {
        final slices = await CaptionPngRenderer.renderAll(
          overlays: const [caption],
          videoWidth: 640,
          videoHeight: 360,
          tempDir: tempDir,
        );
        expect(slices, hasLength(1));
        paths.addAll(slices.map((slice) => slice.pngPath));
        expect(slices.single.x, lessThan(0));
        expect(slices.single.y, lessThan(0));
        expect(slices.single.width, greaterThan(0));
        expect(slices.single.height, greaterThan(0));
      } finally {
        for (final path in paths) {
          final file = File(path);
          if (await file.exists()) await file.delete();
        }
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      }
    },
  );
}
