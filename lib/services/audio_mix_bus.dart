import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:media_kit/media_kit.dart' as mk;

import '../models/audio_clip_item.dart';
import '../models/image_item.dart';
import '../models/project.dart';
import 'video_playback_engine.dart';

/// Mixes every audible timeline source while playing so playback matches the
/// export mixdown: audio clips on all audio tracks sound together with the
/// audio of video clips. Muting (or hiding) a track or clip silences only that
/// source; everything else keeps playing.
///
/// The previewed video keeps its own hardware audio through
/// [VideoPlaybackEngine]; its id is passed to [syncAt] as
/// [previewVideoClipId] so it is never double-played here. Every other video
/// gets an audio-only media_kit player.
class AudioMixBus {
  final Map<String, AudioPlayer> _audioPlayers = {};
  final Map<String, String> _audioPaths = {};
  final Map<String, double> _audioBaseVolume = {};
  final Map<String, mk.Player> _videoPlayers = {};
  final Map<String, String> _videoPaths = {};
  final Map<String, DateTime> _lastCorrection = {};
  double _masterVolume = 1.0;

  static bool get _isTestEnvironment => VideoPlaybackEngine.isTestEnvironment;

  /// True when [clip]'s audio should sound at play time.
  static bool isAudioClipAudible(Project project, AudioClipItem clip) =>
      project.isTrackVisible(clip.trackId) &&
      !project.isTrackMuted(clip.trackId) &&
      clip.volume > 0;

  /// True when [video]'s audio should sound at play time (same rules the
  /// preview video engine uses).
  static bool isVideoAudible(Project project, ImageItem video) =>
      project.isTrackVisible(video.trackId) &&
      !project.isTrackMuted(video.trackId) &&
      !video.isMuted;

  static int audioSourceOffset(AudioClipItem clip, int playheadMs) {
    final inClip = (playheadMs - clip.startTimelineMs).clamp(0, clip.durationMs);
    return clip.fileStartOffsetMs + inClip;
  }

  static int videoSourceOffset(ImageItem video, int playheadMs) {
    final inClip = (playheadMs - video.startMs).clamp(0, video.durationMs);
    final fileOffset = video.sourceStartOffsetMs + inClip;
    if (video.sourceDurationMs != null && video.sourceDurationMs! > 0) {
      return fileOffset.clamp(0, video.sourceDurationMs!);
    }
    return fileOffset;
  }

  /// Scales every player's output (0.0-1.0 live-volume control).
  void setMasterVolume(double volume) {
    _masterVolume = volume.clamp(0.0, 1.0);
  }

  /// Starts/keeps/players in sync at [timelineMs] and stops any source that is
  /// no longer audible. Cheap to call every tick.
  Future<void> syncAt({
    required int timelineMs,
    required Project project,
    required bool playing,
    String? previewVideoClipId,
  }) async {
    if (_isTestEnvironment) return;

    final wantedAudio = <String, AudioClipItem>{};
    for (final clip in project.effectiveAudioClips) {
      if (timelineMs >= clip.startTimelineMs &&
          timelineMs < clip.endTimelineMs &&
          isAudioClipAudible(project, clip)) {
        wantedAudio[clip.id] = clip;
      }
    }
    final wantedVideo = <String, ImageItem>{};
    for (final img in project.images) {
      if (img.isVideo &&
          timelineMs >= img.startMs &&
          timelineMs < img.endMs &&
          img.id != previewVideoClipId &&
          isVideoAudible(project, img)) {
        wantedVideo[img.id] = img;
      }
    }

    for (final id in _audioPlayers.keys.toList()) {
      if (!wantedAudio.containsKey(id)) await _stopAudio(id);
    }
    for (final id in _videoPlayers.keys.toList()) {
      if (!wantedVideo.containsKey(id)) await _stopVideo(id);
    }

    for (final clip in wantedAudio.values) {
      await _syncAudioClip(clip, timelineMs, playing);
    }
    for (final video in wantedVideo.values) {
      await _syncVideoAudio(video, timelineMs, playing);
    }
  }

  Future<void> _syncAudioClip(
    AudioClipItem clip,
    int timelineMs,
    bool playing,
  ) async {
    final player = _audioPlayers.putIfAbsent(clip.id, AudioPlayer.new);
    try {
      if (_audioPaths[clip.id] != clip.filePath) {
        _audioPaths[clip.id] = clip.filePath;
        await player.setFilePath(clip.filePath);
      }
      final targetVolume = clip.volume.clamp(0.0, 1.0) * _masterVolume;
      if (_audioBaseVolume[clip.id] != targetVolume) {
        _audioBaseVolume[clip.id] = targetVolume;
        await player.setVolume(targetVolume);
      }
      final targetMs = audioSourceOffset(clip, timelineMs);
      if (playing) {
        if (!player.playing) {
          await player.seek(Duration(milliseconds: targetMs));
          await player.play();
        } else {
          final now = DateTime.now();
          final last = _lastCorrection[clip.id];
          final cooledDown =
              last == null || now.difference(last).inMilliseconds > 750;
          if (cooledDown &&
              (player.position.inMilliseconds - targetMs).abs() > 120) {
            _lastCorrection[clip.id] = now;
            await player.seek(Duration(milliseconds: targetMs));
          }
        }
      } else {
        if (player.playing) await player.pause();
        await player.seek(Duration(milliseconds: targetMs));
      }
    } catch (e) {
      debugPrint('AudioMixBus: audio clip ${clip.id} sync failed: $e');
    }
  }

  Future<void> _syncVideoAudio(
    ImageItem video,
    int timelineMs,
    bool playing,
  ) async {
    final player = _videoPlayers.putIfAbsent(video.id, mk.Player.new);
    try {
      final targetMs = videoSourceOffset(video, timelineMs);
      final targetVolume = 100.0 * _masterVolume;
      if (_videoPaths[video.id] != video.filePath) {
        _videoPaths[video.id] = video.filePath;
        await player.open(
          mk.Media(video.filePath, start: Duration(milliseconds: targetMs)),
          play: playing,
        );
        await player.setVolume(targetVolume);
        return;
      }
      if (player.state.volume != targetVolume) {
        await player.setVolume(targetVolume);
      }
      if (playing) {
        if (!player.state.playing) {
          await player.seek(Duration(milliseconds: targetMs));
          await player.play();
        } else {
          final now = DateTime.now();
          final last = _lastCorrection[video.id];
          final cooledDown =
              last == null || now.difference(last).inMilliseconds > 750;
          if (cooledDown &&
              (player.state.position.inMilliseconds - targetMs).abs() > 350) {
            _lastCorrection[video.id] = now;
            await player.seek(Duration(milliseconds: targetMs));
          }
        }
      } else {
        if (player.state.playing) await player.pause();
        await player.seek(Duration(milliseconds: targetMs));
      }
    } catch (e) {
      debugPrint('AudioMixBus: video audio ${video.id} sync failed: $e');
    }
  }

  /// Silences and removes one clip's player (clip deleted/muted externally).
  Future<void> stopClip(String clipId) async {
    await _stopAudio(clipId);
    await _stopVideo(clipId);
  }

  /// Pauses every player without unloading it.
  Future<void> pauseAll() async {
    for (final player in _audioPlayers.values) {
      try {
        if (player.playing) await player.pause();
      } catch (_) {}
    }
    for (final player in _videoPlayers.values) {
      try {
        if (player.state.playing) await player.pause();
      } catch (_) {}
    }
  }

  Future<void> _stopAudio(String clipId) async {
    final player = _audioPlayers.remove(clipId);
    _audioPaths.remove(clipId);
    _audioBaseVolume.remove(clipId);
    _lastCorrection.remove(clipId);
    if (player != null) {
      try {
        await player.dispose();
      } catch (_) {}
    }
  }

  Future<void> _stopVideo(String clipId) async {
    final player = _videoPlayers.remove(clipId);
    _videoPaths.remove(clipId);
    _lastCorrection.remove(clipId);
    if (player != null) {
      try {
        await player.dispose();
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    for (final id in _audioPlayers.keys.toList()) {
      await _stopAudio(id);
    }
    for (final id in _videoPlayers.keys.toList()) {
      await _stopVideo(id);
    }
  }
}
