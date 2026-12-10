import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/keyframe_item.dart';
import '../../../models/gradient_spec.dart';
import '../../../models/text_overlay_item.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/caption_presets_library.dart';
import '../../../services/font_loader_service.dart';
import '../../properties/widgets/inline_color_picker.dart';
import 'caption_style_share_dialog.dart';
import 'speech_to_text_dialog.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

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
  // Sentence
  late String _fontFamily;
  late double _fontSize;
  late int _fontWeightValue;
  late bool _isItalic;
  late bool _uppercase;
  late bool _lowercase;
  late double _letterSpacing;
  late double _wordSpacing;
  late double _lineHeight;
  late TextAlign _textAlign;
  late Color _textColor;
  GradientSpec? _textGradient;
  late double _textOpacity;
  late bool _hasBackground;
  late Color _backgroundColor;
  GradientSpec? _backgroundGradient;
  late double _backgroundOpacity;
  late double _backgroundRadius;
  late double _backgroundPaddingX;
  late double _backgroundPaddingY;
  late bool _hasBackgroundBorder;
  late Color _backgroundBorderColor;
  late bool _hasOutline;
  late Color _outlineColor;
  late double _outlineWidth;
  late bool _hasShadow;
  late Color _shadowColor;
  late double _shadowBlur;
  late double _shadowOffsetX;
  late double _shadowOffsetY;
  late bool _hasGlow;
  late Color _glowColor;
  late double _glowBlur;
  late double _positionY;
  late TextAnimationType _animationType;
  late KeyframeEasing _easing;
  late int _animInMs;
  late int _animOutMs;
  late int _wordsPerCaption;
  late CaptionLayoutMode _layoutMode;
  late double _lineGap;
  late EmojiScaleMode _emojiScaleMode;
  late double _emojiScale;
  bool _previewWithEmoji = false;

  // Action Word
  late CaptionEffectMode _effectMode;
  late Color _accentColor;
  GradientSpec? _accentGradient;
  late double _accentOpacity;
  String? _accentFontFamily;
  int? _accentFontWeightValue;
  late bool _accentIsItalic;
  late double _accentScale;
  late bool _accentHasBackground;
  late Color _accentBackgroundColor;
  GradientSpec? _accentBackgroundGradient;
  late double _accentBackgroundOpacity;
  late double _accentBackgroundRadius;
  late double _accentBackgroundPaddingX;
  late double _accentBackgroundPaddingY;
  late TextAnimationType _accentAnimationType;
  late KeyframeEasing _accentEasing;
  late int _accentAnimInMs;
  late int _accentAnimOutMs;
  late bool _accentOverrideOutline;
  late bool _accentHasOutline;
  late Color _accentOutlineColor;
  late double _accentOutlineWidth;
  late bool _accentOverrideShadow;
  late bool _accentHasShadow;
  late Color _accentShadowColor;
  late double _accentShadowBlur;
  late double _accentShadowOffsetX;
  late double _accentShadowOffsetY;

  int _tabIndex = 0; // 0 = Sentence, 1 = Action Word
  String? _activeColorTarget;
  String? _editingPresetId;

  @override
  void initState() {
    super.initState();
    final p = widget.initialPreset;
    _editingPresetId =
        p?.category == CaptionPresetsLibrary.customCategory ? p!.id : null;
    _nameCtrl = TextEditingController(
      text: p != null
          ? (p.category == CaptionPresetsLibrary.customCategory ? p.name : '${p.name} Custom')
          : 'My Custom Style',
    );
    _applyPresetFields(p);
  }

  void _applyPresetFields(CaptionPreset? p) {
    _fontFamily = p?.fontFamily ?? 'Montserrat';
    _fontSize = p?.fontSize ?? 40.0;
    _fontWeightValue = p?.fontWeightValue ?? 800;
    _isItalic = p?.isItalic ?? false;
    _uppercase = p?.uppercase ?? false;
    _lowercase = p?.lowercase ?? false;
    _letterSpacing = p?.letterSpacing ?? 0.0;
    _wordSpacing = p?.wordSpacing ?? 8.0;
    _lineHeight = p?.lineHeight ?? 1.15;
    _textAlign = p?.textAlign ?? TextAlign.center;
    _textColor = p?.textColor ?? Colors.white;
    _textGradient = p?.textGradient;
    _textOpacity = p?.textOpacity ?? 1.0;
    _hasBackground = p?.hasBackground ?? false;
    _backgroundColor = p?.backgroundColor ?? const Color(0xFF111318);
    _backgroundGradient = p?.backgroundGradient;
    _backgroundOpacity = p?.backgroundOpacity ?? 0.85;
    _backgroundRadius = p?.backgroundRadius ?? 12.0;
    _backgroundPaddingX = p?.backgroundPaddingX ?? 14.0;
    _backgroundPaddingY = p?.backgroundPaddingY ?? 8.0;
    _hasBackgroundBorder = p?.hasBackgroundBorder ?? false;
    _backgroundBorderColor = p?.backgroundBorderColor ?? Colors.white24;
    _hasOutline = p?.hasOutline ?? false;
    _outlineColor = p?.outlineColor ?? Colors.black;
    _outlineWidth = p?.outlineWidth ?? 3.0;
    _hasShadow = p?.hasShadow ?? false;
    _shadowColor = p?.shadowColor ?? Colors.black87;
    _shadowBlur = p?.shadowBlur ?? 6.0;
    _shadowOffsetX = p?.shadowOffsetX ?? 2.0;
    _shadowOffsetY = p?.shadowOffsetY ?? 2.0;
    _hasGlow = p?.hasGlow ?? false;
    _glowColor = p?.glowColor ?? const Color(0xFF22D3EE);
    _glowBlur = p?.glowBlur ?? 14.0;
    _positionY = p?.positionY ?? 0.68;
    _animationType = p?.animationType ?? TextAnimationType.popScale;
    _easing = p?.easing ?? KeyframeEasing.easeOutBack;
    _animInMs = p?.animInMs ?? 160;
    _animOutMs = p?.animOutMs ?? 140;
    _wordsPerCaption = p?.wordsPerCaption ?? 3;
    _layoutMode = p?.layoutMode ?? CaptionLayoutMode.singleLine;
    _lineGap = p?.lineGap ?? 6.0;
    _emojiScaleMode = p?.emojiScaleMode ?? EmojiScaleMode.withSentence;
    _emojiScale = p?.emojiScale ?? 1.0;

    _effectMode = p?.effectMode ?? CaptionEffectMode.activeWordColor;
    _accentColor = p?.accentColor ?? const Color(0xFFFACC15);
    _accentGradient = p?.accentGradient;
    _accentOpacity = p?.accentOpacity ?? 1.0;
    _accentFontFamily = p?.accentFontFamily;
    _accentFontWeightValue = p?.accentFontWeightValue;
    _accentIsItalic = p?.accentIsItalic ?? false;
    _accentScale = p?.accentScale ?? 1.15;
    _accentHasBackground = p?.accentHasBackground ?? false;
    _accentBackgroundColor = p?.accentBackgroundColor ?? const Color(0xFF6366F1);
    _accentBackgroundGradient = p?.accentBackgroundGradient;
    _accentBackgroundOpacity = p?.accentBackgroundOpacity ?? 0.90;
    _accentBackgroundRadius = p?.accentBackgroundRadius ?? 6.0;
    _accentBackgroundPaddingX = p?.accentBackgroundPaddingX ?? 6.0;
    _accentBackgroundPaddingY = p?.accentBackgroundPaddingY ?? 2.0;
    _accentAnimationType = p?.accentAnimationType ?? TextAnimationType.none;
    _accentEasing = p?.accentEasing ?? KeyframeEasing.easeOutBack;
    _accentAnimInMs = p?.accentAnimInMs ?? 140;
    _accentAnimOutMs = p?.accentAnimOutMs ?? 120;
    _accentOverrideOutline = p?.accentOverrideOutline ?? false;
    _accentHasOutline = p?.accentHasOutline ?? true;
    _accentOutlineColor = p?.accentOutlineColor ?? Colors.black;
    _accentOutlineWidth = p?.accentOutlineWidth ?? 3.0;
    _accentOverrideShadow = p?.accentOverrideShadow ?? false;
    _accentHasShadow = p?.accentHasShadow ?? true;
    _accentShadowColor = p?.accentShadowColor ?? Colors.black87;
    _accentShadowBlur = p?.accentShadowBlur ?? 6.0;
    _accentShadowOffsetX = p?.accentShadowOffsetX ?? 2.0;
    _accentShadowOffsetY = p?.accentShadowOffsetY ?? 2.0;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  CaptionPreset _buildPreset() => CaptionPreset(
        id: _editingPresetId ?? 'custom_${DateTime.now().millisecondsSinceEpoch}',
        name: _nameCtrl.text.trim().isEmpty ? 'Custom Style' : _nameCtrl.text.trim(),
        category: CaptionPresetsLibrary.customCategory,
        fontFamily: _fontFamily,
        fontSize: _fontSize,
        fontWeightValue: _fontWeightValue,
        isItalic: _isItalic,
        uppercase: _uppercase,
        lowercase: _lowercase,
        letterSpacing: _letterSpacing,
        wordSpacing: _wordSpacing,
        lineHeight: _lineHeight,
        textAlign: _textAlign,
        textColor: _textColor,
        textGradient: _textGradient,
        textOpacity: _textOpacity,
        accentColor: _accentColor,
        accentGradient: _accentGradient,
        accentOpacity: _accentOpacity,
        accentFontFamily: _accentFontFamily,
        accentFontWeightValue: _accentFontWeightValue,
        accentIsItalic: _accentIsItalic,
        accentScale: _accentScale,
        accentHasBackground: _accentHasBackground,
        accentBackgroundColor: _accentBackgroundColor,
        accentBackgroundGradient: _accentBackgroundGradient,
        accentBackgroundOpacity: _accentBackgroundOpacity,
        accentBackgroundRadius: _accentBackgroundRadius,
        accentBackgroundPaddingX: _accentBackgroundPaddingX,
        accentBackgroundPaddingY: _accentBackgroundPaddingY,
        accentAnimationType: _accentAnimationType,
        accentEasing: _accentEasing,
        accentAnimInMs: _accentAnimInMs,
        accentAnimOutMs: _accentAnimOutMs,
        accentOverrideOutline: _accentOverrideOutline,
        accentHasOutline: _accentHasOutline,
        accentOutlineColor: _accentOutlineColor,
        accentOutlineWidth: _accentOutlineWidth,
        accentOverrideShadow: _accentOverrideShadow,
        accentHasShadow: _accentHasShadow,
        accentShadowColor: _accentShadowColor,
        accentShadowBlur: _accentShadowBlur,
        accentShadowOffsetX: _accentShadowOffsetX,
        accentShadowOffsetY: _accentShadowOffsetY,
        effectMode: _effectMode,
        layoutMode: _layoutMode,
        lineGap: _lineGap,
        emojiScaleMode: _emojiScaleMode,
        emojiScale: _emojiScale,
        hasOutline: _hasOutline,
        outlineColor: _outlineColor,
        outlineWidth: _outlineWidth,
        hasShadow: _hasShadow,
        shadowColor: _shadowColor,
        shadowBlur: _shadowBlur,
        shadowOffsetX: _shadowOffsetX,
        shadowOffsetY: _shadowOffsetY,
        hasGlow: _hasGlow,
        glowColor: _glowColor,
        glowBlur: _glowBlur,
        hasBackground: _hasBackground,
        backgroundColor: _backgroundColor,
        backgroundGradient: _backgroundGradient,
        backgroundOpacity: _backgroundOpacity,
        backgroundRadius: _backgroundRadius,
        backgroundPaddingX: _backgroundPaddingX,
        backgroundPaddingY: _backgroundPaddingY,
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
    final captionImportColor = theme.actionButtonColorFor('captionStyleImport', primary);
    final captionShareColor = theme.actionButtonColorFor('captionStyleShare', primary);
    final previewPreset = _buildPreset();

    return AlertDialog(
      backgroundColor: theme.cardSurfaceColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      title: Row(
        children: [
          Icon(Icons.auto_fix_high, size: 18, color: primary),
          const SizedBox(width: 8),
          Expanded(
            child: ThemeGradientMask(role: 'text', child: Text(
              'Create & Save Custom Caption Style',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            )),
          ),
        ],
      ),
      content: SizedBox(
        width: 740,
        height: 560,
        child: Column(
          children: [
            TextField(
              controller: _nameCtrl,
              style: TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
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
              showSampleEmoji: _previewWithEmoji,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Sentence', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                    selected: _tabIndex == 0,
                    selectedColor: primary,
                    onSelected: (_) => setState(() => _tabIndex = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('Action Word', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                    selected: _tabIndex == 1,
                    selectedColor: primary,
                    onSelected: (_) => setState(() => _tabIndex = 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 10, right: 4),
                child: _tabIndex == 0
                    ? _buildSentenceTab(primary)
                    : _buildActionWordTab(primary),
              ),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: captionImportColor,
            side: BorderSide(color: primary.withValues(alpha: 0.6)),
          ),
          icon: ThemeGradientMask(role: 'captionStyleImport', iconId: 'captionStyleImport', child: Icon(Icons.download_for_offline_outlined, size: 15, color: theme.iconColors['captionStyleImport'] ?? captionImportColor)),
          label: ThemeGradientMask(role: 'captionStyleImport', child: Text('Import', style: TextStyle(color: captionImportColor))),
          onPressed: () async {
            final imported = await showImportCaptionStyleDialog(context);
            if (imported != null && mounted) {
              setState(() {
                _editingPresetId = imported.id;
                _nameCtrl.text = imported.name;
                _applyPresetFields(imported);
              });
            }
          },
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: captionShareColor,
            side: BorderSide(color: primary.withValues(alpha: 0.6)),
          ),
          icon: ThemeGradientMask(role: 'captionStyleShare', iconId: 'captionStyleShare', child: Icon(Icons.ios_share, size: 15, color: theme.iconColors['captionStyleShare'] ?? captionShareColor)),
          label: ThemeGradientMask(role: 'captionStyleShare', child: Text('Share', style: TextStyle(color: captionShareColor))),
          onPressed: () => showShareCaptionStyleDialog(context, _buildPreset()),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: primary, foregroundColor: AppColors.on(primary)),
          icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.save_outlined, size: 16)),
          label: ThemeGradientMask(role: 'buttonText', child: const Text('Save Style')),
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

  Widget _buildSentenceTab(Color primary) {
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
                isExpanded: true,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(labelText: 'Sentence Font', isDense: true, border: OutlineInputBorder()),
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
                isExpanded: true,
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
        const SizedBox(height: 4),
        Row(
          children: [
            SizedBox(width: 128, child: ThemeGradientMask(role: 'text', child: Text('Caption Layout', style: TextStyle(fontSize: 11, color: AppColors.textPrimary.withValues(alpha: 0.7))))),
            Expanded(
              child: Wrap(
                spacing: 6,
                children: CaptionLayoutMode.values.map((m) {
                  return ChoiceChip(
                    label: Text(m.label, style: const TextStyle(fontSize: 10.5)),
                    selected: _layoutMode == m,
                    selectedColor: primary,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      _layoutMode = m;
                      if (m == CaptionLayoutMode.singleWord) {
                        _wordsPerCaption = 1;
                      } else if (m == CaptionLayoutMode.doubleLine && _wordsPerCaption < 4) {
                        _wordsPerCaption = 4;
                      }
                    }),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
        if (_layoutMode == CaptionLayoutMode.doubleLine)
          _slider('Top / Bottom Gap', _lineGap, 0, 32, '${_lineGap.round()}px', primary, (v) => setState(() => _lineGap = v)),
        _slider('Word Spacing', _wordSpacing, 0, 32, '${_wordSpacing.round()}px', primary, (v) => setState(() => _wordSpacing = v)),
        _slider('Letter Spacing', _letterSpacing, -1, 8, '${_letterSpacing.toStringAsFixed(1)}px', primary, (v) => setState(() => _letterSpacing = v)),
        _slider('Words / Caption', _wordsPerCaption.clamp(1, 9).toDouble(), 1, 9, '$_wordsPerCaption words', primary, (v) => setState(() => _wordsPerCaption = v.round())),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<EmojiScaleMode>(
                initialValue: _emojiScaleMode,
                isExpanded: true,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(
                  labelText: 'Emoji Size Mode',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: EmojiScaleMode.values
                    .map((m) => DropdownMenuItem(
                          value: m,
                          child: Text(m.label, style: const TextStyle(fontSize: 11.5)),
                        ))
                    .toList(),
                onChanged: (m) {
                  if (m != null) setState(() => _emojiScaleMode = m);
                },
              ),
            ),
            const SizedBox(width: 8),
            FilterChip(
              label: const Text('Preview 🔥', style: TextStyle(fontSize: 11)),
              selected: _previewWithEmoji,
              selectedColor: primary.withValues(alpha: 0.25),
              onSelected: (v) => setState(() => _previewWithEmoji = v),
            ),
          ],
        ),
        if (_emojiScaleMode == EmojiScaleMode.custom)
          _slider(
            'Custom Emoji Scale',
            _emojiScale.clamp(0.5, 2.5),
            0.5,
            2.5,
            '${_emojiScale.toStringAsFixed(2)}x',
            primary,
            (v) => setState(() => _emojiScale = v),
          ),
        _slider('Vertical Position', _positionY, 0.1, 0.9, _positionY.toStringAsFixed(2), primary, (v) => setState(() => _positionY = v)),
        ThemeGradientMask(role: 'border', child: Divider(color: AppColors.textPrimary.withValues(alpha: 0.12))),
        _colorPickerRow('text', 'Sentence Text Color', _textColor, primary, (c) => setState(() => _textColor = c), gradient: _textGradient, onGradientPicked: (g) => setState(() => _textGradient = g)),
        _slider('Sentence Text Opacity', _textOpacity, 0.0, 1.0, '${(_textOpacity * 100).round()}%', primary, (v) => setState(() => _textOpacity = v)),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: ThemeGradientMask(role: 'text', child: Text('Sentence Background Box (Auto-Expands)', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
          value: _hasBackground,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _hasBackground = v),
        ),
        if (_hasBackground) ...[
          _colorPickerRow('bg', 'Sentence Bg Color', _backgroundColor, primary, (c) => setState(() => _backgroundColor = c), gradient: _backgroundGradient, onGradientPicked: (g) => setState(() => _backgroundGradient = g)),
          _slider('Sentence Bg Opacity', _backgroundOpacity, 0.0, 1.0, '${(_backgroundOpacity * 100).round()}%', primary, (v) => setState(() => _backgroundOpacity = v)),
          _slider('Corner Radius', _backgroundRadius, 0, 40, '${_backgroundRadius.round()}px', primary, (v) => setState(() => _backgroundRadius = v)),
          _slider('Bg Padding X', _backgroundPaddingX, 2, 48, '${_backgroundPaddingX.round()}px', primary, (v) => setState(() => _backgroundPaddingX = v)),
          _slider('Bg Padding Y', _backgroundPaddingY, 2, 32, '${_backgroundPaddingY.round()}px', primary, (v) => setState(() => _backgroundPaddingY = v)),
        ],
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: ThemeGradientMask(role: 'text', child: Text('Outline Stroke', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
          value: _hasOutline,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _hasOutline = v),
        ),
        if (_hasOutline) ...[
          _colorPickerRow('outline', 'Outline Color', _outlineColor, primary, (c) => setState(() => _outlineColor = c)),
          _slider('Outline Width', _outlineWidth, 1, 8, '${_outlineWidth.toStringAsFixed(1)}px', primary, (v) => setState(() => _outlineWidth = v)),
        ],
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: ThemeGradientMask(role: 'text', child: Text('Neon Glow', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
          value: _hasGlow,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _hasGlow = v),
        ),
        if (_hasGlow) ...[
          _colorPickerRow('glow', 'Glow Color', _glowColor, primary, (c) => setState(() => _glowColor = c)),
          _slider('Glow Blur', _glowBlur, 4, 28, '${_glowBlur.round()}px', primary, (v) => setState(() => _glowBlur = v)),
        ],
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: ThemeGradientMask(role: 'text', child: Text('Drop Shadow', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
          value: _hasShadow,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _hasShadow = v),
        ),
        if (_hasShadow) ...[
          _colorPickerRow('shadow', 'Shadow Color', _shadowColor, primary, (c) => setState(() => _shadowColor = c)),
          _slider('Shadow Blur', _shadowBlur, 0, 24, '${_shadowBlur.round()}px', primary, (v) => setState(() => _shadowBlur = v)),
          _slider('Shadow Offset X', _shadowOffsetX, -20, 20, '${_shadowOffsetX.round()}px', primary, (v) => setState(() => _shadowOffsetX = v)),
          _slider('Shadow Offset Y', _shadowOffsetY, -20, 20, '${_shadowOffsetY.round()}px', primary, (v) => setState(() => _shadowOffsetY = v)),
        ],
        ThemeGradientMask(role: 'border', child: Divider(color: AppColors.textPrimary.withValues(alpha: 0.12))),
        DropdownButtonFormField<TextAnimationType>(
          initialValue: _animationType,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Sentence Animation', isDense: true, border: OutlineInputBorder()),
          items: TextAnimationType.values
              .map((a) => DropdownMenuItem(value: a, child: Text(a.name, style: const TextStyle(fontSize: 11.5))))
              .toList(),
          onChanged: (v) { if (v != null) setState(() => _animationType = v); },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<KeyframeEasing>(
          initialValue: _easing,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Sentence Easing', isDense: true, border: OutlineInputBorder()),
          items: KeyframeEasing.values
              .map((e) => DropdownMenuItem(value: e, child: Text(e.label, style: const TextStyle(fontSize: 11.5))))
              .toList(),
          onChanged: (v) { if (v != null) setState(() => _easing = v); },
        ),
        _slider('Animate In', _animInMs.toDouble(), 60, 800, '${_animInMs}ms', primary, (v) => setState(() => _animInMs = v.round())),
        _slider('Animate Out', _animOutMs.toDouble(), 60, 800, '${_animOutMs}ms', primary, (v) => setState(() => _animOutMs = v.round())),
      ],
    );
  }

  Widget _buildActionWordTab(Color primary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<CaptionEffectMode>(
          initialValue: _effectMode,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Action Word Mode', isDense: true, border: OutlineInputBorder()),
          items: CaptionEffectMode.values
              .map((m) => DropdownMenuItem(value: m, child: Text(m.label, style: const TextStyle(fontSize: 11.5))))
              .toList(),
          onChanged: (v) { if (v != null) setState(() => _effectMode = v); },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: FontLoaderService.presetFontFamilies.contains(_accentFontFamily) ? _accentFontFamily : null,
                isExpanded: true,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(labelText: 'Action Word Font', isDense: true, border: OutlineInputBorder()),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Same as Sentence', style: TextStyle(fontSize: 11.5))),
                  ...FontLoaderService.presetFontFamilies
                      .map((f) => DropdownMenuItem<String?>(value: f, child: Text(f, style: TextStyle(fontFamily: f, fontSize: 11.5)))),
                ],
                onChanged: (v) => setState(() => _accentFontFamily = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<int?>(
                initialValue: _accentFontWeightValue,
                isExpanded: true,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(labelText: 'Action Weight', isDense: true, border: OutlineInputBorder()),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Same Weight', style: TextStyle(fontSize: 11.5))),
                  ...[300, 400, 500, 600, 700, 800, 900]
                      .map((w) => DropdownMenuItem<int?>(value: w, child: Text('Weight $w', style: const TextStyle(fontSize: 11.5)))),
                ],
                onChanged: (v) => setState(() => _accentFontWeightValue = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        FilterChip(
          label: const Text('Action Word Italic', style: TextStyle(fontSize: 11)),
          selected: _accentIsItalic,
          selectedColor: primary,
          onSelected: (v) => setState(() => _accentIsItalic = v),
        ),
        _slider('Action Word Scale', _accentScale, 0.8, 1.8, '${(_accentScale * 100).round()}%', primary, (v) => setState(() => _accentScale = v)),
        _colorPickerRow('accent', 'Action Word Color', _accentColor, primary, (c) => setState(() => _accentColor = c), gradient: _accentGradient, onGradientPicked: (g) => setState(() => _accentGradient = g)),
        _slider('Action Word Opacity', _accentOpacity, 0.0, 1.0, '${(_accentOpacity * 100).round()}%', primary, (v) => setState(() => _accentOpacity = v)),
        ThemeGradientMask(role: 'border', child: Divider(color: AppColors.textPrimary.withValues(alpha: 0.12))),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: ThemeGradientMask(role: 'text', child: Text('Action Word Background Only', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
          value: _accentHasBackground,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _accentHasBackground = v),
        ),
        if (_accentHasBackground) ...[
          _colorPickerRow('accentBg', 'Action Bg Color', _accentBackgroundColor, primary, (c) => setState(() { _accentBackgroundColor = c; _accentBackgroundGradient = null; }), gradient: _accentBackgroundGradient, onGradientPicked: (g) => setState(() => _accentBackgroundGradient = g)),
          _slider('Action Bg Opacity', _accentBackgroundOpacity, 0.0, 1.0, '${(_accentBackgroundOpacity * 100).round()}%', primary, (v) => setState(() => _accentBackgroundOpacity = v)),
          _slider('Action Bg Radius', _accentBackgroundRadius, 0, 24, '${_accentBackgroundRadius.round()}px', primary, (v) => setState(() => _accentBackgroundRadius = v)),
          _slider('Action Bg Pad X', _accentBackgroundPaddingX, 0, 32, '${_accentBackgroundPaddingX.round()}px', primary, (v) => setState(() => _accentBackgroundPaddingX = v)),
          _slider('Action Bg Pad Y', _accentBackgroundPaddingY, 0, 20, '${_accentBackgroundPaddingY.round()}px', primary, (v) => setState(() => _accentBackgroundPaddingY = v)),
        ],
        ThemeGradientMask(role: 'border', child: Divider(color: AppColors.textPrimary.withValues(alpha: 0.12))),
        DropdownButtonFormField<TextAnimationType>(
          initialValue: _accentAnimationType,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Action Word Animation', isDense: true, border: OutlineInputBorder()),
          items: TextAnimationType.values
              .map((a) => DropdownMenuItem(value: a, child: Text(a.name, style: const TextStyle(fontSize: 11.5))))
              .toList(),
          onChanged: (v) { if (v != null) setState(() => _accentAnimationType = v); },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<KeyframeEasing>(
          initialValue: _accentEasing,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Action Word Interpolation / Easing', isDense: true, border: OutlineInputBorder()),
          items: KeyframeEasing.values
              .map((e) => DropdownMenuItem(value: e, child: Text(e.label, style: const TextStyle(fontSize: 11.5))))
              .toList(),
          onChanged: (v) { if (v != null) setState(() => _accentEasing = v); },
        ),
        _slider('Action Animate In', _accentAnimInMs.toDouble(), 40, 800, '${_accentAnimInMs}ms', primary, (v) => setState(() => _accentAnimInMs = v.round())),
        _slider('Action Animate Out', _accentAnimOutMs.toDouble(), 40, 800, '${_accentAnimOutMs}ms', primary, (v) => setState(() => _accentAnimOutMs = v.round())),
        ThemeGradientMask(role: 'border', child: Divider(color: AppColors.textPrimary.withValues(alpha: 0.12))),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: ThemeGradientMask(role: 'text', child: Text('Custom Action Word Stroke', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
          value: _accentOverrideOutline,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _accentOverrideOutline = v),
        ),
        if (_accentOverrideOutline) ...[
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: ThemeGradientMask(role: 'text', child: Text('Enable Stroke on Action Word', style: TextStyle(fontSize: 11, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
            value: _accentHasOutline,
            activeTrackColor: primary,
            onChanged: (v) => setState(() => _accentHasOutline = v),
          ),
          if (_accentHasOutline) ...[
            _colorPickerRow('accentOutline', 'Action Stroke Color', _accentOutlineColor, primary, (c) => setState(() => _accentOutlineColor = c)),
            _slider('Action Stroke Width', _accentOutlineWidth, 1, 12, '${_accentOutlineWidth.toStringAsFixed(1)}px', primary, (v) => setState(() => _accentOutlineWidth = v)),
          ],
        ],
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: ThemeGradientMask(role: 'text', child: Text('Custom Action Word Shadow', style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary))),
          value: _accentOverrideShadow,
          activeTrackColor: primary,
          onChanged: (v) => setState(() => _accentOverrideShadow = v),
        ),
        if (_accentOverrideShadow) ...[
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: ThemeGradientMask(role: 'text', child: Text('Enable Shadow on Action Word', style: TextStyle(fontSize: 11, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
            value: _accentHasShadow,
            activeTrackColor: primary,
            onChanged: (v) => setState(() => _accentHasShadow = v),
          ),
          if (_accentHasShadow) ...[
            _colorPickerRow('accentShadow', 'Action Shadow Color', _accentShadowColor, primary, (c) => setState(() => _accentShadowColor = c)),
            _slider('Action Shadow Blur', _accentShadowBlur, 0, 24, '${_accentShadowBlur.round()}px', primary, (v) => setState(() => _accentShadowBlur = v)),
            _slider('Action Shadow X', _accentShadowOffsetX, -20, 20, '${_accentShadowOffsetX.round()}px', primary, (v) => setState(() => _accentShadowOffsetX = v)),
            _slider('Action Shadow Y', _accentShadowOffsetY, -20, 20, '${_accentShadowOffsetY.round()}px', primary, (v) => setState(() => _accentShadowOffsetY = v)),
          ],
        ],
      ],
    );
  }

  Widget _slider(String label, double val, double min, double max, String display, Color primary, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(width: 128, child: ThemeGradientMask(role: 'text', child: Text(label, style: TextStyle(fontSize: 11, color: AppColors.textPrimary.withValues(alpha: 0.7))))),
        Expanded(child: ArrowStepSlider(value: val.clamp(min, max), min: min, max: max, activeColor: primary, onChanged: onChanged)),
        SizedBox(width: 58, child: ThemeGradientMask(role: 'text', child: Text(display, textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary.withValues(alpha: 0.7))))),
      ],
    );
  }

  Widget _colorPickerRow(String id, String label, Color current, Color primary, ValueChanged<Color> onPick, {GradientSpec? gradient, ValueChanged<GradientSpec?>? onGradientPicked}) {
    final open = _activeColorTarget == id;
    return TapRegion(
      enabled: open,
      onTapOutside: (_) {
        if (_activeColorTarget == id) {
          setState(() => _activeColorTarget = null);
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(child: ThemeGradientMask(role: 'text', child: Text(label, style: TextStyle(fontSize: 11.5, color: AppColors.textPrimary.withValues(alpha: 0.7))))),
                InkWell(
                  onTap: () => setState(() => _activeColorTarget = open ? null : id),
                  borderRadius: BorderRadius.circular(5),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: gradient == null ? current : null,
                      gradient: gradient?.toGradient(),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: open ? primary : AppColors.textPrimary.withValues(alpha: 0.38), width: open ? 2 : 1),
                    ),
                    child: Text(
                      open ? 'Close Picker' : 'Pick Color',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: current.computeLuminance() > 0.5 ? Colors.black : Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InlineColorPicker(
                title: label,
                currentColor: current,
                currentGradient: gradient,
                onGradientChanged: onGradientPicked,
                onColorChanged: onPick,
              ),
            ),
        ],
      ),
    );
  }
}
