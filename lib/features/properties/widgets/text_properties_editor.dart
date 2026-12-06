import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/keyframe_item.dart';
import '../../../models/text_overlay_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/emoji_text_helper.dart';
import '../../../services/font_loader_service.dart';
import '../../../services/timing_engine.dart';
import '../../timestamps/widgets/emoji_picker_dialog.dart';
import 'inline_color_picker.dart';

class TextPropertiesEditor extends ConsumerStatefulWidget {
  final TextOverlayItem item;
  const TextPropertiesEditor({super.key, required this.item});

  @override
  ConsumerState<TextPropertiesEditor> createState() => _TextPropertiesEditorState();
}

class _TextPropertiesEditorState extends ConsumerState<TextPropertiesEditor> {
  String? _activeColorTarget;
  bool _applySizeToAll = false;
  int _spanStart = 0;
  int _spanEnd = 1;
  String? _spanFont;
  Color? _spanColor;
  double? _spanSize;
  bool _spanBold = false;
  bool _spanItalic = false;

  @override
  void didUpdateWidget(covariant TextPropertiesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id) {
      final len = widget.item.text.length;
      _spanStart = 0;
      _spanEnd = len > 0 ? 1 : 0;
    }
  }

  Future<void> _importCustomFont(BuildContext context) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['ttf', 'otf'], dialogTitle: 'Select Custom Font');
    if (res != null && res.files.single.path != null) {
      final name = await FontLoaderService.loadCustomFont(res.files.single.path!);
      if (name != null) {
        ref.read(projectProvider.notifier).updateTextOverlay(widget.item.copyWith(fontFilePath: res.files.single.path!, fontFamily: name));
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Loaded font: "$name"')));
      }
    }
  }

  void _snapToCurrentImage() {
    final images = ref.read(projectProvider).images;
    if (images.isEmpty) return;
    final idx = TimingEngine.findActiveImageIndex(images, ref.read(playheadPositionProvider));
    final t = idx >= 0 ? images[idx] : images.first;
    ref.read(projectProvider.notifier).trimTextOverlay(widget.item.id, startMs: t.startMs, durationMs: t.durationMs);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('⏱ Snapped text duration to "${t.displayName}"!')));
  }

  Widget _buildColorButton(String target, String label, Color color, Color accent) {
    final open = _activeColorTarget == target;
    return TapRegion(
      enabled: open,
      onTapOutside: (_) {
        if (_activeColorTarget == target) {
          setState(() => _activeColorTarget = null);
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: const TextStyle(fontSize: 11, color: Colors.white70)),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _activeColorTarget = open ? null : target),
                child: Container(
                  width: 58, height: 20,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4), border: Border.all(color: open ? accent : Colors.white38)),
                  alignment: Alignment.center,
                  child: Text(open ? 'Editing' : 'Pick', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color.computeLuminance() > 0.5 ? Colors.black : Colors.white)),
                ),
              ),
            ],
          ),
          if (open)
            InlineColorPicker(
              title: label, currentColor: color,
              onColorChanged: (c) {
                final n = ref.read(projectProvider.notifier);
                if (target == 'text') n.updateTextOverlay(widget.item.copyWith(textColor: c), recordUndo: false);
                if (target == 'shadow') n.updateTextOverlay(widget.item.copyWith(shadowColor: c), recordUndo: false);
                if (target == 'outline') n.updateTextOverlay(widget.item.copyWith(outlineColor: c), recordUndo: false);
                if (target == 'bg') n.updateTextOverlay(widget.item.copyWith(backgroundColor: c), recordUndo: false);
                if (target == 'bgBorder') n.updateTextOverlay(widget.item.copyWith(backgroundBorderColor: c), recordUndo: false);
                if (target == 'glow') n.updateTextOverlay(widget.item.copyWith(glowColor: c), recordUndo: false);
                if (target == 'accent') n.updateTextOverlay(widget.item.copyWith(accentColor: c), recordUndo: false);
                if (target == 'accentBg') n.updateTextOverlay(widget.item.copyWith(accentBackgroundColor: c), recordUndo: false);
                if (target == 'accentOutline') n.updateTextOverlay(widget.item.copyWith(accentOutlineColor: c), recordUndo: false);
                if (target == 'accentShadow') n.updateTextOverlay(widget.item.copyWith(accentShadowColor: c), recordUndo: false);
                if (target == 'span') setState(() => _spanColor = c);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildSliderRow(
    String label,
    double val,
    double min,
    double max,
    String display,
    Color accent,
    ValueChanged<double> onChanged, {
    ValueChanged<double>? onChangeStart,
    ValueChanged<double>? onChangeEnd,
  }) {
    return Row(
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.white70)),
        Expanded(
          child: ArrowStepSlider(
            value: val.clamp(min, max),
            min: min,
            max: max,
            activeColor: accent,
            onChangeStart: onChangeStart,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
        Text(display, style: const TextStyle(fontSize: 10, color: Colors.white70)),
      ],
    );
  }

  Widget _buildStyleToggle(String label, bool active, Color accent, VoidCallback onTap, {bool bold = false, bool italic = false}) {
    final activeFg = accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        width: 28,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? accent : Theme.of(context).scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: active ? accent : Theme.of(context).dividerColor),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            fontStyle: italic ? FontStyle.italic : FontStyle.normal,
            color: active ? activeFg : Colors.white70,
          ),
        ),
      ),
    );
  }

  Widget _buildAlignBtn(IconData icon, TextAlign align, TextOverlayItem item, ProjectNotifier notifier, Color accent) {
    final active = item.textAlign == align;
    final activeFg = accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return InkWell(
      onTap: () => notifier.updateTextOverlay(item.copyWith(textAlign: align)),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        width: 26,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? accent : Theme.of(context).scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: active ? accent : Theme.of(context).dividerColor),
        ),
        child: Icon(icon, size: 13, color: active ? activeFg : Colors.white70),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final notifier = ref.read(projectProvider.notifier);
    final totalCaptions = ref.watch(projectProvider.select((p) => p.textOverlays.length));
    final accent = ref.watch(themeProvider.select((t) => t.textTrackColor));

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            Icon(Icons.title, color: accent, size: 16),
            const SizedBox(width: 6),
            const Text('Text Inspector', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white)),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.errorRed),
              tooltip: 'Delete text overlay',
              onPressed: () { notifier.deleteTextOverlay(item.id); ref.read(selectedTextOverlayIdProvider.notifier).state = null; },
            ),
          ],
        ),
        TextField(
          controller: TextEditingController(text: item.text)..selection = TextSelection.collapsed(offset: item.text.length),
          style: const TextStyle(fontSize: 12, color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Text Content', labelStyle: const TextStyle(color: Colors.white70, fontSize: 11),
            filled: true, fillColor: Theme.of(context).scaffoldBackgroundColor,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: Theme.of(context).dividerColor)),
          ),
          onChanged: (val) => notifier.updateTextOverlay(item.copyWith(text: val)),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  side: BorderSide(color: accent.withValues(alpha: 0.6)),
                ),
                icon: Icon(Icons.emoji_emotions_outlined, size: 13, color: accent),
                label: Text('Add Emoji', style: TextStyle(fontSize: 10.5, color: accent)),
                onPressed: () async {
                  final emoji = await showEmojiPickerDialog(context);
                  if (emoji != null) {
                    final next = item.text.trimRight().isEmpty
                        ? emoji
                        : '${item.text.trimRight()} $emoji';
                    notifier.updateTextOverlay(item.copyWith(text: next));
                  }
                },
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  side: BorderSide(color: accent.withValues(alpha: 0.6)),
                ),
                icon: Icon(Icons.auto_awesome, size: 13, color: accent),
                label: Text('Auto-Emoji', style: TextStyle(fontSize: 10.5, color: accent)),
                onPressed: () {
                  final updated = EmojiTextHelper.autoAddEmojisToText(item.text);
                  if (updated != item.text) {
                    notifier.updateTextOverlay(item.copyWith(text: updated));
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<EmojiScaleMode>(
          initialValue: item.emojiScaleMode,
          isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(
            labelText: 'Emoji Size',
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          ),
          items: EmojiScaleMode.values
              .map((m) => DropdownMenuItem(value: m, child: Text(m.label, style: const TextStyle(fontSize: 11))))
              .toList(),
          onChanged: (m) {
            if (m != null) notifier.updateTextOverlay(item.copyWith(emojiScaleMode: m));
          },
        ),
        if (item.emojiScaleMode == EmojiScaleMode.custom) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              const Text('Emoji Scale', style: TextStyle(fontSize: 10.5, color: Colors.white70)),
              Expanded(
                child: ArrowStepSlider(
                  value: item.emojiScale.clamp(0.5, 2.5),
                  min: 0.5,
                  max: 2.5,
                  divisions: 20,
                  activeColor: accent,
                  onChanged: (v) => notifier.updateTextOverlay(item.copyWith(emojiScale: v), recordUndo: false),
                ),
              ),
              Text('${item.emojiScale.toStringAsFixed(2)}x', style: const TextStyle(fontSize: 10.5, color: Colors.white70)),
            ],
          ),
        ],
        const SizedBox(height: 6),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 4), side: BorderSide(color: accent)),
          icon: Icon(Icons.timer, size: 12, color: accent),
          label: Text('Match Active Image Duration', style: TextStyle(fontSize: 10, color: accent)),
          onPressed: _snapToCurrentImage,
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: FontLoaderService.presetFontFamilies.contains(item.fontFamily) || FontLoaderService.isFontLoaded(item.fontFamily) ? item.fontFamily : 'Roboto',
                isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(labelText: 'Font', contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                items: [
                  ...FontLoaderService.presetFontFamilies.map((f) => DropdownMenuItem(value: f, child: Text(f, style: TextStyle(fontFamily: f, fontSize: 11)))),
                  if (item.fontFilePath != null) DropdownMenuItem(value: item.fontFamily, child: Text('${item.fontFamily} (Custom)', style: TextStyle(fontSize: 11, color: accent))),
                ],
                onChanged: (val) { if (val != null) notifier.updateTextOverlay(item.copyWith(fontFamily: val)); },
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), side: BorderSide(color: accent)),
              icon: Icon(Icons.file_upload, size: 12, color: accent),
              label: Text('Import Font', style: TextStyle(fontSize: 10, color: accent)),
              onPressed: () => _importCustomFont(context),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Pro Typography Toolbar: Bold, Italic, Uppercase, Lowercase, Alignment
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            _buildStyleToggle('B', item.isBold, accent, () => notifier.updateTextOverlay(item.copyWith(isBold: !item.isBold, fontWeightValue: !item.isBold ? 700 : 400)), bold: true),
            _buildStyleToggle('I', item.isItalic, accent, () => notifier.updateTextOverlay(item.copyWith(isItalic: !item.isItalic)), italic: true),
            _buildStyleToggle('AA', item.isUppercase, accent, () => notifier.updateTextOverlay(item.copyWith(isUppercase: !item.isUppercase, isLowercase: false))),
            _buildStyleToggle('aa', item.isLowercase, accent, () => notifier.updateTextOverlay(item.copyWith(isLowercase: !item.isLowercase, isUppercase: false))),
            const SizedBox(width: 4),
            _buildAlignBtn(Icons.format_align_left, TextAlign.left, item, notifier, accent),
            _buildAlignBtn(Icons.format_align_center, TextAlign.center, item, notifier, accent),
            _buildAlignBtn(Icons.format_align_right, TextAlign.right, item, notifier, accent),
          ],
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<int>(
          initialValue: const [300, 400, 500, 600, 700, 800, 900].contains(item.fontWeightValue) ? item.fontWeightValue : 700,
          isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Font Weight', contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
          items: const [
            DropdownMenuItem(value: 300, child: Text('Light (300)', style: TextStyle(fontSize: 11))),
            DropdownMenuItem(value: 400, child: Text('Regular (400)', style: TextStyle(fontSize: 11))),
            DropdownMenuItem(value: 500, child: Text('Medium (500)', style: TextStyle(fontSize: 11))),
            DropdownMenuItem(value: 600, child: Text('SemiBold (600)', style: TextStyle(fontSize: 11))),
            DropdownMenuItem(value: 700, child: Text('Bold (700)', style: TextStyle(fontSize: 11))),
            DropdownMenuItem(value: 800, child: Text('ExtraBold (800)', style: TextStyle(fontSize: 11))),
            DropdownMenuItem(value: 900, child: Text('Black (900)', style: TextStyle(fontSize: 11))),
          ],
          onChanged: (w) {
            if (w != null) notifier.updateTextOverlay(item.copyWith(fontWeightValue: w, isBold: w >= 600));
          },
        ),
        const SizedBox(height: 6),
        _buildColorButton('text', 'Text Color', item.textColor, accent),
        const SizedBox(height: 4),
        DropdownButtonFormField<CaptionEffectMode>(
          initialValue: item.effectMode,
          isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Caption Style Effect', contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
          items: CaptionEffectMode.values.map((m) => DropdownMenuItem(value: m, child: Text(m.label, style: const TextStyle(fontSize: 11)))).toList(),
          onChanged: (m) {
            if (m != null) notifier.updateTextOverlay(item.copyWith(effectMode: m));
          },
        ),
        if (item.effectMode != CaptionEffectMode.none) ...[
          const SizedBox(height: 4),
          _buildColorButton('accent', 'Highlight / Accent Color', item.accentColor, accent),
          const SizedBox(height: 4),
          DropdownButtonFormField<String?>(
            initialValue: FontLoaderService.presetFontFamilies.contains(item.accentFontFamily)
                ? item.accentFontFamily
                : null,
            isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
            decoration: const InputDecoration(
              labelText: 'Action Word Font',
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Same as Caption Font', style: TextStyle(fontSize: 11)),
              ),
              ...FontLoaderService.presetFontFamilies.map(
                (f) => DropdownMenuItem<String?>(
                  value: f,
                  child: Text(f, style: TextStyle(fontFamily: f, fontSize: 11)),
                ),
              ),
            ],
            onChanged: (f) => notifier.updateTextOverlay(
              f == null
                  ? item.copyWith(clearAccentFont: true)
                  : item.copyWith(accentFontFamily: f),
            ),
          ),
          _buildSliderRow(
            'Action Pop',
            item.accentScale,
            0.8,
            1.8,
            '${(item.accentScale * 100).round()}%',
            accent,
            (v) => notifier.updateTextOverlay(item.copyWith(accentScale: v), recordUndo: false),
          ),
          _buildSliderRow(
            'Action Opacity',
            item.accentOpacity,
            0.0,
            1.0,
            '${(item.accentOpacity * 100).round()}%',
            accent,
            (v) => notifier.updateTextOverlay(item.copyWith(accentOpacity: v), recordUndo: false),
          ),
          DropdownButtonFormField<TextAnimationType>(
            initialValue: item.accentAnimationType,
            isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
            decoration: const InputDecoration(
              labelText: 'Action Word Animation',
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            items: TextAnimationType.values
                .map((a) => DropdownMenuItem(value: a, child: Text(a.name, style: const TextStyle(fontSize: 11))))
                .toList(),
            onChanged: (a) {
              if (a != null) notifier.updateTextOverlay(item.copyWith(accentAnimationType: a));
            },
          ),
          const SizedBox(height: 4),
          DropdownButtonFormField<KeyframeEasing>(
            initialValue: item.accentEasing,
            isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
            decoration: const InputDecoration(
              labelText: 'Action Word Interpolation',
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            items: KeyframeEasing.values
                .map((e) => DropdownMenuItem(value: e, child: Text(e.label, style: const TextStyle(fontSize: 11))))
                .toList(),
            onChanged: (e) {
              if (e != null) notifier.updateTextOverlay(item.copyWith(accentEasing: e));
            },
          ),
          _buildSliderRow('Action In', item.accentAnimInMs.toDouble(), 40, 800, '${item.accentAnimInMs}ms', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentAnimInMs: v.round()), recordUndo: false)),
          _buildSliderRow('Action Out', item.accentAnimOutMs.toDouble(), 40, 800, '${item.accentAnimOutMs}ms', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentAnimOutMs: v.round()), recordUndo: false)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Action Word Background Only', style: TextStyle(fontSize: 11, color: Colors.white)),
            value: item.accentHasBackground,
            activeTrackColor: accent,
            onChanged: (v) => notifier.updateTextOverlay(item.copyWith(accentHasBackground: v)),
          ),
          if (item.accentHasBackground) ...[
            _buildColorButton('accentBg', 'Action Bg Color', item.accentBackgroundColor, accent),
            _buildSliderRow('Action Bg Opacity', item.accentBackgroundOpacity, 0.0, 1.0, '${(item.accentBackgroundOpacity * 100).round()}%', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentBackgroundOpacity: v), recordUndo: false)),
            _buildSliderRow('Action Bg Radius', item.accentBackgroundRadius, 0.0, 24.0, '${item.accentBackgroundRadius.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentBackgroundRadius: v), recordUndo: false)),
            _buildSliderRow('Action Bg Pad X', item.accentBackgroundPaddingX, 0.0, 32.0, '${item.accentBackgroundPaddingX.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentBackgroundPaddingX: v), recordUndo: false)),
            _buildSliderRow('Action Bg Pad Y', item.accentBackgroundPaddingY, 0.0, 20.0, '${item.accentBackgroundPaddingY.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentBackgroundPaddingY: v), recordUndo: false)),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Custom Action Stroke', style: TextStyle(fontSize: 11, color: Colors.white)),
            value: item.accentOverrideOutline,
            activeTrackColor: accent,
            onChanged: (v) => notifier.updateTextOverlay(item.copyWith(accentOverrideOutline: v)),
          ),
          if (item.accentOverrideOutline) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enable Action Stroke', style: TextStyle(fontSize: 10.5, color: Colors.white70)),
              value: item.accentHasOutline,
              activeTrackColor: accent,
              onChanged: (v) => notifier.updateTextOverlay(item.copyWith(accentHasOutline: v)),
            ),
            if (item.accentHasOutline) ...[
              _buildColorButton('accentOutline', 'Action Stroke Color', item.accentOutlineColor, accent),
              _buildSliderRow('Action Stroke Width', item.accentOutlineWidth, 1.0, 12.0, '${item.accentOutlineWidth.toStringAsFixed(1)}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentOutlineWidth: v), recordUndo: false)),
            ],
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Custom Action Shadow', style: TextStyle(fontSize: 11, color: Colors.white)),
            value: item.accentOverrideShadow,
            activeTrackColor: accent,
            onChanged: (v) => notifier.updateTextOverlay(item.copyWith(accentOverrideShadow: v)),
          ),
          if (item.accentOverrideShadow) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enable Action Shadow', style: TextStyle(fontSize: 10.5, color: Colors.white70)),
              value: item.accentHasShadow,
              activeTrackColor: accent,
              onChanged: (v) => notifier.updateTextOverlay(item.copyWith(accentHasShadow: v)),
            ),
            if (item.accentHasShadow) ...[
              _buildColorButton('accentShadow', 'Action Shadow Color', item.accentShadowColor, accent),
              _buildSliderRow('Action Shadow Blur', item.accentShadowBlur, 0.0, 24.0, '${item.accentShadowBlur.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentShadowBlur: v), recordUndo: false)),
              _buildSliderRow('Action Shadow X', item.accentShadowOffsetX, -20.0, 20.0, '${item.accentShadowOffsetX.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentShadowOffsetX: v), recordUndo: false)),
              _buildSliderRow('Action Shadow Y', item.accentShadowOffsetY, -20.0, 20.0, '${item.accentShadowOffsetY.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentShadowOffsetY: v), recordUndo: false)),
            ],
          ],
        ],
        const SizedBox(height: 4),
        if (totalCaptions > 1) ...[
          Row(
            children: [
              const Text('Size Scope:', style: TextStyle(fontSize: 10, color: Colors.white70)),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('This One', style: TextStyle(fontSize: 10)),
                selected: !_applySizeToAll,
                selectedColor: accent,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _applySizeToAll = false),
              ),
              const SizedBox(width: 4),
              ChoiceChip(
                label: Text('All ($totalCaptions)', style: const TextStyle(fontSize: 10)),
                selected: _applySizeToAll,
                selectedColor: accent,
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  setState(() => _applySizeToAll = true);
                  notifier.applyTextSizeToAll(fontSize: item.fontSize, scale: item.scale);
                },
              ),
            ],
          ),
        ],
        _buildSliderRow(
          'Size',
          item.fontSize,
          14.0,
          100.0,
          '${item.fontSize.round()}px',
          accent,
          (v) => _applySizeToAll
              ? notifier.applyTextSizeToAll(fontSize: v, recordUndo: false)
              : notifier.updateTextOverlay(item.copyWith(fontSize: v), recordUndo: false),
          onChangeStart: (_) => notifier.recordSnapshot(),
          onChangeEnd: (v) {
            if (!_applySizeToAll && totalCaptions > 1 && mounted) {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 4),
                  content: Text('Size set to ${v.round()}px for this caption'),
                  action: SnackBarAction(
                    label: 'Apply to All ($totalCaptions)',
                    onPressed: () => notifier.applyTextSizeToAll(fontSize: v, scale: item.scale),
                  ),
                ),
              );
            }
          },
        ),
        _buildSliderRow(
          'Scale',
          item.scale,
          0.4,
          2.5,
          '${(item.scale * 100).round()}%',
          accent,
          (v) => _applySizeToAll
              ? notifier.applyTextSizeToAll(scale: v, recordUndo: false)
              : notifier.updateTextOverlay(item.copyWith(scale: v), recordUndo: false),
          onChangeStart: (_) => notifier.recordSnapshot(),
          onChangeEnd: (v) {
            if (!_applySizeToAll && totalCaptions > 1 && mounted) {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 4),
                  content: Text('Scale set to ${(v * 100).round()}% for this caption'),
                  action: SnackBarAction(
                    label: 'Apply to All ($totalCaptions)',
                    onPressed: () => notifier.applyTextSizeToAll(fontSize: item.fontSize, scale: v),
                  ),
                ),
              );
            }
          },
        ),
        _buildSliderRow(
          'Rotation',
          (item.rotation * 180 / math.pi).clamp(-180.0, 180.0),
          -180.0,
          180.0,
          '${(item.rotation * 180 / math.pi).round()}°',
          accent,
          (deg) => notifier.updateTextOverlay(item.copyWith(rotation: deg * math.pi / 180.0), recordUndo: false),
        ),
        _buildSliderRow('Opacity', item.opacity, 0.0, 1.0, '${(item.opacity * 100).round()}%', accent, (v) => notifier.updateTextOverlay(item.copyWith(opacity: v), recordUndo: false)),
        _buildSliderRow('Text Opacity', item.textOpacity, 0.0, 1.0, '${(item.textOpacity * 100).round()}%', accent, (v) => notifier.updateTextOverlay(item.copyWith(textOpacity: v), recordUndo: false)),
        const SizedBox(height: 4),
        Row(
          children: [
            const Text('Layout:', style: TextStyle(fontSize: 10, color: Colors.white70)),
            const SizedBox(width: 6),
            Expanded(
              child: Wrap(
                spacing: 4,
                children: CaptionLayoutMode.values.map((m) {
                  return ChoiceChip(
                    label: Text(m.label, style: const TextStyle(fontSize: 9.5)),
                    selected: item.layoutMode == m,
                    selectedColor: accent,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => notifier.updateTextOverlay(item.copyWith(layoutMode: m)),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
        if (item.layoutMode == CaptionLayoutMode.doubleLine)
          _buildSliderRow('Line Distance', item.lineGap, 0.0, 32.0, '${item.lineGap.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(lineGap: v), recordUndo: false)),
        _buildSliderRow('Word Spacing', item.wordSpacing, 0.0, 32.0, '${item.wordSpacing.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(wordSpacing: v), recordUndo: false)),
        _buildSliderRow('Spacing', item.letterSpacing, -2.0, 16.0, '${item.letterSpacing.toStringAsFixed(1)}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(letterSpacing: v), recordUndo: false)),
        _buildSliderRow('Line Ht', item.lineHeight, 0.8, 2.5, '${item.lineHeight.toStringAsFixed(2)}x', accent, (v) => notifier.updateTextOverlay(item.copyWith(lineHeight: v), recordUndo: false)),
        if (item.text.isNotEmpty) _buildSpanStyleSection(item, notifier, accent),
        SwitchListTile(
          contentPadding: EdgeInsets.zero, title: const Text('Text Background', style: TextStyle(fontSize: 11, color: Colors.white)),
          value: item.hasBackground, activeTrackColor: accent, onChanged: (v) => notifier.updateTextOverlay(item.copyWith(hasBackground: v)),
        ),
        if (item.hasBackground) ...[
          _buildColorButton('bg', 'Bg Color', item.backgroundColor, accent),
          _buildSliderRow('Bg Opac', item.backgroundOpacity, 0.05, 1.0, '${(item.backgroundOpacity * 100).round()}%', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundOpacity: v), recordUndo: false)),
          _buildSliderRow('Radius', item.backgroundRadius, 0.0, 48.0, '${item.backgroundRadius.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundRadius: v), recordUndo: false)),
          _buildSliderRow('Pad X', item.backgroundPaddingX, 0.0, 60.0, '${item.backgroundPaddingX.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundPaddingX: v), recordUndo: false)),
          _buildSliderRow('Pad Y', item.backgroundPaddingY, 0.0, 60.0, '${item.backgroundPaddingY.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundPaddingY: v), recordUndo: false)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero, title: const Text('Background Border', style: TextStyle(fontSize: 11, color: Colors.white)),
            value: item.hasBackgroundBorder, activeTrackColor: accent, onChanged: (v) => notifier.updateTextOverlay(item.copyWith(hasBackgroundBorder: v)),
          ),
          if (item.hasBackgroundBorder) ...[
            _buildColorButton('bgBorder', 'Border Color', item.backgroundBorderColor, accent),
            _buildSliderRow('Border W', item.backgroundBorderWidth, 0.5, 6.0, '${item.backgroundBorderWidth.toStringAsFixed(1)}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundBorderWidth: v), recordUndo: false)),
          ],
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero, title: const Text('Neon / Text Glow', style: TextStyle(fontSize: 11, color: Colors.white)),
          value: item.hasGlow, activeTrackColor: accent, onChanged: (v) => notifier.updateTextOverlay(item.copyWith(hasGlow: v)),
        ),
        if (item.hasGlow) ...[
          _buildColorButton('glow', 'Glow Color', item.glowColor, accent),
          _buildSliderRow('Glow Blur', item.glowBlur, 2.0, 32.0, '${item.glowBlur.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(glowBlur: v), recordUndo: false)),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero, title: const Text('Drop Shadow', style: TextStyle(fontSize: 11, color: Colors.white)),
          value: item.hasShadow, activeTrackColor: accent, onChanged: (v) => notifier.updateTextOverlay(item.copyWith(hasShadow: v)),
        ),
        if (item.hasShadow) ...[
          _buildColorButton('shadow', 'Shadow Color', item.shadowColor, accent),
          _buildSliderRow('Blur', item.shadowBlur, 0.0, 20.0, '${item.shadowBlur.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(shadowBlur: v), recordUndo: false)),
          _buildSliderRow('Offset X', item.shadowOffsetX, -20.0, 20.0, '${item.shadowOffsetX.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(shadowOffsetX: v), recordUndo: false)),
          _buildSliderRow('Offset Y', item.shadowOffsetY, -20.0, 20.0, '${item.shadowOffsetY.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(shadowOffsetY: v), recordUndo: false)),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero, title: const Text('Outline Stroke', style: TextStyle(fontSize: 11, color: Colors.white)),
          value: item.hasOutline, activeTrackColor: accent, onChanged: (v) => notifier.updateTextOverlay(item.copyWith(hasOutline: v)),
        ),
        if (item.hasOutline) ...[
          _buildColorButton('outline', 'Outline Color', item.outlineColor, accent),
          _buildSliderRow('Width', item.outlineWidth, 1.0, 12.0, '${item.outlineWidth.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(outlineWidth: v), recordUndo: false)),
        ],
        const SizedBox(height: 4),
        DropdownButtonFormField<TextAnimationType>(
          initialValue: item.animationType, dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(labelText: 'Animation Effect', contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
          items: TextAnimationType.values.map((a) => DropdownMenuItem(value: a, child: Text(a.name, style: const TextStyle(fontSize: 11)))).toList(),
          onChanged: (val) { if (val != null) notifier.updateTextOverlay(item.copyWith(animationType: val)); },
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<KeyframeEasing>(
          initialValue: item.easing,
          isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
          decoration: const InputDecoration(
            labelText: 'Interpolation',
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          ),
          items: KeyframeEasing.values
              .map((e) => DropdownMenuItem(value: e, child: Text(e.label, style: const TextStyle(fontSize: 11))))
              .toList(),
          onChanged: (val) {
            if (val != null) notifier.updateTextOverlay(item.copyWith(easing: val));
          },
        ),
        const SizedBox(height: 4),
        _buildSliderRow('Duration In', item.animationDurationMs.toDouble(), 100, 2000, '${(item.animationDurationMs / 1000).toStringAsFixed(2)}s', accent, (v) => notifier.updateTextOverlay(item.copyWith(animationDurationMs: v.round()), recordUndo: false)),
        _buildSliderRow('Duration Out', item.animationOutDurationMs.toDouble(), 100, 2000, '${(item.animationOutDurationMs / 1000).toStringAsFixed(2)}s', accent, (v) => notifier.updateTextOverlay(item.copyWith(animationOutDurationMs: v.round()), recordUndo: false)),
      ],
    );
  }

  Widget _buildSpanStyleSection(TextOverlayItem item, ProjectNotifier notifier, Color accent) {
    final len = item.text.length;
    final safeStart = _spanStart.clamp(0, len - 1);
    final safeEnd = _spanEnd.clamp(safeStart + 1, len);
    final selectedSnippet = item.text.substring(safeStart, safeEnd);
    final wordMatches = RegExp(r'\S+').allMatches(item.text).toList();
    final quickColors = <Color>[
      const Color(0xFFFACC15),
      const Color(0xFF22D3EE),
      const Color(0xFFFF4D6D),
      const Color(0xFF22C55E),
      const Color(0xFFA855F7),
      Colors.white,
    ];

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.format_color_text, size: 14, color: accent),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Style Single Letter / Word',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
              if (item.spanStyles.isNotEmpty)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 22),
                  ),
                  onPressed: () => notifier.updateTextOverlay(item.copyWith(spanStyles: const [])),
                  child: const Text('Clear', style: TextStyle(fontSize: 10, color: AppColors.errorRed)),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: wordMatches.map((m) {
              final isMatch = safeStart == m.start && safeEnd == m.end;
              return InkWell(
                onTap: () => setState(() {
                  _spanStart = m.start;
                  _spanEnd = m.end;
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isMatch ? accent.withValues(alpha: 0.25) : Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: isMatch ? accent : Colors.white12),
                  ),
                  child: Text(m.group(0)!, style: const TextStyle(fontSize: 10.5, color: Colors.white)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('Chars $safeStart..$safeEnd: ', style: const TextStyle(fontSize: 10, color: Colors.white70)),
              Expanded(
                child: Text(
                  '"$selectedSnippet"',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: accent),
                ),
              ),
            ],
          ),
          if (len > 1)
            RangeSlider(
              values: RangeValues(safeStart.toDouble(), safeEnd.toDouble()),
              min: 0,
              max: len.toDouble(),
              divisions: len,
              activeColor: accent,
              onChanged: (rv) => setState(() {
                final s = rv.start.round().clamp(0, len - 1);
                final e = rv.end.round().clamp(s + 1, len);
                _spanStart = s;
                _spanEnd = e;
              }),
            ),
          DropdownButtonFormField<String?>(
            initialValue: _spanFont,
            isExpanded: true,
          dropdownColor: Theme.of(context).cardColor,
            decoration: const InputDecoration(
              labelText: 'Selection Font',
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Inherit Font', style: TextStyle(fontSize: 11))),
              ...FontLoaderService.presetFontFamilies.map(
                (f) => DropdownMenuItem<String?>(value: f, child: Text(f, style: TextStyle(fontFamily: f, fontSize: 11))),
              ),
            ],
            onChanged: (f) => setState(() => _spanFont = f),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              ...quickColors.map((c) {
                final sel = _spanColor?.toARGB32() == c.toARGB32();
                return Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: InkWell(
                    onTap: () => setState(() => _spanColor = sel ? null : c),
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(color: sel ? accent : Colors.white24, width: sel ? 2 : 1),
                      ),
                    ),
                  ),
                );
              }),
              const Spacer(),
              _buildStyleToggle('B', _spanBold, accent, () => setState(() => _spanBold = !_spanBold), bold: true),
              const SizedBox(width: 4),
              _buildStyleToggle('I', _spanItalic, accent, () => setState(() => _spanItalic = !_spanItalic), italic: true),
            ],
          ),
          const SizedBox(height: 6),
          _buildColorButton('span', 'Custom Span Color', _spanColor ?? item.textColor, accent),
          const SizedBox(height: 6),
          _buildSliderRow(
            'Span Size',
            _spanSize ?? item.fontSize,
            14.0,
            100.0,
            _spanSize == null ? 'Auto' : '${_spanSize!.round()}px',
            accent,
            (v) => setState(() => _spanSize = v),
          ),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: accent.computeLuminance() > 0.5 ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 6),
              ),
              icon: const Icon(Icons.check, size: 14),
              label: Text('Apply to "$selectedSnippet"', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              onPressed: () {
                final updatedSpans = [
                  ...item.spanStyles.where((s) => !(s.start == safeStart && s.end == safeEnd)),
                  TextSpanStyleOverride(
                    start: safeStart,
                    end: safeEnd,
                    fontFamily: _spanFont,
                    fontSize: _spanSize,
                    fontWeightValue: _spanBold ? 800 : null,
                    isItalic: _spanItalic ? true : null,
                    textColor: _spanColor,
                  ),
                ];
                notifier.updateTextOverlay(item.copyWith(spanStyles: updatedSpans));
              },
            ),
          ),
        ],
      ),
    );
  }
}
