import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../core/constants/app_constants.dart';
import '../models/asset_bin_item.dart';
import '../services/audio_probe_service.dart';

final isLeftPanelCollapsedProvider = StateProvider<bool>((ref) => false);
final leftPanelTabIndexProvider = StateProvider<int>((ref) => 0); // 0 = Clips, 1 = Assets
final assetBinGridViewProvider = StateProvider<bool>((ref) => false);
final selectedAssetBinIdsProvider = StateProvider<Set<String>>((ref) => const {});
final previewedAssetBinIdProvider = StateProvider<String?>((ref) => null);

final assetBinProvider =
    StateNotifierProvider<AssetBinNotifier, List<AssetBinItem>>(
  (ref) => AssetBinNotifier(),
);

class AssetBinNotifier extends StateNotifier<List<AssetBinItem>> {
  static const _uuid = Uuid();

  AssetBinNotifier() : super(const []);

  void addFiles(List<String> paths) {
    if (paths.isEmpty) return;
    final current = List<AssetBinItem>.from(state);
    final addedVideos = <({String id, String path})>[];

    for (final path in paths) {
      final ext = p.extension(path).toLowerCase().replaceAll('.', '');
      final isVideo = AppConstants.supportedVideoExtensions.contains(ext);
      final isImg = AppConstants.supportedImageExtensions.contains(ext);
      if (!isVideo && !isImg) continue;

      final id = _uuid.v4();
      current.add(AssetBinItem(
        id: id,
        filePath: path,
        displayName: p.basename(path),
        isVideo: isVideo,
        orderIndex: current.length,
      ));
      if (isVideo) {
        addedVideos.add((id: id, path: path));
      }
    }

    state = current;

    // Probe video durations asynchronously so pre-import trimming knows total length
    for (final v in addedVideos) {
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
    for (int i = 0; i < updated.length; i++) {
      updated[i] = updated[i].copyWith(orderIndex: i);
    }
    state = updated;
  }

  void moveAssetToNumber(String id, int oneBasedNumber) {
    final oldIdx = state.indexWhere((a) => a.id == id);
    if (oldIdx < 0) return;
    final targetIdx = (oneBasedNumber - 1).clamp(0, state.length - 1);
    final updated = List<AssetBinItem>.from(state);
    final item = updated.removeAt(oldIdx);
    updated.insert(targetIdx, item);
    for (int i = 0; i < updated.length; i++) {
      updated[i] = updated[i].copyWith(orderIndex: i);
    }
    state = updated;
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
    final updated = state.where((a) => a.id != id).toList();
    for (int i = 0; i < updated.length; i++) {
      updated[i] = updated[i].copyWith(orderIndex: i);
    }
    state = updated;
  }

  void replaceAsset(String id, String newFilePath) {
    final ext = p.extension(newFilePath).toLowerCase().replaceAll('.', '');
    final isVideo = AppConstants.supportedVideoExtensions.contains(ext);
    final isImg = AppConstants.supportedImageExtensions.contains(ext);
    if (!isVideo && !isImg) return;

    state = state.map((a) {
      if (a.id != id) return a;
      return AssetBinItem(
        id: a.id,
        filePath: newFilePath,
        displayName: p.basename(newFilePath),
        isVideo: isVideo,
        orderIndex: a.orderIndex,
      );
    }).toList();

    if (isVideo) {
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
