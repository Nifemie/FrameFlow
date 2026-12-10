import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/models/gradient_spec.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_presets_library.dart';
import 'package:frameflow/services/text_editing_service.dart';

void main() {
  test('text overlays retain track assignment and span gradients in JSON', () {
    const gradient = GradientSpec(kind: GradientKind.linear, angle: 42);
    const item = TextOverlayItem(
      id: 'overlay-1',
      trackId: 'text-track-2',
      text: 'Bright word',
      startMs: 250,
      accentGradient: gradient,
      spanStyles: [
        TextSpanStyleOverride(start: 0, end: 6, textGradient: gradient),
      ],
    );
    final decoded = TextOverlayItem.fromJson(item.toJson());
    expect(decoded.trackId, 'text-track-2');
    expect(decoded.accentGradient, gradient);
    expect(decoded.spanStyles.single.textGradient, gradient);
    expect(decoded.copyWith(clearAccentGradient: true).accentGradient, isNull);
  });

  test('caption presets retain and apply action-word gradients', () {
    const gradient = GradientSpec(kind: GradientKind.reflected, angle: 35);
    const preset = CaptionPreset(
      id: 'action-gradient',
      name: 'Action gradient',
      category: 'Saved Custom',
      accentGradient: gradient,
    );
    final loaded = CaptionPreset.fromJson(preset.toJson());
    expect(loaded.accentGradient, gradient);
    expect(loaded.toTextOverlay(
      id: 'caption',
      text: 'Move fast',
      startMs: 0,
      durationMs: 1000,
    ).accentGradient, gradient);
    final existing = TextOverlayItem(id: 'existing', text: 'Move fast', startMs: 0);
    expect(loaded.applyStyleTo(existing).accentGradient, gradient);
  });

  test('text clips can overlap on separate text tracks but not within one track', () {
    final base = TextEditingService.createDefaultOverlay(
      startMs: 1000,
      durationMs: 2000,
      trackId: 'text-a',
    );
    final otherTrack = TextEditingService.createDefaultOverlay(
      startMs: 1000,
      durationMs: 2000,
      trackId: 'text-b',
    );
    final sameTrack = TextEditingService.createDefaultOverlay(
      startMs: 1500,
      durationMs: 1000,
      trackId: 'text-a',
    );

    final resolved = TextEditingService.addOverlay([base, otherTrack], sameTrack);
    expect(resolved.firstWhere((item) => item.id == otherTrack.id).startMs, 1000);
    expect(resolved.firstWhere((item) => item.id == sameTrack.id).startMs, base.endMs);
  });
}
