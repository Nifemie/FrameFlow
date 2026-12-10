import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frameflow/core/theme/app_theme.dart';
import 'package:frameflow/features/preview/widgets/animated_text_overlay.dart';
import 'package:frameflow/models/gradient_spec.dart';
import 'package:frameflow/models/text_overlay_item.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('action-word text gradient wins over the full-caption effect gradient', (tester) async {
    const textGradient = GradientSpec(stops: [
      GradientStop(Colors.red, 0),
      GradientStop(Colors.blue, 1),
    ]);
    const backgroundGradient = GradientSpec(stops: [
      GradientStop(Colors.green, 0),
      GradientStop(Colors.yellow, 1),
    ]);
    const item = TextOverlayItem(
      id: 'action-gradient',
      text: 'Spoken word',
      startMs: 0,
      durationMs: 3000,
      effectMode: CaptionEffectMode.gradientText,
      layoutMode: CaptionLayoutMode.singleWord,
      accentGradient: textGradient,
      accentHasBackground: true,
      accentBackgroundGradient: backgroundGradient,
      spanStyles: [TextSpanStyleOverride(start: 0, end: 6, textColor: Colors.white)],
      hasShadow: false,
    );
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Center(child: AnimatedTextOverlay(item: item, playheadMs: 500)),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.byType(ShaderMask), findsOneWidget);
  });
}
