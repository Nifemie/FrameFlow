import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/theme_generator_service.dart';
import 'advanced_color_picker_dialog.dart';

class GlobalThemeWheelDialog extends ConsumerStatefulWidget {
  const GlobalThemeWheelDialog({super.key});

  @override
  ConsumerState<GlobalThemeWheelDialog> createState() => _GlobalThemeWheelDialogState();
}

class _GlobalThemeWheelDialogState extends ConsumerState<GlobalThemeWheelDialog> {
  late final StudioThemeColors _initialTheme;
  late HSVColor _hsv;
  late ThemeSurfaceMode _surfaceMode;
  ThemeHarmonyMode _harmonyMode = ThemeHarmonyMode.analogous;
  double _surfaceTint = 0.5;
  bool _hasEdited = false;

  @override
  void initState() {
    super.initState();
    _initialTheme = ref.read(themeProvider);
    _syncControlsFromTheme(_initialTheme);
  }

  void _syncControlsFromTheme(StudioThemeColors t) {
    final baseHsv = HSVColor.fromColor(t.buttonColor);
    _hsv = baseHsv.withValue(1.0);
    if (t.viewportColor.computeLuminance() > 0.4) {
      _surfaceMode = ThemeSurfaceMode.softLight;
    } else if (t.viewportColor.toARGB32() == 0xFF000000) {
      _surfaceMode = ThemeSurfaceMode.oledBlack;
    } else {
      _surfaceMode = ThemeSurfaceMode.darkStudio;
    }
  }

  void _applyLive() {
    final generated = ThemeGeneratorService.generate(
      hue: _hsv.hue,
      saturation: _hsv.saturation,
      surfaceMode: _surfaceMode,
      harmonyMode: _harmonyMode,
      surfaceTint: _surfaceTint,
    );
    _hasEdited = true;
    ref.read(themeProvider.notifier).applyGeneratedTheme(generated, persist: false);
  }

  void _revert() {
    setState(() {
      _syncControlsFromTheme(_initialTheme);
      _surfaceTint = 0.5;
      _hasEdited = false;
    });
    ref.read(themeProvider.notifier).applyGeneratedTheme(_initialTheme, persist: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);

    return AlertDialog(
      backgroundColor: theme.cardSurfaceColor,
      title: Row(
        children: [
          Icon(Icons.color_lens_outlined, size: 18, color: theme.buttonColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Global Color Wheel',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: theme.textColor),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Drag the wheel to auto-generate a cohesive theme, text contrast, and matching icons in real time.',
                style: TextStyle(fontSize: 11, color: theme.secondaryTextColor),
              ),
              const SizedBox(height: 14),
              Center(
                child: ColorWheelPicker(
                  hsvColor: _hsv,
                  size: 196,
                  onChanged: (nextHsv) {
                    setState(() => _hsv = nextHsv.withValue(1.0));
                    _applyLive();
                  },
                ),
              ),
              const SizedBox(height: 14),
              // Live generated palette preview swatches
              Row(
                children: [
                  _swatch('Panel', theme.topPanelColor, theme.borderColor),
                  _swatch('Card', theme.cardSurfaceColor, theme.borderColor),
                  _swatch('Text', theme.textColor, theme.borderColor),
                  _swatch('Accent', theme.buttonColor, theme.borderColor),
                  _swatch('Clip', theme.clipColor, theme.borderColor),
                  _swatch('Caption', theme.textTrackColor, theme.borderColor),
                  _swatch('Audio', theme.waveformColor, theme.borderColor),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Surface Mode',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.secondaryTextColor),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _chip(
                    label: 'Dark Studio',
                    selected: _surfaceMode == ThemeSurfaceMode.darkStudio,
                    theme: theme,
                    onTap: () {
                      setState(() => _surfaceMode = ThemeSurfaceMode.darkStudio);
                      _applyLive();
                    },
                  ),
                  const SizedBox(width: 6),
                  _chip(
                    label: 'OLED Black',
                    selected: _surfaceMode == ThemeSurfaceMode.oledBlack,
                    theme: theme,
                    onTap: () {
                      setState(() => _surfaceMode = ThemeSurfaceMode.oledBlack);
                      _applyLive();
                    },
                  ),
                  const SizedBox(width: 6),
                  _chip(
                    label: 'Soft Light',
                    selected: _surfaceMode == ThemeSurfaceMode.softLight,
                    theme: theme,
                    onTap: () {
                      setState(() => _surfaceMode = ThemeSurfaceMode.softLight);
                      _applyLive();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Harmony Style',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.secondaryTextColor),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _chip(
                    label: 'Clean Mono',
                    selected: _harmonyMode == ThemeHarmonyMode.mono,
                    theme: theme,
                    onTap: () {
                      setState(() => _harmonyMode = ThemeHarmonyMode.mono);
                      _applyLive();
                    },
                  ),
                  const SizedBox(width: 6),
                  _chip(
                    label: 'Analogous',
                    selected: _harmonyMode == ThemeHarmonyMode.analogous,
                    theme: theme,
                    onTap: () {
                      setState(() => _harmonyMode = ThemeHarmonyMode.analogous);
                      _applyLive();
                    },
                  ),
                  const SizedBox(width: 6),
                  _chip(
                    label: 'Complementary',
                    selected: _harmonyMode == ThemeHarmonyMode.complementary,
                    theme: theme,
                    onTap: () {
                      setState(() => _harmonyMode = ThemeHarmonyMode.complementary);
                      _applyLive();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    'Surface Tint',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.secondaryTextColor),
                  ),
                  const Spacer(),
                  Text(
                    '${(_surfaceTint * 100).round()}%',
                    style: TextStyle(fontSize: 11, fontFamily: 'Consolas', color: theme.secondaryTextColor),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  activeTrackColor: theme.buttonColor,
                  thumbColor: theme.buttonColor,
                  inactiveTrackColor: theme.borderColor,
                ),
                child: Slider(
                  value: _surfaceTint,
                  min: 0.0,
                  max: 1.0,
                  onChanged: (v) {
                    setState(() => _surfaceTint = v);
                    _applyLive();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _hasEdited ? _revert : null,
          icon: Icon(Icons.undo, size: 15, color: _hasEdited ? theme.textColor : theme.secondaryTextColor.withValues(alpha: 0.4)),
          label: Text(
            'Revert',
            style: TextStyle(color: _hasEdited ? theme.textColor : theme.secondaryTextColor.withValues(alpha: 0.4)),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.buttonColor,
            foregroundColor: theme.buttonColor.computeLuminance() > 0.5 ? Colors.black : Colors.white,
          ),
          onPressed: () {
            ref.read(themeProvider.notifier).applyGeneratedTheme(theme, persist: true);
            Navigator.pop(context);
          },
          child: const Text('Done'),
        ),
      ],
    );
  }

  Widget _swatch(String label, Color color, Color borderColor) {
    return Expanded(
      child: Column(
        children: [
          Container(
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: borderColor, width: 0.8),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(fontSize: 9, color: AppColors.textMuted),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required StudioThemeColors theme,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? theme.buttonColor.withValues(alpha: 0.22) : theme.topPanelColor,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected ? theme.buttonColor : theme.borderColor,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              color: selected ? theme.buttonColor : theme.textColor,
            ),
          ),
        ),
      ),
    );
  }
}
