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

  test('Shift increases the viewport position snap step from 2px to 10px', () {
    const grid = PreviewGuideGrid(columns: 1, rows: 1, snapEnabled: true);
    const position = Offset(0.006666666666666667, 0.006666666666666667);
    final normal = grid.snapPosition(position, const Size(300, 200));
    final shifted = grid.snapPosition(
      position,
      const Size(300, 200),
      shiftHeld: true,
    );
    expect(normal.dx, closeTo(0.013333333333333334, 1e-9));
    expect(shifted.dx, closeTo(0, 1e-9));
    expect(shifted.dy, closeTo(0, 1e-9));
  });

  test('position snapping aligns centres to nearby viewport items', () {
    const grid = PreviewGuideGrid(columns: 1, rows: 1, snapEnabled: true);
    final snapped = grid.snapPosition(
      const Offset(0.37, 0.31),
      const Size(300, 200),
      snapTargets: const [Offset(0.4, 0.3)],
    );
    expect(snapped.dx, 0.4);
    expect(snapped.dy, 0.3);
  });

  test('rotation snaps to 5 degrees normally and 45 degrees with Shift', () {
    const grid = PreviewGuideGrid(snapEnabled: true);
    expect(
      grid.snapRotation(6 * 3.141592653589793 / 180),
      closeTo(5 * 3.141592653589793 / 180, 1e-9),
    );
    expect(
      grid.snapRotation(42 * 3.141592653589793 / 180, shiftHeld: true),
      closeTo(45 * 3.141592653589793 / 180, 1e-9),
    );
  });
}
