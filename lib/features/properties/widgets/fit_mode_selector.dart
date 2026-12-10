import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/image_item.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class FitModeSelector extends StatelessWidget {
  final ImageFitMode currentMode;
  final ValueChanged<ImageFitMode> onModeChanged;

  const FitModeSelector({
    super.key,
    required this.currentMode,
    required this.onModeChanged,
  });

  Widget _buildModeButton({
    required ImageFitMode mode,
    required IconData icon,
    required String label,
  }) {
    final isSelected = (currentMode == mode);

    return InkWell(
      onTap: () => onModeChanged(mode),
      borderRadius: BorderRadius.circular(4),
      child: Builder(
        builder: (context) => Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            color: isSelected ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.2) : Theme.of(context).scaffoldBackgroundColor,
            border: Border.all(
              color: isSelected ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor,
            ),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              ThemeGradientMask(role: 'secondaryText', child: Icon(
                icon,
                size: 16,
                color: isSelected ? Theme.of(context).colorScheme.primary : AppColors.textSecondary,
              )),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'secondaryText', child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
                ),
              )),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ThemeGradientMask(role: 'text', child: Text(
          'Image Fit Mode',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        )),
        const SizedBox(height: 8),
        _buildModeButton(
          mode: ImageFitMode.fit,
          icon: Icons.fit_screen_outlined,
          label: 'Fit (Letterbox)',
        ),
        const SizedBox(height: 6),
        _buildModeButton(
          mode: ImageFitMode.fill,
          icon: Icons.crop_free_outlined,
          label: 'Fill & Crop',
        ),
        const SizedBox(height: 6),
        _buildModeButton(
          mode: ImageFitMode.blurredBackground,
          icon: Icons.blur_on_outlined,
          label: 'Blurred Background',
        ),
        const SizedBox(height: 6),
        _buildModeButton(
          mode: ImageFitMode.center,
          icon: Icons.center_focus_strong_outlined,
          label: 'Center (Original)',
        ),
      ],
    );
  }
}
