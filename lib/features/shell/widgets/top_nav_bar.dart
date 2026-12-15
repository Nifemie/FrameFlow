import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/project.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/offline_stt_service.dart';
import '../../../services/offline_timestamp_service.dart';
import '../../../services/project_storage_service.dart';
import '../../export/widgets/export_dialog.dart';
import '../../timestamps/widgets/create_caption_style_dialog.dart';
import '../../timestamps/widgets/generate_timestamps_dialog.dart';
import '../../timestamps/widgets/manual_timelines_dialog.dart';
import '../../timestamps/widgets/speech_to_text_dialog.dart';
import 'project_rename_dialog.dart';
import 'shortcuts_dialog.dart';
import 'theme_customizer_dialog.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class TopNavBar extends ConsumerWidget {
  const TopNavBar({super.key});

  Future<void> _save(BuildContext context, WidgetRef ref, {bool saveAs = false}) async {
    final project = ref.read(projectProvider);
    final existingPath = ref.read(savedProjectPathProvider);
    if (!saveAs && existingPath != null) {
      await ProjectStorageService.saveProject(project, existingPath);
      if (context.mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(duration: const Duration(seconds: 2), content: ThemeGradientMask(role: 'text', child: Text('Saved to $existingPath'))),
        );
      }
      return;
    }
    final fileName = '${project.name.toLowerCase().replaceAll(' ', '_')}.frameflow';
    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: saveAs ? 'Save Project As' : 'Save Project',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: ['frameflow'],
    );
    if (savePath != null) {
      final validPath = savePath.endsWith('.frameflow') ? savePath : '$savePath.frameflow';
      await ProjectStorageService.saveProject(project, validPath);
      ref.read(savedProjectPathProvider.notifier).state = validPath;
      if (context.mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Saved to $validPath'))));
      }
    }
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Open Project', type: FileType.custom, allowedExtensions: ['frameflow', 'json'],
    );
    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      final loaded = await ProjectStorageService.loadProject(path);
      ref.read(projectProvider.notifier).loadProject(loaded);
      ref.read(savedProjectPathProvider.notifier).state = path;
      ref.read(selectedImageIdProvider.notifier).state = null;
      ref.read(playheadPositionProvider.notifier).state = 0;
      ref.read(playheadMicrosProvider.notifier).state = 0;
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Loaded: ${loaded.name}'))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final project = ref.watch(projectProvider);
    final notifier = ref.read(projectProvider.notifier);
    final theme = ref.watch(themeProvider);

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.gradientFor('topPanel') == null ? theme.topPanelColor : null,
        gradient: theme.gradientFor('topPanel')?.toGradient(),
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor, width: 1)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 1440;
          final isVeryCompact = constraints.maxWidth < 1220;

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
              SizedBox(
                width: 22,
                height: 22,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.asset(
                    'assets/images/app_logo.jpg',
                    width: 22,
                    height: 22,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => ThemeGradientMask(role: 'button', child: Icon(
                      Icons.movie_creation_outlined,
                      color: Theme.of(context).colorScheme.primary,
                      size: 20,
                    )),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (!isVeryCompact) ...[
                ThemeGradientMask(role: 'text', child: Text(AppConstants.appName, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: theme.textColor))),
                const SizedBox(width: 8),
              ],
              ThemeGradientMask(role: 'border', child: VerticalDivider(width: 1, indent: 12, endIndent: 12, color: Theme.of(context).dividerColor)),
              const SizedBox(width: 2),

              // File actions
              IconButton(icon: theme.iconWithGradient('newProject', ThemeGradientMask(iconId: 'newProject', child: Icon(Icons.note_add_outlined, size: 17, color: theme.iconColor('newProject', theme.textColor)))), tooltip: 'New (Ctrl+N)', splashRadius: 16, onPressed: () { notifier.newProject(); ref.read(savedProjectPathProvider.notifier).state = null; }),
              IconButton(icon: theme.iconWithGradient('openProject', ThemeGradientMask(iconId: 'openProject', child: Icon(Icons.folder_open_outlined, size: 17, color: theme.iconColor('openProject', theme.textColor)))), tooltip: 'Open (Ctrl+O)', splashRadius: 16, onPressed: () => _open(context, ref)),
              PopupMenuButton<String>(
                tooltip: 'Save / Save As',
                padding: EdgeInsets.zero,
                offset: const Offset(0, 36),
                color: AppColors.cardSurface,
                icon: theme.iconWithGradient('saveProject', ThemeGradientMask(iconId: 'saveProject', child: Icon(Icons.save_outlined, size: 17, color: theme.iconColor('saveProject', theme.textColor)))),
                onSelected: (val) => _save(context, ref, saveAs: val == 'save_as'),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'save',
                    child: Row(
                      children: [
                        theme.iconWithGradient('saveProject', ThemeGradientMask(iconId: 'saveProject', child: Icon(Icons.save_outlined, size: 15, color: theme.iconColor('saveProject', theme.textColor)))),
                        const SizedBox(width: 8),
                        ThemeGradientMask(role: 'text', child: Text('Save (Ctrl+S)', style: TextStyle(fontSize: 12, color: theme.textColor))),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'save_as',
                    child: Row(
                      children: [
                        theme.iconWithGradient('saveProject', ThemeGradientMask(iconId: 'saveProject', child: Icon(Icons.save_as_outlined, size: 15, color: theme.iconColor('saveProject', theme.textColor)))),
                        const SizedBox(width: 8),
                        ThemeGradientMask(role: 'text', child: Text('Save As...', style: TextStyle(fontSize: 12, color: theme.textColor))),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(width: 2),
              IconButton(
                icon: ThemeGradientMask(role: 'text', child: const Icon(Icons.undo, size: 17)),
                tooltip: 'Undo (Ctrl+Z)',
                splashRadius: 16,
                onPressed: notifier.canUndo ? notifier.undo : null,
                color: notifier.canUndo ? theme.iconColor('undo', theme.textColor) : theme.secondaryTextColor.withValues(alpha: 0.4),
              ),
              IconButton(
                icon: ThemeGradientMask(role: 'text', child: const Icon(Icons.redo, size: 17)),
                tooltip: 'Redo (Ctrl+Y)',
                splashRadius: 16,
                onPressed: notifier.canRedo ? notifier.redo : null,
                color: notifier.canRedo ? theme.iconColor('redo', theme.textColor) : theme.secondaryTextColor.withValues(alpha: 0.4),
              ),

              const SizedBox(width: 2),
              ThemeGradientMask(role: 'border', child: VerticalDivider(width: 1, indent: 12, endIndent: 12, color: Theme.of(context).dividerColor)),
              const SizedBox(width: 6),

              // Project Title
              InkWell(
                onTap: () => showDialog(
                  context: context,
                  builder: (_) => ProjectRenameDialog(currentName: project.name, onSaved: notifier.setProjectName),
                ),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: isCompact ? 90 : 130),
                        child: ThemeGradientMask(role: 'secondaryText', child: Text(
                          project.name,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.secondaryTextColor),
                          overflow: TextOverflow.ellipsis,
                        )),
                      ),
                      const SizedBox(width: 4),
                      ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.edit, size: 11, color: theme.secondaryTextColor)),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 8),
              // Timing Mode Badge (Auto vs Manual)
              Tooltip(
                message: 'Toggle Timing Mode (${project.timingMode.label})',
                child: InkWell(
                  onTap: notifier.toggleTimingMode,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.buttonColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.buttonColor,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        theme.iconWithGradient('timingMode', ThemeGradientMask(iconId: 'timingMode', child: Icon(
                          project.timingMode == TimingMode.automatic ? Icons.bolt : Icons.tune,
                          size: 12,
                          color: theme.iconColor('timingMode', theme.buttonColor),
                        ))),
                        const SizedBox(width: 4),
                        ThemeGradientMask(role: 'button', child: Text(
                          project.timingMode.label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: theme.buttonColor,
                          ),
                        )),
                      ],
                    ),
                  ),
                ),
              ),

              if (!isCompact) ...[
                const SizedBox(width: 10),
                ThemeGradientMask(role: 'border', child: VerticalDivider(width: 1, indent: 12, endIndent: 12, color: Theme.of(context).dividerColor)),
                const SizedBox(width: 6),

                // Workspace Focus Modes
                _buildFocusButton(ref, WorkspaceFocusMode.normal, Icons.grid_view_rounded, 'Normal Workspace'),
                const SizedBox(width: 2),
                _buildFocusButton(ref, WorkspaceFocusMode.timeline, Icons.view_timeline_rounded, 'Timeline Focus'),
                const SizedBox(width: 2),
                _buildFocusButton(ref, WorkspaceFocusMode.preview, Icons.smart_display_rounded, 'Preview Focus'),
                const SizedBox(width: 2),
                _buildFocusButton(ref, WorkspaceFocusMode.media, Icons.perm_media_rounded, 'Media Focus'),
              ],

                    ],
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Theme & Color Customizer button
              IconButton(
                icon: theme.iconWithGradient('themeCustomize', ThemeGradientMask(iconId: 'themeCustomize', child: Icon(Icons.palette_outlined, size: 18, color: theme.iconColor('themeCustomize', theme.buttonColor)))),
                tooltip: 'Customize Theme & Colors',
                splashRadius: 16,
                onPressed: () => showDialog(context: context, builder: (_) => const ThemeCustomizerDialog()),
              ),
              // Shortcuts info button
              IconButton(
                icon: theme.iconWithGradient('shortcuts', ThemeGradientMask(iconId: 'shortcuts', child: Icon(Icons.keyboard_outlined, size: 18, color: theme.iconColor('shortcuts', AppColors.textSecondary)))),
                tooltip: 'Keyboard Shortcuts',
                splashRadius: 16,
                onPressed: () => showDialog(context: context, builder: (_) => const ShortcutsDialog()),
              ),
              const SizedBox(width: 6),

              // Manual Timelines (Create, Name, Save & Apply)
              IconButton(
                icon: theme.iconWithGradient('manualTimelines', ThemeGradientMask(iconId: 'manualTimelines', child: Icon(
                  Icons.bookmarks_outlined,
                  size: 18,
                  color: theme.iconColor('manualTimelines', theme.buttonColor),
                ))),
                tooltip: 'Manual Timelines (Create, Save & Reuse)',
                splashRadius: 16,
                onPressed: () => showDialog(context: context, builder: (_) => const ManualTimelinesDialog()),
              ),
              // Offline Speech-to-Text & Auto-Captions
              IconButton(
                icon: theme.iconWithGradient('autoCaptions', ThemeGradientMask(iconId: 'autoCaptions', child: Icon(
                  Icons.subtitles_outlined,
                  size: 18,
                  color: theme.iconColor('autoCaptions', theme.textTrackColor),
                ))),
                tooltip: 'Offline Speech-to-Text & Auto-Captions',
                splashRadius: 16,
                onPressed: () => showDialog(context: context, builder: (_) => const SpeechToTextDialog()),
              ),
              // Create & Save Custom Caption Style
              IconButton(
                icon: theme.iconWithGradient('createCaptionStyle', ThemeGradientMask(iconId: 'createCaptionStyle', child: Icon(
                  Icons.auto_fix_high,
                  size: 17,
                  color: theme.iconColor('createCaptionStyle', theme.buttonColor),
                ))),
                tooltip: 'Create & Save Custom Caption Style',
                splashRadius: 16,
                onPressed: () => showDialog(context: context, builder: (_) => const CreateCaptionStyleDialog()),
              ),
              // View Last Generated Captions / STT Output
              Consumer(
                builder: (context, ref, _) {
                  final hasLastStt = ref.watch(lastGeneratedSttProvider) != null;
                  return IconButton(
                    icon: ThemeGradientMask(role: 'mutedText', child: Icon(
                      Icons.playlist_play,
                      size: 19,
                      color: hasLastStt ? theme.rangeColor : AppColors.textMuted,
                    )),
                    tooltip: hasLastStt
                        ? 'View Last Generated Captions / Output'
                        : 'No Generated Captions Yet',
                    splashRadius: 16,
                    onPressed: () {
                      if (!hasLastStt) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Transcribe audio first to view saved captions.'))),
                        );
                        return;
                      }
                      showDialog(
                        context: context,
                        builder: (_) => const SpeechToTextDialog(showLastResults: true),
                      );
                    },
                  );
                },
              ),
              const SizedBox(width: 4),

              // Generate Timestamps Button (unique indigo color, Export button style)
              Tooltip(
                message: 'Generate Offline Timestamps from Audio + Script',
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.gradientFor('range') == null ? theme.rangeColor : Colors.transparent,
                    foregroundColor: theme.buttonForegroundColor,
                    padding: EdgeInsets.symmetric(horizontal: isVeryCompact ? 7 : 10, vertical: 7),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                  ).copyWith(
                    backgroundBuilder: theme.gradientFor('range') == null ? null : (context, states, child) => DecoratedBox(
                      decoration: BoxDecoration(gradient: theme.gradientFor('range')!.toGradient()),
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                  onPressed: () => showDialog(context: context, builder: (_) => const GenerateTimestampsDialog()),
                  icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.record_voice_over_outlined, size: 15)),
                  label: ThemeGradientMask(role: 'buttonText', child: Text(
                    isVeryCompact ? 'Timestamps' : 'Generate Timestamps',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                  )),
                ),
              ),
              const SizedBox(width: 4),
              // View Last Generated Timestamps Table Icon
              Consumer(
                builder: (context, ref, _) {
                  final hasLast = ref.watch(lastGeneratedTimestampsProvider) != null;
                  return IconButton(
                    icon: theme.iconWithGradient('timestampHistory', ThemeGradientMask(iconId: 'timestampHistory', child: Icon(
                      Icons.table_chart_outlined,
                      size: 18,
                      color: hasLast
                          ? theme.iconColor('timestampHistory', const Color(0xFF818CF8))
                          : AppColors.textMuted,
                    ))),
                    tooltip: hasLast ? 'View Last Timestamp Table' : 'No Generated Timestamps Yet',
                    splashRadius: 16,
                    onPressed: () {
                      if (!hasLast) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: ThemeGradientMask(role: 'text', child: Text('Generate timestamps first to view the table.'))),
                        );
                        return;
                      }
                      showDialog(
                        context: context,
                        builder: (_) => const GenerateTimestampsDialog(showLastResults: true),
                      );
                    },
                  );
                },
              ),
              const SizedBox(width: 6),

              // Export Video Button
              ElevatedButton.icon(
                style: AppTheme.withRoleGradient(
                  ElevatedButton.styleFrom(
                    backgroundColor: theme.gradientFor('export') == null ? theme.exportColor : Colors.transparent,
                    foregroundColor: theme.gradientFor('export') == null
                        ? theme.foregroundFor(theme.exportColor)
                        : theme.foregroundForGradient(theme.gradientFor('export')!),
                    padding: EdgeInsets.symmetric(horizontal: isVeryCompact ? 7 : 10, vertical: 7),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                  ),
                  theme,
                  'export',
                ),
                onPressed: () => showDialog(context: context, builder: (_) => const ExportDialog()),
                icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.file_upload_outlined, size: 15)),
                label: ThemeGradientMask(role: 'buttonText', child: Text(
                  isVeryCompact ? 'Export' : 'Export Video',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                )),
              ),

              const SizedBox(width: 6),
              ThemeGradientMask(role: 'border', child: VerticalDivider(width: 1, indent: 12, endIndent: 12, color: Theme.of(context).dividerColor)),
              const SizedBox(width: 6),

                      // User Account Profile Pill
                      _buildUserAccountPill(context, ref, isVeryCompact),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildUserAccountPill(BuildContext context, WidgetRef ref, [bool isCompact = false]) {
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final profile = authState.profile;
    final name = (profile?.displayName.isNotEmpty == true)
        ? profile!.displayName
        : (user?.email?.split('@').first ?? 'User');

    return PopupMenuButton<String>(
      tooltip: 'Account Settings',
      padding: EdgeInsets.zero,
      color: Theme.of(context).cardColor,
      offset: const Offset(0, 38),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      onSelected: (val) {
        if (val == 'sign_out') {
          ref.read(authProvider.notifier).signOut();
        } else if (val == 'refresh') {
          ref.read(authProvider.notifier).refreshProfile();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ThemeGradientMask(role: 'text', child: Text(
                name,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              )),
              const SizedBox(height: 2),
              ThemeGradientMask(role: 'secondaryText', child: Text(
                user?.email ?? '',
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
              )),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.exportGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: AppColors.exportGreen.withValues(alpha: 0.4), width: 0.8),
                ),
                child: ThemeGradientMask(role: 'success', child: Text(
                  'Plan: Free Early Access (Active)',
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.exportGreen),
                )),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'refresh',
          child: Row(
            children: [
              ThemeGradientMask(role: 'text', child: Icon(Icons.sync, size: 14, color: AppColors.textPrimary.withValues(alpha: 0.7))),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'text', child: Text('Sync / Refresh License', style: TextStyle(fontSize: 11, color: AppColors.textPrimary))),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'sign_out',
          child: Row(
            children: [
              ThemeGradientMask(role: 'error', child: Icon(Icons.logout, size: 14, color: AppColors.errorRed)),
              SizedBox(width: 8),
              ThemeGradientMask(role: 'error', child: Text('Sign Out', style: TextStyle(fontSize: 11, color: AppColors.errorRed))),
            ],
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Theme.of(context).dividerColor, width: 0.8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 10,
              backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
              child: ThemeGradientMask(role: 'button', child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : 'U',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
              )),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isCompact ? 60 : 90),
              child: ThemeGradientMask(role: 'text', child: Text(
                name,
                style: TextStyle(fontSize: 11, color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              )),
            ),
            const SizedBox(width: 4),
            ThemeGradientMask(role: 'secondaryText', child: Icon(Icons.arrow_drop_down, size: 14, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _buildFocusButton(WidgetRef ref, WorkspaceFocusMode mode, IconData icon, String tooltip) {
    final activeMode = ref.watch(workspaceFocusModeProvider);
    final btnColor = ref.watch(themeProvider.select((t) => t.buttonColor));
    final isActive = activeMode == mode;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () {
          ref.read(workspaceFocusModeProvider.notifier).state =
              isActive && mode != WorkspaceFocusMode.normal ? WorkspaceFocusMode.normal : mode;
        },
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isActive ? btnColor.withValues(alpha: 0.18) : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: isActive ? btnColor : Colors.transparent,
              width: 1,
            ),
          ),
          child: ThemeGradientMask(iconId: 'workspaceFocus', child: Icon(
            icon,
            size: 16,
            color: isActive ? btnColor : ref.watch(themeProvider.select((t) => t.iconColor('workspaceFocus', AppColors.textSecondary))),
          )),
        ),
      ),
    );
  }
}
