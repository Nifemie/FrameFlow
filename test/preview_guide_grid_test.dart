import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:frameflow/models/preview_guide_grid.dart';

void main() {
  test(
    'guide grid creates custom divisions and snaps each axis within tolerance',
    () {
      const grid = PreviewGuideGrid(columns: 3, rows: 4, snapEnabled: true);
      expect(grid.verticalAlignments, hasLength(2));
      expect(grid.verticalAlignments[0], closeTo(-1 / 3, 1e-12));
      expect(grid.verticalAlignments[1], closeTo(1 / 3, 1e-12));
      expect(grid.horizontalAlignments, [-0.5, 0, 0.5]);
      final snapped = grid.snapPosition(
        const Offset(0.32, 0.48),
        const Size(300, 200),
      );
      expect(snapped.dx, closeTo(1 / 3, 0.0001));
      expect(snapped.dy, 0.5);
    },
  );

  test('guide snapping is disabled unless enabled', () {
    const grid = PreviewGuideGrid(columns: 3, rows: 3);
    expect(
      grid.snapPosition(const Offset(0.32, 0.32), const Size(300, 300)),
      const Offset(0.32, 0.32),
    );
  });
}
