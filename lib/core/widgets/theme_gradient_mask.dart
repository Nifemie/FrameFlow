import 'package:flutter/material.dart';

import '../../models/gradient_spec.dart';
import '../../providers/theme_provider.dart';
import '../theme/app_theme.dart';

/// Applies an active Studio theme gradient to the pixels of one UI element.
/// It is intentionally a no-op when the selected role is in solid-colour mode.
class ThemeGradientBorder extends StatelessWidget {
  final Widget child;
  final String role;
  final BorderRadius borderRadius;
  final double width;

  const ThemeGradientBorder({
    super.key,
    required this.child,
    required this.role,
    this.borderRadius = BorderRadius.zero,
    this.width = 1,
  });

  @override
  Widget build(BuildContext context) {
    final gradient = Theme.of(context).extension<StudioThemeGradients>()?.gradientFor(role);
    if (gradient == null) return child;
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _ThemeGradientBorderPainter(gradient, borderRadius, width),
            ),
          ),
        ),
      ],
    );
  }
}

class _ThemeGradientBorderPainter extends CustomPainter {
  final GradientSpec gradient;
  final BorderRadius radius;
  final double strokeWidth;

  const _ThemeGradientBorderPainter(this.gradient, this.radius, this.strokeWidth);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = strokeWidth / 2;
    final rrect = radius.toRRect(rect.deflate(inset));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = gradient.createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _ThemeGradientBorderPainter old) =>
      old.gradient != gradient || old.radius != radius || old.strokeWidth != strokeWidth;
}

class ThemeGradientMask extends StatelessWidget {
  final Widget child;
  final String? role;
  final String? iconId;

  const ThemeGradientMask({
    super.key,
    required this.child,
    this.role,
    this.iconId,
  }) : assert(role != null || iconId != null);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).extension<StudioThemeGradients>();
    // Button contents (labels and icons wrapped with the 'buttonText' role)
    // always follow the Btn Text setting together: the shared button
    // foreground or gradient wins over any per-icon override, so a button's
    // icon can never disagree with its label. Standalone icons are unaffected
    // and keep their per-icon Colors-tab overrides.
    if (role == 'buttonText') {
      final gradient = theme?.gradientFor('buttonText');
      if (gradient == null) return child;
      return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: gradient.createShader,
        child: child,
      );
    }
    final iconChild = child;
    final inferredIconId = iconChild is Icon ? StudioIconCatalog.idFor(iconChild.icon) : null;
    final effectiveIconId = iconId ?? inferredIconId;
    if (effectiveIconId != null) {
      final iconGradient = theme?.iconGradientFor(effectiveIconId);
      if (iconGradient != null) {
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: iconGradient.createShader,
          child: child,
        );
      }
      final iconColor = theme?.colors.explicitIconColorFor(effectiveIconId);
      if (iconColor != null) {
        return ColorFiltered(
          colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
          child: child,
        );
      }
    }
    final gradient = role == null ? null : theme?.gradientFor(role!);
    if (gradient == null) return child;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: gradient.createShader,
      child: child,
    );
  }
}
