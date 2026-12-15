import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/image_item.dart';
import '../models/project.dart';
import '../providers/project_provider.dart';
import '../providers/selection_provider.dart';
import 'audio_mix_bus.dart';
import 'video_playback_engine.dart';

/// Drives timeline playback.
///
/// Every audible source (audio clips on all audio tracks plus the audio of
/// video clips) is mixed together by [AudioMixBus] and kept aligned to the
/// software timeline clock; the previewed video keeps hardware playback
/// through [VideoPlaybackEngine] and carries its own audio so A/V sync stays
/// exact. Muting a track or clip silences only that source - everything else
/// keeps playing together.
class PlaybackController {
  final Ref _ref;
  final AudioMixBus _mix = AudioMixBus();
  Timer? _timer;
  bool _isTicking = false;
  DateTime? _lastClockTick;
  DateTime _lastVideoDriftSync = DateTime.now();
  DateTime _lastAudioSeek = DateTime.now();
  double _masterVolume = 1.0;

  PlaybackController(this._ref) {
    // Keep the previewed video's volume live when tracks/clips are muted.
    _ref.listen<Project>(projectProvider, (_, _) {
      final project = _ref.read(projectProvider);
      final activeVid = _findActiveVideoClip(
        project,
        _ref.read(playheadPositionProvider),
      );
      if (activeVid != null &&
          VideoPlaybackEngine.currentClipId == activeVid.id) {
        final isVideoMuted = !AudioMixBus.isVideoAudible(project, activeVid);
        VideoPlaybackEngine.setVolume(isVideoMuted ? 0.0 : 100.0);
      }
    });
  }

  void stopAudioIfActive(String clipId) {
    _mix.stopClip(clipId);
  }

  ImageItem? _findActiveVideoClip(Project project, int timelineMs) {
    for (final img in project.images) {
      if (img.isVideo && img.startMs <= timelineMs && timelineMs < img.endMs) {
        return img;
      }
    }
    return null;
  }

  void scrub(int targetMs) {
    if (_ref.read(isPlayingProvider)) pause();
    final total = _ref.read(projectProvider).totalDurationMs;
    final clamped = targetMs.clamp(0, total);
    _ref.read(playheadPositionProvider.notifier).state = clamped;
    _ref.read(playheadMicrosProvider.notifier).state = clamped * 1000;
    _syncVideoAudioSeek(clamped, false);
  }

  void setLiveVolume(double volume) {
    _masterVolume = volume.clamp(0.0, 1.0);
    _mix.setMasterVolume(_masterVolume);
  }

  void _startClock() {
    _timer?.cancel();
    _lastClockTick = DateTime.now();
    _timer = Timer.periodic(const Duration(milliseconds: 16), (timer) async {
      if (!_ref.read(isPlayingProvider)) return;
      // v22: the clock advances on EVERY tick - action words flip exactly on
      // their cue even while the audio mixer is still busy (a slow sync used
      // to stall the clock and make words arrive late "sometimes"). Truncating
      // to whole milliseconds would run it behind the real audio; millionths
      // of a second keep the captions locked to what is being said.
      final now = DateTime.now();
      final elapsedUs = _lastClockTick != null
          ? now.difference(_lastClockTick!).inMicroseconds
          : 50000;
      _lastClockTick = now;
      final project = _ref.read(projectProvider);
      final totalMs = project.totalDurationMs;

      final int curUs = max(_ref.read(playheadMicrosProvider), _ref.read(playheadPositionProvider) * 1000) + elapsedUs;
      int cur = curUs ~/ 1000;
      if (cur >= totalMs) {
        await pause();
        _ref.read(playheadPositionProvider.notifier).state = 0;
        _ref.read(playheadMicrosProvider.notifier).state = 0;
        return;
      }
      _ref.read(playheadPositionProvider.notifier).state = cur;
      _ref.read(playheadMicrosProvider.notifier).state = curUs;

      // Mixing + video housekeeping is single-flight so it can never stall
      // the clock above.
      if (_isTicking) return;
      _isTicking = true;
      try {
        // Mix every audible source at the playhead (audio clips + video
        // audio), except the previewed video which keeps its own hardware
        // audio below.
        final activeVid = _findActiveVideoClip(project, cur);
        await _mix.syncAt(
          timelineMs: cur,
          project: project,
          playing: true,
          previewVideoClipId: activeVid?.id,
        );

        // Keep hardware video playback tightly synchronized with the timeline
        // clock (v22: the old 600 ms slop let the heard words drift away from
        // the captions; 200 ms bounds the worst-case slip).
        if (activeVid != null) {
          final isVideoMuted = !AudioMixBus.isVideoAudible(project, activeVid);
          final expectedOffset = _calculateVideoSourceOffset(activeVid, cur);

          if (VideoPlaybackEngine.currentClipId != activeVid.id ||
              (!VideoPlaybackEngine.isPlaying &&
                  !VideoPlaybackEngine.isOpening)) {
            // Open a new clip (or resume a stalled one).
            await VideoPlaybackEngine.playVideo(
              activeVid,
              expectedOffset,
              isMuted: isVideoMuted,
            );
          } else if (VideoPlaybackEngine.isPlaying) {
            final vidOffset = VideoPlaybackEngine.positionMs;
            if ((vidOffset - expectedOffset).abs() > 200 &&
                now.difference(_lastVideoDriftSync).inMilliseconds > 800) {
              _lastVideoDriftSync = now;
              await VideoPlaybackEngine.seekVideo(expectedOffset);
            }
          }
        } else {
          if (VideoPlaybackEngine.isPlaying) {
            await VideoPlaybackEngine.pauseVideo();
          }
        }
      } finally {
        _isTicking = false;
      }
    });
  }

  Future<void> togglePlayPause() async =>
      _ref.read(isPlayingProvider) ? await pause() : await play();

  Future<void> play() async {
    final project = _ref.read(projectProvider);
    if (project.totalDurationMs <= 0) return;
    final cur = _ref.read(playheadPositionProvider);
    final startMs = cur >= project.totalDurationMs ? 0 : cur;
    _ref.read(playheadPositionProvider.notifier).state = startMs;
    _ref.read(playheadMicrosProvider.notifier).state = startMs * 1000;
    _ref.read(isPlayingProvider.notifier).state = true;

    _mix.setMasterVolume(_masterVolume);
    final video = _findActiveVideoClip(project, startMs);
    await _mix.syncAt(
      timelineMs: startMs,
      project: project,
      playing: true,
      previewVideoClipId: video?.id,
    );

    // Start hardware-accelerated video playback.
    if (video != null) {
      final isVideoMuted = !AudioMixBus.isVideoAudible(project, video);
      final offsetMs = _calculateVideoSourceOffset(video, startMs);
      await VideoPlaybackEngine.playVideo(
        video,
        offsetMs,
        isMuted: isVideoMuted,
      );
    }

    _startClock();
  }

  Future<void> pause() async {
    _timer?.cancel();
    _timer = null;
    try {
      await _mix.pauseAll();
    } catch (_) {}
    await VideoPlaybackEngine.pauseVideo();
    _ref.read(isPlayingProvider.notifier).state = false;
  }

  Future<void> _syncVideoAudioSeek(int clamped, bool isPlaying) async {
    final project = _ref.read(projectProvider);
    final video = _findActiveVideoClip(project, clamped);
    if (video != null) {
      final isVideoMuted = !AudioMixBus.isVideoAudible(project, video);
      final offsetMs = _calculateVideoSourceOffset(video, clamped);
      if (isPlaying) {
        await VideoPlaybackEngine.playVideo(
          video,
          offsetMs,
          isMuted: isVideoMuted,
        );
      } else {
        await VideoPlaybackEngine.prepareVideo(video, offsetMs);
      }
    } else {
      await VideoPlaybackEngine.pauseVideo();
    }
  }

  int _calculateVideoSourceOffset(ImageItem video, int playheadMs) {
    final offsetInClip = (playheadMs - video.startMs).clamp(0, video.durationMs);
    final fileOffset = video.sourceStartOffsetMs + offsetInClip;
    if (video.sourceDurationMs != null && video.sourceDurationMs! > 0) {
      return fileOffset.clamp(0, video.sourceDurationMs!);
    }
    return fileOffset;
  }

  Future<void> seek(int targetMs, {bool syncAudioImmediately = false}) async {
    final project = _ref.read(projectProvider);
    final clamped = targetMs.clamp(0, project.totalDurationMs);
    _ref.read(playheadPositionProvider.notifier).state = clamped;
    _ref.read(playheadMicrosProvider.notifier).state = clamped * 1000;
    final isPlaying = _ref.read(isPlayingProvider);
    final video = _findActiveVideoClip(project, clamped);

    if (isPlaying ||
        syncAudioImmediately ||
        DateTime.now().difference(_lastAudioSeek).inMilliseconds > 75) {
      _lastAudioSeek = DateTime.now();
      await _mix.syncAt(
        timelineMs: clamped,
        project: project,
        playing: isPlaying,
        previewVideoClipId: video?.id,
      );
    }

    await _syncVideoAudioSeek(clamped, isPlaying);
  }

  void stepNext() {
    final p = _ref.read(projectProvider), cur = _ref.read(playheadPositionProvider);
    for (final img in p.images) {
      if (img.startMs > cur + 100) {
        seek(img.startMs, syncAudioImmediately: true);
        ref.read(selectedImageIdProvider.notifier).state = img.id;
        return;
      }
    }
  }

  void stepPrevious() {
    final p = _ref.read(projectProvider), cur = _ref.read(playheadPositionProvider);
    for (int i = p.images.length - 1; i >= 0; i--) {
      if (p.images[i].startMs < cur - 200) {
        seek(p.images[i].startMs, syncAudioImmediately: true);
        ref.read(selectedImageIdProvider.notifier).state = p.images[i].id;
        return;
      }
    }
    seek(0, syncAudioImmediately: true);
  }

  Ref get ref => _ref;

  void dispose() {
    _timer?.cancel();
    _mix.dispose();
    VideoPlaybackEngine.dispose();
  }
}

final playbackControllerProvider = Provider<PlaybackController>((ref) {
  final controller = PlaybackController(ref);
  ref.onDispose(() => controller.dispose());
  return controller;
});
