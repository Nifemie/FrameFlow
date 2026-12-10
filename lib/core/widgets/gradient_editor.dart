import 'package:flutter/material.dart';

import '../../models/gradient_spec.dart';
import '../theme/app_theme.dart';
import 'arrow_step_wrapper.dart';
import 'theme_gradient_mask.dart';

/// Edits the shape of a [GradientSpec]: type, colour stops, angle, centre,
/// size and spread. The colour of the selected stop is edited by the host
/// colour picker (wheel / HSL / RGB / hex), which calls back with the new spec.
class GradientEditor extends StatelessWidget {
  final GradientSpec gradient;
  final int selectedStop;
  final ValueChanged<int> onSelectStop;
  final ValueChanged<GradientSpec> onChanged;
  final bool compact;

  const GradientEditor({
    super.key,
    required this.gradient,
    required this.selectedStop,
    required this.onSelectStop,
    required this.onChanged,
    this.compact = false,
  });

  double get _fs => compact ? 9.5 : 11;

  static Color colorAt(GradientSpec g, double t) {
    final stops = g.sortedStops;
    if (t <= stops.first.position) return stops.first.color;
    if (t >= stops.last.position) return stops.last.color;
    for (int i = 0; i < stops.length - 1; i++) {
      final a = stops[i];
      final b = stops[i + 1];
      if (t >= a.position && t <= b.position) {
        final span = (b.position - a.position).abs() < 1e-6 ? 1.0 : (b.position - a.position);
        return Color.lerp(a.color, b.color, (t - a.position) / span) ?? a.color;
      }
    }
    return stops.last.color;
  }

  void _addStop() {
    final sorted = gradient.sortedStops;
    double bestGap = -1;
    double pos = 0.5;
    for (int i = 0; i < sorted.length - 1; i++) {
      final gap = sorted[i + 1].position - sorted[i].position;
      if (gap > bestGap) {
        bestGap = gap;
        pos = sorted[i].position + gap / 2;
      }
    }
    _addStopAt(pos);
  }

  void _addStopAt(double pos) {
    final next = [...gradient.stops, GradientStop(colorAt(gradient, pos), pos)];
    onChanged(gradient.copyWith(stops: next));
    onSelectStop(next.length - 1);
  }

  void _removeStop() {
    if (gradient.stops.length <= 2) return;
    final next = List<GradientStop>.from(gradient.stops)..removeAt(selectedStop.clamp(0, gradient.stops.length - 1));
    onChanged(gradient.copyWith(stops: next));
    onSelectStop(0);
  }

  void _updateStop(GradientStop stop) {
    final next = List<GradientStop>.from(gradient.stops);
    next[selectedStop.clamp(0, next.length - 1)] = stop;
    onChanged(gradient.copyWith(stops: next));
  }

  @override
  Widget build(BuildContext context) {
    final sel = selectedStop.clamp(0, gradient.stops.length - 1);
    final stop = gradient.stops[sel];
    final kind = gradient.kind;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Gradient type
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: GradientKind.values.map((k) {
            final active = k == kind;
            return InkWell(
              onTap: () => onChanged(gradient.copyWith(kind: k)),
              borderRadius: BorderRadius.circular(5),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 4 : 5),
                decoration: BoxDecoration(
                  color: active ? AppColors.accentOrange.withValues(alpha: 0.2) : AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: active ? AppColors.accentOrange : AppColors.surfaceBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ThemeGradientMask(role: 'secondaryText', child: Icon(k.icon, size: compact ? 11 : 13, color: active ? AppColors.accentOrange : AppColors.textSecondary)),
                    const SizedBox(width: 4),
                    ThemeGradientMask(role: 'secondaryText', child: Text(
                      k.label,
                      style: TextStyle(fontSize: _fs, fontWeight: FontWeight.bold, color: active ? AppColors.accentOrange : AppColors.textSecondary),
                    )),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),

        // Live preview of the full gradient shape
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: compact ? 44 : 64,
            width: double.infinity,
            child: CustomPaint(painter: GradientPreviewPainter(gradient)),
          ),
        ),
        const SizedBox(height: 8),

        // Colour-stop bar
        _StopBar(
          gradient: gradient,
          selected: sel,
          height: compact ? 16 : 20,
          onSelect: onSelectStop,
          onMove: (i, pos) {
            final next = List<GradientStop>.from(gradient.stops);
            next[i] = next[i].copyWith(position: pos);
            onChanged(gradient.copyWith(stops: next));
          },
          onAddAt: _addStopAt,
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ThemeGradientMask(role: 'secondaryText', child: Text('Stop ${sel + 1} of ${gradient.stops.length}', style: TextStyle(fontSize: _fs, color: AppColors.textSecondary))),
            ),
            _MiniButton(icon: Icons.add, label: 'Stop', compact: compact, onTap: _addStop),
            _MiniButton(
              icon: Icons.remove,
              label: 'Stop',
              compact: compact,
              onTap: gradient.stops.length > 2 ? _removeStop : null,
            ),
            _MiniButton(icon: Icons.swap_horiz, label: 'Reverse', compact: compact, onTap: () => onChanged(gradient.reversed())),
          ],
        ),
        const SizedBox(height: 4),
        _GSlider(
          label: 'Stop position',
          valueText: '${(stop.position * 100).round()}%',
          value: stop.position,
          min: 0,
          max: 1,
          compact: compact,
          onChanged: (v) => _updateStop(stop.copyWith(position: v)),
        ),
        _GSlider(
          label: 'Stop opacity',
          valueText: '${(stop.color.a * 100).round()}%',
          value: stop.color.a,
          min: 0,
          max: 1,
          compact: compact,
          onChanged: (v) => _updateStop(stop.copyWith(color: stop.color.withValues(alpha: v))),
        ),
        if (kind.usesAngle)
          _GSlider(
            label: kind == GradientKind.angular ? 'Start angle' : 'Angle',
            valueText: '${gradient.angle.round()}°',
            value: gradient.angle % 360,
            min: 0,
            max: 360,
            compact: compact,
            onChanged: (v) => onChanged(gradient.copyWith(angle: v)),
          ),
        if (kind.usesCenter) ...[
          _GSlider(
            label: 'Centre X',
            valueText: '${(gradient.centerX * 100).round()}%',
            value: gradient.centerX,
            min: -1,
            max: 1,
            compact: compact,
            onChanged: (v) => onChanged(gradient.copyWith(centerX: v)),
          ),
          _GSlider(
            label: 'Centre Y',
            valueText: '${(gradient.centerY * 100).round()}%',
            value: gradient.centerY,
            min: -1,
            max: 1,
            compact: compact,
            onChanged: (v) => onChanged(gradient.copyWith(centerY: v)),
          ),
        ],
        if (kind.usesRadius)
          _GSlider(
            label: 'Size',
            valueText: '${(gradient.radius * 100).round()}%',
            value: gradient.radius,
            min: 0.05,
            max: 2,
            compact: compact,
            onChanged: (v) => onChanged(gradient.copyWith(radius: v)),
          ),
        if (kind.usesSpread) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ThemeGradientMask(role: 'secondaryText', child: Text('Spread', style: TextStyle(fontSize: _fs, color: AppColors.textSecondary))),
              ),
              ...GradientSpread.values.map((sp) {
                final active = sp == gradient.spread;
                return Padding(
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    onTap: () => onChanged(gradient.copyWith(spread: sp)),
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: active ? AppColors.accentOrange.withValues(alpha: 0.2) : AppColors.surfaceLight,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: active ? AppColors.accentOrange : AppColors.surfaceBorder),
                      ),
                      child: ThemeGradientMask(role: 'secondaryText', child: Text(
                        sp.label,
                        style: TextStyle(fontSize: _fs, fontWeight: FontWeight.bold, color: active ? AppColors.accentOrange : AppColors.textSecondary),
                      )),
                    ),
                  ),
                );
              }),
            ],
          ),
        ],
        const SizedBox(height: 8),
        ThemeGradientMask(role: 'secondaryText', child: Text('Gradient Presets', style: TextStyle(fontSize: _fs, fontWeight: FontWeight.bold, color: AppColors.textSecondary))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: GradientSpec.presets.map((p) {
            final s = compact ? 22.0 : 28.0;
            return Tooltip(
              message: p.kind.label,
              child: GestureDetector(
                onTap: () {
                  onChanged(p);
                  onSelectStop(0);
                },
                child: Container(
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: p == gradient ? AppColors.textPrimary : AppColors.surfaceBorder, width: p == gradient ? 2 : 1),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: CustomPaint(painter: GradientPreviewPainter(p)),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

/// Paints a gradient over a checkerboard so transparent stops are visible.
class GradientPreviewPainter extends CustomPainter {
  final GradientSpec gradient;
  const GradientPreviewPainter(this.gradient);

  @override
  void paint(Canvas canvas, Size size) {
    paintCheckerboard(canvas, size);
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
  }

  @override
  bool shouldRepaint(covariant GradientPreviewPainter old) => old.gradient != gradient;
}

void paintCheckerboard(Canvas canvas, Size size, {double cell = 6}) {
  final light = Paint()..color = const Color(0xFFBDBDBD);
  final dark = Paint()..color = const Color(0xFF8A8A8A);
  canvas.drawRect(Offset.zero & size, light);
  for (double y = 0; y < size.height; y += cell) {
    for (double x = 0; x < size.width; x += cell) {
      if (((x / cell).floor() + (y / cell).floor()).isOdd) {
        canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), dark);
      }
    }
  }
}

class _StopBar extends StatelessWidget {
  final GradientSpec gradient;
  final int selected;
  final double height;
  final ValueChanged<int> onSelect;
  final void Function(int index, double position) onMove;
  final ValueChanged<double> onAddAt;

  const _StopBar({
    required this.gradient,
    required this.selected,
    required this.height,
    required this.onSelect,
    required this.onMove,
    required this.onAddAt,
  });

  @override
  Widget build(BuildContext context) {
    const handle = 12.0;
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth - handle;
      double posOf(Offset local) => ((local.dx - handle / 2) / w).clamp(0.0, 1.0);
      final linear = GradientSpec(stops: gradient.stops);
      return SizedBox(
        height: height + handle + 2,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: handle / 2,
              right: handle / 2,
              top: 0,
              height: height,
              child: Tooltip(
                message: 'Double-click to add a colour stop',
                waitDuration: const Duration(milliseconds: 700),
                child: GestureDetector(
                  onDoubleTapDown: (d) => onAddAt(((d.localPosition.dx) / w).clamp(0.0, 1.0)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: CustomPaint(painter: GradientPreviewPainter(linear), size: Size(w, height)),
                  ),
                ),
              ),
            ),
            for (int i = 0; i < gradient.stops.length; i++)
              Positioned(
                left: gradient.stops[i].position * w,
                top: height - 4,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => onSelect(i),
                  onHorizontalDragStart: (_) => onSelect(i),
                  onHorizontalDragUpdate: (d) {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box == null) return;
                    onMove(i, posOf(box.globalToLocal(d.globalPosition)));
                  },
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeLeftRight,
                    child: Container(
                      width: handle,
                      height: handle + 4,
                      decoration: BoxDecoration(
                        color: gradient.stops[i].color.withValues(alpha: 1),
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(
                          color: i == selected ? AppColors.textPrimary : AppColors.surfaceBorder,
                          width: i == selected ? 2 : 1,
                        ),
                        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 2)],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }
}

class _MiniButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool compact;
  final VoidCallback? onTap;

  const _MiniButton({required this.icon, required this.label, required this.compact, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final fg = enabled ? AppColors.textPrimary : AppColors.textMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: AppColors.surfaceBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 10 : 12, color: fg),
            const SizedBox(width: 2),
            Text(label, style: TextStyle(fontSize: compact ? 9 : 10, color: fg)),
          ],
        ),
      ),
    );
  }
}

class _GSlider extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final bool compact;
  final ValueChanged<double> onChanged;

  const _GSlider({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.compact,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final fs = compact ? 9.5 : 11.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ThemeGradientMask(role: 'secondaryText', child: Text(label, style: TextStyle(fontSize: fs, color: AppColors.textSecondary))),
            ThemeGradientMask(role: 'text', child: Text(valueText, style: TextStyle(fontFamily: 'Consolas', fontSize: fs, color: AppColors.textPrimary))),
          ],
        ),
        SizedBox(
          height: compact ? 22 : 28,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: compact ? 3 : 4,
              thumbShape: RoundSliderThumbShape(enabledThumbRadius: compact ? 5 : 6),
              overlayShape: RoundSliderOverlayShape(overlayRadius: compact ? 10 : 12),
              activeTrackColor: AppColors.accentOrange,
              inactiveTrackColor: AppColors.surfaceBorder,
              thumbColor: AppColors.textPrimary,
            ),
            child: ArrowStepSlider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
