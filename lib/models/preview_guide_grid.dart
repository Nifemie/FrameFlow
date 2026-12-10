import 'package:flutter/material.dart';

/// Non-destructive viewport guides and centre-point snapping for the preview.
@immutable
class PreviewGuideGrid {
  final int columns;
  final int rows;
  final bool visible;
  final bool snapEnabled;
  final Color lineColor;

  const PreviewGuideGrid({
    this.columns = 3,
    this.rows = 3,
    this.visible = false,
    this.snapEnabled = false,
    this.lineColor = Colors.amberAccent,
  });

  PreviewGuideGrid copyWith({
    int? columns,
    int? rows,
    bool? visible,
    bool? snapEnabled,
    Color? lineColor,
  }) => PreviewGuideGrid(
    columns: (columns ?? this.columns).clamp(1, 20),
    rows: (rows ?? this.rows).clamp(1, 20),
    visible: visible ?? this.visible,
    snapEnabled: snapEnabled ?? this.snapEnabled,
    lineColor: lineColor ?? this.lineColor,
  );

  List<double> get verticalAlignments => [
    for (var i = 1; i < columns; i++) -1.0 + 2.0 * i / columns,
  ];

  List<double> get horizontalAlignments => [
    for (var i = 1; i < rows; i++) -1.0 + 2.0 * i / rows,
  ];

  /// Snaps an item's normalized centre position to the nearest internal grid
  /// line when it is within [thresholdPx] on that axis.
  Offset snapPosition(
    Offset normalizedPosition,
    Size viewportSize, {
    double thresholdPx = 12,
  }) {
    if (!snapEnabled) return normalizedPosition;
    return Offset(
      _snapAxis(
        normalizedPosition.dx,
        viewportSize.width,
        columns,
        thresholdPx,
      ),
      _snapAxis(normalizedPosition.dy, viewportSize.height, rows, thresholdPx),
    );
  }

  double _snapAxis(
    double value,
    double extent,
    int divisions,
    double thresholdPx,
  ) {
    if (divisions <= 1 || extent <= 0) return value;
    var best = value;
    var bestDistance = thresholdPx;
    for (var i = 1; i < divisions; i++) {
      final target = -1.0 + 2.0 * i / divisions;
      final distance = (target - value).abs() * extent / 2.0;
      if (distance <= bestDistance) {
        best = target;
        bestDistance = distance;
      }
    }
    return best;
  }
}
