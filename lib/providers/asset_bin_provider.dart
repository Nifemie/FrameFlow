import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../core/constants/app_constants.dart';
import '../models/asset_bin_item.dart';
import '../services/audio_probe_service.dart';

final isLeftPanelCollapsedProvider = StateProvider<bool>((ref) => false);
final leftPanelTabIndexProvider = StateProvider<int>((ref) => 0); // 0 = Clips, 1 = Assets
final assetBinGridViewProvider = StateProvider<bool>((ref) => false);
final assetBinShowAudioSectionProvider = StateProvider<bool>((ref) => false);
final selectedAssetBinIdsProvider = StateProvider<Set<String>>((ref) => const {});
final previewedAssetBinIdProvider = StateProvider<String?>((ref) => null);

final assetBinProvider =
    StateNotifierProvider<AssetBinNotifier, List<AssetBinItem>>(
  (ref) => AssetBinNotifier(),
);

class AssetBinNotifier extends StateNotifier<List<AssetBinItem>> {
  static const _uuid = Uuid();

  AssetBinNotifier() : super(const []);

  List<AssetBinItem> _reindexed(List<AssetBinItem> items) {
    int mediaIdx = 0;
    int audioIdx = 0;
    return items.map((a) {
      if (a.isAudio) {
        return a.copyWith(orderIndex: audioIdx++);
      } else {
        return a.copyWith(orderIndex: mediaIdx++);
      }
    }).toList();
  }

  void addFiles(List<String> paths) {
    if (paths.isEmpty) return;
    final current = List<AssetBinItem>.from(state);
    final addedTimed = <({String id, String path})>[];

    for (final path in paths) {
      final ext = p.extension(path).toLowerCase().replaceAll('.', '');
      final isVideo = AppConstants.supportedVideoExtensions.contains(ext);
      final isImg = AppConstants.supportedImageExtensions.contains(ext);
      final isAudio = AppConstants.supportedAudioExtensions.contains(ext);
      if (!isVideo && !isImg && !isAudio) continue;

      final id = _uuid.v4();
      current.add(AssetBinItem(
        id: id,
        filePath: path,
        displayName: p.basename(path),
        isVideo: isVideo,
        isAudio: isAudio,
        orderIndex: 0,
      ));
      if (isVideo || isAudio) {
        addedTimed.add((id: id, path: path));
      }
    }

    state = _reindexed(current);

    // Probe video/audio durations asynchronously so pre-import trimming knows total length
    for (final v in addedTimed) {
      AudioProbeService.getAudioDurationMs(v.path).then((dur) {
        if (dur > 0 && mounted) {
          state = state
              .map((a) => a.id == v.id ? a.copyWith(sourceDurationMs: dur) : a)
              .toList();
        }
      });
    }
  }

  void renameAsset(String id, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    state = state.map((a) => a.id == id ? a.copyWith(displayName: trimmed) : a).toList();
  }

  void reorderAsset(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.length) return;
    final updated = List<AssetBinItem>.from(state);
    if (newIndex > oldIndex) newIndex -= 1;
    final clampedNew = newIndex.clamp(0, updated.length - 1);
    final item = updated.removeAt(oldIndex);
    updated.insert(clampedNew, item);
    state = _reindexed(updated);
  }

  void reorderAssetInSection(bool isAudioSection, int oldIndex, int newIndex) {
    final section = state.where((a) => a.isAudio == isAudioSection).toList();
    final others = state.where((a) => a.isAudio != isAudioSection).toList();
    if (oldIndex < 0 || oldIndex >= section.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    final clampedNew = newIndex.clamp(0, section.length - 1);
    final item = section.removeAt(oldIndex);
    section.insert(clampedNew, item);
    state = _reindexed(isAudioSection ? [...others, ...section] : [...section, ...others]);
  }

  void moveAssetToNumber(String id, int oneBasedNumber) {
    final targetItem = state.where((a) => a.id == id).firstOrNull;
    if (targetItem == null) return;
    final section = state.where((a) => a.isAudio == targetItem.isAudio).toList();
    final others = state.where((a) => a.isAudio != targetItem.isAudio).toList();
    final oldIdx = section.indexWhere((a) => a.id == id);
    if (oldIdx < 0) return;
    final targetIdx = (oneBasedNumber - 1).clamp(0, section.length - 1);
    final item = section.removeAt(oldIdx);
    section.insert(targetIdx, item);
    state = _reindexed(targetItem.isAudio ? [...others, ...section] : [...section, ...others]);
  }

  void setVideoTrim(String id, int startMs, int endMs) {
    state = state.map((a) {
      if (a.id != id) return a;
      final maxDur = a.sourceDurationMs;
      final upper = (maxDur != null && maxDur > 0) ? maxDur : endMs;
      final clampedStart = startMs.clamp(0, (upper - 200).clamp(0, upper));
      final clampedEnd = endMs.clamp(clampedStart + 200, upper);
      return a.copyWith(
        sourceStartOffsetMs: clampedStart,
        customEndOffsetMs: clampedEnd,
        sourceDurationMs: a.sourceDurationMs ?? clampedEnd,
      );
    }).toList();
  }

  void removeAsset(String id) {
    state = _reindexed(state.where((a) => a.id != id).toList());
  }

  void replaceAsset(String id, String newFilePath) {
    final ext = p.extension(newFilePath).toLowerCase().replaceAll('.', '');
    final isVideo = AppConstants.supportedVideoExtensions.contains(ext);
    final isImg = AppConstants.supportedImageExtensions.contains(ext);
    final isAudio = AppConstants.supportedAudioExtensions.contains(ext);
    if (!isVideo && !isImg && !isAudio) return;

    state = _reindexed(state.map((a) {
      if (a.id != id) return a;
      return AssetBinItem(
        id: a.id,
        filePath: newFilePath,
        displayName: p.basename(newFilePath),
        isVideo: isVideo,
        isAudio: isAudio,
        orderIndex: a.orderIndex,
      );
    }).toList());

    if (isVideo || isAudio) {
      AudioProbeService.getAudioDurationMs(newFilePath).then((dur) {
        if (dur > 0 && mounted) {
          state = state
              .map((a) => a.id == id ? a.copyWith(sourceDurationMs: dur) : a)
              .toList();
        }
      });
    }
  }

  void clearAll() {
    state = const [];
  }
}
