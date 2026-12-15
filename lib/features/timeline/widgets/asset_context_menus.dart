import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../core/widgets/arrow_step_wrapper.dart';
import '../../../models/audio_clip_item.dart';
import '../../../models/image_item.dart';
import '../../../models/text_overlay_item.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/asset_bin_provider.dart';
import '../../../providers/export_range_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/property_copy_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../services/image_property_copy_service.dart';
import '../../../services/property_copy_service.dart';
import '../../../services/audio_probe_service.dart';
import '../../../services/caption_presets_library.dart';
import '../../../services/ffmpeg_service.dart';
import '../../../services/offline_timestamp_service.dart';
import '../../../services/playback_controller.dart';
import '../../../services/video_playback_engine.dart';
import '../../properties/widgets/audio_range_dialog.dart';
import '../../properties/widgets/video_range_dialog.dart';
import '../../shell/widgets/advanced_color_picker_dialog.dart';
import '../../timestamps/widgets/match_to_timestamp_dialog.dart';
import '../../timestamps/widgets/bulk_timestamp_dialog.dart';
import '../../timestamps/widgets/caption_style_share_dialog.dart';
import '../../timestamps/widgets/generate_timestamps_dialog.dart';
import '../../timestamps/widgets/create_caption_style_dialog.dart';
import '../../timestamps/widgets/speech_to_text_dialog.dart';
import 'animation_randomisation_dialog.dart';
import 'audio_script_cues_dialog.dart';
import 'audio_volume_dialog.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

/// Unified right-click context menu builder for all asset types (Images, Videos, Text, Audio).
class AssetContextMenus {
  static PropertyCopyPayload? _imageClipboard(WidgetRef ref) {
    final payload = ref.read(propertyCopyProvider);
    const sections = {
      'Framing & Alignment',
      'Motion & Effects',
      'Background',
      'All Changed Settings',
    };
    if (payload == null ||
        payload.values.isEmpty ||
        !sections.contains(payload.section) ||
        payload.kind != (payload.section == 'All Changed Settings'
            ? 'image:all'
            : 'image:${payload.section}')) {
      return null;
    }
    return payload;
  }

  static PropertyCopyPayload? _textClipboard(
    WidgetRef ref,
    TextOverlayItem item,
  ) {
    final payload = ref.read(propertyCopyProvider);
    const sections = {
      'Typography & Layout',
      'Caption Style & Action Word',
      'Background & Effects',
      'Animation & Timing',
      'Word / Letter Overrides',
      'All Changed Settings',
    };
    if (payload == null ||
        payload.values.isEmpty ||
        !sections.contains(payload.section)) {
      return null;
    }
    final expectedKind = switch (payload.section) {
      'Word / Letter Overrides' =>
        'text:${payload.section}:${item.text}',
      'All Changed Settings' => 'text:all',
      _ => 'text:${payload.section}',
    };
    return payload.kind == expectedKind ? payload : null;
  }

  static String _pasteLabel(String section) => switch (section) {
    'Motion & Effects' || 'Background & Effects' => 'Paste Effects',
    'Framing & Alignment' => 'Paste Framing & Alignment',
    'Background' => 'Paste Background Settings',
    'Typography & Layout' => 'Paste Typography & Layout',
    'Caption Style & Action Word' => 'Paste Caption Style',
    'Animation & Timing' => 'Paste Animation & Timing',
    'Word / Letter Overrides' => 'Paste Word / Letter Overrides',
    'All Changed Settings' => 'Paste All Copied Settings / Effects',
    _ => 'Paste Copied Settings',
  };

  static int _pasteImageClipboard(WidgetRef ref, ImageItem clickedItem) {
    final payload = _imageClipboard(ref);
    if (payload == null) return 0;
    final selectedIds = ref.read(selectedClipIdsProvider);
    final targetIds = selectedIds.contains(clickedItem.id)
        ? selectedIds
        : {clickedItem.id};
    final updates = <String, ImageItem>{};
    for (final target in ref.read(projectProvider).images) {
      if (!targetIds.contains(target.id)) continue;
      if (payload.section == 'Background' && !target.isColorBackground) {
        continue;
      }
      final fields = Map<String, dynamic>.from(payload.values);
      if (!target.isColorBackground) {
        fields.remove('backgroundColorValue');
        fields.remove('backgroundGradient');
      }
      if (fields.isEmpty) continue;
      updates[target.id] = ImagePropertyCopyService.applyFields(
        target,
        fields,
      );
    }
    ref.read(projectProvider.notifier).updateImagesById(updates);
    return updates.length;
  }

  static int _pasteTextClipboard(WidgetRef ref, TextOverlayItem clickedItem) {
    final payload = _textClipboard(ref, clickedItem);
    if (payload == null) return 0;
    final selectedIds = ref.read(selectedTextOverlayIdsProvider);
    final targetIds = selectedIds.contains(clickedItem.id)
        ? selectedIds
        : {clickedItem.id};
    final updates = <String, TextOverlayItem>{};
    for (final target in ref.read(projectProvider).textOverlays) {
      if (!targetIds.contains(target.id)) continue;
      if (payload.section == 'Word / Letter Overrides' &&
          target.text != clickedItem.text) {
        continue;
      }
      final fields = Map<String, dynamic>.from(payload.values);
      if (payload.section == 'All Changed Settings' &&
          payload.sourceText != target.text) {
        fields.remove('spanStyles');
      }
      updates[target.id] = PropertyCopyService.applyTextFields(
        target,
        fields,
      );
    }
    ref.read(projectProvider.notifier).updateTextOverlaysById(updates);
    return updates.length;
  }

  static Future<void> showMediaClipMenu({
    required BuildContext context,
    required WidgetRef ref,
    required Offset globalPosition,
    required ImageItem item,
  }) async {
    if (!ref.read(selectedClipIdsProvider).contains(item.id)) {
      SelectionHelper.selectImage(ref, item.id);
    }
    final selectedImageIds = ref.read(selectedClipIdsProvider);
    final imageTargetIds = selectedImageIds.contains(item.id)
        ? selectedImageIds
        : {item.id};
    final imageSelectionCount = imageTargetIds.length;
    final pastePayload = _imageClipboard(ref);
    final allChangedFields = ImagePropertyCopyService.allChangedFields(item);
    final notifier = ref.read(projectProvider.notifier);
    final playhead = ref.read(playheadPositionProvider);

    final selected = await showMenu<String>(
      context: context,
      color: Theme.of(context).cardColor,
      position: RelativeRect.fromLTRB(globalPosition.dx, globalPosition.dy, globalPosition.dx, globalPosition.dy),
      items: [
        PopupMenuItem(
          value: 'properties',
          child: Row(children: [ThemeGradientMask(role: 'clip', child: Icon(Icons.tune, size: 15, color: AppColors.clipBlueLight)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Show Properties', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        if (allChangedFields.isNotEmpty)
          PopupMenuItem(
            value: 'copy_all_changed',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.content_copy, size: 15, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Copy All Changed Settings / Effects', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        if (pastePayload != null)
          PopupMenuItem(
            value: 'paste_copied_properties',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.content_paste, size: 15, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text(_pasteLabel(pastePayload.section), style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        PopupMenuItem(
          value: 'edit_time',
          child: Row(children: [ThemeGradientMask(role: 'text', child: Icon(Icons.schedule, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Change Start / End Time...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'match_timestamp',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.vertical_align_center, size: 15, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Match to Timestamp...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'copy_timing',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.content_copy, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Copy Timing (Start - End)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'animations',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.auto_awesome, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Randomise / Edit Animations...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        if (item.isVideo) ...[
          PopupMenuItem(
            value: 'stt_captions',
            child: Row(children: [Icon(Icons.subtitles_outlined, size: 15, color: AppColors.accentBlue), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Transcribe / Auto-Captions (Offline)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
          PopupMenuItem(
            value: 'generate_timestamps',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.record_voice_over_outlined, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Generate Timestamps (Offline)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
          PopupMenuItem(
            value: 'extract_audio',
            child: Row(children: [ThemeGradientMask(role: 'success', child: Icon(Icons.audiotrack_outlined, size: 15, color: AppColors.exportGreen)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Extract Audio to New Track', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
          PopupMenuItem(
            value: 'video_range',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.movie_filter_outlined, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Set Video Range (In / Out)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
          PopupMenuItem(
            value: 'toggle_mute',
            child: Row(children: [
              ThemeGradientMask(role: 'success', child: Icon(item.isMuted ? Icons.volume_up : Icons.volume_off, size: 15, color: item.isMuted ? AppColors.exportGreen : AppColors.errorRed)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text(item.isMuted ? 'Unmute Video Audio' : 'Mute Video Audio', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        ],
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'replace_assets',
          child: Row(children: [ThemeGradientMask(role: 'range', child: Icon(Icons.swap_horiz, size: 15, color: AppColors.accentPurple)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Replace from Assets Window...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'replace_pc',
          child: Row(children: [Icon(Icons.folder_open_outlined, size: 15, color: AppColors.accentBlue), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Replace from PC...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'split',
          child: Row(children: [ThemeGradientMask(role: 'clip', child: Icon(Icons.content_cut, size: 15, color: AppColors.clipBlueLight)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Split at Playhead (S)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'duplicate',
          child: Row(children: [ThemeGradientMask(role: 'text', child: Icon(Icons.copy, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Duplicate Clip (Ctrl+D)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'mark',
          child: Row(children: [
            ThemeGradientMask(role: 'warning', child: Icon(item.isMarked ? Icons.bookmark_remove : Icons.bookmark_add, size: 15, color: AppColors.warningYellow)),
            const SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text(item.isMarked ? 'Unmark Asset' : 'Mark Asset', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'delete_gap',
          child: Row(children: [ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 15, color: AppColors.errorRed)), SizedBox(width: 8), ThemeGradientMask(role: 'error', child: Text(imageSelectionCount > 1 ? 'Delete Selected ($imageSelectionCount, Keep Blank Space)' : 'Delete (Keep Blank Space)', style: TextStyle(fontSize: 12, color: AppColors.errorRed)))]),
        ),
        PopupMenuItem(
          value: 'delete_ripple',
          child: Row(children: [ThemeGradientMask(role: 'error', child: Icon(Icons.delete_sweep_outlined, size: 15, color: AppColors.errorRed)), SizedBox(width: 8), ThemeGradientMask(role: 'error', child: Text(imageSelectionCount > 1 ? 'Ripple Delete Selected ($imageSelectionCount)' : 'Ripple Delete (Close Gap)', style: TextStyle(fontSize: 12, color: AppColors.errorRed)))]),
        ),
      ],
    );

    if (!context.mounted || selected == null) return;
    switch (selected) {
      case 'copy_all_changed':
        ref.read(propertyCopyProvider.notifier).state = PropertyCopyPayload(
          kind: 'image:all',
          section: 'All Changed Settings',
          values: allChangedFields,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Copied ${allChangedFields.length} changed setting${allChangedFields.length == 1 ? '' : 's'}')),
        );
        break;
      case 'paste_copied_properties':
        final pastedCount = _pasteImageClipboard(ref, item);
        if (pastedCount > 0 && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Pasted settings to $pastedCount clip${pastedCount == 1 ? '' : 's'}')),
          );
        }
        break;
      case 'edit_time':
        _showEditClipTimeDialog(context, ref, item);
        break;
      case 'match_timestamp':
        showDialog<void>(
          context: context,
          builder: (_) => MatchToTimestampDialog(item: item),
        );
        break;
      case 'copy_timing':
        final timing = '${TimeParser.formatStandard(item.startMs)} - ${TimeParser.formatStandard(item.endMs)}';
        Clipboard.setData(ClipboardData(text: timing));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(duration: const Duration(milliseconds: 1200), content: ThemeGradientMask(role: 'text', child: Text('Copied timing: $timing'))),
        );
        break;
      case 'animations':
        showDialog(context: context, builder: (_) => const AnimationRandomisationDialog());
        break;
      case 'video_range':
        showDialog(context: context, builder: (_) => VideoRangeDialog(item: item));
        break;
      case 'stt_captions':
        showDialog(context: context, builder: (_) => SpeechToTextDialog(videoClip: item));
        break;
      case 'generate_timestamps':
        showDialog(context: context, builder: (_) => GenerateTimestampsDialog(initialVideoClip: item));
        break;
      case 'extract_audio':
        final baseName = p.basenameWithoutExtension(item.filePath);
        final outName = '${baseName}_extracted.wav';
        final outPath = p.join(
          Directory.systemTemp.path,
          'frameflow_audio_${item.id}_${DateTime.now().millisecondsSinceEpoch}.wav',
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Extracting audio from "${item.displayName}"...'))),
          );
        }
        final ok = await FFmpegService.extractAudio(
          videoPath: item.filePath,
          outputPath: outPath,
          startMs: item.sourceStartOffsetMs,
          durationMs: item.durationMs,
        );
        if (ok) {
          final newTrackId = notifier.addTrack(
            name: 'Audio ($baseName)',
            type: TrackType.audio,
            insertAfterTrackId: item.trackId,
          );
          notifier.addExtractedAudioClip(
            filePath: outPath,
            fileName: outName,
            startTimelineMs: item.startMs,
            durationMs: item.durationMs,
            trackId: newTrackId,
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Extracted audio to new track directly under "${item.displayName}"'))),
            );
          }
        } else if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Could not extract audio (video may have no audio stream or FFmpeg is missing).'))),
          );
        }
        break;
      case 'toggle_mute':
        notifier.toggleImageMute(item.id);
        VideoPlaybackEngine.setVolume(!item.isMuted ? 0.0 : 100.0);
        break;
      case 'replace_assets':
        _showReplaceFromAssetsDialog(context, ref, item);
        break;
      case 'replace_pc':
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: [
            ...AppConstants.supportedVideoExtensions,
            ...AppConstants.supportedImageExtensions,
          ],
          dialogTitle: 'Replace "${item.displayName}" from PC',
        );
        if (picked != null && picked.files.single.path != null) {
          notifier.replaceImageMedia(
            item.id,
            newFilePath: picked.files.single.path!,
            newDisplayName: picked.files.single.name,
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Replaced with "${picked.files.single.name}"'))),
            );
          }
        }
        break;
      case 'split':
        final ok = notifier.splitAtPlayhead(playhead);
        if (!ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Position playhead inside clip (>100ms from edges) to split'))),
          );
        }
        break;
      case 'duplicate':
        notifier.duplicateImage(item.id);
        break;
      case 'mark':
        notifier.toggleAssetMark(item.id);
        break;
      case 'delete_gap':
        notifier.removeClipsPreservingGaps(imageTargetIds);
        SelectionHelper.clearAll(ref);
        break;
      case 'delete_ripple':
        for (final id in imageTargetIds) {
          notifier.removeImage(id, preserveGap: false);
        }
        SelectionHelper.clearAll(ref);
        break;
    }
  }

  static Future<void> showTextOverlayMenu({
    required BuildContext context,
    required WidgetRef ref,
    required Offset globalPosition,
    required TextOverlayItem item,
  }) async {
    final curSel = ref.read(selectedTextOverlayIdsProvider);
    if (!curSel.contains(item.id)) {
      SelectionHelper.selectTextOverlay(ref, item.id);
    }
    final selectedIds = ref.read(selectedTextOverlayIdsProvider);
    final multiCount = selectedIds.length;
    final pastePayload = _textClipboard(ref, item);
    final allChangedFields = PropertyCopyService.allChangedTextFields(item);
    final notifier = ref.read(projectProvider.notifier);

    final selected = await showMenu<String>(
      context: context,
      color: Theme.of(context).cardColor,
      position: RelativeRect.fromLTRB(globalPosition.dx, globalPosition.dy, globalPosition.dx, globalPosition.dy),
      items: [
        if (multiCount > 1)
          PopupMenuItem(
            value: 'style_selected',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.style_outlined, size: 15, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Change Style for Selected ($multiCount)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          )
        else
          PopupMenuItem(
            value: 'style_one',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.style_outlined, size: 15, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Change Caption Style (This)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        PopupMenuItem(
          value: 'style_all',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.auto_awesome_mosaic_outlined, size: 15, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Change Style for All Captions...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'properties',
          child: Row(children: [ThemeGradientMask(role: 'warning', child: Icon(Icons.tune, size: 15, color: AppColors.warningYellow)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Show Text Properties', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        if (allChangedFields.isNotEmpty)
          PopupMenuItem(
            value: 'copy_all_changed',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.content_copy, size: 15, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Copy All Changed Settings / Effects', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        if (pastePayload != null)
          PopupMenuItem(
            value: 'paste_copied_properties',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(Icons.content_paste, size: 15, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text(_pasteLabel(pastePayload.section), style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        PopupMenuItem(
          value: 'apply_settings_all',
          child: Row(children: [
            ThemeGradientMask(role: 'button', child: Icon(Icons.format_paint_outlined, size: 15, color: Theme.of(context).colorScheme.primary)),
            const SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text('Apply Settings / Effects to All Captions', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        PopupMenuItem(
          value: 'edit_time',
          child: Row(children: [ThemeGradientMask(role: 'text', child: Icon(Icons.schedule, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Change Start / Duration...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'copy_timing',
          child: Row(children: [ThemeGradientMask(role: 'warning', child: Icon(Icons.content_copy, size: 15, color: AppColors.warningYellow)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Copy Timing (Start - End)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'duplicate',
          child: Row(children: [ThemeGradientMask(role: 'text', child: Icon(Icons.copy, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Duplicate Text', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'mark',
          child: Row(children: [
            ThemeGradientMask(role: 'warning', child: Icon(item.isMarked ? Icons.bookmark_remove : Icons.bookmark_add, size: 15, color: AppColors.warningYellow)),
            const SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text(item.isMarked ? 'Unmark Text' : 'Mark Text', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'delete',
          child: Row(children: [ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 15, color: AppColors.errorRed)), const SizedBox(width: 8), ThemeGradientMask(role: 'error', child: Text(multiCount > 1 ? 'Delete Selected Captions ($multiCount)' : 'Delete Text', style: TextStyle(fontSize: 12, color: AppColors.errorRed)))]),
        ),
      ],
    );

    if (selected == null) return;
    // v28: deleting needs no context - run it even if the widget that opened
    // the menu unmounted while it was open ("the delete options doesnt work
    // on text / caption timeline").
    if (selected == 'delete') {
      if (multiCount > 1) {
        notifier.deleteTextOverlays(selectedIds);
      } else {
        notifier.deleteTextOverlay(item.id);
      }
      SelectionHelper.clearAll(ref);
      return;
    }
    // v30: "when i right click ... i should get option to apply setting/effects
    // to all captions. and it affects all caption on that timeline" - copy this
    // caption's full settings / effects onto every caption on its own track.
    // Needs no context, so it runs even if the menu's opener unmounted.
    if (selected == 'apply_settings_all') {
      final project = ref.read(projectProvider);
      final firstTextTrackId = project.effectiveTracks
          .where((t) => t.type == TrackType.text)
          .firstOrNull
          ?.id;
      String laneOf(TextOverlayItem o) => o.trackId ?? firstTextTrackId ?? '';
      final sourceLane = laneOf(item);
      final snapshot = PropertyCopyService.allTextFields(item);
      final updates = <String, TextOverlayItem>{};
      for (final t in project.textOverlays) {
        if (t.id == item.id || laneOf(t) != sourceLane) continue;
        updates[t.id] = PropertyCopyService.applyTextFields(t, snapshot);
      }
      if (updates.isNotEmpty) {
        notifier.updateTextOverlaysById(updates);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Applied settings to ${updates.length} caption${updates.length == 1 ? '' : 's'}')),
        );
      }
      return;
    }
    if (!context.mounted) return;
    switch (selected) {
      case 'copy_all_changed':
        ref.read(propertyCopyProvider.notifier).state = PropertyCopyPayload(
          kind: 'text:all',
          section: 'All Changed Settings',
          values: allChangedFields,
          sourceText: item.text,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Copied ${allChangedFields.length} changed setting${allChangedFields.length == 1 ? '' : 's'}')),
        );
        break;
      case 'paste_copied_properties':
        final pastedCount = _pasteTextClipboard(ref, item);
        if (pastedCount > 0 && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Pasted settings to $pastedCount caption${pastedCount == 1 ? '' : 's'}')),
          );
        }
        break;
      case 'style_one':
        _showCaptionStylePickerDialog(context: context, ref: ref, item: item, applyToAll: false);
        break;
      case 'style_selected':
        _showCaptionStylePickerDialog(context: context, ref: ref, item: item, applyToAll: false, selectedIdsOverride: selectedIds);
        break;
      case 'style_all':
        _showCaptionStylePickerDialog(context: context, ref: ref, item: item, applyToAll: true);
        break;
      case 'edit_time':
        _showEditTextTimeDialog(context, ref, item);
        break;
      case 'copy_timing':
        final timing = '${TimeParser.formatStandard(item.startMs)} - ${TimeParser.formatStandard(item.endMs)}';
        Clipboard.setData(ClipboardData(text: timing));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(duration: const Duration(milliseconds: 1200), content: ThemeGradientMask(role: 'text', child: Text('Copied timing: $timing'))),
        );
        break;
      case 'duplicate':
        final copy = item.copyWith(
          id: '${item.id}_copy_${DateTime.now().millisecondsSinceEpoch}',
          startMs: item.endMs,
        );
        notifier.addTextOverlay(copy);
        break;
      case 'mark':
        notifier.toggleAssetMark(item.id);
        break;
    }
  }

  static Future<void> showAudioClipMenu({
    required BuildContext context,
    required WidgetRef ref,
    required Offset globalPosition,
    required AudioClipItem clip,
  }) async {
    if (!ref.read(selectedAudioClipIdsProvider).contains(clip.id)) {
      SelectionHelper.selectAudioClip(ref, clip.id);
    }
    final selectedAudioIds = ref.read(selectedAudioClipIdsProvider);
    final audioTargetIds = selectedAudioIds.contains(clip.id)
        ? selectedAudioIds
        : {clip.id};
    final notifier = ref.read(projectProvider.notifier);
    final playhead = ref.read(playheadPositionProvider);
    final cachedEntry = ref.read(audioTranscriptCacheProvider)[clip.filePath.toLowerCase()];
    final hasWordCues = clip.wordCues.isNotEmpty || (cachedEntry?.wordCues.isNotEmpty ?? false);
    final showWordCues = ref.read(showAudioWordCuesProvider);
    final wordCueMode = ref.read(audioWordCueDisplayModeProvider);

    final selected = await showMenu<String>(
      context: context,
      color: Theme.of(context).cardColor,
      position: RelativeRect.fromLTRB(globalPosition.dx, globalPosition.dy, globalPosition.dx, globalPosition.dy),
      items: [
        PopupMenuItem(
          value: 'properties',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.tune, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Show Audio Properties', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        if (hasWordCues) ...[
          PopupMenuItem(
            value: 'toggle_word_cues',
            child: Row(children: [
              ThemeGradientMask(role: 'button', child: Icon(showWordCues ? Icons.subtitles_off_outlined : Icons.subtitles_outlined, size: 15, color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text(showWordCues ? 'Hide Spoken Words Above Audio' : 'Show Spoken Words Above Audio', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
          for (final mode in AudioWordCueDisplayMode.values)
            PopupMenuItem(
              value: 'word_cue_mode:${mode.name}',
              height: 32,
              child: Padding(
                padding: const EdgeInsets.only(left: 14),
                child: Row(children: [
                  ThemeGradientMask(role: 'mutedText', child: Icon(
                    wordCueMode == mode ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                    size: 13,
                    color: wordCueMode == mode ? Theme.of(context).colorScheme.primary : AppColors.textMuted,
                  )),
                  const SizedBox(width: 8),
                  ThemeGradientMask(role: 'secondaryText', child: Text(
                    'Wave Words: ${mode.label}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: wordCueMode == mode ? AppColors.textPrimary : AppColors.textSecondary,
                      fontWeight: wordCueMode == mode ? FontWeight.w600 : FontWeight.normal,
                    ),
                  )),
                ]),
              ),
            ),
          const PopupMenuDivider(),
        ],
        PopupMenuItem(
          value: 'paste_script_cues',
          child: Row(children: [
            ThemeGradientMask(role: 'button', child: Icon(hasWordCues ? Icons.edit_note : Icons.subtitles_outlined, size: 15, color: Theme.of(context).colorScheme.primary)),
            const SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text(hasWordCues ? 'Edit Script for Spoken Words...' : 'Paste Script (Show Spoken Words)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        PopupMenuItem(
          value: 'stt_captions',
          child: Row(children: [
            Icon(Icons.mic_none_outlined, size: 15, color: AppColors.accentBlue),
            SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text('Transcribe / Auto-Captions (Offline)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        PopupMenuItem(
          value: 'audio_range',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.graphic_eq, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Set Audio Range (In / Out)...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'copy_timing',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.content_copy, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Copy Timing (Start - End)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'volume',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.volume_up, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Adjust Volume...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'duplicate',
          child: Row(children: [ThemeGradientMask(role: 'text', child: Icon(Icons.copy, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Duplicate Audio Clip (Ctrl+D)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'replace_audio_pc',
          child: Row(children: [Icon(Icons.swap_horiz, size: 15, color: AppColors.accentBlue), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Replace Audio from PC...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'split',
          child: Row(children: [ThemeGradientMask(role: 'clip', child: Icon(Icons.content_cut, size: 15, color: AppColors.clipBlueLight)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Split Audio at Playhead (S)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'mark',
          child: Row(children: [
            ThemeGradientMask(role: 'warning', child: Icon(clip.isMarked ? Icons.bookmark_remove : Icons.bookmark_add, size: 15, color: AppColors.warningYellow)),
            const SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text(clip.isMarked ? 'Unmark Audio' : 'Mark Audio', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'delete',
          child: Row(children: [ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 15, color: AppColors.errorRed)), SizedBox(width: 8), ThemeGradientMask(role: 'error', child: Text(audioTargetIds.length > 1 ? 'Delete Selected Audio (${audioTargetIds.length})' : 'Delete Audio Clip', style: TextStyle(fontSize: 12, color: AppColors.errorRed)))]),
        ),
      ],
    );

    if (!context.mounted || selected == null) return;
    if (selected.startsWith('word_cue_mode:')) {
      final modeName = selected.substring('word_cue_mode:'.length);
      final mode = AudioWordCueDisplayMode.values.firstWhere(
        (m) => m.name == modeName,
        orElse: () => AudioWordCueDisplayMode.allWords,
      );
      ref.read(audioWordCueDisplayModeProvider.notifier).state = mode;
      if (clip.wordCues.isEmpty && cachedEntry != null && cachedEntry.wordCues.isNotEmpty) {
        notifier.attachWordCuesForAudioPath(
          clip.filePath,
          scriptText: cachedEntry.scriptText,
          wordCues: cachedEntry.wordCues,
        );
      }
      ref.read(showAudioWordCuesProvider.notifier).state = true;
      return;
    }
    switch (selected) {
      case 'duplicate':
        final newCopyIds = notifier.duplicateAudioClips([clip.id]);
        if (newCopyIds.isNotEmpty) {
          SelectionHelper.selectAudioClip(ref, newCopyIds.first);
        }
        break;
      case 'toggle_word_cues':
        if (clip.wordCues.isEmpty && cachedEntry != null && cachedEntry.wordCues.isNotEmpty) {
          notifier.attachWordCuesForAudioPath(
            clip.filePath,
            scriptText: cachedEntry.scriptText,
            wordCues: cachedEntry.wordCues,
          );
          ref.read(showAudioWordCuesProvider.notifier).state = true;
        } else {
          ref.read(showAudioWordCuesProvider.notifier).state = !showWordCues;
        }
        break;
      case 'paste_script_cues':
        showDialog(context: context, builder: (_) => AudioScriptCuesDialog(clip: clip));
        break;
      case 'stt_captions':
        showDialog(context: context, builder: (_) => SpeechToTextDialog(audioClip: clip));
        break;
      case 'audio_range':
        showDialog(context: context, builder: (_) => AudioRangeDialog(clip: clip));
        break;
      case 'copy_timing':
        final timing = '${TimeParser.formatStandard(clip.startTimelineMs)} - ${TimeParser.formatStandard(clip.endTimelineMs)}';
        Clipboard.setData(ClipboardData(text: timing));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(duration: const Duration(milliseconds: 1200), content: ThemeGradientMask(role: 'text', child: Text('Copied timing: $timing'))),
        );
        break;
      case 'volume':
        showDialog(context: context, builder: (_) => AudioVolumeDialog(clip: clip));
        break;
      case 'replace_audio_pc':
        final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: AppConstants.supportedAudioExtensions,
          dialogTitle: 'Replace Audio "${clip.fileName}" from PC',
        );
        if (picked != null && picked.files.single.path != null) {
          final path = picked.files.single.path!;
          final name = picked.files.single.name;
          final dur = await AudioProbeService.getAudioDurationMs(path);
          notifier.replaceAudioMedia(
            clip.id,
            newFilePath: path,
            newFileName: name,
            newSourceDurationMs: dur > 0 ? dur : clip.durationMs,
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Replaced audio with "$name"'))),
            );
          }
        }
        break;
      case 'split':
        notifier.splitSpecificAudioClip(clip.id, atTimelineMs: playhead);
        break;
      case 'mark':
        notifier.toggleAssetMark(clip.id);
        break;
      case 'delete':
        for (final id in audioTargetIds) {
          notifier.deleteAudioClip(id);
        }
        SelectionHelper.clearAll(ref);
        break;
    }
  }

  static void _showEditClipTimeDialog(BuildContext context, WidgetRef ref, ImageItem item) {
    final startCtrl = TextEditingController(text: TimeParser.formatStandard(item.startMs));
    final endCtrl = TextEditingController(text: TimeParser.formatStandard(item.endMs));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: ThemeGradientMask(role: 'text', child: Text('Change Clip Timing', style: TextStyle(fontSize: 14, color: AppColors.textPrimary))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ArrowStepWrapper(controller: startCtrl, isTimestamp: true, child: TextField(controller: startCtrl, decoration: const InputDecoration(labelText: 'Start Time (e.g. 00:05)'), style: TextStyle(fontFamily: 'Consolas', color: AppColors.textPrimary))),
            const SizedBox(height: 10),
            ArrowStepWrapper(controller: endCtrl, isTimestamp: true, child: TextField(controller: endCtrl, decoration: const InputDecoration(labelText: 'End Time (e.g. 00:12)'), style: TextStyle(fontFamily: 'Consolas', color: AppColors.textPrimary))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
          ElevatedButton(
            onPressed: () {
              final notifier = ref.read(projectProvider.notifier);
              notifier.updateStartTimestamp(item.id, startCtrl.text.trim());
              notifier.updateTimestamp(item.id, endCtrl.text.trim());
              Navigator.pop(ctx);
            },
            child: ThemeGradientMask(role: 'text', child: const Text('Apply')),
          ),
        ],
      ),
    );
  }

  static void _showEditTextTimeDialog(BuildContext context, WidgetRef ref, TextOverlayItem item) {
    final startCtrl = TextEditingController(text: TimeParser.formatStandard(item.startMs));
    final durCtrl = TextEditingController(text: (item.durationMs / 1000).toStringAsFixed(1));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: ThemeGradientMask(role: 'text', child: Text('Change Text Timing', style: TextStyle(fontSize: 14, color: AppColors.textPrimary))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ArrowStepWrapper(controller: startCtrl, isTimestamp: true, child: TextField(controller: startCtrl, decoration: const InputDecoration(labelText: 'Start Time (e.g. 00:05)'), style: TextStyle(fontFamily: 'Consolas', color: AppColors.textPrimary))),
            const SizedBox(height: 10),
            ArrowStepWrapper(controller: durCtrl, isDecimal: true, minValue: 0.2, child: TextField(controller: durCtrl, decoration: const InputDecoration(labelText: 'Duration (seconds, e.g. 3.5)'), style: TextStyle(fontFamily: 'Consolas', color: AppColors.textPrimary))),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
          ElevatedButton(
            onPressed: () {
              final s = TimeParser.parseToMs(startCtrl.text);
              final dSec = double.tryParse(durCtrl.text.trim());
              ref.read(projectProvider.notifier).trimTextOverlay(
                item.id,
                startMs: s,
                durationMs: dSec != null ? (dSec * 1000).round().clamp(200, 3600000) : null,
              );
              Navigator.pop(ctx);
            },
            child: ThemeGradientMask(role: 'text', child: const Text('Apply')),
          ),
        ],
      ),
    );
  }

  /// Right-click context menu for an entire timeline track (affects the whole timeline).
  static Future<void> showTimelineMenu({
    required BuildContext context,
    required WidgetRef ref,
    required Offset globalPosition,
    required TimelineTrackItem track,
    int? clickMs,
    int? emptyStartMs,
    int? emptyEndMs,
    VoidCallback? onFillEmptyWithMedia,
    VoidCallback? onFillEmptyFromAssets,
    VoidCallback? onFillEmptyWithColor,
    VoidCallback? onAddMedia,
    VoidCallback? onAddFolder,
    VoidCallback? onAddBg,
    VoidCallback? onAddText,
    VoidCallback? onFillEmptyWithText,
  }) async {
    final notifier = ref.read(projectProvider.notifier);
    final rangeState = ref.read(exportRangeProvider);
    final int targetMs = clickMs ?? ref.read(playheadPositionProvider) ?? 0;
    final hitSavedIdx = rangeState.savedRanges.indexWhere((r) => targetMs >= r.startMs && targetMs <= r.endMs);
    final isMedia = track.isVideoOrBg;
    final isText = track.type == TrackType.text;
    final hasEmptyRange = (isMedia || isText) && emptyStartMs != null && emptyEndMs != null && emptyEndMs > emptyStartMs;
    final emptyLabel = hasEmptyRange
        ? '${TimeParser.formatStandard(emptyStartMs)} → ${TimeParser.formatStandard(emptyEndMs)}'
        : '';

    final selected = await showMenu<String>(
      context: context,
      color: Theme.of(context).cardColor,
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 420),
      position: RelativeRect.fromLTRB(globalPosition.dx, globalPosition.dy, globalPosition.dx, globalPosition.dy),
      items: [
        if (isText && hasEmptyRange && onFillEmptyWithText != null)
          PopupMenuItem(
            value: 'fill_empty_text',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.title, size: 15, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 8), Flexible(child: ThemeGradientMask(role: 'text', child: Text('Fill Space ($emptyLabel) with Text', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary))))]),
          ),
        if (isText && onAddText != null)
          PopupMenuItem(
            value: 'add_text_here',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.add, size: 15, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 8), Flexible(child: ThemeGradientMask(role: 'text', child: Text('Add Text at ${TimeParser.formatStandard(targetMs)}', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary))))]),
          ),
        if (isText && (onFillEmptyWithText != null || onAddText != null)) const PopupMenuDivider(),
        if (hasEmptyRange && onFillEmptyFromAssets != null)
          PopupMenuItem(
            value: 'fill_empty_assets',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.inventory_2_outlined, size: 15, color: Theme.of(context).colorScheme.primary)), const SizedBox(width: 8), Flexible(child: ThemeGradientMask(role: 'text', child: Text('Fill Space ($emptyLabel) from Assets Window...', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary))))]),
          ),
        if (hasEmptyRange && onFillEmptyWithMedia != null)
          PopupMenuItem(
            value: 'fill_empty_media',
            child: Row(children: [ThemeGradientMask(role: 'clip', child: Icon(Icons.add_photo_alternate, size: 15, color: AppColors.clipBlueLight)), const SizedBox(width: 8), Flexible(child: ThemeGradientMask(role: 'text', child: Text('Fill Space ($emptyLabel) from PC...', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary))))]),
          ),
        if (hasEmptyRange && onFillEmptyWithColor != null)
          PopupMenuItem(
            value: 'fill_empty_color',
            child: Row(children: [ThemeGradientMask(role: 'underlay', child: Icon(Icons.palette, size: 15, color: AppColors.matte)), const SizedBox(width: 8), Flexible(child: ThemeGradientMask(role: 'text', child: Text('Fill Space ($emptyLabel) with Background', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textPrimary))))]),
          ),
        if (isMedia && hasEmptyRange && (onFillEmptyFromAssets != null || onFillEmptyWithMedia != null || onFillEmptyWithColor != null)) const PopupMenuDivider(),
        if (isMedia && onAddMedia != null)
          PopupMenuItem(
            value: 'add_media',
            child: Row(children: [ThemeGradientMask(role: 'clip', child: Icon(Icons.add_photo_alternate_outlined, size: 15, color: AppColors.clipBlueLight)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Add Videos / Images...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        if (isMedia && onAddFolder != null)
          PopupMenuItem(
            value: 'add_folder',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.folder_open, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Import Folder of Media...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        if (isMedia && onAddBg != null)
          PopupMenuItem(
            value: 'add_bg',
            child: Row(children: [ThemeGradientMask(role: 'underlay', child: Icon(Icons.palette_outlined, size: 15, color: AppColors.matte)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Add Solid Color Background', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        if (isMedia)
          PopupMenuItem(
            value: 'create_blank',
            child: Row(children: [ThemeGradientMask(role: 'text', child: Icon(Icons.space_bar, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Create Blank Space at Playhead...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        if (isMedia) const PopupMenuDivider(),
        if (isMedia)
          PopupMenuItem(
            value: 'randomize_anim',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.auto_awesome, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Randomize Animations...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        if (isMedia || track.type == TrackType.audio)
          PopupMenuItem(
            value: 'bulk_timestamps',
            child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.access_time, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Bulk Set / Import Timestamps...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        if (isMedia || track.type == TrackType.text)
          PopupMenuItem(
            value: 'pack_left',
            child: Row(children: [Icon(Icons.format_align_left, size: 15, color: AppColors.accentBlue), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Auto-Rearrange from Left (Pack)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        if (isMedia || track.type == TrackType.audio) const PopupMenuDivider(),
        PopupMenuItem(
          value: 'set_export_in',
          child: Row(children: [ThemeGradientMask(role: 'success', child: Icon(Icons.first_page, size: 15, color: AppColors.exportGreen)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Set Export In Point (I)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'set_export_out',
          child: Row(children: [ThemeGradientMask(role: 'success', child: Icon(Icons.last_page, size: 15, color: AppColors.exportGreen)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Set Export Out Point (O)', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        if (hitSavedIdx >= 0)
          PopupMenuItem(
            value: 'delete_saved_range',
            child: Row(children: [ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 15, color: AppColors.errorRed)), const SizedBox(width: 8), ThemeGradientMask(role: 'error', child: Text('Delete Range #${hitSavedIdx + 1}', style: TextStyle(fontSize: 12, color: AppColors.errorRed)))]),
          ),
        if (rangeState.inMs != null || rangeState.outMs != null)
          PopupMenuItem(
            value: 'clear_export_range',
            child: Row(children: [ThemeGradientMask(role: 'text', child: Icon(Icons.clear_all, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Delete Active Range', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
          ),
        if (rangeState.savedRanges.isNotEmpty)
          PopupMenuItem(
            value: 'clear_all_ranges',
            child: Row(children: [ThemeGradientMask(role: 'error', child: Icon(Icons.layers_clear, size: 15, color: AppColors.errorRed)), SizedBox(width: 8), ThemeGradientMask(role: 'error', child: Text('Delete All Ranges', style: TextStyle(fontSize: 12, color: AppColors.errorRed)))]),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'timeline_color',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.color_lens_outlined, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Change Timeline Color...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'rename_track',
          child: Row(children: [ThemeGradientMask(role: 'button', child: Icon(Icons.edit, size: 15, color: Theme.of(context).colorScheme.primary)), SizedBox(width: 8), ThemeGradientMask(role: 'text', child: Text('Rename Timeline...', style: TextStyle(fontSize: 12, color: AppColors.textPrimary)))]),
        ),
        PopupMenuItem(
          value: 'toggle_vis',
          child: Row(children: [
            ThemeGradientMask(role: 'text', child: Icon(track.isVisible ? Icons.visibility_off : Icons.visibility, size: 15, color: AppColors.textPrimary.withValues(alpha: 0.7))),
            const SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text(track.isVisible ? 'Hide Timeline' : 'Show Timeline', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
          ]),
        ),
        if (track.canMute)
          PopupMenuItem(
            value: 'toggle_mute',
            child: Row(children: [
              ThemeGradientMask(role: 'success', child: Icon(track.isMuted ? Icons.volume_up : Icons.volume_off, size: 15, color: track.isMuted ? AppColors.exportGreen : AppColors.errorRed)),
              const SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text(track.isMuted ? 'Unmute Timeline Audio' : 'Mute Timeline Audio', style: TextStyle(fontSize: 12, color: AppColors.textPrimary))),
            ]),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'delete_track',
          child: Row(children: [ThemeGradientMask(role: 'error', child: Icon(Icons.delete_outline, size: 15, color: AppColors.errorRed)), SizedBox(width: 8), ThemeGradientMask(role: 'error', child: Text('Delete / Clear Timeline', style: TextStyle(fontSize: 12, color: AppColors.errorRed)))]),
        ),
      ],
    );

    if (selected == null) return;
    // v30: deleting a track needs no context - run it even if the widget that
    // opened the menu unmounted while it was open ("delete button on the left
    // track dont work for the whole caption, also delete on right click of the
    // track didnt work as well" - the same guard bug v28 fixed for captions).
    if (selected == 'delete_track') {
      notifier.removeTrack(track.id);
      return;
    }
    if (!context.mounted) return;
    switch (selected) {
      case 'fill_empty_text':
        onFillEmptyWithText?.call();
        break;
      case 'add_text_here':
        onAddText?.call();
        break;
      case 'fill_empty_assets':
        onFillEmptyFromAssets?.call();
        break;
      case 'fill_empty_media':
        onFillEmptyWithMedia?.call();
        break;
      case 'fill_empty_color':
        onFillEmptyWithColor?.call();
        break;
      case 'add_media':
        onAddMedia?.call();
        break;
      case 'add_folder':
        onAddFolder?.call();
        break;
      case 'add_bg':
        onAddBg?.call();
        break;
      case 'create_blank':
        _showCreateBlankDialog(context, ref, track.id);
        break;
      case 'randomize_anim':
        showDialog(context: context, builder: (_) => const AnimationRandomisationDialog());
        break;
      case 'bulk_timestamps':
        showDialog(
          context: context,
          builder: (_) => BulkTimestampDialog(
            trackId: track.id,
            trackName: track.name,
            isAudio: track.type == TrackType.audio,
          ),
        );
        break;
      case 'pack_left':
        notifier.autoArrangeFromLeft(trackId: track.id);
        break;
      case 'set_export_in':
        final playheadMs = ref.read(playheadPositionProvider);
        final totalMs = ref.read(projectProvider).totalDurationMs;
        ref.read(exportRangeProvider.notifier).setInPoint(playheadMs, totalDurationMs: totalMs);
        break;
      case 'set_export_out':
        final playheadMs = ref.read(playheadPositionProvider);
        final totalMs = ref.read(projectProvider).totalDurationMs;
        ref.read(exportRangeProvider.notifier).setOutPoint(playheadMs, totalDurationMs: totalMs);
        break;
      case 'delete_saved_range':
        if (hitSavedIdx >= 0) {
          ref.read(exportRangeProvider.notifier).removeSavedRange(hitSavedIdx);
        }
        break;
      case 'clear_export_range':
        ref.read(exportRangeProvider.notifier).clearRange();
        break;
      case 'clear_all_ranges':
        ref.read(exportRangeProvider.notifier).clearRange();
        ref.read(exportRangeProvider.notifier).clearSavedRanges();
        break;
      case 'timeline_color':
        final initialColor = track.customColor ?? Theme.of(context).colorScheme.surfaceContainerHighest;
        showDialog<void>(
          context: context,
          builder: (_) => AdvancedColorPickerDialog(
            title: 'Timeline Color: ${track.name}',
            initialColor: initialColor,
            initialGradient: track.colorGradient,
            onColorChanged: (c) => notifier.setTrackColor(track.id, c.toARGB32()),
            onGradientChanged: (g) => notifier.setTrackGradient(track.id, g),
          ),
        );
        break;
      case 'rename_track':
        showRenameTrackDialog(context, ref, track);
        break;
      case 'toggle_vis':
        notifier.toggleTrackVisibility(track.id);
        break;
      case 'toggle_mute':
        notifier.toggleTrackMute(track.id);
        final willBeMuted = !track.isMuted;
        if (track.type == TrackType.audio) {
          ref.read(playbackControllerProvider).setLiveVolume(willBeMuted ? 0.0 : 1.0);
        } else {
          VideoPlaybackEngine.setVolume(willBeMuted ? 0.0 : 100.0);
        }
        break;
    }
  }

  static void _showCreateBlankDialog(BuildContext context, WidgetRef ref, String trackId) {
    final durCtrl = TextEditingController(text: '3.0');
    final playheadMs = ref.read(playheadPositionProvider);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: ThemeGradientMask(role: 'text', child: Text('Create Blank Space', style: TextStyle(fontSize: 14, color: AppColors.textPrimary))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ThemeGradientMask(role: 'secondaryText', child: Text(
              'Insert blank space at ${TimeParser.formatStandard(playheadMs)}',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            )),
            const SizedBox(height: 10),
            ArrowStepWrapper(
              controller: durCtrl,
              isDecimal: true,
              minValue: 0.2,
              child: TextField(
                controller: durCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(fontFamily: 'Consolas', color: AppColors.textPrimary),
                decoration: const InputDecoration(
                  labelText: 'Duration (seconds)',
                  hintText: '3.0',
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
          ElevatedButton(
            onPressed: () {
              final sec = double.tryParse(durCtrl.text.trim());
              if (sec != null && sec >= 0.2) {
                ref.read(projectProvider.notifier).createBlankAtPlayhead(
                  trackId,
                  playheadMs,
                  durationMs: (sec * 1000).round(),
                );
                Navigator.pop(ctx);
              }
            },
            child: ThemeGradientMask(role: 'text', child: const Text('Create Blank')),
          ),
        ],
      ),
    );
  }

  static void showRenameTrackDialog(BuildContext context, WidgetRef ref, TimelineTrackItem track) {
    final ctrl = TextEditingController(text: track.name);
    void submit(BuildContext ctx) {
      final name = ctrl.text.trim();
      if (name.isNotEmpty) {
        ref.read(projectProvider.notifier).renameTrack(track.id, name);
      }
      Navigator.pop(ctx);
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: ThemeGradientMask(role: 'text', child: Text('Rename Timeline', style: TextStyle(fontSize: 14, color: AppColors.textPrimary))),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
          decoration: const InputDecoration(
            labelText: 'Timeline Name',
            hintText: 'e.g. Assets 1, B-Roll, Background',
          ),
          onSubmitted: (_) => submit(ctx),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
          ElevatedButton(
            onPressed: () => submit(ctx),
            child: ThemeGradientMask(role: 'text', child: const Text('Save')),
          ),
        ],
      ),
    );
  }

  static void _showReplaceFromAssetsDialog(BuildContext context, WidgetRef ref, ImageItem item) {
    final binAssets = ref.read(assetBinProvider);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).cardColor,
        title: Row(
          children: [
            ThemeGradientMask(role: 'range', child: Icon(Icons.swap_horiz, size: 18, color: AppColors.accentPurple)),
            SizedBox(width: 8),
            ThemeGradientMask(role: 'text', child: Text('Replace from Assets Window', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary))),
          ],
        ),
        content: SizedBox(
          width: 380,
          height: 320,
          child: binAssets.isEmpty
              ? Center(
                  child: ThemeGradientMask(role: 'mutedText', child: Text(
                    'Assets Window is empty.\nAdd images or videos to the Assets tab first.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  )),
                )
              : ListView.separated(
                  itemCount: binAssets.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final a = binAssets[idx];
                    return InkWell(
                      onTap: () {
                        ref.read(projectProvider.notifier).replaceImageMedia(
                              item.id,
                              newFilePath: a.filePath,
                              newDisplayName: a.displayName,
                              sourceStartOffsetMs: a.sourceStartOffsetMs,
                              sourceDurationMs: a.sourceDurationMs ?? a.customEndOffsetMs,
                            );
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Replaced "${item.displayName}" with "${a.displayName}"'))),
                        );
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: Theme.of(context).dividerColor),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 32,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: Colors.black,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: a.isVideo
                                  ? ThemeGradientMask(role: 'button', child: Icon(Icons.videocam, size: 18, color: Theme.of(context).colorScheme.primary))
                                  : Image.file(
                                      File(a.filePath),
                                      fit: BoxFit.cover,
                                      cacheWidth: 96,
                                      errorBuilder: (_, _, _) => ThemeGradientMask(role: 'mutedText', child: Icon(Icons.image, size: 16, color: AppColors.textMuted)),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ThemeGradientMask(role: 'text', child: Text(
                                '#${a.orderIndex + 1} ${a.displayName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                              )),
                            ),
                            ThemeGradientMask(role: 'mutedText', child: Icon(Icons.chevron_right, size: 16, color: AppColors.textMuted)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: ThemeGradientMask(role: 'text', child: const Text('Cancel'))),
        ],
      ),
    );
  }

  static Future<void> _showCaptionStylePickerDialog({
    required BuildContext context,
    required WidgetRef ref,
    required TextOverlayItem item,
    required bool applyToAll,
    Set<String>? selectedIdsOverride,
  }) async {
    String selectedCategory = 'All';
    String searchQuery = '';
    bool allCaptions = applyToAll;
    CaptionPreset selectedPreset = CaptionPresetsLibrary.presets.first;
    final totalCount = ref.read(projectProvider).textOverlays.length;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final primary = Theme.of(ctx).colorScheme.primary;
          final filtered = CaptionPresetsLibrary.byCategory(selectedCategory).where((p) {
            if (searchQuery.trim().isEmpty) return true;
            final q = searchQuery.toLowerCase();
            return p.name.toLowerCase().contains(q) || p.category.toLowerCase().contains(q);
          }).toList();

          return AlertDialog(
            backgroundColor: Theme.of(ctx).cardColor,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            title: Row(
              children: [
                Icon(Icons.style_outlined, size: 18, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: ThemeGradientMask(role: 'text', child: Text(
                    allCaptions
                        ? 'Change Style for All Captions ($totalCount)'
                        : 'Change Caption Style',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                  )),
                ),
              ],
            ),
            content: SizedBox(
              width: 660,
              height: 560,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ChoiceChip(
                        label: ThemeGradientMask(role: 'text', child: const Text('This Caption Only', style: TextStyle(fontSize: 11))),
                        selected: !allCaptions,
                        selectedColor: primary,
                        onSelected: (_) => setDialogState(() => allCaptions = false),
                      ),
                      ChoiceChip(
                        label: ThemeGradientMask(role: 'text', child: Text('All Captions ($totalCount)', style: const TextStyle(fontSize: 11))),
                        selected: allCaptions,
                        selectedColor: primary,
                        onSelected: (_) => setDialogState(() => allCaptions = true),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primary,
                          side: BorderSide(color: primary.withValues(alpha: 0.6)),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.download_for_offline_outlined, size: 14)),
                        label: ThemeGradientMask(role: 'buttonText', child: const Text('Import', style: TextStyle(fontSize: 11))),
                        onPressed: () async {
                          final imported = await showImportCaptionStyleDialog(ctx);
                          if (imported != null) {
                            setDialogState(() {
                              selectedCategory = CaptionPresetsLibrary.customCategory;
                              selectedPreset = imported;
                            });
                          }
                        },
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primary,
                          side: BorderSide(color: primary.withValues(alpha: 0.6)),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.add, size: 14)),
                        label: ThemeGradientMask(role: 'buttonText', child: const Text('Create Style', style: TextStyle(fontSize: 11))),
                        onPressed: () async {
                          final created = await showDialog<CaptionPreset>(
                            context: ctx,
                            builder: (_) => const CreateCaptionStyleDialog(),
                          );
                          if (created != null) {
                            setDialogState(() {
                              selectedCategory = CaptionPresetsLibrary.customCategory;
                              selectedPreset = created;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AnimatedCaptionPreview(
                    preset: selectedPreset,
                    borderColor: primary,
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: CaptionPresetsLibrary.categories.map((cat) {
                        final sel = cat == selectedCategory;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: ThemeGradientMask(role: 'secondaryText', child: Text(
                              cat,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: sel ? AppColors.textPrimary : AppColors.textSecondary,
                              ),
                            )),
                            selected: sel,
                            selectedColor: primary,
                            backgroundColor: Theme.of(ctx).scaffoldBackgroundColor,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setDialogState(() => selectedCategory = cat),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (v) => setDialogState(() => searchQuery = v),
                    style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      hintText: 'Search Captions.ai / CapCut styles...',
                      prefixIcon: ThemeGradientMask(role: 'text', child: Icon(Icons.search, size: 16)),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 8),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: GridView.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 2.7,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (_, idx) {
                        final preset = filtered[idx];
                        final isSel = preset.id == selectedPreset.id;
                        return InkWell(
                          onTap: () => setDialogState(() => selectedPreset = preset),
                          onDoubleTap: () {
                            final notifier = ref.read(projectProvider.notifier);
                            if (allCaptions) {
                              notifier.applyCaptionPresetToAll(preset);
                            } else {
                              notifier.applyCaptionPreset(item.id, preset);
                            }
                            Navigator.pop(ctx);
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? primary.withValues(alpha: 0.2)
                                  : Theme.of(ctx).scaffoldBackgroundColor,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isSel ? primary : AppColors.textPrimary.withValues(alpha: 0.12),
                                width: isSel ? 1.5 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: preset.hasBackground
                                        ? preset.backgroundColor.withValues(alpha: preset.backgroundOpacity)
                                        : Colors.black54,
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(color: preset.accentColor.withValues(alpha: 0.7)),
                                  ),
                                  child: Text(
                                    'Aa',
                                    style: TextStyle(
                                      fontFamily: preset.fontFamily,
                                      fontSize: 12,
                                      fontWeight: preset.fontWeightValue >= 700
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      fontStyle: preset.isItalic ? FontStyle.italic : FontStyle.normal,
                                      color: preset.textColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ThemeGradientMask(role: 'text', child: Text(
                                        preset.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textPrimary,
                                        ),
                                      )),
                                      ThemeGradientMask(role: 'mutedText', child: Text(
                                        '${preset.category} · ${preset.effectMode.label}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          color: AppColors.textMuted,
                                        ),
                                      )),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Share Style',
                                  icon: ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.ios_share, size: 14, color: AppColors.textSecondary)),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                                  onPressed: () => showShareCaptionStyleDialog(ctx, preset),
                                ),
                                if (preset.category == CaptionPresetsLibrary.customCategory)
                                  IconButton(
                                    tooltip: 'Edit Custom Style',
                                    icon: Icon(Icons.edit_outlined, size: 15, color: primary),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                                    onPressed: () async {
                                      final updated = await showDialog<CaptionPreset>(
                                        context: ctx,
                                        builder: (_) => CreateCaptionStyleDialog(initialPreset: preset),
                                      );
                                      if (updated != null) {
                                        setDialogState(() => selectedPreset = updated);
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: ThemeGradientMask(role: 'text', child: const Text('Cancel')),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: primary, foregroundColor: AppColors.on(primary)),
                onPressed: () {
                  final notifier = ref.read(projectProvider.notifier);
                  if (allCaptions) {
                    notifier.applyCaptionPresetToAll(selectedPreset);
                  } else if (selectedIdsOverride != null && selectedIdsOverride.length > 1) {
                    notifier.applyCaptionPresetToSelected(selectedIdsOverride, selectedPreset);
                  } else {
                    notifier.applyCaptionPreset(item.id, selectedPreset);
                  }
                  Navigator.pop(ctx);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        duration: const Duration(milliseconds: 1400),
                        content: ThemeGradientMask(role: 'text', child: Text(
                          allCaptions
                              ? 'Applied "${selectedPreset.name}" to all $totalCount captions'
                              : 'Applied "${selectedPreset.name}" to caption',
                        )),
                      ),
                    );
                  }
                },
                child: ThemeGradientMask(role: 'text', child: Text(allCaptions ? 'Apply to All ($totalCount)' : 'Apply Style')),
              ),
            ],
          );
        },
      ),
    );
  }
}
