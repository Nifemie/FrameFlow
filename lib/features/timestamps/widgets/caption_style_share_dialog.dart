import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../services/caption_presets_library.dart';
import 'speech_to_text_dialog.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

/// Shows a dialog to copy a shareable caption style code or export a `.ffstyle` file.
Future<void> showShareCaptionStyleDialog(
  BuildContext context,
  CaptionPreset preset,
) async {
  final shareCode = preset.toShareCode();
  final safeName = preset.name
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final fileName = '${safeName.isEmpty ? 'caption_style' : safeName}.ffstyle';

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      final primary = Theme.of(ctx).colorScheme.primary;
      return AlertDialog(
        backgroundColor: Theme.of(ctx).cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        title: Row(
          children: [
            Icon(Icons.ios_share, size: 18, color: primary),
            const SizedBox(width: 8),
            Expanded(
              child: ThemeGradientMask(role: 'text', child: Text(
                'Share Caption Style · ${preset.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              )),
            ),
          ],
        ),
        content: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedCaptionPreview(preset: preset, borderColor: primary),
              const SizedBox(height: 10),
              ThemeGradientMask(role: 'secondaryText', child: Text(
                'Share this code with another FrameFlow user, or export a .ffstyle file they can import.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              )),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 96),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.textPrimary.withValues(alpha: 0.12)),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    shareCode,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: AppColors.textPrimary.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: ThemeGradientMask(role: 'text', child: const Text('Close')),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: primary,
              side: BorderSide(color: primary.withValues(alpha: 0.6)),
            ),
            icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.file_download_outlined, size: 16)),
            label: ThemeGradientMask(role: 'buttonText', child: const Text('Export .ffstyle File')),
            onPressed: () async {
              final savePath = await FilePicker.platform.saveFile(
                dialogTitle: 'Export Caption Style',
                fileName: fileName,
                type: FileType.custom,
                allowedExtensions: ['ffstyle', 'json'],
              );
              if (savePath == null) return;
              final normalizedPath = savePath.toLowerCase().endsWith('.ffstyle') ||
                      savePath.toLowerCase().endsWith('.json')
                  ? savePath
                  : '$savePath.ffstyle';
              await File(normalizedPath).writeAsString(preset.toShareFileJson());
              if (!ctx.mounted) return;
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Exported "${preset.name}" to $normalizedPath'))),
              );
            },
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: primary,
              foregroundColor: AppColors.on(primary),
            ),
            icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.copy, size: 15)),
            label: ThemeGradientMask(role: 'buttonText', child: const Text('Copy Share Code')),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: shareCode));
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Copied share code for "${preset.name}"'))),
              );
            },
          ),
        ],
      );
    },
  );
}

/// Shows a dialog to import a shared caption style from a share code or `.ffstyle` file.
Future<CaptionPreset?> showImportCaptionStyleDialog(BuildContext context) async {
  final codeCtrl = TextEditingController();
  final nameCtrl = TextEditingController();
  CaptionPreset? parsedPreview;
  String? errorText;

  void parseInput(StateSetter setDialogState) {
    final raw = codeCtrl.text.trim();
    if (raw.isEmpty) {
      setDialogState(() {
        parsedPreview = null;
        errorText = null;
      });
      return;
    }
    try {
      final overrideName = nameCtrl.text.trim().isEmpty ? null : nameCtrl.text.trim();
      final preset = CaptionPreset.fromShareInput(raw, overrideName: overrideName);
      setDialogState(() {
        parsedPreview = preset;
        errorText = null;
        if (nameCtrl.text.trim().isEmpty) {
          nameCtrl.text = preset.name;
        }
      });
    } catch (e) {
      setDialogState(() {
        parsedPreview = null;
        errorText = e is FormatException ? e.message : 'Invalid caption style data.';
      });
    }
  }

  final result = await showDialog<CaptionPreset>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final primary = Theme.of(ctx).colorScheme.primary;
        return AlertDialog(
          backgroundColor: Theme.of(ctx).cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          title: Row(
            children: [
              Icon(Icons.download_for_offline_outlined, size: 18, color: primary),
              const SizedBox(width: 8),
              Expanded(
                child: ThemeGradientMask(role: 'text', child: Text(
                  'Import Shared Caption Style',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                )),
              ),
            ],
          ),
          content: SizedBox(
            width: 540,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ThemeGradientMask(role: 'secondaryText', child: Text(
                        'Paste a FrameFlow share code (FFSTYLE1:...) or load a .ffstyle file.',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      )),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primary,
                        side: BorderSide(color: primary.withValues(alpha: 0.6)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                      icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.folder_open, size: 15)),
                      label: ThemeGradientMask(role: 'buttonText', child: const Text('Open .ffstyle', style: TextStyle(fontSize: 11))),
                      onPressed: () async {
                        final picked = await FilePicker.platform.pickFiles(
                          dialogTitle: 'Import Caption Style (.ffstyle)',
                          type: FileType.custom,
                          allowedExtensions: ['ffstyle', 'json'],
                        );
                        final path = picked?.files.single.path;
                        if (path == null) return;
                        final content = await File(path).readAsString();
                        codeCtrl.text = content;
                        nameCtrl.clear();
                        parseInput(setDialogState);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: codeCtrl,
                  minLines: 3,
                  maxLines: 5,
                  onChanged: (_) => parseInput(setDialogState),
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Paste FFSTYLE1:... share code or JSON here',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  onChanged: (_) {
                    if (codeCtrl.text.trim().isNotEmpty) {
                      parseInput(setDialogState);
                    }
                  },
                  style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Style Name (optional)',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                if (parsedPreview != null) ...[
                  const SizedBox(height: 10),
                  AnimatedCaptionPreview(
                    preset: parsedPreview!,
                    borderColor: primary,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: ThemeGradientMask(role: 'text', child: const Text('Cancel')),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: AppColors.on(primary),
              ),
              icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.save_alt, size: 15)),
              label: ThemeGradientMask(role: 'buttonText', child: const Text('Import & Save')),
              onPressed: parsedPreview == null
                  ? null
                  : () async {
                      final imported = await CaptionPresetsLibrary.importSharedPreset(
                        codeCtrl.text,
                        overrideName: nameCtrl.text.trim().isEmpty ? null : nameCtrl.text.trim(),
                      );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx, imported);
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: ThemeGradientMask(role: 'text', child: Text('Imported caption style "${imported.name}" to Saved Custom')),
                        ),
                      );
                    },
            ),
          ],
        );
      },
    ),
  );

  codeCtrl.dispose();
  nameCtrl.dispose();
  return result;
}
