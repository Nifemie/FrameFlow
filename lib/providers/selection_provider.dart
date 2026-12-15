import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'asset_bin_provider.dart';
import '../models/preview_guide_grid.dart';

/// Workspace Focus Modes as specified in the PRD.
enum WorkspaceFocusMode {
  normal,
  timeline,
  preview,
  media,
}

/// Controls the active workspace layout mode.
final workspaceFocusModeProvider = StateProvider<WorkspaceFocusMode>((ref) => WorkspaceFocusMode.normal);

/// Controls user-customized timeline height in pixels (resizable vertically).
final timelineHeightProvider = StateProvider<double>((ref) => 300.0);

/// Holds the ID of the primary selected ImageItem in the UI.
final selectedImageIdProvider = StateProvider<String?>((ref) => null);

/// Holds the set of all currently selected clip IDs for multi-selection operations.
final selectedClipIdsProvider = StateProvider<Set<String>>((ref) => {});

/// Holds the ID of the currently selected AudioClipItem in the UI.
final selectedAudioClipIdProvider = StateProvider<String?>((ref) => null);

/// Holds the set of all currently selected AudioClipItem IDs for multi-selection.
final selectedAudioClipIdsProvider = StateProvider<Set<String>>((ref) => {});

/// Holds the ID of the primary selected TextOverlayItem in the UI.
final selectedTextOverlayIdProvider = StateProvider<String?>((ref) => null);

/// Holds the set of all currently selected TextOverlayItem IDs for multi-selection.
final selectedTextOverlayIdsProvider = StateProvider<Set<String>>((ref) => {});

/// Holds the current playhead position in milliseconds (0 to project total duration).
final playheadPositionProvider = StateProvider<int>((ref) => 0);

/// Holds the current playhead position in MICROSECONDS. The playback clock
/// accumulates microseconds (never truncated whole milliseconds), so caption
/// word reveals can land finer than a millisecond against the real audio.
final playheadMicrosProvider = StateProvider<int>((ref) => 0);

/// Tracks whether preview playback is currently playing.
final isPlayingProvider = StateProvider<bool>((ref) => false);

/// Tracks timeline horizontal zoom scale factor (1.0 = normal, 2.0 = zoomed in).
final timelineZoomProvider = StateProvider<double>((ref) => 1.0);

/// Tracks whether CapCut-style magnetic snapping is active on the timeline.
final snappingEnabledProvider = StateProvider<bool>((ref) => true);

/// Configurable composition guides and snapping in the preview viewport.
final previewGuideGridProvider = StateProvider<PreviewGuideGrid>((ref) => const PreviewGuideGrid());

/// Preview playback decoding quality (controls decode resolution & filter quality
/// for smooth playback on low-end PCs; never affects final FFmpeg export quality).
enum PreviewQuality {
  high('High', null, FilterQuality.high),
  standard('Standard', 1280, FilterQuality.medium),
  medium('Medium', 854, FilterQuality.low),
  low('Low', 640, FilterQuality.low),
  veryLow('Very Low', 360, FilterQuality.none);

  final String label;
  final int? cacheWidth;
  final FilterQuality filterQuality;
  const PreviewQuality(this.label, this.cacheWidth, this.filterQuality);
}

final previewQualityProvider = StateProvider<PreviewQuality>((ref) => PreviewQuality.medium);

/// Holds the active snap guide line position in milliseconds while dragging/trimming.
final activeSnapLineMsProvider = StateProvider<int?>((ref) => null);

/// Unified selection helpers so clicking any image, video, text, or audio
/// clears conflicting selections and immediately displays that asset's properties.
class SelectionHelper {
  static void selectImage(WidgetRef ref, String id) {
    ref.read(previewedAssetBinIdProvider.notifier).state = null;
    ref.read(selectedAudioClipIdProvider.notifier).state = null;
    ref.read(selectedAudioClipIdsProvider.notifier).state = {};
    ref.read(selectedTextOverlayIdProvider.notifier).state = null;
    ref.read(selectedTextOverlayIdsProvider.notifier).state = {};
    ref.read(selectedClipIdsProvider.notifier).state = {id};
    ref.read(selectedImageIdProvider.notifier).state = id;
  }

  static void selectTextOverlay(WidgetRef ref, String id, {bool additive = false}) {
    ref.read(previewedAssetBinIdProvider.notifier).state = null;
    ref.read(selectedAudioClipIdProvider.notifier).state = null;
    ref.read(selectedAudioClipIdsProvider.notifier).state = {};
    ref.read(selectedImageIdProvider.notifier).state = null;
    ref.read(selectedClipIdsProvider.notifier).state = {};
    if (additive) {
      final current = Set<String>.from(ref.read(selectedTextOverlayIdsProvider));
      if (current.contains(id)) {
        current.remove(id);
      } else {
        current.add(id);
      }
      ref.read(selectedTextOverlayIdsProvider.notifier).state = current;
      ref.read(selectedTextOverlayIdProvider.notifier).state =
          current.contains(id) ? id : current.lastOrNull;
    } else {
      ref.read(selectedTextOverlayIdsProvider.notifier).state = {id};
      ref.read(selectedTextOverlayIdProvider.notifier).state = id;
    }
  }

  static void selectAudioClip(WidgetRef ref, String id, {bool additive = false}) {
    ref.read(previewedAssetBinIdProvider.notifier).state = null;
    ref.read(selectedImageIdProvider.notifier).state = null;
    ref.read(selectedClipIdsProvider.notifier).state = {};
    ref.read(selectedTextOverlayIdProvider.notifier).state = null;
    ref.read(selectedTextOverlayIdsProvider.notifier).state = {};
    if (additive) {
      final current = Set<String>.from(ref.read(selectedAudioClipIdsProvider));
      if (current.contains(id)) {
        current.remove(id);
      } else {
        current.add(id);
      }
      ref.read(selectedAudioClipIdsProvider.notifier).state = current;
      ref.read(selectedAudioClipIdProvider.notifier).state =
          current.contains(id) ? id : current.lastOrNull;
    } else {
      ref.read(selectedAudioClipIdsProvider.notifier).state = {id};
      ref.read(selectedAudioClipIdProvider.notifier).state = id;
    }
  }

  static void clearAll(WidgetRef ref) {
    ref.read(previewedAssetBinIdProvider.notifier).state = null;
    ref.read(selectedImageIdProvider.notifier).state = null;
    ref.read(selectedClipIdsProvider.notifier).state = {};
    ref.read(selectedTextOverlayIdProvider.notifier).state = null;
    ref.read(selectedTextOverlayIdsProvider.notifier).state = {};
    ref.read(selectedAudioClipIdProvider.notifier).state = null;
    ref.read(selectedAudioClipIdsProvider.notifier).state = {};
  }
}
