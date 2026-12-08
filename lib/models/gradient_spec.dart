import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The shape a [GradientSpec] spreads its colours along.
enum GradientKind {
  linear('Linear', Icons.gradient),
  reflected('Reflected', Icons.compare_arrows),
  radial('Radial', Icons.radio_button_checked),
  angular('Angular', Icons.rotate_right),
  diamond('Diamond', Icons.diamond_outlined);

  final String label;
  final IconData icon;
  const GradientKind(this.label, this.icon);

  bool get usesAngle => this == linear || this == reflected || this == angular;
  bool get usesCenter => this == radial || this == angular || this == diamond || this == reflected;
  bool get usesRadius => this == radial || this == diamond;
  bool get usesSpread => this == linear || this == radial;
}

/// How a gradient continues past its last colour stop.
enum GradientSpread {
  pad('Pad', TileMode.clamp),
  repeat('Repeat', TileMode.repeated),
  mirror('Mirror', TileMode.mirror);

  final String label;
  final TileMode tileMode;
  const GradientSpread(this.label, this.tileMode);
}

@immutable
class GradientStop {
  final Color color;

  /// Position along the gradient, 0.0 – 1.0.
  final double position;

  const GradientStop(this.color, this.position);

  GradientStop copyWith({Color? color, double? position}) =>
      GradientStop(color ?? this.color, position ?? this.position);

  Map<String, dynamic> toJson() => {'c': color.toARGB32(), 'p': position};

  factory GradientStop.fromJson(Map<String, dynamic> j) =>
      GradientStop(Color((j['c'] as num).toInt()), ((j['p'] as num?) ?? 0).toDouble().clamp(0.0, 1.0));

  @override
  bool operator ==(Object other) =>
      other is GradientStop && other.color.toARGB32() == color.toARGB32() && other.position == position;

  @override
  int get hashCode => Object.hash(color.toARGB32(), position);
}

/// A serialisable gradient used for colour mattes and text fills/backgrounds.
///
/// It renders identically in the live preview (via [toGradient] / [createShader])
/// and in export (the renderers paint with the same shader on a `dart:ui` canvas).
@immutable
class GradientSpec {
  final GradientKind kind;
  final List<GradientStop> stops;

  /// Direction in degrees (0 = left → right, 90 = top → bottom).
  final double angle;

  /// Centre in alignment units, -1.0 – 1.0.
  final double centerX;
  final double centerY;

  /// Size of radial / diamond gradients as a fraction of the box's shorter side.
  final double radius;
  final GradientSpread spread;

  const GradientSpec({
    this.kind = GradientKind.linear,
    this.stops = const [GradientStop(Color(0xFFFF6600), 0), GradientStop(Color(0xFF8B5CF6), 1)],
    this.angle = 0,
    this.centerX = 0,
    this.centerY = 0,
    this.radius = 0.5,
    this.spread = GradientSpread.pad,
  });

  /// A two-stop gradient running from [from] to a hue-shifted partner colour.
  factory GradientSpec.fromColor(Color from, {GradientKind kind = GradientKind.linear}) {
    final hsl = HSLColor.fromColor(from);
    final partner = hsl.withHue((hsl.hue + 60) % 360).withLightness((hsl.lightness * 0.85).clamp(0.15, 0.85)).toColor();
    return GradientSpec(kind: kind, stops: [GradientStop(from, 0), GradientStop(partner.withValues(alpha: from.a), 1)]);
  }

  /// Ready-made gradients shown in the picker.
  static const List<GradientSpec> presets = [
    GradientSpec(stops: [GradientStop(Color(0xFFFF512F), 0), GradientStop(Color(0xFFDD2476), 1)]),
    GradientSpec(stops: [GradientStop(Color(0xFF00C6FF), 0), GradientStop(Color(0xFF0072FF), 1)], angle: 90),
    GradientSpec(stops: [GradientStop(Color(0xFFF7971E), 0), GradientStop(Color(0xFFFFD200), 1)], angle: 45),
    GradientSpec(stops: [GradientStop(Color(0xFF11998E), 0), GradientStop(Color(0xFF38EF7D), 1)], angle: 135),
    GradientSpec(stops: [GradientStop(Color(0xFF8E2DE2), 0), GradientStop(Color(0xFF4A00E0), 1)], kind: GradientKind.radial, radius: 0.8),
    GradientSpec(stops: [GradientStop(Color(0xFFFC466B), 0), GradientStop(Color(0xFF3F5EFB), 1)], kind: GradientKind.reflected, angle: 90),
    GradientSpec(
      kind: GradientKind.angular,
      stops: [
        GradientStop(Color(0xFFFF0000), 0),
        GradientStop(Color(0xFFFFFF00), 0.17),
        GradientStop(Color(0xFF00FF00), 0.33),
        GradientStop(Color(0xFF00FFFF), 0.5),
        GradientStop(Color(0xFF0000FF), 0.67),
        GradientStop(Color(0xFFFF00FF), 0.83),
        GradientStop(Color(0xFFFF0000), 1),
      ],
    ),
    GradientSpec(stops: [GradientStop(Color(0xFFFFFFFF), 0), GradientStop(Color(0xFF000000), 1)], kind: GradientKind.diamond, radius: 0.7),
    GradientSpec(stops: [GradientStop(Color(0xFF0F2027), 0), GradientStop(Color(0xFF203A43), 0.5), GradientStop(Color(0xFF2C5364), 1)], angle: 90),
    GradientSpec(stops: [GradientStop(Color(0xFFFFFFFF), 0), GradientStop(Color(0x00FFFFFF), 1)], angle: 90),
  ];

  /// Stops sorted by position (rendering requires ascending order).
  List<GradientStop> get sortedStops {
    final list = List<GradientStop>.from(stops)..sort((a, b) => a.position.compareTo(b.position));
    if (list.isEmpty) return const [GradientStop(Colors.black, 0), GradientStop(Colors.white, 1)];
    if (list.length == 1) return [list.first.copyWith(position: 0), list.first.copyWith(position: 1)];
    return list;
  }

  List<Color> get colors => sortedStops.map((s) => s.color).toList();
  List<double> get positions => sortedStops.map((s) => s.position).toList();

  /// First colour, used where only a solid colour can be shown.
  Color get primaryColor => sortedStops.first.color;

  /// The same gradient with every stop's alpha multiplied by [factor].
  GradientSpec withOpacity(double factor) {
    if (factor >= 0.999) return this;
    return copyWith(
      stops: stops.map((s) => s.copyWith(color: s.color.withValues(alpha: (s.color.a * factor).clamp(0.0, 1.0)))).toList(),
    );
  }

  GradientSpec reversed() => copyWith(stops: stops.map((s) => s.copyWith(position: 1 - s.position)).toList());

  /// A Flutter [Gradient] usable in [BoxDecoration], [ShaderMask] and painters.
  Gradient toGradient() {
    final rad = angle * math.pi / 180.0;
    final center = Alignment(centerX, centerY);
    switch (kind) {
      case GradientKind.linear:
        return LinearGradient(
          colors: colors,
          stops: positions,
          tileMode: spread.tileMode,
          transform: GradientRotation(rad),
        );
      case GradientKind.reflected:
        return LinearGradient(
          begin: center,
          end: Alignment(centerX + 1, centerY),
          colors: colors,
          stops: positions,
          tileMode: TileMode.mirror,
          transform: GradientRotation(rad),
        );
      case GradientKind.radial:
        return RadialGradient(
          center: center,
          radius: radius.clamp(0.02, 3.0),
          colors: colors,
          stops: positions,
          tileMode: spread.tileMode,
        );
      case GradientKind.angular:
        return SweepGradient(
          center: center,
          colors: colors,
          stops: positions,
          transform: GradientRotation(rad),
        );
      case GradientKind.diamond:
        return _DiamondGradient(this);
    }
  }

  Shader createShader(Rect rect) => toGradient().createShader(rect);

  GradientSpec copyWith({
    GradientKind? kind,
    List<GradientStop>? stops,
    double? angle,
    double? centerX,
    double? centerY,
    double? radius,
    GradientSpread? spread,
  }) {
    return GradientSpec(
      kind: kind ?? this.kind,
      stops: stops ?? this.stops,
      angle: angle ?? this.angle,
      centerX: centerX ?? this.centerX,
      centerY: centerY ?? this.centerY,
      radius: radius ?? this.radius,
      spread: spread ?? this.spread,
    );
  }

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'stops': stops.map((s) => s.toJson()).toList(),
        'angle': angle,
        'cx': centerX,
        'cy': centerY,
        'radius': radius,
        'spread': spread.name,
      };

  static GradientSpec? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    final rawStops = j['stops'];
    final stops = rawStops is List
        ? rawStops.whereType<Map>().map((m) => GradientStop.fromJson(Map<String, dynamic>.from(m))).toList()
        : <GradientStop>[];
    if (stops.isEmpty) return null;
    return GradientSpec(
      kind: GradientKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => GradientKind.linear),
      stops: stops,
      angle: (j['angle'] as num?)?.toDouble() ?? 0,
      centerX: (j['cx'] as num?)?.toDouble() ?? 0,
      centerY: (j['cy'] as num?)?.toDouble() ?? 0,
      radius: (j['radius'] as num?)?.toDouble() ?? 0.5,
      spread: GradientSpread.values.firstWhere((s) => s.name == j['spread'], orElse: () => GradientSpread.pad),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GradientSpec &&
          other.kind == kind &&
          listEquals(other.stops, stops) &&
          other.angle == angle &&
          other.centerX == centerX &&
          other.centerY == centerY &&
          other.radius == radius &&
          other.spread == spread;

  @override
  int get hashCode => Object.hash(kind, Object.hashAll(stops), angle, centerX, centerY, radius, spread);
}

/// Diamond gradients have no native Skia shader, so the pattern is drawn once
/// into a small image (4 clipped linear gradients, one per quadrant) and used
/// as an [ImageShader] stretched over the target rect.
class _DiamondGradient extends Gradient {
  final GradientSpec spec;

  _DiamondGradient(this.spec) : super(colors: spec.colors, stops: spec.positions);

  static const int _res = 256;
  static final Map<int, ui.Image> _cache = {};

  ui.Image _image() {
    final key = Object.hash(Object.hashAll(spec.sortedStops), spec.centerX, spec.centerY, spec.radius);
    final cached = _cache[key];
    if (cached != null) return cached;

    final size = _res.toDouble();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, size, size));
    final c = Offset((spec.centerX + 1) / 2 * size, (spec.centerY + 1) / 2 * size);
    final r = (spec.radius.clamp(0.02, 3.0)) * size;
    final quadrants = [
      (Rect.fromLTRB(c.dx, c.dy, size, size), const Offset(1, 1)),
      (Rect.fromLTRB(0, c.dy, c.dx, size), const Offset(-1, 1)),
      (Rect.fromLTRB(0, 0, c.dx, c.dy), const Offset(-1, -1)),
      (Rect.fromLTRB(c.dx, 0, size, c.dy), const Offset(1, -1)),
    ];
    for (final (rect, dir) in quadrants) {
      if (rect.isEmpty) continue;
      // Along (±1, ±1): t = (|x| + |y|) / r, so the gradient ends at (r/2, r/2).
      final end = c + Offset(dir.dx * r / 2, dir.dy * r / 2);
      final paint = Paint()..shader = ui.Gradient.linear(c, end, spec.colors, spec.positions, TileMode.clamp);
      canvas.save();
      canvas.clipRect(rect);
      canvas.drawRect(rect, paint);
      canvas.restore();
    }
    final img = recorder.endRecording().toImageSync(_res, _res);
    if (_cache.length > 48) {
      _cache.values.first.dispose();
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = img;
    return img;
  }

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    final img = _image();
    final m = Matrix4.identity()
      ..translateByDouble(rect.left, rect.top, 0, 1)
      ..scaleByDouble(rect.width / _res, rect.height / _res, 1, 1);
    return ImageShader(img, TileMode.clamp, TileMode.clamp, m.storage, filterQuality: FilterQuality.medium);
  }

  @override
  Gradient scale(double factor) => _DiamondGradient(spec.withOpacity(factor));

  @override
  Gradient withOpacity(double opacity) => _DiamondGradient(spec.withOpacity(opacity));

  @override
  bool operator ==(Object other) => other is _DiamondGradient && other.spec == spec;

  @override
  int get hashCode => spec.hashCode;
}
