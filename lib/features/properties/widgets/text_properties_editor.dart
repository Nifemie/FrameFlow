import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/keyframe_item.dart';
import '../../../models/text_overlay_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/property_copy_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/emoji_text_helper.dart';
import '../../../services/font_loader_service.dart';
import '../../../services/property_copy_service.dart';
import '../../../services/timing_engine.dart';
import '../../timestamps/widgets/emoji_picker_dialog.dart';
import 'inline_color_picker.dart';
import 'property_copy_paste_actions.dart';
import '../../../models/gradient_spec.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class TextPropertiesEditor extends ConsumerStatefulWidget {
  final TextOverlayItem item;
  const TextPropertiesEditor({super.key, required this.item});

  @override
  ConsumerState<TextPropertiesEditor> createState() => _TextPropertiesEditorState();
}

class _TextPropertiesEditorState extends ConsumerState<TextPropertiesEditor> {
  final Set<String> _expandedSections = <String>{};
  String? _activeColorTarget;
  bool _applySizeToAll = false;
  bool _applyTransformToAll = false;
  int _spanStart = 0;
  int _spanEnd = 1;
  String? _spanFont;
  Color? _spanColor;
  GradientSpec? _spanGradient;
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

  /// Gradient currently set for a colour target that supports gradients.
  GradientSpec? _gradientFor(String target) {
    switch (target) {
      case 'text':
        return widget.item.textGradient;
      case 'bg':
        return widget.item.backgroundGradient;
      case 'accent':
        return widget.item.accentGradient;
      case 'accentBg':
        return widget.item.accentBackgroundGradient;
      case 'span':
        return _spanGradient;
      default:
        return null;
    }
  }

  void _setGradient(String target, GradientSpec? g) {
    final n = ref.read(projectProvider.notifier);
    if (target == 'text') {
      n.updateTextOverlay(
        g == null ? widget.item.copyWith(clearTextGradient: true) : widget.item.copyWith(textGradient: g),
        recordUndo: false,
      );
    }
    if (target == 'bg') {
      n.updateTextOverlay(
        g == null ? widget.item.copyWith(clearBackgroundGradient: true) : widget.item.copyWith(backgroundGradient: g),
        recordUndo: false,
      );
    }
    if (target == 'accent') {
      n.updateTextOverlay(g == null ? widget.item.copyWith(clearAccentGradient: true) : widget.item.copyWith(accentGradient: g), recordUndo: false);
    }
    if (target == 'accentBg') {
      n.updateTextOverlay(g == null ? widget.item.copyWith(clearAccentBackgroundGradient: true) : widget.item.copyWith(accentBackgroundGradient: g), recordUndo: false);
    }
    if (target == 'span') {
      setState(() => _spanGradient = g);
      _commitSpanDraft(recordUndo: false);
    }
  }

  void _applyBackgroundToAll(TextOverlayItem source) {
    final notifier = ref.read(projectProvider.notifier);
    final overlays = ref.read(projectProvider).textOverlays;
    if (overlays.length < 2) return;

    notifier.recordSnapshot();
    for (final target in overlays) {
      notifier.updateTextOverlay(
        target.copyWith(
          hasBackground: source.hasBackground,
          backgroundColor: source.backgroundColor,
          backgroundGradient: source.backgroundGradient,
          clearBackgroundGradient: source.backgroundGradient == null,
          backgroundOpacity: source.backgroundOpacity,
          backgroundRadius: source.backgroundRadius,
          backgroundPaddingX: source.backgroundPaddingX,
          backgroundPaddingY: source.backgroundPaddingY,
          hasBackgroundBorder: source.hasBackgroundBorder,
          backgroundBorderColor: source.backgroundBorderColor,
          backgroundBorderWidth: source.backgroundBorderWidth,
        ),
        recordUndo: false,
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Background applied to all ${overlays.length} captions')),
      );
  }

  Widget _copyPasteActions(TextOverlayItem item, String section) {
    final changed = PropertyCopyService.changedTextFields(item, section);
    final kind = section == 'Word / Letter Overrides'
        ? 'text:$section:${item.text}'
        : 'text:$section';
    return PropertyCopyPasteActions(
      kind: kind,
      section: section,
      hasChangedValues: changed.isNotEmpty,
      onCopy: () {
        ref.read(propertyCopyProvider.notifier).state = PropertyCopyPayload(kind: kind, section: section, values: changed);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Copied ${changed.length} changed caption setting${changed.length == 1 ? '' : 's'}')),
        );
      },
      onPaste: () {
        final payload = ref.read(propertyCopyProvider);
        if (payload == null || payload.kind != kind || payload.section != section) return;
        final selectedIds = ref.read(selectedTextOverlayIdsProvider);
        final targets = ref.read(projectProvider).textOverlays.where((target) {
          final selected = selectedIds.isEmpty
              ? target.id == item.id
              : selectedIds.contains(target.id);
          final compatible = section != 'Word / Letter Overrides' ||
              target.text == item.text;
          return selected && compatible;
        });
        final updates = <String, TextOverlayItem>{
          for (final target in targets) target.id: PropertyCopyService.applyTextFields(target, payload.values),
        };
        ref.read(projectProvider.notifier).updateTextOverlaysById(updates);
        if (updates.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Pasted settings to ${updates.length} caption${updates.length == 1 ? '' : 's'}')),
          );
        }
      },
    );
  }

  Widget _buildColorButton(String target, String label, Color color, Color accent) {
    final open = _activeColorTarget == target;
    final supportsGradient = target == 'text' || target == 'bg' || target == 'accent' || target == 'accentBg' || target == 'span';
    final gradient = _gradientFor(target);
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: ThemeGradientMask(role: 'text', child: Text(label, style: TextStyle(fontSize: 11, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                ),
                GestureDetector(
                  onTap: () => setState(() => _activeColorTarget = open ? null : target),
                  child: Container(
                    width: 60,
                    height: 22,
                    decoration: BoxDecoration(
                      color: gradient == null ? color : null,
                      gradient: gradient?.toGradient(),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: open ? accent : AppColors.textPrimary.withValues(alpha: 0.3),
                        width: open ? 1.5 : 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      open ? 'Editing' : 'Pick',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: (gradient?.primaryColor ?? color).computeLuminance() > 0.5 ? Colors.black : Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (open) ...[
            const SizedBox(height: 6),
            InlineColorPicker(
              title: label, currentColor: color,
              currentGradient: gradient,
              onGradientChanged: supportsGradient ? (g) => _setGradient(target, g) : null,
              onColorChanged: (c) {
                final n = ref.read(projectProvider.notifier);
                if (target == 'text') n.updateTextOverlay(widget.item.copyWith(textColor: c, clearTextGradient: true), recordUndo: false);
                if (target == 'shadow') n.updateTextOverlay(widget.item.copyWith(shadowColor: c), recordUndo: false);
                if (target == 'outline') n.updateTextOverlay(widget.item.copyWith(outlineColor: c), recordUndo: false);
                if (target == 'bg') n.updateTextOverlay(widget.item.copyWith(backgroundColor: c, clearBackgroundGradient: true), recordUndo: false);
                if (target == 'bgBorder') n.updateTextOverlay(widget.item.copyWith(backgroundBorderColor: c), recordUndo: false);
                if (target == 'glow') n.updateTextOverlay(widget.item.copyWith(glowColor: c), recordUndo: false);
                if (target == 'accent') n.updateTextOverlay(widget.item.copyWith(accentColor: c, clearAccentGradient: true), recordUndo: false);
                if (target == 'accentBg') n.updateTextOverlay(widget.item.copyWith(accentBackgroundColor: c, clearAccentBackgroundGradient: true), recordUndo: false);
                if (target == 'accentOutline') n.updateTextOverlay(widget.item.copyWith(accentOutlineColor: c), recordUndo: false);
                if (target == 'accentShadow') n.updateTextOverlay(widget.item.copyWith(accentShadowColor: c), recordUndo: false);
                if (target == 'span') {
                  setState(() { _spanColor = c; _spanGradient = null; });
                  _commitSpanDraft(recordUndo: false);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required Color accent,
    required List<Widget> children,
    Widget? trailing,
  }) {
    final isExpanded = _expandedSections.contains(title);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: isExpanded ? 10 : 8),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isExpanded
              ? accent.withValues(alpha: 0.45)
              : Theme.of(context).dividerColor.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() {
                      if (isExpanded) {
                        _expandedSections.remove(title);
                      } else {
                        _expandedSections.add(title);
                      }
                    }),
                    borderRadius: BorderRadius.circular(5),
                    child: Row(
                      children: [
                        Icon(icon, size: 13, color: accent),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ThemeGradientMask(role: 'secondaryText', child: Text(
                            title.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: isExpanded ? AppColors.textPrimary : AppColors.textSecondary,
                            ),
                          )),
                        ),
                        ThemeGradientMask(role: 'secondaryText', child: Icon(
                          isExpanded ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right,
                          size: 16,
                          color: isExpanded ? accent : AppColors.textSecondary,
                        )),
                      ],
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          if (isExpanded) ...[
            const SizedBox(height: 10),
            ...children,
          ],
        ],
      ),
    );
  }

  Widget _buildSwitchRow(
    String label,
    bool value,
    Color accent,
    ValueChanged<bool> onChanged, {
    bool subtle = false,
  }) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(5),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: ThemeGradientMask(role: 'text', child: Text(
                label,
                style: TextStyle(
                  fontSize: subtle ? 10.5 : 11,
                  fontWeight: subtle ? FontWeight.normal : FontWeight.w500,
                  color: subtle ? AppColors.textPrimary.withValues(alpha: 0.7) : AppColors.textPrimary,
                ),
              )),
            ),
            SizedBox(
              height: 24,
              child: Transform.scale(
                scale: 0.76,
                alignment: Alignment.centerRight,
                child: Switch(
                  value: value,
                  activeTrackColor: accent,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: onChanged,
                ),
              ),
            ),
          ],
        ),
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: ThemeGradientMask(role: 'text', child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary.withValues(alpha: 0.7)),
            )),
          ),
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
          SliderNumericInput(
            value: val,
            min: min,
            max: max,
            display: display,
            accent: accent,
            onChanged: onChanged,
            onChangeStart: onChangeStart,
            onChangeEnd: onChangeEnd,
          ),
        ],
      ),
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
        child: ThemeGradientMask(role: 'text', child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            fontStyle: italic ? FontStyle.italic : FontStyle.normal,
            color: active ? activeFg : AppColors.textPrimary.withValues(alpha: 0.7),
          ),
        )),
      ),
    );
  }

  void _updateTextTransform({
    double? positionX,
    double? positionY,
    double? rotation,
    double? scale,
    double? opacity,
  }) {
    final notifier = ref.read(projectProvider.notifier);
    final project = ref.read(projectProvider);
    final updates = <String, TextOverlayItem>{};
    final targets = _applyTransformToAll ? project.textOverlays : [widget.item];
    for (final target in targets) {
      updates[target.id] = target.copyWith(
        positionX: positionX,
        positionY: positionY,
        rotation: rotation,
        scale: scale,
        opacity: opacity,
      );
    }
    notifier.updateTextOverlaysById(updates, recordUndo: false);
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
        child: ThemeGradientMask(role: 'text', child: Icon(icon, size: 13, color: active ? activeFg : AppColors.textPrimary.withValues(alpha: 0.7))),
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
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(Icons.title, color: accent, size: 15),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ThemeGradientMask(role: 'text', child: Text(
                  'Text Inspector',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                )),
              ),
              IconButton(
                icon: ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 18, color: AppColors.errorRed)),
                tooltip: 'Delete text overlay',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  notifier.deleteTextOverlay(item.id);
                  ref.read(selectedTextOverlayIdProvider.notifier).state = null;
                },
              ),
            ],
          ),
        ),

        // 1. Content & Emojis
        _buildSection(
          title: 'Content & Emojis',
          icon: Icons.text_fields,
          accent: accent,
          children: [
            TextField(
              controller: TextEditingController(text: item.text)
                ..selection = TextSelection.collapsed(offset: item.text.length),
              style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(
                labelText: 'Text Content',
                labelStyle: TextStyle(color: AppColors.textPrimary.withValues(alpha: 0.7), fontSize: 11),
                filled: true,
                fillColor: Theme.of(context).cardColor,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              onChanged: (val) => notifier.updateTextOverlay(item.copyWith(text: val)),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      side: BorderSide(color: accent.withValues(alpha: 0.55)),
                    ),
                    icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.emoji_emotions_outlined, size: 13, color: accent)),
                    label: ThemeGradientMask(role: 'buttonText', child: Text('Add Emoji', style: TextStyle(fontSize: 10.5, color: accent))),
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
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      side: BorderSide(color: accent.withValues(alpha: 0.55)),
                    ),
                    icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.auto_awesome, size: 13, color: accent)),
                    label: ThemeGradientMask(role: 'buttonText', child: Text('Auto-Emoji', style: TextStyle(fontSize: 10.5, color: accent))),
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
            const SizedBox(height: 10),
            DropdownButtonFormField<EmojiScaleMode>(
              initialValue: item.emojiScaleMode,
              isExpanded: true,
              dropdownColor: Theme.of(context).cardColor,
              decoration: const InputDecoration(
                labelText: 'Emoji Size',
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              items: EmojiScaleMode.values
                  .map((m) => DropdownMenuItem(value: m, child: Text(m.label, style: const TextStyle(fontSize: 11))))
                  .toList(),
              onChanged: (m) {
                if (m != null) notifier.updateTextOverlay(item.copyWith(emojiScaleMode: m));
              },
            ),
            if (item.emojiScaleMode == EmojiScaleMode.custom) ...[
              const SizedBox(height: 8),
              _buildSliderRow(
                'Emoji Scale',
                item.emojiScale.clamp(0.5, 2.5),
                0.5,
                2.5,
                '${item.emojiScale.toStringAsFixed(2)}x',
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(emojiScale: v), recordUndo: false),
              ),
            ],
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  side: BorderSide(color: accent.withValues(alpha: 0.7)),
                ),
                icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.timer, size: 13, color: accent)),
                label: ThemeGradientMask(role: 'buttonText', child: Text('Match Active Image Duration', style: TextStyle(fontSize: 10.5, color: accent))),
                onPressed: _snapToCurrentImage,
              ),
            ),
          ],
        ),

        // Transform controls for the selected caption or every caption.
        _buildSection(
          title: 'Text / Caption Transform',
          icon: Icons.open_with,
          accent: accent,
          children: [
            if (totalCaptions > 1)
              Row(
                children: [
                  ThemeGradientMask(role: 'text', child: Text('Apply to', style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                  const Spacer(),
                  ChoiceChip(
                    label: const Text('This One', style: TextStyle(fontSize: 10)),
                    selected: !_applyTransformToAll,
                    selectedColor: accent,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _applyTransformToAll = false),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: Text('All ($totalCaptions)', style: const TextStyle(fontSize: 10)),
                    selected: _applyTransformToAll,
                    selectedColor: accent,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _applyTransformToAll = true),
                  ),
                ],
              ),
            _buildSliderRow(
              'Position X', item.positionX, -3.0, 3.0, item.positionX.toStringAsFixed(2), accent,
              (v) => _updateTextTransform(positionX: v),
              onChangeStart: (_) => notifier.recordSnapshot(),
            ),
            _buildSliderRow(
              'Position Y', item.positionY, -3.0, 3.0, item.positionY.toStringAsFixed(2), accent,
              (v) => _updateTextTransform(positionY: v),
              onChangeStart: (_) => notifier.recordSnapshot(),
            ),
            _buildSliderRow(
              'Rotation', (item.rotation * 180 / math.pi).clamp(-180.0, 180.0), -180.0, 180.0,
              '${(item.rotation * 180 / math.pi).round()}°', accent,
              (v) => _updateTextTransform(rotation: v * math.pi / 180.0),
              onChangeStart: (_) => notifier.recordSnapshot(),
            ),
            _buildSliderRow(
              'Scale', item.scale, 0.4, 2.5, '${(item.scale * 100).round()}%', accent,
              (v) => _updateTextTransform(scale: v),
              onChangeStart: (_) => notifier.recordSnapshot(),
            ),
            _buildSliderRow(
              'Opacity', item.opacity, 0.0, 1.0, '${(item.opacity * 100).round()}%', accent,
              (v) => _updateTextTransform(opacity: v),
              onChangeStart: (_) => notifier.recordSnapshot(),
            ),
          ],
        ),

        // 2. Typography & Layout
        _buildSection(
          title: 'Typography & Layout',
          icon: Icons.font_download_outlined,
          accent: accent,
          trailing: _copyPasteActions(item, 'Typography & Layout'),
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: FontLoaderService.presetFontFamilies.contains(item.fontFamily) ||
                            FontLoaderService.isFontLoaded(item.fontFamily)
                        ? item.fontFamily
                        : 'Roboto',
                    isExpanded: true,
                    dropdownColor: Theme.of(context).cardColor,
                    decoration: const InputDecoration(
                      labelText: 'Font',
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    items: [
                      ...FontLoaderService.presetFontFamilies.map(
                        (f) => DropdownMenuItem(value: f, child: Text(f, style: TextStyle(fontFamily: f, fontSize: 11))),
                      ),
                      if (item.fontFilePath != null)
                        DropdownMenuItem(
                          value: item.fontFamily,
                          child: Text('${item.fontFamily} (Custom)', style: TextStyle(fontSize: 11, color: accent)),
                        ),
                    ],
                    onChanged: (val) {
                      if (val != null) notifier.updateTextOverlay(item.copyWith(fontFamily: val));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    side: BorderSide(color: accent.withValues(alpha: 0.7)),
                  ),
                  icon: ThemeGradientMask(role: 'buttonText', child: Icon(Icons.file_upload, size: 13, color: accent)),
                  label: ThemeGradientMask(role: 'buttonText', child: Text('Import', style: TextStyle(fontSize: 10.5, color: accent))),
                  onPressed: () => _importCustomFont(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _buildStyleToggle(
                  'B',
                  item.isBold,
                  accent,
                  () => notifier.updateTextOverlay(
                    item.copyWith(isBold: !item.isBold, fontWeightValue: !item.isBold ? 700 : 400),
                  ),
                  bold: true,
                ),
                const SizedBox(width: 4),
                _buildStyleToggle(
                  'I',
                  item.isItalic,
                  accent,
                  () => notifier.updateTextOverlay(item.copyWith(isItalic: !item.isItalic)),
                  italic: true,
                ),
                const SizedBox(width: 4),
                _buildStyleToggle(
                  'AA',
                  item.isUppercase,
                  accent,
                  () => notifier.updateTextOverlay(item.copyWith(isUppercase: !item.isUppercase, isLowercase: false)),
                ),
                const SizedBox(width: 4),
                _buildStyleToggle(
                  'aa',
                  item.isLowercase,
                  accent,
                  () => notifier.updateTextOverlay(item.copyWith(isLowercase: !item.isLowercase, isUppercase: false)),
                ),
                const Spacer(),
                _buildAlignBtn(Icons.format_align_left, TextAlign.left, item, notifier, accent),
                const SizedBox(width: 4),
                _buildAlignBtn(Icons.format_align_center, TextAlign.center, item, notifier, accent),
                const SizedBox(width: 4),
                _buildAlignBtn(Icons.format_align_right, TextAlign.right, item, notifier, accent),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: const [300, 400, 500, 600, 700, 800, 900].contains(item.fontWeightValue)
                  ? item.fontWeightValue
                  : 700,
              isExpanded: true,
              dropdownColor: Theme.of(context).cardColor,
              decoration: const InputDecoration(
                labelText: 'Font Weight',
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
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
            if (totalCaptions > 1) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  ThemeGradientMask(role: 'text', child: Text('Size Scope', style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                  const Spacer(),
                  ChoiceChip(
                    label: const Text('This One', style: TextStyle(fontSize: 10)),
                    selected: !_applySizeToAll,
                    selectedColor: accent,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _applySizeToAll = false),
                  ),
                  const SizedBox(width: 6),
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
            const SizedBox(height: 8),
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
              'Text Opacity',
              item.textOpacity,
              0.0,
              1.0,
              '${(item.textOpacity * 100).round()}%',
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(textOpacity: v), recordUndo: false),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                ThemeGradientMask(role: 'text', child: Text('Layout', style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    alignment: WrapAlignment.end,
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
            const SizedBox(height: 6),
            if (item.layoutMode == CaptionLayoutMode.doubleLine)
              _buildSliderRow(
                'Line Gap',
                item.lineGap,
                0.0,
                32.0,
                '${item.lineGap.round()}px',
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(lineGap: v), recordUndo: false),
              ),
            _buildSliderRow(
              'Word Space',
              item.wordSpacing,
              0.0,
              32.0,
              '${item.wordSpacing.round()}px',
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(wordSpacing: v), recordUndo: false),
            ),
            _buildSliderRow(
              'Letter Space',
              item.letterSpacing,
              -2.0,
              16.0,
              '${item.letterSpacing.toStringAsFixed(1)}px',
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(letterSpacing: v), recordUndo: false),
            ),
            _buildSliderRow(
              'Line Height',
              item.lineHeight,
              0.8,
              2.5,
              '${item.lineHeight.toStringAsFixed(2)}x',
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(lineHeight: v), recordUndo: false),
            ),
          ],
        ),

        // 3. Caption Style & Action Word
        _buildSection(
          title: 'Caption Style & Action Word',
          icon: Icons.auto_awesome,
          accent: accent,
          trailing: _copyPasteActions(item, 'Caption Style & Action Word'),
          children: [
            _buildColorButton('text', 'Text Color', item.textColor, accent),
            const SizedBox(height: 10),
            DropdownButtonFormField<CaptionEffectMode>(
              initialValue: item.effectMode,
              isExpanded: true,
              dropdownColor: Theme.of(context).cardColor,
              decoration: const InputDecoration(
                labelText: 'Caption Style Effect',
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              items: CaptionEffectMode.values
                  .map((m) => DropdownMenuItem(value: m, child: Text(m.label, style: const TextStyle(fontSize: 11))))
                  .toList(),
              onChanged: (m) {
                if (m != null) notifier.updateTextOverlay(item.copyWith(effectMode: m));
              },
            ),
            if (item.effectMode != CaptionEffectMode.none) ...[
              const SizedBox(height: 10),
              _buildColorButton('accent', 'Highlight / Accent Color', item.accentColor, accent),
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: FontLoaderService.presetFontFamilies.contains(item.accentFontFamily)
                    ? item.accentFontFamily
                    : null,
                isExpanded: true,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(
                  labelText: 'Action Word Font',
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
              const SizedBox(height: 8),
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
                'Action Opac',
                item.accentOpacity,
                0.0,
                1.0,
                '${(item.accentOpacity * 100).round()}%',
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(accentOpacity: v), recordUndo: false),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<TextAnimationType>(
                initialValue: item.accentAnimationType,
                isExpanded: true,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(
                  labelText: 'Action Word Animation',
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                items: TextAnimationType.values
                    .map((a) => DropdownMenuItem(value: a, child: Text(a.name, style: const TextStyle(fontSize: 11))))
                    .toList(),
                onChanged: (a) {
                  if (a != null) notifier.updateTextOverlay(item.copyWith(accentAnimationType: a));
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<KeyframeEasing>(
                initialValue: item.accentEasing,
                isExpanded: true,
                dropdownColor: Theme.of(context).cardColor,
                decoration: const InputDecoration(
                  labelText: 'Action Word Interpolation',
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                items: KeyframeEasing.values
                    .map((e) => DropdownMenuItem(value: e, child: Text(e.label, style: const TextStyle(fontSize: 11))))
                    .toList(),
                onChanged: (e) {
                  if (e != null) notifier.updateTextOverlay(item.copyWith(accentEasing: e));
                },
              ),
              const SizedBox(height: 8),
              _buildSliderRow(
                'Action In',
                item.accentAnimInMs.toDouble(),
                40,
                800,
                '${item.accentAnimInMs}ms',
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(accentAnimInMs: v.round()), recordUndo: false),
              ),
              _buildSliderRow(
                'Action Out',
                item.accentAnimOutMs.toDouble(),
                40,
                800,
                '${item.accentAnimOutMs}ms',
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(accentAnimOutMs: v.round()), recordUndo: false),
              ),
              const SizedBox(height: 6),
              ThemeGradientMask(role: 'border', child: Divider(height: 12, color: Theme.of(context).dividerColor.withValues(alpha: 0.5))),
              _buildSwitchRow(
                'Action Word Background Only',
                item.accentHasBackground,
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(accentHasBackground: v)),
              ),
              if (item.accentHasBackground) ...[
                const SizedBox(height: 6),
                _buildColorButton('accentBg', 'Action Bg Color', item.accentBackgroundColor, accent),
                const SizedBox(height: 4),
                _buildSliderRow('Bg Opacity', item.accentBackgroundOpacity, 0.0, 1.0, '${(item.accentBackgroundOpacity * 100).round()}%', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentBackgroundOpacity: v), recordUndo: false)),
                _buildSliderRow('Bg Radius', item.accentBackgroundRadius, 0.0, 24.0, '${item.accentBackgroundRadius.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentBackgroundRadius: v), recordUndo: false)),
                _buildSliderRow('Bg Pad X', item.accentBackgroundPaddingX, 0.0, 32.0, '${item.accentBackgroundPaddingX.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentBackgroundPaddingX: v), recordUndo: false)),
                _buildSliderRow('Bg Pad Y', item.accentBackgroundPaddingY, 0.0, 20.0, '${item.accentBackgroundPaddingY.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentBackgroundPaddingY: v), recordUndo: false)),
              ],
              _buildSwitchRow(
                'Custom Action Stroke',
                item.accentOverrideOutline,
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(accentOverrideOutline: v)),
              ),
              if (item.accentOverrideOutline) ...[
                _buildSwitchRow(
                  'Enable Action Stroke',
                  item.accentHasOutline,
                  accent,
                  (v) => notifier.updateTextOverlay(item.copyWith(accentHasOutline: v)),
                  subtle: true,
                ),
                if (item.accentHasOutline) ...[
                  const SizedBox(height: 6),
                  _buildColorButton('accentOutline', 'Action Stroke Color', item.accentOutlineColor, accent),
                  const SizedBox(height: 4),
                  _buildSliderRow('Stroke W', item.accentOutlineWidth, 1.0, 12.0, '${item.accentOutlineWidth.toStringAsFixed(1)}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentOutlineWidth: v), recordUndo: false)),
                ],
              ],
              _buildSwitchRow(
                'Custom Action Shadow',
                item.accentOverrideShadow,
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(accentOverrideShadow: v)),
              ),
              if (item.accentOverrideShadow) ...[
                _buildSwitchRow(
                  'Enable Action Shadow',
                  item.accentHasShadow,
                  accent,
                  (v) => notifier.updateTextOverlay(item.copyWith(accentHasShadow: v)),
                  subtle: true,
                ),
                if (item.accentHasShadow) ...[
                  const SizedBox(height: 6),
                  _buildColorButton('accentShadow', 'Action Shadow Color', item.accentShadowColor, accent),
                  const SizedBox(height: 4),
                  _buildSliderRow('Shadow Blur', item.accentShadowBlur, 0.0, 24.0, '${item.accentShadowBlur.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentShadowBlur: v), recordUndo: false)),
                  _buildSliderRow('Shadow X', item.accentShadowOffsetX, -20.0, 20.0, '${item.accentShadowOffsetX.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentShadowOffsetX: v), recordUndo: false)),
                  _buildSliderRow('Shadow Y', item.accentShadowOffsetY, -20.0, 20.0, '${item.accentShadowOffsetY.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(accentShadowOffsetY: v), recordUndo: false)),
                ],
              ],
            ],
          ],
        ),

        // 4. Word / Letter Span Overrides
        if (item.text.isNotEmpty) _buildSpanStyleSection(item, notifier, accent),

        // 5. Background & Effects
        _buildSection(
          title: 'Background & Effects',
          icon: Icons.layers_outlined,
          accent: accent,
          trailing: _copyPasteActions(item, 'Background & Effects'),
          children: [
            _buildSwitchRow(
              'Text Background',
              item.hasBackground,
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(hasBackground: v)),
            ),
            if (item.hasBackground) ...[
              const SizedBox(height: 6),
              _buildColorButton('bg', 'Bg Color', item.backgroundColor, accent),
              const SizedBox(height: 4),
              _buildSliderRow('Bg Opacity', item.backgroundOpacity, 0.05, 1.0, '${(item.backgroundOpacity * 100).round()}%', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundOpacity: v), recordUndo: false)),
              _buildSliderRow('Radius', item.backgroundRadius, 0.0, 48.0, '${item.backgroundRadius.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundRadius: v), recordUndo: false)),
              _buildSliderRow('Pad X', item.backgroundPaddingX, 0.0, 60.0, '${item.backgroundPaddingX.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundPaddingX: v), recordUndo: false)),
              _buildSliderRow('Pad Y', item.backgroundPaddingY, 0.0, 60.0, '${item.backgroundPaddingY.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundPaddingY: v), recordUndo: false)),
              _buildSwitchRow(
                'Background Border',
                item.hasBackgroundBorder,
                accent,
                (v) => notifier.updateTextOverlay(item.copyWith(hasBackgroundBorder: v)),
                subtle: true,
              ),
              if (item.hasBackgroundBorder) ...[
                const SizedBox(height: 6),
                _buildColorButton('bgBorder', 'Border Color', item.backgroundBorderColor, accent),
                const SizedBox(height: 4),
                _buildSliderRow('Border W', item.backgroundBorderWidth, 0.5, 6.0, '${item.backgroundBorderWidth.toStringAsFixed(1)}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(backgroundBorderWidth: v), recordUndo: false)),
              ],
              if (totalCaptions > 1) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _applyBackgroundToAll(item),
                    icon: const Icon(Icons.copy_all, size: 14),
                    label: Text('Apply to All ($totalCaptions)'),
                  ),
                ),
              ],
            ],
            _buildSwitchRow(
              'Neon / Text Glow',
              item.hasGlow,
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(hasGlow: v)),
            ),
            if (item.hasGlow) ...[
              const SizedBox(height: 6),
              _buildColorButton('glow', 'Glow Color', item.glowColor, accent),
              const SizedBox(height: 4),
              _buildSliderRow('Glow Blur', item.glowBlur, 2.0, 32.0, '${item.glowBlur.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(glowBlur: v), recordUndo: false)),
            ],
            _buildSwitchRow(
              'Drop Shadow',
              item.hasShadow,
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(hasShadow: v)),
            ),
            if (item.hasShadow) ...[
              const SizedBox(height: 6),
              _buildColorButton('shadow', 'Shadow Color', item.shadowColor, accent),
              const SizedBox(height: 4),
              _buildSliderRow('Blur', item.shadowBlur, 0.0, 20.0, '${item.shadowBlur.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(shadowBlur: v), recordUndo: false)),
              _buildSliderRow('Offset X', item.shadowOffsetX, -20.0, 20.0, '${item.shadowOffsetX.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(shadowOffsetX: v), recordUndo: false)),
              _buildSliderRow('Offset Y', item.shadowOffsetY, -20.0, 20.0, '${item.shadowOffsetY.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(shadowOffsetY: v), recordUndo: false)),
            ],
            _buildSwitchRow(
              'Outline Stroke',
              item.hasOutline,
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(hasOutline: v)),
            ),
            if (item.hasOutline) ...[
              const SizedBox(height: 6),
              _buildColorButton('outline', 'Outline Color', item.outlineColor, accent),
              const SizedBox(height: 4),
              _buildSliderRow('Width', item.outlineWidth, 1.0, 12.0, '${item.outlineWidth.round()}px', accent, (v) => notifier.updateTextOverlay(item.copyWith(outlineWidth: v), recordUndo: false)),
            ],
          ],
        ),

        // 6. Animation & Timing
        _buildSection(
          title: 'Animation & Timing',
          icon: Icons.animation,
          accent: accent,
          trailing: _copyPasteActions(item, 'Animation & Timing'),
          children: [
            DropdownButtonFormField<TextAnimationType>(
              initialValue: item.animationType,
              isExpanded: true,
              dropdownColor: Theme.of(context).cardColor,
              decoration: const InputDecoration(
                labelText: 'Animation Effect',
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              items: TextAnimationType.values
                  .map((a) => DropdownMenuItem(value: a, child: Text(a.name, style: const TextStyle(fontSize: 11))))
                  .toList(),
              onChanged: (val) {
                if (val != null) notifier.updateTextOverlay(item.copyWith(animationType: val));
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<KeyframeEasing>(
              initialValue: item.easing,
              isExpanded: true,
              dropdownColor: Theme.of(context).cardColor,
              decoration: const InputDecoration(
                labelText: 'Interpolation',
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              items: KeyframeEasing.values
                  .map((e) => DropdownMenuItem(value: e, child: Text(e.label, style: const TextStyle(fontSize: 11))))
                  .toList(),
              onChanged: (val) {
                if (val != null) notifier.updateTextOverlay(item.copyWith(easing: val));
              },
            ),
            const SizedBox(height: 8),
            _buildSliderRow(
              'Duration In',
              item.animationDurationMs.toDouble(),
              100,
              2000,
              '${(item.animationDurationMs / 1000).toStringAsFixed(2)}s',
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(animationDurationMs: v.round()), recordUndo: false),
            ),
            _buildSliderRow(
              'Duration Out',
              item.animationOutDurationMs.toDouble(),
              100,
              2000,
              '${(item.animationOutDurationMs / 1000).toStringAsFixed(2)}s',
              accent,
              (v) => notifier.updateTextOverlay(item.copyWith(animationOutDurationMs: v.round()), recordUndo: false),
            ),
          ],
        ),
      ],
    );
  }

  void _commitSpanDraft({bool recordUndo = false}) {
    final current = ref.read(projectProvider).textOverlays.where((e) => e.id == widget.item.id).firstOrNull ?? widget.item;
    if (current.text.isEmpty) return;
    final start = _spanStart.clamp(0, current.text.length - 1);
    final end = _spanEnd.clamp(start + 1, current.text.length);
    final updated = [
      ...current.spanStyles.where((s) => !(s.start == start && s.end == end)),
      TextSpanStyleOverride(
        start: start,
        end: end,
        fontFamily: _spanFont,
        fontSize: _spanSize,
        fontWeightValue: _spanBold ? 800 : null,
        isItalic: _spanItalic ? true : null,
        textColor: _spanColor,
        textGradient: _spanGradient,
      ),
    ];
    ref.read(projectProvider.notifier).updateTextOverlay(current.copyWith(spanStyles: updated), recordUndo: recordUndo);
  }

  void _loadSpanDraft(TextOverlayItem item, int start, int end) {
    final existing = item.spanStyles.where((s) => s.start == start && s.end == end).firstOrNull;
    _spanFont = existing?.fontFamily;
    _spanSize = existing?.fontSize;
    _spanBold = existing?.fontWeightValue != null && existing!.fontWeightValue! >= 600;
    _spanItalic = existing?.isItalic ?? false;
    _spanColor = existing?.textColor;
    _spanGradient = existing?.textGradient;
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
      AppColors.textPrimary,
    ];

    return _buildSection(
      title: 'Word / Letter Overrides',
      icon: Icons.format_color_text,
      accent: accent,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _copyPasteActions(item, 'Word / Letter Overrides'),
          if (item.spanStyles.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 20),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => notifier.updateTextOverlay(item.copyWith(spanStyles: const [])),
              child: ThemeGradientMask(role: 'error', child: Text('Clear', style: TextStyle(fontSize: 10, color: AppColors.errorRed))),
            ),
        ],
      ),
      children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: wordMatches.map((m) {
              final isMatch = safeStart == m.start && safeEnd == m.end;
              return InkWell(
                onTap: () => setState(() {
                  _spanStart = m.start;
                  _spanEnd = m.end;
                  _loadSpanDraft(item, m.start, m.end);
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isMatch ? accent.withValues(alpha: 0.25) : Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: isMatch ? accent : AppColors.textPrimary.withValues(alpha: 0.12)),
                  ),
                  child: ThemeGradientMask(role: 'text', child: Text(m.group(0)!, style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary))),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              ThemeGradientMask(role: 'text', child: Text('Chars $safeStart..$safeEnd: ', style: TextStyle(fontSize: 10, color: AppColors.textPrimary.withValues(alpha: 0.7)))),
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
                _loadSpanDraft(item, s, e);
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
            onChanged: (f) { setState(() => _spanFont = f); _commitSpanDraft(recordUndo: false); },
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              ...quickColors.map((c) {
                final sel = _spanColor?.toARGB32() == c.toARGB32();
                return Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: InkWell(
                    onTap: () { setState(() { _spanColor = sel ? null : c; _spanGradient = null; }); _commitSpanDraft(recordUndo: false); },
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(color: sel ? accent : AppColors.textPrimary.withValues(alpha: 0.24), width: sel ? 2 : 1),
                      ),
                    ),
                  ),
                );
              }),
              const Spacer(),
              _buildStyleToggle('B', _spanBold, accent, () { setState(() => _spanBold = !_spanBold); _commitSpanDraft(recordUndo: false); }, bold: true),
              const SizedBox(width: 4),
              _buildStyleToggle('I', _spanItalic, accent, () { setState(() => _spanItalic = !_spanItalic); _commitSpanDraft(recordUndo: false); }, italic: true),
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
            (v) { setState(() => _spanSize = v); _commitSpanDraft(recordUndo: false); },
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: accent.computeLuminance() > 0.5 ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.check, size: 14)),
              label: ThemeGradientMask(role: 'buttonText', child: Text('Apply to "$selectedSnippet"', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
              onPressed: () => _commitSpanDraft(recordUndo: true),
            ),
          ),
        ],
    );
  }
}
