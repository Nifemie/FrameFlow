import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/image_item.dart';
import '../../../providers/project_provider.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class TimestampEditor extends StatefulWidget {
  final ImageItem item;
  final bool isLastImage;
  final bool hasVoiceOver;

  const TimestampEditor({
    super.key,
    required this.item,
    required this.isLastImage,
    required this.hasVoiceOver,
  });

  @override
  State<TimestampEditor> createState() => _TimestampEditorState();
}

class _TimestampEditorState extends State<TimestampEditor> {
  late TextEditingController _startCtrl;
  late TextEditingController _endCtrl;

  @override
  void initState() {
    super.initState();
    _startCtrl = TextEditingController(
      text: widget.item.userStartTimestampInput ?? TimeParser.formatStandard(widget.item.startMs),
    );
    _endCtrl = TextEditingController(
      text: widget.item.userEndTimestampInput ?? TimeParser.formatStandard(widget.item.endMs),
    );
  }

  @override
  void didUpdateWidget(covariant TimestampEditor old) {
    super.didUpdateWidget(old);
    if (old.item.id != widget.item.id ||
        old.item.userStartTimestampInput != widget.item.userStartTimestampInput) {
      _startCtrl.text = widget.item.userStartTimestampInput ??
          TimeParser.formatStandard(widget.item.startMs);
    }
    if (old.item.id != widget.item.id ||
        old.item.userEndTimestampInput != widget.item.userEndTimestampInput) {
      _endCtrl.text = widget.item.userEndTimestampInput ??
          TimeParser.formatStandard(widget.item.endMs);
    }
  }

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  Widget _buildField(String label, TextEditingController ctrl, ValueChanged<String> onSubmit) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ThemeGradientMask(role: 'text', child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textPrimary))),
        const SizedBox(height: 4),
        ArrowStepWrapper(
          controller: ctrl,
          isTimestamp: true,
          onStepApplied: (val) => onSubmit(val.trim()),
          child: TextField(
            controller: ctrl,
            style: TextStyle(fontFamily: 'Consolas', fontSize: 12, color: AppColors.textPrimary),
            decoration: InputDecoration(
              filled: true,
              fillColor: Theme.of(context).scaffoldBackgroundColor,
              hintText: '00:00',
              hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 11),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: Theme.of(context).dividerColor)),
              suffixIcon: IconButton(
                icon: ThemeGradientMask(role: 'button', child: Icon(Icons.check, size: 14, color: Theme.of(context).colorScheme.primary)),
                onPressed: () => onSubmit(ctrl.text.trim()),
              ),
            ),
            onSubmitted: (val) => onSubmit(val.trim()),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final notifier = ref.read(projectProvider.notifier);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildField('Start Time (Gap)', _startCtrl, (v) => notifier.updateStartTimestamp(widget.item.id, v)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildField('End Time', _endCtrl, (v) => notifier.updateTimestamp(widget.item.id, v)),
                ),
              ],
            ),
            if (widget.isLastImage && widget.hasVoiceOver)
              Padding(
                padding: EdgeInsets.only(top: 6),
                child: ThemeGradientMask(role: 'button', child: Text('⚡ Auto-extends to voice-over duration', style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.primary))),
              ),
            if (widget.item.validationError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    ThemeGradientMask(role: 'error', child: Icon(Icons.warning_amber_rounded, size: 14, color: AppColors.errorRed)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: ThemeGradientMask(role: 'error', child: Text(widget.item.validationError!, style: TextStyle(fontSize: 10, color: AppColors.errorRed))),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
