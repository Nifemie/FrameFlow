import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../timestamps/services/csv_service.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class ImportTimestampDialog extends StatefulWidget {
  final int imageCount;
  final List<String> initialTimestamps;

  const ImportTimestampDialog({
    super.key,
    required this.imageCount,
    required this.initialTimestamps,
  });

  @override
  State<ImportTimestampDialog> createState() => _ImportTimestampDialogState();
}

class _ImportTimestampDialogState extends State<ImportTimestampDialog> {
  late final TextEditingController _controller;
  List<String> _parsed = [];

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTimestamps.join('\n'));
    _parsed = List.from(widget.initialTimestamps);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String val) {
    setState(() => _parsed = CsvService.parseTimestampsFromText(val));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Row(
        children: [
          ThemeGradientMask(role: 'button', child: Icon(Icons.timer, color: Theme.of(context).colorScheme.primary, size: 20)),
          const SizedBox(width: 8),
          ThemeGradientMask(role: 'text', child: Text('Paste Folder Timestamps', style: TextStyle(fontSize: 15, color: AppColors.textPrimary, fontWeight: FontWeight.bold))),
          const Spacer(),
          ThemeGradientMask(role: 'success', child: Text('${_parsed.length}/${widget.imageCount} set', style: TextStyle(fontSize: 11, color: AppColors.exportGreen))),
        ],
      ),
      content: SizedBox(
        width: 360,
        height: 260,
        child: Column(
          children: [
            ThemeGradientMask(role: 'secondaryText', child: Text('Paste timestamps or ranges for blank gaps (e.g. 00:04, 00:10 - 00:15):', style: TextStyle(fontSize: 11, color: AppColors.textSecondary))),
            const SizedBox(height: 8),
            Expanded(
              child: TextField(
                controller: _controller,
                maxLines: null,
                expands: true,
                style: TextStyle(fontSize: 12, fontFamily: 'monospace', color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: '00:03\n00:04\n00:10 - 00:15 (blank gap before)\n00:19...',
                  hintStyle: TextStyle(color: AppColors.textMuted),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                ),
                onChanged: _onChanged,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
        if (_parsed.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.of(context).pop(<String>[]),
            child: ThemeGradientMask(role: 'error', child: Text('Clear', style: TextStyle(color: AppColors.errorRed))),
          ),
        ElevatedButton(
          style: AppTheme.withRoleGradient(
            ElevatedButton.styleFrom(backgroundColor: AppColors.clipBlue, foregroundColor: AppColors.on(AppColors.clipBlue)),
            AppColors.current,
            'clip',
          ),
          onPressed: () => Navigator.of(context).pop(_parsed),
          child: ThemeGradientMask(role: 'text', child: Text('Apply ${_parsed.length} Timestamps')),
        ),
      ],
    );
  }
}
