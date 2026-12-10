import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/animation_preset.dart';
import '../../../models/asset_animation.dart';
import '../../../models/asset_transform.dart';
import '../../../models/image_item.dart';
import '../../../models/keyframe_item.dart';
import '../../../providers/project_provider.dart';
import '../../../services/animation_library.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class AssetAnimationEditor extends ConsumerWidget {
  final ImageItem item;
  const AssetAnimationEditor({super.key, required this.item});

  void _updateT(WidgetRef ref, AssetTransform newT) => ref.read(projectProvider.notifier).updateImageTransform(item.id, newT, recordUndo: true);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = item.transform;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ThemeGradientMask(role: 'mutedText', child: Text('TRANSFORM & MOTION', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textMuted, letterSpacing: 0.5))),
            TextButton(onPressed: () => _updateT(ref, AssetTransform.identity), child: ThemeGradientMask(role: 'button', child: Text('Reset', style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.primary)))),
          ],
        ),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: _buildNumField('Pos X', (t.positionX * 100).round(), (v) => _updateT(ref, t.copyWith(positionX: v / 100.0)), minVal: -300, maxVal: 300)),
          const SizedBox(width: 8),
          Expanded(child: _buildNumField('Pos Y', (t.positionY * 100).round(), (v) => _updateT(ref, t.copyWith(positionY: v / 100.0)), minVal: -300, maxVal: 300)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: _buildNumField('Scale %', (t.scaleX * 100).round(), (v) => _updateT(ref, t.copyWith(scaleX: v / 100.0, scaleY: v / 100.0)), minVal: 5, maxVal: 500)),
          const SizedBox(width: 8),
          Expanded(child: _buildNumField('Rot °', (t.rotation * 180 / pi).round(), (v) => _updateT(ref, t.copyWith(rotation: v * pi / 180)), minVal: -360, maxVal: 360)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          ThemeGradientMask(role: 'mutedText', child: Text('Opacity', style: TextStyle(fontSize: 10, color: AppColors.textMuted))),
          Expanded(child: ArrowStepSlider(value: t.opacity, min: 0.0, max: 1.0, activeColor: Theme.of(context).colorScheme.primary, onChanged: (v) => _updateT(ref, t.copyWith(opacity: v)))),
          ThemeGradientMask(role: 'text', child: Text('${(t.opacity * 100).round()}%', style: TextStyle(fontSize: 10, color: AppColors.textPrimary))),
        ]),
        const SizedBox(height: 8),
        ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            ThemeGradientMask(role: 'mutedText', child: Text('ANIMATIONS (${item.animations.length})', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.textMuted, letterSpacing: 0.5))),
            PopupMenuButton<AnimationPreset>(
              tooltip: 'Add Animation', icon: ThemeGradientMask(role: 'button', child: Icon(Icons.add_circle_outline, size: 16, color: Theme.of(context).colorScheme.primary)),
              padding: EdgeInsets.zero, color: AppColors.cardSurface,
              onSelected: (p) => ref.read(projectProvider.notifier).addImageAnimation(item.id, p.toAssetAnimation()),
              itemBuilder: (_) => AnimationLibrary.presets.map((p) => PopupMenuItem(value: p, child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(p.icon, size: 14, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text(p.name, style: TextStyle(fontSize: 11, color: AppColors.textPrimary)))]))).toList(),
            ),
          ],
        ),
        if (item.animations.isEmpty)
          Padding(padding: EdgeInsets.symmetric(vertical: 8), child: ThemeGradientMask(role: 'mutedText', child: Text('No animation applied. Use + or Randomise.', style: TextStyle(fontSize: 10, color: AppColors.textMuted, fontStyle: FontStyle.italic))))
        else
          ...item.animations.map((a) => _buildAnimationRow(ref, a)),
      ],
    );
  }

  Widget _buildAnimationRow(WidgetRef ref, AssetAnimation a) {
    final preset = AnimationLibrary.findById(a.presetId);
    final name = preset?.name ?? a.presetId;
    return Builder(
      builder: (context) => Container(
        margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, borderRadius: BorderRadius.circular(4), border: Border.all(color: Theme.of(context).dividerColor)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            ThemeGradientMask(role: 'button', child: Icon(preset?.icon ?? Icons.movie_filter, size: 14, color: Theme.of(context).colorScheme.primary)),
            const SizedBox(width: 6),
            Expanded(child: ThemeGradientMask(role: 'text', child: Text(name, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary)))),
            IconButton(iconSize: 14, padding: EdgeInsets.zero, constraints: const BoxConstraints(), icon: ThemeGradientMask(role: 'mutedText', child: Icon(a.isLocked ? Icons.lock : Icons.lock_open, color: a.isLocked ? AppColors.warningYellow : AppColors.textMuted)), onPressed: () => ref.read(projectProvider.notifier).updateImageAnimation(item.id, a.copyWith(isLocked: !a.isLocked))),
            const SizedBox(width: 6),
            IconButton(iconSize: 14, padding: EdgeInsets.zero, constraints: const BoxConstraints(), icon: ThemeGradientMask(role: 'error', child: Icon(Icons.close, color: AppColors.errorRed)), onPressed: () => ref.read(projectProvider.notifier).removeImageAnimation(item.id, a.id)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            _phaseChip(ref, a, isExit: false, label: 'IN'),
            const SizedBox(width: 4),
            _phaseChip(ref, a, isExit: true, label: 'OUT'),
            const Spacer(),
            _dirIcon(ref, a, 'left', Icons.arrow_back),
            _dirIcon(ref, a, 'right', Icons.arrow_forward),
            _dirIcon(ref, a, 'top', Icons.arrow_upward),
            _dirIcon(ref, a, 'bottom', Icons.arrow_downward),
            _dirIcon(ref, a, 'center', Icons.filter_center_focus),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            ThemeGradientMask(role: 'mutedText', child: Text('${a.durationMs}ms', style: TextStyle(fontSize: 9.5, color: AppColors.textMuted))),
            Expanded(child: ArrowStepSlider(value: a.durationMs.toDouble().clamp(100.0, 3000.0), min: 100.0, max: 3000.0, divisions: 29, activeColor: Theme.of(context).colorScheme.primary, onChanged: (v) => ref.read(projectProvider.notifier).updateImageAnimation(item.id, a.copyWith(durationMs: v.round())))),
          ]),
          const SizedBox(height: 2),
          Builder(
            builder: (context) => DropdownButtonFormField<KeyframeEasing>(
              initialValue: a.easing,
              isDense: true,
              dropdownColor: Theme.of(context).cardColor,
              decoration: InputDecoration(
                labelText: 'Interpolation',
                labelStyle: TextStyle(fontSize: 10, color: AppColors.textMuted),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                border: OutlineInputBorder(),
              ),
              items: KeyframeEasing.values
                  .map((e) => DropdownMenuItem(value: e, child: ThemeGradientMask(role: 'text', child: Text(e.label, style: TextStyle(fontSize: 11, color: AppColors.textPrimary)))))
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  ref.read(projectProvider.notifier).updateImageAnimation(item.id, a.copyWith(easing: val));
                }
              },
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _phaseChip(WidgetRef ref, AssetAnimation a, {required bool isExit, required String label}) {
    final active = isExit ? a.isExit : a.isEntrance;
    return InkWell(
      onTap: () {
        final next = isExit
            ? a.copyWith(isExit: !a.isExit)
            : a.copyWith(isEntrance: !a.isEntrance);
        ref.read(projectProvider.notifier).updateImageAnimation(item.id, next);
      },
      child: Builder(
        builder: (context) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: active ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor, borderRadius: BorderRadius.circular(3)),
          child: ThemeGradientMask(role: 'mutedText', child: Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: active ? AppColors.textPrimary : AppColors.textMuted))),
        ),
      ),
    );
  }

  Widget _dirIcon(WidgetRef ref, AssetAnimation a, String dir, IconData icon) {
    final active = a.direction == dir;
    return InkWell(
      onTap: () => ref.read(projectProvider.notifier).updateImageAnimation(item.id, a.copyWith(direction: dir)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Builder(
          builder: (context) => ThemeGradientMask(role: 'mutedText', child: Icon(icon, size: 14, color: active ? Theme.of(context).colorScheme.primary : AppColors.textMuted)),
        ),
      ),
    );
  }

  Widget _buildNumField(
    String label,
    int value,
    ValueChanged<int> onChanged, {
    int minVal = -1000,
    int maxVal = 1000,
  }) {
    return _EditableNumField(
      label: label,
      value: value,
      minVal: minVal,
      maxVal: maxVal,
      onChanged: onChanged,
    );
  }
}

class _EditableNumField extends StatefulWidget {
  final String label;
  final int value;
  final int minVal;
  final int maxVal;
  final ValueChanged<int> onChanged;

  const _EditableNumField({
    required this.label,
    required this.value,
    required this.minVal,
    required this.maxVal,
    required this.onChanged,
  });

  @override
  State<_EditableNumField> createState() => _EditableNumFieldState();
}

class _EditableNumFieldState extends State<_EditableNumField> {
  late TextEditingController _ctrl;
  late FocusNode _focus;
  double _scrubAccum = 0.0;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.value}');
    _focus = FocusNode()
      ..addListener(() {
        if (!_focus.hasFocus) _commit();
      });
  }

  @override
  void didUpdateWidget(covariant _EditableNumField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focus.hasFocus) {
      _ctrl.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final parsed = int.tryParse(_ctrl.text.trim());
    if (parsed == null) {
      _ctrl.text = '${widget.value}';
      return;
    }
    final clamped = parsed.clamp(widget.minVal, widget.maxVal);
    _ctrl.text = '$clamped';
    if (clamped != widget.value) {
      widget.onChanged(clamped);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _focus.hasFocus ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.resizeLeftRight,
            child: GestureDetector(
              onHorizontalDragStart: (_) => _scrubAccum = widget.value.toDouble(),
              onHorizontalDragUpdate: (d) {
                _scrubAccum = (_scrubAccum + d.delta.dx * 0.6).clamp(
                  widget.minVal.toDouble(),
                  widget.maxVal.toDouble(),
                );
                final next = _scrubAccum.round();
                if (next != widget.value) {
                  _ctrl.text = '$next';
                  widget.onChanged(next);
                }
              },
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ThemeGradientMask(role: 'mutedText', child: Text(
                  widget.label,
                  style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                )),
              ),
            ),
          ),
          Expanded(
            child: ArrowStepWrapper(
              controller: _ctrl,
              minValue: widget.minVal.toDouble(),
              maxValue: widget.maxVal.toDouble(),
              onStepApplied: (_) => _commit(),
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                textAlign: TextAlign.right,
                keyboardType: const TextInputType.numberWithOptions(signed: true),
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                ),
                onSubmitted: (_) => _commit(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
