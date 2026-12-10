import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frameflow/features/timeline/widgets/timeline_ruler.dart';

void main() {
  testWidgets(
    'ruler width ends at the project duration instead of forcing 10 seconds',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TimelineRuler(
              totalDurationMs: 5000,
              pixelsPerSecond: 40,
              onSeek: (_) {},
            ),
          ),
        ),
      );

      final rulerPaint = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .firstWhere((paint) => paint.size.height == 24);
      expect(rulerPaint.size, const Size(200, 24));
    },
  );
}
