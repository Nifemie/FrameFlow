import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;
import 'package:flutter/material.dart' show Color, Colors, Offset, Paint, PaintingStyle, Rect, RRect, Radius, Size, BoxFit, applyBoxFit, Alignment, FilterQuality;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../models/asset_animation.dart';
import '../models/asset_transform.dart';
import '../models/audio_clip_item.dart';
import '../models/image_item.dart';
import '../models/project.dart';
import '../models/text_overlay_item.dart';
import '../models/timeline_gap.dart';
import '../models/timeline_marker.dart';
import '../models/voice_over.dart';
import 'text_editing_service.dart';
import 'video_metadata_service.dart';
import 'timing_engine.dart';

class ProjectStorageService {
  /// Converts a Project instance into a JSON-encodable Map.
  static Map<String, dynamic> projectToMap(Project project) {
    return {
      'id': project.id,
      'name': project.name,
      'aspectRatio': project.aspectRatio.name,
      'resolution': project.resolution.name,
      'timingMode': project.timingMode.name,
      'fps': project.fps,
      'scriptText': project.scriptText,
      'voiceOver': project.voiceOver == null
          ? null
          : {
              'filePath': project.voiceOver!.filePath,
              'fileName': project.voiceOver!.fileName,
              'durationMs': project.voiceOver!.durationMs,
            },
      'audioClips': project.audioClips.map((c) => {
        'id': c.id,
        'filePath': c.filePath,
        'fileName': c.fileName,
        'startTimelineMs': c.startTimelineMs,
        'fileStartOffsetMs': c.fileStartOffsetMs,
        'durationMs': c.durationMs,
        'sourceDurationMs': c.sourceDurationMs,
        'volume': c.volume,
        'orderIndex': c.orderIndex,
        'isMarked': c.isMarked,
        'transcriptScript': c.transcriptScript,
        'wordCues': c.wordCues.map((w) => w.toJson()).toList(),
      }).toList(),
      'images': project.images.map((img) => {
        'id': img.id, 'filePath': img.filePath, 'displayName': img.displayName,
        'orderIndex': img.orderIndex, 'userStartTimestampInput': img.userStartTimestampInput,
        'userEndTimestampInput': img.userEndTimestampInput, 'fitMode': img.fitMode.name,
        'backgroundColorValue': img.backgroundColorValue, 'trackId': img.trackId,
        'sourceStartOffsetMs': img.sourceStartOffsetMs,
        'sourceDurationMs': img.sourceDurationMs,
        'isMuted': img.isMuted,
        'isMarked': img.isMarked,
        'transform': img.transform.toJson(),
        'animations': img.animations.map((a) => a.toJson()).toList(),
      }).toList(),
      'textOverlays': project.textOverlays.map((t) => t.toJson()).toList(),
      'markers': project.markers.map((m) => m.toMap()).toList(),
      'explicitGaps': project.explicitGaps.map((g) => g.toMap()).toList(),
    };
  }

  /// Deserializes a Map into a Project instance and recalibrates the sequence.
  static Project projectFromMap(Map<String, dynamic> map) {
    final ratio = VideoAspectRatio.values.firstWhere(
      (r) => r.name == map['aspectRatio'],
      orElse: () => VideoAspectRatio.ratio16x9,
    );
    final res = VideoResolution.values.firstWhere(
      (r) => r.name == map['resolution'],
      orElse: () => VideoResolution.res1080p,
    );
    final timingMode = TimingMode.values.firstWhere(
      (t) => t.name == map['timingMode'],
      orElse: () => TimingMode.automatic,
    );

    VoiceOver? voiceOver;
    if (map['voiceOver'] != null) {
      final voMap = map['voiceOver'] as Map<String, dynamic>;
      voiceOver = VoiceOver(
        filePath: voMap['filePath'] as String,
        fileName: voMap['fileName'] as String,
        durationMs: voMap['durationMs'] as int,
      );
    }

    final rawImages = (map['images'] as List<dynamic>? ?? []).map((item) {
      final imgMap = item as Map<String, dynamic>;
      final fit = ImageFitMode.values.firstWhere(
        (f) => f.name == imgMap['fitMode'],
        orElse: () => ImageFitMode.fit,
      );

      final anims = (imgMap['animations'] as List<dynamic>? ?? [])
          .map((a) => AssetAnimation.fromJson(a as Map<String, dynamic>))
          .toList();
      final transform = imgMap['transform'] != null
          ? AssetTransform.fromJson(imgMap['transform'] as Map<String, dynamic>)
          : AssetTransform.identity;

      return ImageItem(
        id: imgMap['id'] as String,
        filePath: imgMap['filePath'] as String,
        displayName: imgMap['displayName'] as String,
        orderIndex: imgMap['orderIndex'] as int,
        userStartTimestampInput: imgMap['userStartTimestampInput'] as String?,
        userEndTimestampInput: imgMap['userEndTimestampInput'] as String?,
        fitMode: fit,
        backgroundColorValue: imgMap['backgroundColorValue'] as int?,
        trackId: imgMap['trackId'] as String? ?? 'track_v1',
        sourceStartOffsetMs: imgMap['sourceStartOffsetMs'] as int? ?? 0,
        sourceDurationMs: imgMap['sourceDurationMs'] as int?,
        isMuted: imgMap['isMuted'] as bool? ?? false,
        isMarked: imgMap['isMarked'] as bool? ?? false,
        transform: transform,
        animations: anims,
      );
    }).toList();

    final calculated = TimingEngine.calculateSequence(
      images: rawImages,
      voiceOverDurationMs: voiceOver?.durationMs,
    );

    final audioClips = (map['audioClips'] as List<dynamic>? ?? []).map((c) {
      final cm = c as Map<String, dynamic>;
      return AudioClipItem(
        id: cm['id'] as String,
        filePath: cm['filePath'] as String,
        fileName: cm['fileName'] as String,
        startTimelineMs: cm['startTimelineMs'] as int,
        fileStartOffsetMs: cm['fileStartOffsetMs'] as int? ?? 0,
        durationMs: cm['durationMs'] as int,
        sourceDurationMs: cm['sourceDurationMs'] as int?,
        volume: (cm['volume'] as num?)?.toDouble() ?? 1.0,
        orderIndex: cm['orderIndex'] as int,
        isMarked: cm['isMarked'] as bool? ?? false,
        transcriptScript: cm['transcriptScript'] as String?,
        wordCues: (cm['wordCues'] as List<dynamic>? ?? const [])
            .map((w) => AudioWordCue.fromJson(w as Map<String, dynamic>))
            .toList(),
      );
    }).toList();

    final textOverlays = (map['textOverlays'] as List<dynamic>? ?? []).map((t) {
      return TextOverlayItem.fromJson(t as Map<String, dynamic>);
    }).toList();

    final markers = (map['markers'] as List<dynamic>? ?? []).map((m) {
      return TimelineMarker.fromMap(m as Map<String, dynamic>);
    }).toList();

    final explicitGaps = (map['explicitGaps'] as List<dynamic>? ?? []).map((g) {
      return TimelineGap.fromMap(g as Map<String, dynamic>);
    }).toList();

    return Project(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'Untitled Project',
      images: calculated,
      voiceOver: voiceOver,
      audioClips: audioClips,
      textOverlays: TextEditingService.resolveNoOverlap(textOverlays),
      markers: markers,
      explicitGaps: explicitGaps,
      scriptText: map['scriptText'] as String?,
      timingMode: timingMode,
      aspectRatio: ratio,
      resolution: res,
      fps: map['fps'] as int? ?? 30,
    );
  }

  static bool _fileAssociationRegistered = false;

  /// Registers `.frameflow` file icon & type in Windows HKCU registry so saved
  /// project files display the FrameFlow logo instead of a blank white icon.
  static Future<void> ensureWindowsFileAssociation() async {
    if (_fileAssociationRegistered ||
        !Platform.isWindows ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    _fileAssociationRegistered = true;
    try {
      final exePath = Platform.resolvedExecutable;
      String iconValue = '$exePath,0';
      try {
        final localAppData = Platform.environment['LOCALAPPDATA'];
        if (localAppData != null && localAppData.isNotEmpty) {
          final icoDir = Directory('$localAppData\\FrameFlow');
          if (!icoDir.existsSync()) icoDir.createSync(recursive: true);
          final data = await rootBundle.load('assets/images/app_icon.ico');
          final icoFile = File('${icoDir.path}\\frameflow_file_${data.lengthInBytes}.ico');
          await icoFile.writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            flush: true,
          );
          if (icoFile.existsSync()) {
            iconValue = icoFile.path;
          }
        }
      } catch (_) {}
      String? thumbDllPath;
      try {
        final localAppData = Platform.environment['LOCALAPPDATA'];
        if (localAppData != null && localAppData.isNotEmpty) {
          final icoDir = Directory('$localAppData\\FrameFlow');
          if (!icoDir.existsSync()) icoDir.createSync(recursive: true);
          final dllFile = File('${icoDir.path}\\frameflow_thumb.dll');
          final dllData = await rootBundle.load('assets/bin/frameflow_thumb.dll');
          await dllFile.writeAsBytes(
            dllData.buffer.asUint8List(dllData.offsetInBytes, dllData.lengthInBytes),
            flush: true,
          );
          if (dllFile.existsSync()) thumbDllPath = dllFile.path;
        }
      } catch (_) {}

      const thumbClsid = '{9B4E7C12-5A3D-4F8B-91E2-6C7D8A0F1234}';
      const thumbShellEx = '{e357fccd-a995-4576-b01f-234630154e96}';
      await Future.wait([
        if (thumbDllPath != null) ...[
          Process.run('reg', [
            'add',
            'HKCU\\Software\\Classes\\CLSID\\$thumbClsid',
            '/ve',
            '/d',
            'FrameFlow Project Thumbnail Provider',
            '/f',
          ]),
          Process.run('reg', [
            'add',
            'HKCU\\Software\\Classes\\CLSID\\$thumbClsid\\InprocServer32',
            '/ve',
            '/d',
            thumbDllPath,
            '/f',
          ]),
          Process.run('reg', [
            'add',
            'HKCU\\Software\\Classes\\CLSID\\$thumbClsid\\InprocServer32',
            '/v',
            'ThreadingModel',
            '/d',
            'Both',
            '/f',
          ]),
          Process.run('reg', [
            'add',
            'HKCU\\Software\\Classes\\.frameflow\\ShellEx\\$thumbShellEx',
            '/ve',
            '/d',
            thumbClsid,
            '/f',
          ]),
          Process.run('reg', [
            'add',
            'HKCU\\Software\\Classes\\FrameFlow.Project\\ShellEx\\$thumbShellEx',
            '/ve',
            '/d',
            thumbClsid,
            '/f',
          ]),
        ],
        Process.run('reg', [
          'add',
          r'HKCU\Software\Classes\.frameflow',
          '/ve',
          '/d',
          'FrameFlow.Project',
          '/f',
        ]),
        Process.run('reg', [
          'add',
          r'HKCU\Software\Classes\FrameFlow.Project',
          '/ve',
          '/d',
          'FrameFlow Project File',
          '/f',
        ]),
        Process.run('reg', [
          'add',
          r'HKCU\Software\Classes\FrameFlow.Project\DefaultIcon',
          '/ve',
          '/d',
          iconValue,
          '/f',
        ]),
        Process.run('reg', [
          'add',
          r'HKCU\Software\Classes\FrameFlow.Project\shell\open\command',
          '/ve',
          '/d',
          '"$exePath" "%1"',
          '/f',
        ]),
      ]);
      await Process.run('ie4uinit.exe', ['-ClearIconCache']).catchError((_) => ProcessResult(0, 0, '', ''));
      await Process.run('ie4uinit.exe', ['-show']).catchError((_) => ProcessResult(0, 0, '', ''));
    } catch (_) {}
  }

  static String _thumbPathForProjectFile(String validPath) {
    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
    var hash = 0x811c9dc5;
    for (final code in validPath.toLowerCase().codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return '$localAppData\\FrameFlow\\thumbs\\thumb_${hash.toRadixString(16)}.png';
  }

  /// Renders a 256x256 square thumbnail of the first frame of [project]
  /// with the FrameFlow logo badge at the bottom-right corner.
  static Future<String?> _generateProjectThumbnailPng(
    Project project,
    String validPath,
  ) async {
    if (!Platform.isWindows || Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    final localAppData = Platform.environment['LOCALAPPDATA'];
    if (localAppData == null || localAppData.isEmpty) return null;

    ui.Image? frameImg;
    ui.Image? logoImg;
    try {
      const int size = 256;
      const canvasSize = Size(256, 256);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder, const Rect.fromLTWH(0, 0, 256, 256));

      // Dark studio backdrop
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 256, 256),
        Paint()..color = const Color(0xFF141418),
      );

      // Find first visible clip (lowest startMs, or first in project.images)
      ImageItem? firstClip;
      final visible = project.images
          .where((img) => project.isTrackVisible(img.trackId))
          .toList()
        ..sort((a, b) => a.startMs.compareTo(b.startMs));
      if (visible.isNotEmpty) {
        firstClip = visible.first;
      }

      if (firstClip != null) {
        if (firstClip.isColorBackground) {
          canvas.drawRect(
            const Rect.fromLTWH(0, 0, 256, 256),
            Paint()..color = Color(firstClip.backgroundColorValue ?? 0xFF000000),
          );
        } else {
          String? imgPath;
          if (firstClip.isVideo) {
            imgPath = VideoMetadataService.getCachedThumbnail(firstClip.filePath) ??
                await VideoMetadataService.getThumbnailPath(firstClip.filePath);
          } else {
            imgPath = firstClip.filePath;
          }
          if (imgPath != null && File(imgPath).existsSync()) {
            final bytes = await File(imgPath).readAsBytes();
            final codec = await ui.instantiateImageCodec(bytes, targetWidth: 512);
            final frame = await codec.getNextFrame();
            frameImg = frame.image;
            codec.dispose();

            final srcSize = Size(frameImg.width.toDouble(), frameImg.height.toDouble());
            final fitted = applyBoxFit(BoxFit.cover, srcSize, canvasSize);
            final srcSub = Alignment.center.inscribe(fitted.source, Offset.zero & srcSize);
            final dstSub = Alignment.center.inscribe(fitted.destination, Offset.zero & canvasSize);
            canvas.drawImageRect(
              frameImg,
              srcSub,
              dstSub,
              Paint()..filterQuality = FilterQuality.high,
            );
          }
        }
      }

      // Draw FrameFlow logo badge at bottom-right corner
      try {
        final logoData = await rootBundle.load('assets/images/app_logo.jpg');
        final logoCodec = await ui.instantiateImageCodec(
          logoData.buffer.asUint8List(logoData.offsetInBytes, logoData.lengthInBytes),
          targetWidth: 128,
        );
        final logoFrame = await logoCodec.getNextFrame();
        logoImg = logoFrame.image;
        logoCodec.dispose();

        const double badgeSize = 76.0;
        const double margin = 10.0;
        final badgeRect = const Rect.fromLTWH(
          size - badgeSize - margin,
          size - badgeSize - margin,
          badgeSize,
          badgeSize,
        );
        final badgeRRect = RRect.fromRectAndRadius(badgeRect, const Radius.circular(12));
        canvas.save();
        canvas.clipRRect(badgeRRect);
        canvas.drawImageRect(
          logoImg,
          Rect.fromLTWH(0, 0, logoImg.width.toDouble(), logoImg.height.toDouble()),
          badgeRect,
          Paint()..filterQuality = FilterQuality.high,
        );
        canvas.restore();
        canvas.drawRRect(
          badgeRRect,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.65)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
      } catch (_) {}

      final pic = recorder.endRecording();
      final outImg = await pic.toImage(size, size);
      pic.dispose();
      final bd = await outImg.toByteData(format: ui.ImageByteFormat.png);
      outImg.dispose();
      if (bd == null) return null;

      final thumbPath = _thumbPathForProjectFile(validPath);
      final thumbFile = File(thumbPath);
      if (!thumbFile.parent.existsSync()) {
        thumbFile.parent.createSync(recursive: true);
      }
      await thumbFile.writeAsBytes(bd.buffer.asUint8List(), flush: true);
      return thumbPath;
    } catch (_) {
      return null;
    } finally {
      frameImg?.dispose();
      logoImg?.dispose();
    }
  }

  /// Saves a project to a `.frameflow` file.
  static Future<void> saveProject(Project project, String filePath) async {
    await ensureWindowsFileAssociation();
    final validPath = filePath.endsWith('.frameflow') ? filePath : '$filePath.frameflow';
    final thumbPath = await _generateProjectThumbnailPng(project, validPath);
    final map = <String, dynamic>{
      'thumbnailPngPath': ?thumbPath,
      ...projectToMap(project),
    };
    final file = File(validPath);
    final jsonStr = const JsonEncoder.withIndent('  ').convert(map);
    await file.writeAsString(jsonStr);
  }

  /// Saves a project to [filePath] off the UI thread so 1-second background
  /// autosaving never causes frame drops or interferes with playback/undo.
  static Future<void> saveProjectBackground(Project project, String filePath) async {
    try {
      final validPath = filePath.endsWith('.frameflow') ? filePath : '$filePath.frameflow';
      final existingThumb = _thumbPathForProjectFile(validPath);
      final map = <String, dynamic>{
        if (File(existingThumb).existsSync()) 'thumbnailPngPath': existingThumb,
        ...projectToMap(project),
      };
      await Isolate.run(() async {
        final jsonStr = jsonEncode(map);
        await File(validPath).writeAsString(jsonStr);
      });
    } catch (_) {}
  }

  /// Loads a project from a `.frameflow` file.
  static Future<Project> loadProject(String filePath) async {
    final file = File(filePath);
    final jsonStr = await file.readAsString();
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    return projectFromMap(map);
  }

  /// Gets the File handle for the autosave cache.
  static Future<File> getAutosaveFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/frameflow_autosave.json');
  }

  /// Checks if an autosave recovery file exists.
  static Future<bool> hasAutosave() async {
    try {
      final file = await getAutosaveFile();
      return file.existsSync() && (await file.length()) > 0;
    } catch (_) {
      return false;
    }
  }

  /// Loads the autosaved project, if present.
  static Future<Project?> loadAutosave() async {
    try {
      final file = await getAutosaveFile();
      if (!file.existsSync()) return null;
      final jsonStr = await file.readAsString();
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      return projectFromMap(map);
    } catch (_) {
      return null;
    }
  }

  /// Deletes the autosave cache file.
  static Future<void> clearAutosave() async {
    try {
      final file = await getAutosaveFile();
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// Saves autosave recovery state to app documents directory off the UI thread.
  static Future<void> saveAutosave(Project project) async {
    try {
      final file = await getAutosaveFile();
      final path = file.path;
      final map = projectToMap(project);
      await Isolate.run(() async {
        final jsonStr = jsonEncode(map);
        await File(path).writeAsString(jsonStr);
      });
    } catch (_) {}
  }
}
