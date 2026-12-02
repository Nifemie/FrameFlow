import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

  ColorInputFormat _inputFormat = ColorInputFormat.hex;
  late TextEditingController _colorInputCtrl;
  final FocusNode _colorInputFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _initialTheme = ref.read(themeProvider);
    _syncControlsFromTheme(_initialTheme);
    _colorInputCtrl = TextEditingController(
      text: ThemeGeneratorService.formatColorInput(_hsv.toColor(), _inputFormat),
    );
  }

  @override
  void dispose() {
    _colorInputCtrl.dispose();
    _colorInputFocus.dispose();
    super.dispose();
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

  void _syncInputText([Color? color]) {
    if (_colorInputFocus.hasFocus) return;
    _colorInputCtrl.text = ThemeGeneratorService.formatColorInput(
      color ?? _hsv.toColor(),
      _inputFormat,
    );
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
      _colorInputCtrl.text = ThemeGeneratorService.formatColorInput(_hsv.toColor(), _inputFormat);
    });
    ref.read(themeProvider.notifier).applyGeneratedTheme(_initialTheme, persist: true);
  }

  void _onColorTextChanged(String text) {
    final parsed = ThemeGeneratorService.parseColorInput(text, hint: _inputFormat);
    if (parsed == null) return;
    setState(() {
      _hsv = HSVColor.fromColor(parsed).withValue(1.0);
    });
    _applyLive();
  }

  void _editSwatch(String label, Color current, StudioThemeColors Function(Color c) applyFn) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black26,
      builder: (_) => AdvancedColorPickerDialog(
        title: 'Edit $label Colour',
        initialColor: current,
        onColorChanged: (c) {
          setState(() => _hasEdited = true);
          ref.read(themeProvider.notifier).applyGeneratedTheme(applyFn(c), persist: false);
        },
      ),
    );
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
        width: 410,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Drag the wheel or enter Hex / RGB / HSL to auto-generate a theme. Click any swatch below to fine-tune.',
                style: TextStyle(fontSize: 11, color: theme.secondaryTextColor),
              ),
              const SizedBox(height: 14),
              Center(
                child: ColorWheelPicker(
                  hsvColor: _hsv,
                  size: 190,
                  onChanged: (nextHsv) {
                    setState(() {
                      _hsv = nextHsv.withValue(1.0);
                      _colorInputCtrl.text = ThemeGeneratorService.formatColorInput(
                        _hsv.toColor(),
                        _inputFormat,
                      );
                    });
                    _applyLive();
                  },
                ),
              ),
              const SizedBox(height: 12),
              // Color Input Row (Hex / RGB / HSL)
              Row(
                children: [
                  _formatPill('HEX', ColorInputFormat.hex, theme),
                  const SizedBox(width: 4),
                  _formatPill('RGB', ColorInputFormat.rgb, theme),
                  const SizedBox(width: 4),
                  _formatPill('HSL', ColorInputFormat.hsl, theme),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 30,
                      child: TextField(
                        controller: _colorInputCtrl,
                        focusNode: _colorInputFocus,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontFamily: 'Consolas',
                          color: theme.textColor,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                          filled: true,
                          fillColor: theme.topPanelColor,
                          hintText: _inputFormat == ColorInputFormat.hex
                              ? '#8B5CF6'
                              : (_inputFormat == ColorInputFormat.rgb ? '139, 92, 246' : '258, 90%, 66%'),
                          hintStyle: TextStyle(fontSize: 11, color: theme.secondaryTextColor),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(5),
                            borderSide: BorderSide(color: theme.borderColor),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(5),
                            borderSide: BorderSide(color: theme.buttonColor, width: 1.2),
                          ),
                        ),
                        onChanged: _onColorTextChanged,
                        onSubmitted: (v) {
                          _onColorTextChanged(v);
                          _colorInputFocus.unfocus();
                          _syncInputText();
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Live generated palette swatches (all 18 theme colors, clickable & editable)
              Text(
                'Theme Palette (Click any swatch to edit)',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: theme.secondaryTextColor),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _swatch(
                    'Top',
                    theme.topPanelColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Top Panel', theme.topPanelColor, (c) => theme.copyWith(presetName: 'custom', topPanelColor: c)),
                  ),
                  _swatch(
                    'Left',
                    theme.leftPanelColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Left Panel', theme.leftPanelColor, (c) => theme.copyWith(presetName: 'custom', leftPanelColor: c)),
                  ),
                  _swatch(
                    'Right',
                    theme.rightPanelColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Right Panel', theme.rightPanelColor, (c) => theme.copyWith(presetName: 'custom', rightPanelColor: c)),
                  ),
                  _swatch(
                    'Viewport',
                    theme.viewportColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Viewport', theme.viewportColor, (c) => theme.copyWith(presetName: 'custom', viewportColor: c)),
                  ),
                  _swatch(
                    'Controls',
                    theme.viewportControlsColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Viewport Controls', theme.viewportControlsColor, (c) => theme.copyWith(presetName: 'custom', viewportControlsColor: c)),
                  ),
                  _swatch(
                    'Timeline',
                    theme.timelineColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Timeline', theme.timelineColor, (c) => theme.copyWith(presetName: 'custom', timelineColor: c)),
                  ),
                  _swatch(
                    'Card Bg',
                    theme.cardSurfaceColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Card Background', theme.cardSurfaceColor, (c) => theme.copyWith(presetName: 'custom', cardSurfaceColor: c)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _swatch(
                    'Border',
                    theme.borderColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Border & Divider', theme.borderColor, (c) => theme.copyWith(presetName: 'custom', borderColor: c)),
                  ),
                  _swatch(
                    'Text',
                    theme.textColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Text', theme.textColor, (c) => theme.copyWith(presetName: 'custom', textColor: c)),
                  ),
                  _swatch(
                    '2nd Text',
                    theme.secondaryTextColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Secondary Text', theme.secondaryTextColor, (c) => theme.copyWith(presetName: 'custom', secondaryTextColor: c)),
                  ),
                  _swatch(
                    'Button',
                    theme.buttonColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch(
                      'Button / Accent',
                      theme.buttonColor,
                      (c) {
                        _hsv = HSVColor.fromColor(c).withValue(1.0);
                        _syncInputText(c);
                        return theme.copyWith(presetName: 'custom', buttonColor: c);
                      },
                    ),
                  ),
                  _swatch(
                    'Btn Text',
                    theme.buttonTextColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Button & Export Text', theme.buttonTextColor, (c) => theme.copyWith(presetName: 'custom', buttonTextColor: c)),
                  ),
                  _swatch(
                    'Select',
                    theme.selectionBorderColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Selection Box', theme.selectionBorderColor, (c) => theme.copyWith(presetName: 'custom', selectionBorderColor: c)),
                  ),
                  _swatch(
                    'Error',
                    theme.errorColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Error & Delete', theme.errorColor, (c) => theme.copyWith(presetName: 'custom', errorColor: c)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _swatch(
                    'Playhead',
                    theme.playheadColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Playhead', theme.playheadColor, (c) => theme.copyWith(presetName: 'custom', playheadColor: c)),
                  ),
                  _swatch(
                    'Export',
                    theme.exportColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Export', theme.exportColor, (c) => theme.copyWith(presetName: 'custom', exportColor: c)),
                  ),
                  _swatch(
                    'Range',
                    theme.rangeColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Range', theme.rangeColor, (c) => theme.copyWith(presetName: 'custom', rangeColor: c)),
                  ),
                  _swatch(
                    'Clip',
                    theme.clipColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Clip', theme.clipColor, (c) => theme.copyWith(presetName: 'custom', clipColor: c)),
                  ),
                  _swatch(
                    'Caption',
                    theme.textTrackColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Caption Track', theme.textTrackColor, (c) => theme.copyWith(presetName: 'custom', textTrackColor: c)),
                  ),
                  _swatch(
                    'Audio',
                    theme.waveformColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Audio Waveform', theme.waveformColor, (c) => theme.copyWith(presetName: 'custom', waveformColor: c)),
                  ),
                  _swatch(
                    'Matte',
                    theme.underlayColor,
                    theme.borderColor,
                    theme.secondaryTextColor,
                    () => _editSwatch('Underlay / Matte', theme.underlayColor, (c) => theme.copyWith(presetName: 'custom', underlayColor: c)),
                  ),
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
            foregroundColor: theme.buttonTextColor,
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

  Widget _formatPill(String label, ColorInputFormat fmt, StudioThemeColors theme) {
    final active = _inputFormat == fmt;
    return InkWell(
      onTap: () {
        setState(() {
          _inputFormat = fmt;
          _colorInputFocus.unfocus();
          _colorInputCtrl.text = ThemeGeneratorService.formatColorInput(_hsv.toColor(), fmt);
        });
      },
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        decoration: BoxDecoration(
          color: active ? theme.buttonColor.withValues(alpha: 0.22) : theme.topPanelColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: active ? theme.buttonColor : theme.borderColor,
            width: active ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: active ? theme.buttonColor : theme.secondaryTextColor,
          ),
        ),
      ),
    );
  }

  Widget _swatch(String label, Color color, Color borderColor, Color labelColor, VoidCallback onTap) {
    return Expanded(
      child: Tooltip(
        message: 'Click to change $label colour',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              children: [
                Container(
                  height: 20,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(fontSize: 8.5, color: labelColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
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
