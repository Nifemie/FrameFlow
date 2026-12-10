import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frameflow/features/timestamps/widgets/speech_to_text_dialog.dart';
import 'package:frameflow/models/gradient_spec.dart';
import 'package:frameflow/models/text_overlay_item.dart';
import 'package:frameflow/services/caption_presets_library.dart';

const _captionGradient = GradientSpec(stops: [
  GradientStop(Colors.red, 0),
  GradientStop(Colors.blue, 1),
]);
const _actionGradient = GradientSpec(stops: [
  GradientStop(Colors.cyan, 0),
  GradientStop(Colors.purple, 1),
]);
const _actionBackgroundGradient = GradientSpec(stops: [
  GradientStop(Colors.green, 0),
  GradientStop(Colors.yellow, 1),
]);

CaptionPreset _preset({GradientSpec? actionGradient}) => CaptionPreset(
      id: 'preview-action',
      name: 'Preview action',
      category: 'Test',
      effectMode: CaptionEffectMode.activeWordColor,
      layoutMode: CaptionLayoutMode.singleLine,
      wordsPerCaption: 3,
      textGradient: _captionGradient,
      textColor: Colors.white,
      accentColor: Colors.lime,
      accentGradient: actionGradient,
      accentHasBackground: true,
      accentBackgroundGradient: _actionBackgroundGradient,
      accentBackgroundOpacity: 1,
      accentOpacity: 1,
      accentHasOutline: false,
      hasShadow: false,
      animationType: TextAnimationType.none,
      accentAnimationType: TextAnimationType.none,
    );

void main() {
  testWidgets('caption text gradient does not mask solid action text or its background', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AnimatedCaptionPreview(preset: _preset(), borderColor: Colors.white),
      ),
    ));
    await tester.pump();

    final activeWord = find.text('The');
    expect(activeWord, findsOneWidget);
    expect(find.ancestor(of: activeWord, matching: find.byType(ShaderMask)), findsNothing);

    final actionBackground = find.byWidgetPredicate((widget) {
      if (widget is! Container || widget.decoration is! BoxDecoration) return false;
      return (widget.decoration as BoxDecoration).gradient == _actionBackgroundGradient.toGradient();
    });
    expect(actionBackground, findsOneWidget);
    expect(find.ancestor(of: actionBackground, matching: find.byType(ShaderMask)), findsNothing);
  });

  testWidgets('caption preset preview applies the action-word gradient only to its text', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AnimatedCaptionPreview(
          preset: _preset(actionGradient: _actionGradient),
          borderColor: Colors.white,
        ),
      ),
    ));
    await tester.pump();

    final activeWord = find.text('The');
    expect(activeWord, findsOneWidget);
    expect(find.ancestor(of: activeWord, matching: find.byType(ShaderMask)), findsOneWidget);

    final actionBackground = find.byWidgetPredicate((widget) {
      if (widget is! Container || widget.decoration is! BoxDecoration) return false;
      return (widget.decoration as BoxDecoration).gradient == _actionBackgroundGradient.toGradient();
    });
    expect(actionBackground, findsOneWidget);
    expect(find.ancestor(of: actionBackground, matching: find.byType(ShaderMask)), findsNothing);
  });
}
