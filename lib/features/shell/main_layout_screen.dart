import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/time_parser.dart';
import '../../models/project.dart';
import '../../providers/asset_bin_provider.dart';
import '../../providers/export_range_provider.dart';
import '../../providers/project_provider.dart';
import '../../providers/selection_provider.dart';
import '../../providers/shortcut_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/playback_controller.dart';
import '../../services/project_storage_service.dart';
import '../export/widgets/export_dialog.dart';
import '../media/media_panel.dart';
import '../preview/preview_panel.dart';
import '../properties/properties_panel.dart';
import '../timeline/services/timeline_zoom_controller.dart';
import '../timeline/timeline_container.dart';
import '../timeline/widgets/animation_randomisation_dialog.dart';
import 'widgets/bottom_status_bar.dart';
import 'widgets/top_nav_bar.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/theme_gradient_mask.dart';

class MainLayoutScreen extends ConsumerStatefulWidget {
  const MainLayoutScreen({super.key});

  @override
  ConsumerState<MainLayoutScreen> createState() => _MainLayoutScreenState();
}

class _MainLayoutScreenState extends ConsumerState<MainLayoutScreen> {
  Timer? _autosaveTimer;
  Timer? _unsavedReminderTimer;
  DateTime? _unsavedReminderSnoozedUntil;
  Project? _lastAutosavedProject;
  String? _lastAutosavedPath;
  bool _isAutosaving = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
    ProjectStorageService.ensureWindowsFileAssociation();
    _autosaveTimer = Timer.periodic(const Duration(seconds: 1), (_) => _runAutosaveTick());
    _unsavedReminderTimer = Timer.periodic(const Duration(seconds: 25), (_) => _showUnsavedReminderIfNeeded());
  }

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    _unsavedReminderTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    super.dispose();
  }

  Future<void> _runAutosaveTick() async {
    if (!mounted || _isAutosaving) return;
    final project = ref.read(projectProvider);
    final savedPath = ref.read(savedProjectPathProvider);

    final hasContent = project.images.isNotEmpty ||
        project.textOverlays.isNotEmpty ||
        project.voiceOver != null ||
        project.audioClips.isNotEmpty;
    if (!hasContent) return;

    // Skip work if nothing changed since the last autosave tick.
    if (identical(project, _lastAutosavedProject) && savedPath == _lastAutosavedPath) {
      return;
    }

    _isAutosaving = true;
    try {
      await ProjectStorageService.saveAutosave(project);
      if (savedPath != null) {
        await ProjectStorageService.saveProjectBackground(project, savedPath);
      }
      _lastAutosavedProject = project;
      _lastAutosavedPath = savedPath;
    } finally {
      _isAutosaving = false;
    }
  }

  void _showUnsavedReminderIfNeeded() {
    if (!mounted) return;
    final savedPath = ref.read(savedProjectPathProvider);
    if (savedPath != null) return;
    if (_unsavedReminderSnoozedUntil != null &&
        DateTime.now().isBefore(_unsavedReminderSnoozedUntil!)) {
      return;
    }

    final project = ref.read(projectProvider);
    final hasUnsavedWork = project.images.isNotEmpty ||
        project.textOverlays.isNotEmpty ||
        project.voiceOver != null ||
        project.audioClips.isNotEmpty;
    if (!hasUnsavedWork) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        // This reminder carries its own snoozing X - no second close icon.
        showCloseIcon: false,
        content: Row(
          children: [
            const Expanded(
              child: ThemeGradientMask(role: 'text', child: Text('Unsaved project — save & name your file to enable direct file autosave.')),
            ),
            IconButton(
              icon: ThemeGradientMask(role: 'text', child: Icon(Icons.close, size: 16, color: AppColors.textPrimary.withValues(alpha: 0.7))),
              tooltip: 'Dismiss temporarily',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: () {
                _unsavedReminderSnoozedUntil = DateTime.now().add(const Duration(minutes: 2));
                messenger.hideCurrentSnackBar();
              },
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'Save Now',
          onPressed: () => _quickSave(context, ref),
        ),
      ),
    );
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    // Do not intercept if a modal dialog is open or user is typing in a text field
    if (ModalRoute.of(context)?.isCurrent != true) return false;

    final focus = FocusManager.instance.primaryFocus;
    final isTyping = focus != null &&
        (focus.context?.widget is EditableText ||
            focus.context?.findAncestorWidgetOfExactType<EditableText>() != null);
    if (isTyping) {
      if (HardwareKeyboard.instance.isControlPressed && event.logicalKey == LogicalKeyboardKey.keyS) {
        _quickSave(context, ref);
        return true;
      }
      return false;
    }

    final playback = ref.read(playbackControllerProvider);
    final notifier = ref.read(projectProvider.notifier);
    final shortcuts = ref.read(shortcutProvider);
    final isCtrl = HardwareKeyboard.instance.isControlPressed;
    final isShift = HardwareKeyboard.instance.isShiftPressed;

    if (isCtrl) {
      if (event.logicalKey == LogicalKeyboardKey.keyZ) {
        if (isShift) {
          if (notifier.redo() && mounted) {
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(duration: Duration(milliseconds: 800), content: ThemeGradientMask(role: 'text', child: Text('↪️ Redo'))));
          }
        } else {
          if (notifier.undo() && mounted) {
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(duration: Duration(milliseconds: 800), content: ThemeGradientMask(role: 'text', child: Text('↩️ Undo'))));
          }
        }
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyY) {
        if (notifier.redo() && mounted) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(duration: Duration(milliseconds: 800), content: ThemeGradientMask(role: 'text', child: Text('↪️ Redo'))));
        }
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyS) { _quickSave(context, ref); return true; }
      if (event.logicalKey == LogicalKeyboardKey.keyN) { notifier.newProject(); ref.read(savedProjectPathProvider.notifier).state = null; return true; }
      if (event.logicalKey == LogicalKeyboardKey.keyE) { showDialog(context: context, builder: (_) => const ExportDialog()); return true; }
      if (event.logicalKey == LogicalKeyboardKey.keyD) {
        final sel = ref.read(selectedImageIdProvider);
        if (sel != null) {
          notifier.duplicateImage(sel);
          return true;
        }
        final selAudio = ref.read(selectedAudioClipIdProvider);
        if (selAudio != null) {
          notifier.duplicateAudioClips([selAudio]);
        }
        return true;
      }
      if (isShift && event.logicalKey == LogicalKeyboardKey.keyA) {
        showDialog(context: context, builder: (_) => const AnimationRandomisationDialog());
        return true;
      }
      return false;
    }

    if (event.logicalKey == shortcuts.playPauseKey) { playback.togglePlayPause(); return true; }
    if (event.logicalKey == shortcuts.splitKey) { _splitClip(context, ref); return true; }
    if (event.logicalKey == shortcuts.stampKey) { _stampCut(context, ref); return true; }
    if (event.logicalKey == LogicalKeyboardKey.keyK) {
      final ms = ref.read(playheadPositionProvider);
      final count = ref.read(projectProvider).markers.length + 1;
      notifier.addMarker(ms, label: 'Marker $count');
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyI) {
      final ms = ref.read(playheadPositionProvider);
      final totalMs = ref.read(projectProvider).totalDurationMs;
      ref.read(exportRangeProvider.notifier).setInPoint(ms, totalDurationMs: totalMs);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyO) {
      final ms = ref.read(playheadPositionProvider);
      final totalMs = ref.read(projectProvider).totalDurationMs;
      ref.read(exportRangeProvider.notifier).setOutPoint(ms, totalDurationMs: totalMs);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.bracketLeft) {
      final ms = ref.read(playheadPositionProvider);
      final selImg = ref.read(selectedImageIdProvider);
      final selAud = ref.read(selectedAudioClipIdProvider);
      final ok = notifier.trimSingleAssetBeforePlayhead(
        ms,
        selectedImageId: selImg,
        selectedAudioId: selAud,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 1000),
            content: ThemeGradientMask(role: 'text', child: Text(ok
                ? '✂️ Deleted before ${TimeParser.formatDetailed(ms)} on active asset'
                : 'Place playhead inside an asset (>100ms from edges) to trim start')),
          ),
        );
      }
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.bracketRight) {
      final ms = ref.read(playheadPositionProvider);
      final selImg = ref.read(selectedImageIdProvider);
      final selAud = ref.read(selectedAudioClipIdProvider);
      final ok = notifier.trimSingleAssetAfterPlayhead(
        ms,
        selectedImageId: selImg,
        selectedAudioId: selAud,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 1000),
            content: ThemeGradientMask(role: 'text', child: Text(ok
                ? '✂️ Cut & deleted after ${TimeParser.formatDetailed(ms)} on active asset'
                : 'Place playhead inside an asset (>100ms from edges) to trim end')),
          ),
        );
      }
      return true;
    }
    if (HardwareKeyboard.instance.isAltPressed && event.logicalKey == LogicalKeyboardKey.keyX) {
      ref.read(exportRangeProvider.notifier).clearRange();
      return true;
    }
    if (event.logicalKey == shortcuts.deleteKey || event.logicalKey == LogicalKeyboardKey.delete || event.logicalKey == LogicalKeyboardKey.backspace) {
      bool deletedAny = false;
      final audioSelIds = ref.read(selectedAudioClipIdsProvider);
      final audioSel = ref.read(selectedAudioClipIdProvider);
      final audioToDelete = audioSelIds.isNotEmpty
          ? audioSelIds
          : (audioSel != null ? {audioSel} : <String>{});
      if (audioToDelete.isNotEmpty) {
        for (final id in audioToDelete) {
          notifier.deleteAudioClip(id);
        }
        ref.read(selectedAudioClipIdsProvider.notifier).state = {};
        ref.read(selectedAudioClipIdProvider.notifier).state = null;
        deletedAny = true;
      }

      final textSelIds = ref.read(selectedTextOverlayIdsProvider);
      final textSel = ref.read(selectedTextOverlayIdProvider);
      final textToDelete = textSelIds.isNotEmpty
          ? textSelIds
          : (textSel != null ? {textSel} : <String>{});
      if (textToDelete.isNotEmpty) {
        notifier.deleteTextOverlays(textToDelete);
        ref.read(selectedTextOverlayIdsProvider.notifier).state = {};
        ref.read(selectedTextOverlayIdProvider.notifier).state = null;
        deletedAny = true;
      }

      final multiSel = ref.read(selectedClipIdsProvider);
      final singleSel = ref.read(selectedImageIdProvider);
      final toDelete = multiSel.isNotEmpty ? multiSel : (singleSel != null ? {singleSel} : <String>{});
      if (toDelete.isNotEmpty) {
        notifier.removeClipsPreservingGaps(toDelete);
        ref.read(selectedClipIdsProvider.notifier).state = {};
        ref.read(selectedImageIdProvider.notifier).state = null;
        deletedAny = true;
      }
      if (deletedAny && mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          duration: Duration(milliseconds: 1000),
          content: ThemeGradientMask(role: 'text', child: Text('Removed selected timeline item(s)')),
        ));
      }
      return deletedAny;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) { playback.stepPrevious(); return true; }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) { playback.stepNext(); return true; }
    if (event.logicalKey == LogicalKeyboardKey.equal) {
      final z = ref.read(timelineZoomProvider);
      ref.read(timelineZoomProvider.notifier).state = (z + 0.25).clamp(TimelineZoomController.minZoom, TimelineZoomController.maxZoom);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.minus) {
      final z = ref.read(timelineZoomProvider);
      ref.read(timelineZoomProvider.notifier).state = (z - 0.25).clamp(TimelineZoomController.minZoom, TimelineZoomController.maxZoom);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.home) {
      if (isShift) { playback.seek(0); } else {
        final totalMs = ref.read(projectProvider).totalDurationMs;
        final w = MediaQuery.of(context).size.width - 64;
        ref.read(timelineZoomProvider.notifier).state = TimelineZoomController.calculateFitZoom(totalDurationMs: totalMs, viewportWidth: w);
      }
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.end && isShift) {
      playback.seek(ref.read(projectProvider).totalDurationMs);
      return true;
    }
    return false;
  }

  void _stampCut(BuildContext context, WidgetRef ref) {
    final playheadMs = ref.read(playheadPositionProvider);
    final fileName = ref.read(projectProvider.notifier).stampCurrentCutPoint(playheadMs);
    if (fileName != null && context.mounted) {
      final timeStr = TimeParser.formatDetailed(playheadMs);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(milliseconds: 1200),
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        content: ThemeGradientMask(role: 'button', child: Text('✂️ Cut "$fileName" at $timeStr', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold))),
      ));
    }
  }

  void _splitClip(BuildContext context, WidgetRef ref) {
    final playhead = ref.read(playheadPositionProvider);
    final selectedAudioId = ref.read(selectedAudioClipIdProvider);
    final ok = ref.read(projectProvider.notifier).smartSplitAtPlayhead(playhead, selectedAudioId: selectedAudioId);
    if (context.mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(milliseconds: 1200),
        content: ThemeGradientMask(role: 'text', child: Text(ok ? '✂️ Clip split at ${TimeParser.formatDetailed(playhead)}' : 'Cannot split: place playhead inside clip (>100ms from edges)')),
      ));
    }
  }

  Future<void> _quickSave(BuildContext context, WidgetRef ref) async {
    final project = ref.read(projectProvider);
    final existingPath = ref.read(savedProjectPathProvider);
    if (existingPath != null) {
      await ProjectStorageService.saveProject(project, existingPath);
      if (context.mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(duration: const Duration(seconds: 2), content: ThemeGradientMask(role: 'text', child: Text('Saved to $existingPath'))),
        );
      }
      return;
    }
    final defaultFileName = '${project.name.toLowerCase().replaceAll(' ', '_')}.frameflow';
    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Project', fileName: defaultFileName, type: FileType.custom, allowedExtensions: ['frameflow'],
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const TopNavBar(),
          Expanded(child: _buildWorkspaceArea(context, ref)),
          const BottomStatusBar(),
        ],
      ),
    );
  }

  Widget _buildLeftPanel(WidgetRef ref, double expandedWidth) {
    final isCollapsed = ref.watch(isLeftPanelCollapsedProvider);
    final theme = ref.watch(themeProvider);
    if (!isCollapsed) {
      return SizedBox(width: expandedWidth, child: const MediaPanel());
    }
    return Container(
      width: 32,
      decoration: BoxDecoration(
        color: theme.gradientFor('leftPanel') == null ? theme.leftPanelColor : null,
        gradient: theme.gradientFor('leftPanel')?.toGradient(),
        border: Border(right: BorderSide(color: Theme.of(context).dividerColor, width: 1)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 4),
          Tooltip(
            message: 'Expand Clips & Assets Panel',
            child: IconButton(
              icon: ThemeGradientMask(role: 'button', child: Icon(Icons.chevron_right, size: 18, color: theme.buttonColor)),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: () => ref.read(isLeftPanelCollapsedProvider.notifier).state = false,
            ),
          ),
          const SizedBox(height: 12),
          RotatedBox(
            quarterTurns: 3,
            child: ThemeGradientMask(role: 'text', child: Text(
              'CLIPS / ASSETS',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: theme.textColor.withValues(alpha: 0.6),
              ),
            )),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkspaceArea(BuildContext context, WidgetRef ref) {
    final focusMode = ref.watch(workspaceFocusModeProvider);
    final timelineHeight = ref.watch(timelineHeightProvider);

    switch (focusMode) {
      case WorkspaceFocusMode.timeline:
        return Column(
          children: [
            SizedBox(
              height: 200,
              child: Row(
                children: [
                  _buildLeftPanel(ref, 280),
                  const Expanded(child: PreviewPanel()),
                  const PropertiesPanel(),
                ],
              ),
            ),
            _buildVerticalSplitter(context, ref),
            const Expanded(child: TimelineContainer()),
          ],
        );

      case WorkspaceFocusMode.preview:
        return const Column(
          children: [
            Expanded(child: PreviewPanel()),
            SizedBox(height: 220, child: TimelineContainer()),
          ],
        );

      case WorkspaceFocusMode.media:
        return Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  _buildLeftPanel(ref, 580),
                  const Expanded(child: PreviewPanel()),
                  const PropertiesPanel(),
                ],
              ),
            ),
            _buildVerticalSplitter(context, ref),
            SizedBox(
              height: timelineHeight.clamp(200.0, 520.0),
              child: const TimelineContainer(),
            ),
          ],
        );

      case WorkspaceFocusMode.normal:
        return Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  _buildLeftPanel(ref, 280),
                  const Expanded(child: PreviewPanel()),
                  const PropertiesPanel(),
                ],
              ),
            ),
            _buildVerticalSplitter(context, ref),
            SizedBox(
              height: timelineHeight.clamp(200.0, 520.0),
              child: const TimelineContainer(),
            ),
          ],
        );
    }
  }

  Widget _buildVerticalSplitter(BuildContext context, WidgetRef ref) {
    bool hovering = false;
    return StatefulBuilder(
      builder: (ctx, setSplitterState) {
        final primary = Theme.of(ctx).colorScheme.primary;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragUpdate: (details) {
            final currentH = ref.read(timelineHeightProvider);
            final screenH = MediaQuery.of(context).size.height;
            final newH = (currentH - details.delta.dy).clamp(160.0, screenH - 220.0);
            ref.read(timelineHeightProvider.notifier).state = newH;
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeUpDown,
            onEnter: (_) => setSplitterState(() => hovering = true),
            onExit: (_) => setSplitterState(() => hovering = false),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 6,
              color: hovering
                  ? primary.withValues(alpha: 0.18)
                  : Theme.of(ctx).cardColor,
              alignment: Alignment.center,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: hovering ? 56 : 36,
                height: 2,
                decoration: BoxDecoration(
                  color: hovering ? primary : Theme.of(ctx).dividerColor,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}