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
    List<Offset> snapTargets = const [],
    bool shiftHeld = false,
  }) {
    if (!snapEnabled || viewportSize.width <= 0 || viewportSize.height <= 0) {
      return normalizedPosition;
    }
    final stepPx = shiftHeld ? 10.0 : 2.0;
    final thresholdPx = shiftHeld ? 20.0 : 12.0;
    var result = Offset(
      _snapToPixelStep(normalizedPosition.dx, viewportSize.width, stepPx),
      _snapToPixelStep(normalizedPosition.dy, viewportSize.height, stepPx),
    );
    result = Offset(
      _snapAxis(result.dx, viewportSize.width, columns, thresholdPx),
      _snapAxis(result.dy, viewportSize.height, rows, thresholdPx),
    );
    return Offset(
      _snapToNearestTarget(
        result.dx,
        snapTargets.map((target) => target.dx),
        viewportSize.width,
        thresholdPx,
      ),
      _snapToNearestTarget(
        result.dy,
        snapTargets.map((target) => target.dy),
        viewportSize.height,
        thresholdPx,
      ),
    );
  }

  /// Snaps rotation to 5-degree increments normally, or 45 degrees with Shift.
  double snapRotation(double radians, {bool shiftHeld = false}) {
    if (!snapEnabled) return radians;
    final step = (shiftHeld ? 45.0 : 5.0) * 3.141592653589793 / 180.0;
    return (radians / step).round() * step;
  }

  double _snapToPixelStep(double value, double extent, double stepPx) {
    final centerPx = extent * 0.5 + value * extent * 0.5;
    final snappedPx = (centerPx / stepPx).round() * stepPx;
    return ((snappedPx - extent * 0.5) * 2.0 / extent)
        .clamp(-2.0, 2.0)
        .toDouble();
  }

  double _snapToNearestTarget(
    double value,
    Iterable<double> targets,
    double extent,
    double thresholdPx,
  ) {
    var best = value;
    var bestDistance = thresholdPx;
    for (final target in targets) {
      final distance = (target - value).abs() * extent * 0.5;
      if (distance < bestDistance) {
        best = target;
        bestDistance = distance;
      }
    }
    return best;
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
