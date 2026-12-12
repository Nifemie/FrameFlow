import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/time_parser.dart';
import '../../../models/audio_clip_item.dart';
import '../../../models/image_item.dart';
import '../../../models/project.dart';
import '../../../models/text_overlay_item.dart';
import '../../../models/timeline_track_item.dart';
import '../../../providers/project_provider.dart';
import '../../../providers/selection_provider.dart';
import '../../../providers/theme_provider.dart';
import '../../../services/video_metadata_service.dart';
import '../../timeline/widgets/asset_context_menus.dart';
import '../../timestamps/widgets/bulk_timestamp_dialog.dart';
import 'folder_import_dialog.dart';
import 'image_card.dart';
import '../../../core/widgets/theme_gradient_mask.dart';

class ImageListView extends ConsumerStatefulWidget {
  const ImageListView({super.key});

  @override
  ConsumerState<ImageListView> createState() => _ImageListViewState();
}

class _ImageListViewState extends ConsumerState<ImageListView> {
  String _targetTrack = 'all';
  bool _filtersExpanded = true;
  bool _gridView = false;
  String? _imageAnchorId;
  String? _audioAnchorId;
  String? _textAnchorId;

  String _imageDestinationTrack() {
    final tracks = ref.read(projectProvider).effectiveTracks;
    if (_targetTrack != 'all') {
      final selected = tracks.where((t) => t.id == _targetTrack).firstOrNull;
      if (selected?.isVideoOrBg == true) return selected!.id;
    }
    return tracks.where((t) => t.type == TrackType.mainVideo).firstOrNull?.id ??
        tracks.where((t) => t.isVideoOrBg).firstOrNull?.id ??
        'track_v1';
  }

  Future<void> _pickImages() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        ...AppConstants.supportedVideoExtensions,
        ...AppConstants.supportedImageExtensions,
      ],
      allowMultiple: true,
    );
    if (result != null) _addPaths(result.paths.whereType<String>().toList());
  }

  Future<void> _pickFolder() async {
    final folderPath = await FilePicker.platform.getDirectoryPath();
    if (folderPath == null || !mounted) return;
    showDialog(
      context: context,
      builder: (_) => FolderImportDialog(
        directoryPath: folderPath,
        onImportConfirmed: (paths, stamps) => _addPaths(paths, stamps),
      ),
    );
  }

  void _addPaths(List<String> paths, [List<String>? timestamps]) {
    if (paths.isEmpty) return;
    final targetTrack = _imageDestinationTrack();
    final playheadMs = ref.read(playheadPositionProvider);
    ref
        .read(projectProvider.notifier)
        .addImages(paths, trackId: targetTrack, insertAtMs: playheadMs);
    if (timestamps != null && timestamps.isNotEmpty) {
      ref
          .read(projectProvider.notifier)
          .applyBulkTimestamps(timestamps, trackId: targetTrack);
    }
  }

  List<ImageItem> _imagesForSelection() {
    final project = ref.read(projectProvider);
    final images = _targetTrack == 'all'
        ? List<ImageItem>.from(project.images)
        : project.images.where((i) => i.trackId == _targetTrack).toList();
    images.sort((a, b) => a.startMs.compareTo(b.startMs));
    return images;
  }

  List<AudioClipItem> _audioForSelection() {
    final project = ref.read(projectProvider);
    final audio =
        project.effectiveAudioClips
            .where((a) => _targetTrack == 'all' || a.trackId == _targetTrack)
            .toList()
          ..sort((a, b) => a.startTimelineMs.compareTo(b.startTimelineMs));
    return audio;
  }

  List<TextOverlayItem> _textForSelection() {
    final project = ref.read(projectProvider);
    final firstTextTrack = project.effectiveTracks
        .where((t) => t.type == TrackType.text)
        .firstOrNull
        ?.id;
    final text = project.textOverlays.where((item) {
      final owner = item.trackId ?? firstTextTrack;
      return _targetTrack == 'all' || owner == _targetTrack;
    }).toList()..sort((a, b) => a.startMs.compareTo(b.startMs));
    return text;
  }

  void _selectImage(ImageItem item) {
    var all = _imagesForSelection();
    if (_targetTrack == 'all' && _imageAnchorId != null) {
      final anchorTrack = ref
          .read(projectProvider)
          .images
          .where((i) => i.id == _imageAnchorId)
          .firstOrNull
          ?.trackId;
      if (anchorTrack != null) {
        all = all.where((i) => i.trackId == anchorTrack).toList();
      }
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final control = HardwareKeyboard.instance.isControlPressed;
    if (shift && _imageAnchorId != null) {
      final anchor = all.indexWhere((i) => i.id == _imageAnchorId);
      final clicked = all.indexWhere((i) => i.id == item.id);
      if (anchor >= 0 && clicked >= 0) {
        SelectionHelper.selectImage(ref, item.id);
        ref.read(selectedClipIdsProvider.notifier).state = all
            .sublist(
              anchor < clicked ? anchor : clicked,
              (anchor > clicked ? anchor : clicked) + 1,
            )
            .map((i) => i.id)
            .toSet();
        ref.read(selectedImageIdProvider.notifier).state = item.id;
        return;
      }
    }
    if (control) {
      final selected = Set<String>.from(ref.read(selectedClipIdsProvider));
      if (selected.contains(item.id)) {
        selected.remove(item.id);
      } else {
        selected.add(item.id);
      }
      SelectionHelper.selectImage(ref, item.id);
      ref.read(selectedClipIdsProvider.notifier).state = selected;
      ref.read(selectedImageIdProvider.notifier).state =
          selected.contains(item.id) ? item.id : selected.lastOrNull;
      return;
    }
    _imageAnchorId = item.id;
    _audioAnchorId = null;
    _textAnchorId = null;
    SelectionHelper.selectImage(ref, item.id);
  }

  void _selectAudio(AudioClipItem item) {
    var all = _audioForSelection();
    if (_targetTrack == 'all' && _audioAnchorId != null) {
      final anchorTrack = ref
          .read(projectProvider)
          .effectiveAudioClips
          .where((a) => a.id == _audioAnchorId)
          .firstOrNull
          ?.trackId;
      if (anchorTrack != null) {
        all = all.where((a) => a.trackId == anchorTrack).toList();
      }
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (shift && _audioAnchorId != null) {
      final anchor = all.indexWhere((a) => a.id == _audioAnchorId);
      final clicked = all.indexWhere((a) => a.id == item.id);
      if (anchor >= 0 && clicked >= 0) {
        SelectionHelper.selectAudioClip(ref, item.id);
        ref.read(selectedAudioClipIdsProvider.notifier).state = all
            .sublist(
              anchor < clicked ? anchor : clicked,
              (anchor > clicked ? anchor : clicked) + 1,
            )
            .map((a) => a.id)
            .toSet();
        ref.read(selectedAudioClipIdProvider.notifier).state = item.id;
        return;
      }
    }
    _audioAnchorId = item.id;
    _imageAnchorId = null;
    _textAnchorId = null;
    SelectionHelper.selectAudioClip(ref, item.id);
  }

  void _selectText(TextOverlayItem item) {
    var all = _textForSelection();
    if (_targetTrack == 'all' && _textAnchorId != null) {
      final project = ref.read(projectProvider);
      final firstTextTrack = project.effectiveTracks
          .where((t) => t.type == TrackType.text)
          .firstOrNull
          ?.id;
      final anchor = project.textOverlays
          .where((t) => t.id == _textAnchorId)
          .firstOrNull;
      final anchorTrack = anchor?.trackId ?? firstTextTrack;
      if (anchorTrack != null) {
        all = all
            .where((t) => (t.trackId ?? firstTextTrack) == anchorTrack)
            .toList();
      }
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (shift && _textAnchorId != null) {
      final anchor = all.indexWhere((t) => t.id == _textAnchorId);
      final clicked = all.indexWhere((t) => t.id == item.id);
      if (anchor >= 0 && clicked >= 0) {
        SelectionHelper.selectTextOverlay(ref, item.id);
        ref.read(selectedTextOverlayIdsProvider.notifier).state = all
            .sublist(
              anchor < clicked ? anchor : clicked,
              (anchor > clicked ? anchor : clicked) + 1,
            )
            .map((t) => t.id)
            .toSet();
        ref.read(selectedTextOverlayIdProvider.notifier).state = item.id;
        return;
      }
    }
    _textAnchorId = item.id;
    _imageAnchorId = null;
    _audioAnchorId = null;
    SelectionHelper.selectTextOverlay(ref, item.id);
  }

  void _deleteSelected() {
    final notifier = ref.read(projectProvider.notifier);
    final imageIds = ref.read(selectedClipIdsProvider);
    final selectedImage = ref.read(selectedImageIdProvider);
    final idsToDelete = imageIds.isNotEmpty
        ? imageIds
        : (selectedImage == null ? <String>{} : {selectedImage});
    if (idsToDelete.isNotEmpty) notifier.removeClipsPreservingGaps(idsToDelete);

    final audioIds = ref.read(selectedAudioClipIdsProvider);
    final selectedAudio = ref.read(selectedAudioClipIdProvider);
    final audioToDelete = audioIds.isNotEmpty
        ? audioIds
        : (selectedAudio == null ? <String>{} : {selectedAudio});
    for (final id in audioToDelete) {
      notifier.deleteAudioClip(id);
    }

    final textIds = ref.read(selectedTextOverlayIdsProvider);
    final selectedText = ref.read(selectedTextOverlayIdProvider);
    final textToDelete = textIds.isNotEmpty
        ? textIds
        : (selectedText == null ? <String>{} : {selectedText});
    if (textToDelete.isNotEmpty) notifier.deleteTextOverlays(textToDelete);

    SelectionHelper.clearAll(ref);
  }

  int _trackItemCount(Project project, TimelineTrackItem track) {
    if (track.type == TrackType.audio) {
      return project.effectiveAudioClips
          .where((a) => a.trackId == track.id)
          .length;
    }
    if (track.type == TrackType.text) {
      final firstTextTrack = project.effectiveTracks
          .where((t) => t.type == TrackType.text)
          .firstOrNull
          ?.id;
      return project.textOverlays
          .where(
            (t) =>
                t.trackId == track.id ||
                (t.trackId == null && track.id == firstTextTrack),
          )
          .length;
    }
    return project.images.where((i) => i.trackId == track.id).length;
  }

  @override
  Widget build(BuildContext context) {
    final project = ref.watch(projectProvider);
    final selectedImages = ref.watch(selectedClipIdsProvider);
    final selectedImageId = ref.watch(selectedImageIdProvider);
    final selectedAudios = ref.watch(selectedAudioClipIdsProvider);
    final selectedAudioId = ref.watch(selectedAudioClipIdProvider);
    final selectedTexts = ref.watch(selectedTextOverlayIdsProvider);
    final selectedTextId = ref.watch(selectedTextOverlayIdProvider);
    final tracks = project.effectiveTracks;
    final theme = ref.watch(themeProvider);
    final totalItems =
        project.images.length +
        project.effectiveAudioClips.length +
        project.textOverlays.length;
    final selectedCount =
        (selectedImages.isNotEmpty
            ? selectedImages.length
            : (selectedImageId == null ? 0 : 1)) +
        (selectedAudios.isNotEmpty
            ? selectedAudios.length
            : (selectedAudioId == null ? 0 : 1)) +
        (selectedTexts.isNotEmpty
            ? selectedTexts.length
            : (selectedTextId == null ? 0 : 1));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(
            children: [
              Expanded(
                child: ThemeGradientMask(
                  role: 'text',
                  child: Text(
                    'Clips ($totalItems)',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: theme.textColor,
                    ),
                  ),
                ),
              ),
              if (selectedCount > 0)
                IconButton(
                  tooltip: 'Delete $selectedCount selected timeline item(s)',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: _deleteSelected,
                  icon: ThemeGradientMask(
                    role: 'error',
                    child: Icon(
                      Icons.delete_outline,
                      size: 16,
                      color: AppColors.errorRed,
                    ),
                  ),
                ),
              IconButton(
                icon: theme.iconWithGradient(
                  'addColorMatte',
                  ThemeGradientMask(
                    iconId: 'addColorMatte',
                    child: Icon(
                      Icons.palette_outlined,
                      size: 16,
                      color: theme.iconColor('addColorMatte', AppColors.matte),
                    ),
                  ),
                ),
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: 'Add Color Matte',
                splashRadius: 14,
                onPressed: () {
                  final underlay = tracks
                      .where((t) => t.type == TrackType.backgroundUnderlay)
                      .firstOrNull;
                  ref
                      .read(projectProvider.notifier)
                      .addColorBackground(
                        trackId: _targetTrack == 'all'
                            ? (underlay?.id ?? 'track_v1')
                            : _targetTrack,
                      );
                },
              ),
              IconButton(
                icon: theme.iconWithGradient(
                  'bulkTimestamps',
                  ThemeGradientMask(
                    iconId: 'bulkTimestamps',
                    child: Icon(
                      Icons.playlist_add_check,
                      size: 16,
                      color: theme.iconColor(
                        'bulkTimestamps',
                        theme.buttonColor,
                      ),
                    ),
                  ),
                ),
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: 'Bulk paste timestamps or CSV',
                splashRadius: 14,
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => const BulkTimestampDialog(),
                ),
              ),
              IconButton(
                icon: theme.iconWithGradient(
                  'importFolder',
                  ThemeGradientMask(
                    iconId: 'importFolder',
                    child: Icon(
                      Icons.folder_open,
                      size: 16,
                      color: theme.iconColor('importFolder', theme.buttonColor),
                    ),
                  ),
                ),
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                tooltip: 'Import folder of images',
                splashRadius: 14,
                onPressed: _pickFolder,
              ),
              const SizedBox(width: 4),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.buttonColor,
                  foregroundColor: theme.buttonForegroundColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  minimumSize: const Size(0, 28),
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                onPressed: _pickImages,
                icon: ThemeGradientMask(
                  role: 'buttonText',
                  child: const Icon(Icons.add_photo_alternate, size: 13),
                ),
                label: ThemeGradientMask(
                  role: 'buttonText',
                  child: const Text('Add'),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _filtersExpanded
                    ? Wrap(
                        spacing: 4,
                        runSpacing: 3,
                        children: [
                          _buildFilterChip(
                            'all',
                            'All ($totalItems)',
                            theme.buttonColor,
                          ),
                          for (final track in tracks)
                            _buildFilterChip(
                              track.id,
                              '${track.name} (${_trackItemCount(project, track)})',
                              track.type == TrackType.audio
                                  ? Theme.of(context).colorScheme.primary
                                  : (track.type == TrackType.text
                                        ? AppColors.accentPurple
                                        : theme.buttonColor),
                            ),
                        ],
                      )
                    : Wrap(
                        spacing: 4,
                        runSpacing: 3,
                        children: [
                          _buildFilterChip(
                            'all',
                            'All ($totalItems)',
                            theme.buttonColor,
                          ),
                          if (_targetTrack != 'all')
                            for (final track in tracks.where(
                              (t) => t.id == _targetTrack,
                            ))
                              _buildFilterChip(
                                track.id,
                                '${track.name} (${_trackItemCount(project, track)})',
                                track.type == TrackType.audio
                                    ? Theme.of(context).colorScheme.primary
                                    : (track.type == TrackType.text
                                          ? AppColors.accentPurple
                                          : theme.buttonColor),
                              ),
                        ],
                      ),
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: _gridView
                    ? 'Switch to list view'
                    : 'Switch to grid view',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 25,
                  height: 25,
                ),
                padding: EdgeInsets.zero,
                onPressed: () => setState(() => _gridView = !_gridView),
                icon: ThemeGradientMask(
                  role: 'button',
                  child: Icon(
                    _gridView ? Icons.view_list : Icons.grid_view,
                    size: 15,
                    color: theme.buttonColor,
                  ),
                ),
              ),
              IconButton(
                tooltip: _filtersExpanded
                    ? 'Collapse track filters'
                    : 'Expand track filters',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 25,
                  height: 25,
                ),
                padding: EdgeInsets.zero,
                onPressed: () =>
                    setState(() => _filtersExpanded = !_filtersExpanded),
                icon: ThemeGradientMask(
                  role: 'mutedText',
                  child: Icon(
                    _filtersExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 17,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        ThemeGradientMask(
          role: 'border',
          child: Divider(height: 1, color: Theme.of(context).dividerColor),
        ),
        Expanded(
          child: _targetTrack == 'all'
              ? ListView(
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    for (final track in tracks)
                      _buildTrackSection(track, project),
                  ],
                )
              : Builder(
                  builder: (context) {
                    final track = tracks
                        .where((t) => t.id == _targetTrack)
                        .firstOrNull;
                    if (track == null) return const SizedBox.shrink();
                    return ListView(
                      padding: const EdgeInsets.only(bottom: 8),
                      children: [_buildTrackSection(track, project)],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildTrackSection(TimelineTrackItem track, Project project) {
    final count = _trackItemCount(project, track);
    final rows = switch (track.type) {
      TrackType.audio => _buildAudioRows(
        project.effectiveAudioClips
            .where((a) => a.trackId == track.id)
            .toList(),
      ),
      TrackType.text => _buildTextRows(_textsForTrack(project, track)),
      _ => _buildImageRows(
        project.images.where((i) => i.trackId == track.id).toList(),
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(7, 6, 7, 3),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            children: [
              ThemeGradientMask(
                role: 'button',
                child: Icon(
                  track.type == TrackType.audio
                      ? Icons.audiotrack
                      : (track.type == TrackType.text
                            ? Icons.subtitles_outlined
                            : Icons.video_collection_outlined),
                  size: 13,
                  color: track.type == TrackType.audio
                      ? Theme.of(context).colorScheme.primary
                      : (track.type == TrackType.text
                            ? AppColors.accentPurple
                            : Theme.of(context).colorScheme.primary),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: ThemeGradientMask(
                  role: 'secondaryText',
                  child: Text(
                    track.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              ThemeGradientMask(
                role: 'mutedText',
                child: Text('$count', style: const TextStyle(fontSize: 9.5)),
              ),
            ],
          ),
        ),
        if (count == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 3, 8, 6),
            child: ThemeGradientMask(
              role: 'mutedText',
              child: Text(
                'No items on this track',
                style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
              ),
            ),
          )
        else
          ...rows,
      ],
    );
  }

  List<TextOverlayItem> _textsForTrack(
    Project project,
    TimelineTrackItem track,
  ) {
    final firstTextTrack = project.effectiveTracks
        .where((t) => t.type == TrackType.text)
        .firstOrNull
        ?.id;
    return project.textOverlays
        .where(
          (t) =>
              t.trackId == track.id ||
              (t.trackId == null && track.id == firstTextTrack),
        )
        .toList()
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
  }

  List<Widget> _buildImageRows(List<ImageItem> images) {
    images.sort((a, b) => a.startMs.compareTo(b.startMs));
    if (_gridView) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final availableWidth = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 240.0;
              const spacing = 5.0;
              final columns = ((availableWidth + spacing) / 145)
                  .round()
                  .clamp(1, 5)
                  .toInt();
              final tileWidth =
                  (availableWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final item in images)
                    _buildImageGridTile(item, width: tileWidth),
                ],
              );
            },
          ),
        ),
      ];
    }
    return [
      for (int index = 0; index < images.length; index++)
        _buildImageRow(images[index], images, index),
    ];
  }

  Widget _buildImageGridTile(ImageItem item, {required double width}) {
    final selected =
        ref.watch(selectedClipIdsProvider).contains(item.id) ||
        ref.watch(selectedImageIdProvider) == item.id;
    final thumbPath = item.isVideo
        ? VideoMetadataService.getCachedThumbnail(item.filePath)
        : null;
    return GestureDetector(
      onTap: () => _selectImage(item),
      onSecondaryTapUp: (details) => AssetContextMenus.showMediaClipMenu(
        context: context,
        ref: ref,
        globalPosition: details.globalPosition,
        item: item,
      ),
      child: Container(
        width: width,
        height: width * 0.9,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).dividerColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (item.isColorBackground)
              Container(
                decoration: BoxDecoration(
                  color:
                      item.backgroundColor ??
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  gradient: item.backgroundGradient?.toGradient(),
                ),
                child: const Center(
                  child: Icon(Icons.palette_outlined, color: Colors.white70),
                ),
              )
            else if (item.isVideo &&
                thumbPath != null &&
                File(thumbPath).existsSync())
              Image.file(
                File(thumbPath),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _gridVideoFallback(),
              )
            else if (item.isVideo)
              _gridVideoFallback()
            else
              Image.file(
                File(item.filePath),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                color: Colors.black.withValues(alpha: 0.72),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      TimeParser.formatStandard(item.startMs),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 8,
                        fontFamily: 'Consolas',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gridVideoFallback() => Container(
    color: Colors.black87,
    child: Center(
      child: Icon(
        Icons.videocam_rounded,
        size: 22,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  Widget _buildImageRow(ImageItem item, List<ImageItem> images, int index) {
    final selectedIds = ref.watch(selectedClipIdsProvider);
    final selectedId = ref.watch(selectedImageIdProvider);
    final isSelected = selectedIds.contains(item.id) || selectedId == item.id;
    return DragTarget<ImageItem>(
      key: ValueKey('clip_list_${item.id}'),
      onWillAcceptWithDetails: (details) => details.data.id != item.id,
      onAcceptWithDetails: (details) {
        final draggedIdx = images.indexWhere((i) => i.id == details.data.id);
        final insertBefore = draggedIdx < 0 || draggedIdx > index;
        ref
            .read(projectProvider.notifier)
            .reorderAndOccupy(
              details.data.id,
              item.id,
              insertBefore: insertBefore,
            );
      },
      builder: (context, candidateData, _) => Draggable<ImageItem>(
        data: item,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: 230,
            child: Opacity(
              opacity: 0.88,
              child: ImageCard(
                item: item,
                isSelected: true,
                onTap: () {},
                onRemove: () {},
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(
          opacity: 0.35,
          child: _imageCard(item, images, isSelected),
        ),
        child: Container(
          decoration: candidateData.isNotEmpty
              ? BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    ),
                  ),
                )
              : null,
          child: _imageCard(item, images, isSelected),
        ),
      ),
    );
  }

  Widget _imageCard(ImageItem item, List<ImageItem> images, bool isSelected) {
    return GestureDetector(
      onSecondaryTapUp: (details) => AssetContextMenus.showMediaClipMenu(
        context: context,
        ref: ref,
        globalPosition: details.globalPosition,
        item: item,
      ),
      child: ImageCard(
        item: item,
        isSelected: isSelected,
        onTap: () => _selectImage(item),
        onRemove: () {
          ref.read(projectProvider.notifier).removeImage(item.id);
          if (ref.read(selectedImageIdProvider) == item.id) {
            SelectionHelper.clearAll(ref);
          }
        },
      ),
    );
  }

  List<Widget> _buildAudioRows(List<AudioClipItem> clips) {
    clips.sort((a, b) => a.startTimelineMs.compareTo(b.startTimelineMs));
    return [
      for (final clip in clips)
        Builder(
          builder: (context) {
            final selectedIds = ref.watch(selectedAudioClipIdsProvider);
            final selectedId = ref.watch(selectedAudioClipIdProvider);
            final isSelected =
                selectedIds.contains(clip.id) || selectedId == clip.id;
            final accent = Theme.of(context).colorScheme.primary;
            return GestureDetector(
              onTap: () => _selectAudio(clip),
              onSecondaryTapUp: (details) =>
                  AssetContextMenus.showAudioClipMenu(
                    context: context,
                    ref: ref,
                    globalPosition: details.globalPosition,
                    clip: clip,
                  ),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? accent.withValues(alpha: 0.15)
                      : Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: isSelected ? accent : Theme.of(context).dividerColor,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.audiotrack, size: 16, color: accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ThemeGradientMask(
                            role: 'text',
                            child: Text(
                              clip.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          ThemeGradientMask(
                            role: 'secondaryText',
                            child: Text(
                              '${TimeParser.formatStandard(clip.startTimelineMs)} - ${TimeParser.formatStandard(clip.endTimelineMs)}',
                              style: const TextStyle(
                                fontSize: 9,
                                fontFamily: 'Consolas',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
    ];
  }

  List<Widget> _buildTextRows(List<TextOverlayItem> overlays) {
    overlays.sort((a, b) => a.startMs.compareTo(b.startMs));
    return [
      for (final item in overlays)
        Builder(
          builder: (context) {
            final selectedIds = ref.watch(selectedTextOverlayIdsProvider);
            final selectedId = ref.watch(selectedTextOverlayIdProvider);
            final isSelected =
                selectedIds.contains(item.id) || selectedId == item.id;
            final accent = AppColors.accentPurple;
            final endMs = item.startMs + item.durationMs;
            return GestureDetector(
              onTap: () => _selectText(item),
              onSecondaryTapUp: (details) =>
                  AssetContextMenus.showTextOverlayMenu(
                    context: context,
                    ref: ref,
                    globalPosition: details.globalPosition,
                    item: item,
                  ),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? accent.withValues(alpha: 0.14)
                      : Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: isSelected ? accent : Theme.of(context).dividerColor,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.subtitles_outlined, size: 15, color: accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ThemeGradientMask(
                            role: 'text',
                            child: Text(
                              item.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          ThemeGradientMask(
                            role: 'secondaryText',
                            child: Text(
                              '${TimeParser.formatStandard(item.startMs)} - ${TimeParser.formatStandard(endMs)}',
                              style: const TextStyle(
                                fontSize: 9,
                                fontFamily: 'Consolas',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
    ];
  }

  Widget _buildFilterChip(String trackKey, String label, Color accentColor) {
    final isSelected = _targetTrack == trackKey;
    return InkWell(
      onTap: () => setState(() => _targetTrack = trackKey),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? accentColor : Theme.of(context).dividerColor,
            width: isSelected ? 1.0 : 0.6,
          ),
        ),
        child: ThemeGradientMask(
          role: 'mutedText',
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? AppColors.textPrimary : AppColors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
