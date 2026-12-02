import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/keyframe_item.dart';
import '../../../models/text_overlay_item.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/caption_presets_library.dart';
import '../../../services/font_loader_service.dart';
import 'speech_to_text_dialog.dart';

class CreateCaptionStyleDialog extends ConsumerStatefulWidget {
  final CaptionPreset? initialPreset;
  const CreateCaptionStyleDialog({super.key, this.initialPreset});

  @override
  ConsumerState<CreateCaptionStyleDialog> createState() =>
      _CreateCaptionStyleDialogState();
}

class _CreateCaptionStyleDialogState
    extends ConsumerState<CreateCaptionStyleDialog> {
  late final TextEditingController _nameCtrl;
  late String _fontFamily;
  late double _fontSize;
  late int _fontWeightValue;
  late bool _isItalic;
  late bool _uppercase;
  late bool _lowercase;
  late double _letterSpacing;
  late double _lineHeight;
  late TextAlign _textAlign;
  late Color _textColor;
  late Color _accentColor;
  String? _accentFontFamily;
  int? _accentFontWeightValue;
  late bool _accentIsItalic;
  late double _accentScale;
  late CaptionEffectMode _effectMode;
  late bool _hasOutline;
  late Color _outlineColor;
  late double _outlineWidth;
  late bool _hasShadow;
  late Color _shadowColor;
  late double _shadowBlur;
  late bool _hasGlow;
  late Color _glowColor;
  late double _glowBlur;
  late bool _hasBackground;
  late Color _backgroundColor;
  late double _backgroundOpacity;
  late double _backgroundRadius;
  late bool _hasBackgroundBorder;
  late Color _backgroundBorderColor;
  late double _positionY;
  late TextAnimationType _animationType;
  late KeyframeEasing _easing;
  late int _animInMs;
  late int _animOutMs;
  late int _wordsPerCaption;
  int _tabIndex = 0;

  static const List<Color> _palette = [
    Colors.white,
    Color(0xFFFACC15),
    Color(0xFF22D3EE),
    Color(0xFF22C55E),
    Color(0xFFFF4D6D),
    Color(0xFFA855F7),
    Color(0xFF3B82F6),
    Color(0xFFF97316),
    Color(0xFF111827),
    Colors.black,
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.initialPreset;
    _nameCtrl = TextEditingController(
      text: p != null ? '${p.name} Custom' : 'My Custom Style',
    );
    _fontFamily = p?.fontFamily ?? 'Montserrat';
    _fontSize = p?.fontSize ?? 40.0;
    _fontWeightValue = p?.fontWeightValue ?? 800;
    _isItalic = p?.isItalic ?? false;
    _uppercase = p?.uppercase ?? false;
    _lowercase = p?.lowercase ?? false;
    _letterSpacing = p?.letterSpacing ?? 0.0;
    _lineHeight = p?.lineHeight ?? 1.15;
    _textAlign = p?.textAlign ?? TextAlign.center;
    _textColor = p?.textColor ?? Colors.white;
    _accentColor = p?.accentColor ?? const Color(0xFFFACC15);
    _accentFontFamily = p?.accentFontFamily;
    _accentFontWeightValue = p?.accentFontWeightValue;
    _accentIsItalic = p?.accentIsItalic ?? false;
    _accentScale = p?.accentScale ?? 1.12;
    _effectMode = p?.effectMode ?? CaptionEffectMode.activeWordColor;
    _hasOutline = p?.hasOutline ?? true;
    _outlineColor = p?.outlineColor ?? Colors.black;
    _outlineWidth = p?.outlineWidth ?? 3.0;
    _hasShadow = p?.hasShadow ?? true;
    _shadowColor = p?.shadowColor ?? Colors.black87;
    _shadowBlur = p?.shadowBlur ?? 6.0;
    _hasGlow = p?.hasGlow ?? false;
    _glowColor = p?.glowColor ?? const Color(0xFF22D3EE);
    _glowBlur = p?.glowBlur ?? 14.0;
    _hasBackground = p?.hasBackground ?? false;
    _backgroundColor = p?.backgroundColor ?? const Color(0xFF111318);
    _backgroundOpacity = p?.backgroundOpacity ?? 0.85;
    _backgroundRadius = p?.backgroundRadius ?? 12.0;
    _hasBackgroundBorder = p?.hasBackgroundBorder ?? false;
    _backgroundBorderColor = p?.backgroundBorderColor ?? Colors.white24;
    _positionY = p?.positionY ?? 0.68;
    _animationType = p?.animationType ?? TextAnimationType.popScale;
    _easing = p?.easing ?? KeyframeEasing.easeOutBack;
    _animInMs = p?.animInMs ?? 160;
    _animOutMs = p?.animOutMs ?? 140;
    _wordsPerCaption = p?.wordsPerCaption ?? 3;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  CaptionPreset _buildPreset() => CaptionPreset(
        id: widget.initialPreset?.category == CaptionPresetsLibrary.customCategory
            ? widget.initialPreset!.id
            : 'custom_${DateTime.now().millisecondsSinceEpoch}',
        name: _nameCtrl.text.trim().isEmpty ? 'Custom Style' : _nameCtrl.text.trim(),
        category: CaptionPresetsLibrary.customCategory,
        fontFamily: _fontFamily,
        fontSize: _fontSize,
        fontWeightValue: _fontWeightValue,
        isItalic: _isItalic,
        uppercase: _uppercase,
        lowercase: _lowercase,
        letterSpacing: _letterSpacing,
        lineHeight: _lineHeight,
        textAlign: _textAlign,
        textColor: _textColor,
        accentColor: _accentColor,
        accentFontFamily: _accentFontFamily,
        accentFontWeightValue: _accentFontWeightValue,
        accentIsItalic: _accentIsItalic,
        accentScale: _accentScale,
        effectMode: _effectMode,
        hasOutline: _hasOutline,
        outlineColor: _outlineColor,
        outlineWidth: _outlineWidth,
        hasShadow: _hasShadow,
        shadowColor: _shadowColor,
        shadowBlur: _shadowBlur,
        hasGlow: _hasGlow,
        glowColor: _glowColor,
        glowBlur: _glowBlur,
        hasBackground: _hasBackground,
        backgroundColor: _backgroundColor,
        backgroundOpacity: _backgroundOpacity,
        backgroundRadius: _backgroundRadius,
        hasBackgroundBorder: _hasBackgroundBorder,
        backgroundBorderColor: _backgroundBorderColor,
        positionY: _positionY,
        animationType: _animationType,
        easing: _easing,
        animInMs: _animInMs,
        animOutMs: _animOutMs,
        wordsPerCaption: _wordsPerCaption,
      );

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);
    final primary = theme.buttonColor;
    final previewPreset = _buildPreset();

    return AlertDialog(
      backgroundColor: theme.cardSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      title: Row(
        children: [
          Icon(Icons.auto_fix_high, size: 18, color: primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Create & Save Custom Caption Style',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 720,
        height: 540,
        child: Column(
          children: [
            TextField(
              controller: _nameCtrl,
              style: const TextStyle(fontSize: 12.5, color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Style Name',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            AnimatedCaptionPreview(
              preset: previewPreset,
              borderColor: primary,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final entry in const [
                  (0, 'Typography & Action Words'),
                  (1, 'Colors, Effects & Box'),
                  (2, 'Animation & Easing'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(entry.$2, style: const TextStyle(fontSize: 11)),
                      selected: _tabIndex == entry.$1,
                      selectedColor: primary,
                      onSelected: (_) => setState(() => _tabIndex = entry.$1),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 10, right: 4),
                child: _tabIndex == 0
                    ? _buildTypographyTab(primary)
                    : (_tabIndex == 1
                        ? _buildEffectsTab(primary)
                        : _buildAnimationTab(primary)),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: primary, foregroundColor: Colors.white),
          icon: const Icon(Icons.save_outlined, size: 16),
          label: const Text('Save Style'),
          onPressed: () async {
            final saved = _buildPreset();
            await CaptionPresetsLibrary.saveCustomPreset(saved);
            if (!context.mounted) return;
            Navigator.pop(context, saved);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Saved caption style "${saved.name}" to Saved Custom')),
            );
          },
        ),
      ],
    );
  }

  Widget _buildTypographyTab(Color primary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: FontLoaderService.presetFontFamilies.contains(_fontFamily)
                    ? _fontFamily
                    : FontLoaderService.presetFontFamilies.first,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(labelText: 'Caption Font', isDense: true, border: OutlineInputBorder()),
                items: FontLoaderService.presetFontFamilies
                    .map((f) => DropdownMenuItem(value: f, child: Text(f, style: TextStyle(fontFamily: f, fontSize: 11.5))))
                    .toList(),
                onChanged: (v) { if (v != null) setState(() => _fontFamily = v); },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _fontWeightValue,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(labelText: 'Weight', isDense: true, border: OutlineInputBorder()),
                items: const [300, 400, 500, 600, 700, 800, 900]
                    .map((w) => DropdownMenuItem(value: w, child: Text('Weight $w', style: const TextStyle(fontSize: 11.5))))
                    .toList(),
                onChanged: (v) { if (v != null) setState(() => _fontWeightValue = v); },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            FilterChip(
              label: const Text('Italic', style: TextStyle(fontSize: 11)),
              selected: _isItalic,
              selectedColor: primary,
              onSelected: (v) => setState(() => _isItalic = v),
            ),
            FilterChip(
              label: const Text('UPPERCASE', style: TextStyle(fontSize: 11)),
              selected: _uppercase,
              selectedColor: primary,
              onSelected: (v) => setState(() { _uppercase = v; if (v) _lowercase = false; }),
            ),
            FilterChip(
              label: const Text('lowercase', style: TextStyle(fontSize: 11)),
              selected: _lowercase,
              selectedColor: primary,
              onSelected: (v) => setState(() { _lowercase = v; if (v) _uppercase = false; }),
            ),
          ],
        ),
        _slider('Font Size', _fontSize, 20, 72, '${_fontSize.round()}px', primary, (v) => setState(() => _fontSize = v)),
        _slider('Letter Spacing', _letterSpacing, -1, 8, '${_letterSpacing.toStringAsFixed(1)}px', primary, (v) => setState(() => _letterSpacing = v)),
        _slider('Words / Caption', _wordsPerCaption.toDouble(), 1, 8, '$_wordsPerCaption words', primary, (v) => setState(() => _wordsPerCaption = v.round())),
        _slider('Vertical Position', _positionY, 0.1, 0.9, _positionY.toStringAsFixed(2), primary, (v) => setState(() => _positionY = v)),
        const Divider(color: Colors.white12),
        Text('ACTION / ACTIVE WORD STYLING', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: primary)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: FontLoaderService.presetFontFamilies.contains(_accentFontFamily) ? _accentFontFamily : null,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(labelText: 'Action Word Font', isDense: true, border: OutlineInputBorder()),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Same as Caption Font', style: TextStyle(fontSize: 11.5))),
                  ...FontLoaderService.presetFontFamilies
                      .map((f) => DropdownMenuItem<String?>(value: f, child: Text(f, style: TextStyle(fontFamily: f, fontSize: 11.5)))),
                ],
                onChanged: (v) => setState(() => _accentFontFamily = v),
              ),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('Action Italic', style: TextStyle(fontSize: 11)),
              selected: _accentIsItalic,
              selectedColor: primary,
              onSelected: (v) => setState(() => _accentIsItalic = v),
            ),
          ],
        ),
        _slider('Action Word Pop', _accentScale, 0.8, 1.6, '${(_accentScale * 100).round()}%', primary, (v) => setState(() => _accentScale = v)),
      ],
    );
  }

  Widget _buildEffectsTab(Color primary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<CaptionEffectMode>(
          initialValue: _effectMode,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Word / Caption Effect Mode', isDense: true, border: OutlineInputBorder()),
          items: CaptionEffectMode.values
              .map((m) => DropdownMenuItem(value: m, child: Text(m.label, style: const TextStyle(fontSize: 11.5))))
              .toList(),
          onChanged: (v) { if (v != null) setState(() => _effectMode = v); },
        ),
        const SizedBox(height: 8),
        _colorRow('Text Color', _textColor, primary, (c) => setState(() => _textColor = c)),
        _colorRow('Action Word / Accent Color', _accentColor, primary, (c) => setState(() => _accentColor = c)),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Outline Stroke', style: TextStyle(fontSize: 11.5, color: Colors.white)),
          value: _hasOutline,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _hasOutline = v),
        ),
        if (_hasOutline) ...[
          _colorRow('Outline Color', _outlineColor, primary, (c) => setState(() => _outlineColor = c)),
          _slider('Outline Width', _outlineWidth, 1, 8, '${_outlineWidth.toStringAsFixed(1)}px', primary, (v) => setState(() => _outlineWidth = v)),
        ],
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Neon Glow', style: TextStyle(fontSize: 11.5, color: Colors.white)),
          value: _hasGlow,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _hasGlow = v),
        ),
        if (_hasGlow) ...[
          _colorRow('Glow Color', _glowColor, primary, (c) => setState(() => _glowColor = c)),
          _slider('Glow Blur', _glowBlur, 4, 28, '${_glowBlur.round()}px', primary, (v) => setState(() => _glowBlur = v)),
        ],
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Background Pill / Box', style: TextStyle(fontSize: 11.5, color: Colors.white)),
          value: _hasBackground,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _hasBackground = v),
        ),
        if (_hasBackground) ...[
          _colorRow('Box Color', _backgroundColor, primary, (c) => setState(() => _backgroundColor = c)),
          _slider('Box Opacity', _backgroundOpacity, 0.2, 1.0, '${(_backgroundOpacity * 100).round()}%', primary, (v) => setState(() => _backgroundOpacity = v)),
          _slider('Corner Radius', _backgroundRadius, 0, 40, '${_backgroundRadius.round()}px', primary, (v) => setState(() => _backgroundRadius = v)),
        ],
      ],
    );
  }

  Widget _buildAnimationTab(Color primary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<TextAnimationType>(
          initialValue: _animationType,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Animation Style (All Supported)', isDense: true, border: OutlineInputBorder()),
          items: TextAnimationType.values
              .map((a) => DropdownMenuItem(value: a, child: Text(a.name, style: const TextStyle(fontSize: 11.5))))
              .toList(),
          onChanged: (v) { if (v != null) setState(() => _animationType = v); },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<KeyframeEasing>(
          initialValue: _easing,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Easing / Interpolation (All Supported)', isDense: true, border: OutlineInputBorder()),
          items: KeyframeEasing.values
              .map((e) => DropdownMenuItem(value: e, child: Text(e.label, style: const TextStyle(fontSize: 11.5))))
              .toList(),
          onChanged: (v) { if (v != null) setState(() => _easing = v); },
        ),
        const SizedBox(height: 8),
        _slider('Animate In', _animInMs.toDouble(), 60, 800, '${_animInMs}ms', primary, (v) => setState(() => _animInMs = v.round())),
        _slider('Animate Out', _animOutMs.toDouble(), 60, 800, '${_animOutMs}ms', primary, (v) => setState(() => _animOutMs = v.round())),
      ],
    );
  }

  Widget _slider(String label, double val, double min, double max, String display, Color primary, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70))),
        Expanded(child: Slider(value: val.clamp(min, max), min: min, max: max, activeColor: primary, onChanged: onChanged)),
        SizedBox(width: 64, child: Text(display, textAlign: TextAlign.right, style: const TextStyle(fontSize: 10.5, color: Colors.white70))),
      ],
    );
  }

  Widget _colorRow(String label, Color current, Color primary, ValueChanged<Color> onPick) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 150, child: Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70))),
          Expanded(
            child: Wrap(
              spacing: 6,
              children: _palette.map((c) {
                final sel = current.toARGB32() == c.toARGB32();
                return InkWell(
                  onTap: () => onPick(c),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(color: sel ? primary : Colors.white24, width: sel ? 2.2 : 1),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
