import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StudioIconDef {
  final String id;
  final String label;
  final String group;
  final IconData icon;
  final Color defaultColor;

  const StudioIconDef({
    required this.id,
    required this.label,
    required this.group,
    required this.icon,
    required this.defaultColor,
  });
}

class StudioIconCatalog {
  static const List<StudioIconDef> all = [
    // Top Bar
    StudioIconDef(id: 'newProject', label: 'New Project', group: 'Top Bar', icon: Icons.note_add_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'openProject', label: 'Open Project', group: 'Top Bar', icon: Icons.folder_open_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'saveProject', label: 'Save Project', group: 'Top Bar', icon: Icons.save_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'undo', label: 'Undo', group: 'Top Bar', icon: Icons.undo, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'redo', label: 'Redo', group: 'Top Bar', icon: Icons.redo, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'timingMode', label: 'Timing Mode', group: 'Top Bar', icon: Icons.bolt, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'workspaceFocus', label: 'Workspace Focus', group: 'Top Bar', icon: Icons.grid_view_rounded, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'themeCustomize', label: 'Customize Theme', group: 'Top Bar', icon: Icons.palette_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'shortcuts', label: 'Keyboard Shortcuts', group: 'Top Bar', icon: Icons.keyboard_outlined, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'manualTimelines', label: 'Manual Timelines', group: 'Top Bar', icon: Icons.bookmarks_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'autoCaptions', label: 'Auto-Captions (STT)', group: 'Top Bar', icon: Icons.subtitles_outlined, defaultColor: Color(0xFFF59E0B)),
    StudioIconDef(id: 'generateTimestamps', label: 'Generate Timestamps', group: 'Top Bar', icon: Icons.record_voice_over_outlined, defaultColor: Color(0xFF6366F1)),
    StudioIconDef(id: 'timestampHistory', label: 'Timestamp History Table', group: 'Top Bar', icon: Icons.history, defaultColor: Color(0xFF818CF8)),
    StudioIconDef(id: 'exportVideo', label: 'Export Video', group: 'Top Bar', icon: Icons.file_upload_outlined, defaultColor: Color(0xFFFFFFFF)),

    // Left Panel
    StudioIconDef(id: 'collapseLeftPanel', label: 'Collapse Left Panel', group: 'Left Panel', icon: Icons.chevron_left, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'assetViewToggle', label: 'Assets List / Grid Toggle', group: 'Left Panel', icon: Icons.grid_view_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'assetSelectAll', label: 'Select All Assets', group: 'Left Panel', icon: Icons.select_all, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'importVoiceOver', label: 'Import Voice-Over', group: 'Left Panel', icon: Icons.audio_file_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'addColorMatte', label: 'Add Color Matte', group: 'Left Panel', icon: Icons.palette_outlined, defaultColor: Colors.purpleAccent),
    StudioIconDef(id: 'bulkTimestamps', label: 'Bulk Timestamps', group: 'Left Panel', icon: Icons.playlist_add_check, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'importFolder', label: 'Import Folder', group: 'Left Panel', icon: Icons.folder_open, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'addMedia', label: 'Add Media', group: 'Left Panel', icon: Icons.add_photo_alternate, defaultColor: Color(0xFFFFFFFF)),
    StudioIconDef(id: 'addFolder', label: 'Import Assets Folder', group: 'Left Panel', icon: Icons.create_new_folder_outlined, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'assetPreview', label: 'Asset Preview', group: 'Left Panel', icon: Icons.preview_outlined, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'clipTrackBadge', label: 'Clip Track Badge (V1 / BG)', group: 'Left Panel', icon: Icons.label_outline, defaultColor: Color(0xFF2563EB)),
    StudioIconDef(id: 'rangeTimestamp', label: 'Range Timestamp', group: 'Timestamps', icon: Icons.linear_scale, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'endTimestamp', label: 'End Timestamp', group: 'Timestamps', icon: Icons.last_page, defaultColor: Color(0xFFEAB308)),

    // Viewport Controls
    StudioIconDef(id: 'prevCut', label: 'Previous Cut', group: 'Viewport Controls', icon: Icons.skip_previous, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'playPause', label: 'Play / Pause', group: 'Viewport Controls', icon: Icons.play_arrow, defaultColor: Color(0xFFFFFFFF)),
    StudioIconDef(id: 'nextCut', label: 'Next Cut', group: 'Viewport Controls', icon: Icons.skip_next, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'stampCut', label: 'Stamp Cut (M)', group: 'Viewport Controls', icon: Icons.bookmark_add, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'splitClip', label: 'Split Clip (S)', group: 'Viewport Controls', icon: Icons.content_cut, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'aspectRatio', label: 'Aspect Ratio', group: 'Viewport Controls', icon: Icons.aspect_ratio, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'previewQuality', label: 'Preview Quality', group: 'Viewport Controls', icon: Icons.high_quality_outlined, defaultColor: Color(0xFF9CA3AF)),

    // Timeline & Tracks
    StudioIconDef(id: 'timelineHeader', label: 'Timeline Header', group: 'Timeline & Tracks', icon: Icons.view_timeline_rounded, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'snapToggle', label: 'Snap Toggle', group: 'Timeline & Tracks', icon: Icons.vertical_align_center, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'markK', label: 'Mark (K)', group: 'Timeline & Tracks', icon: Icons.bookmark_add_outlined, defaultColor: Colors.amber),
    StudioIconDef(id: 'packLeft', label: 'Pack Left', group: 'Timeline & Tracks', icon: Icons.format_align_left, defaultColor: Colors.cyanAccent),
    StudioIconDef(id: 'rangeIn', label: 'Range In (I)', group: 'Timeline & Tracks', icon: Icons.first_page, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'rangeOut', label: 'Range Out (O)', group: 'Timeline & Tracks', icon: Icons.last_page, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'rangeAdd', label: 'Add Range', group: 'Timeline & Tracks', icon: Icons.add_box_outlined, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'audioWordCues', label: 'Audio Word Cues', group: 'Timeline & Tracks', icon: Icons.subtitles_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'zoomOutIn', label: 'Zoom Out / In', group: 'Timeline & Tracks', icon: Icons.zoom_in, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'zoomSlider', label: 'Zoom Scale Slider', group: 'Timeline & Tracks', icon: Icons.linear_scale, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'zoomFit', label: 'Zoom Fit', group: 'Timeline & Tracks', icon: Icons.fit_screen_rounded, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'randomiseAnim', label: 'Randomise Animations', group: 'Timeline & Tracks', icon: Icons.auto_awesome, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'addTrack', label: 'Add Track', group: 'Timeline & Tracks', icon: Icons.add, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'trackVisibility', label: 'Track Visibility (Eye)', group: 'Timeline & Tracks', icon: Icons.visibility, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'trackMute', label: 'Track Mute', group: 'Timeline & Tracks', icon: Icons.volume_up, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'trackTimestamp', label: 'Track Timestamps', group: 'Timeline & Tracks', icon: Icons.access_time, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'trackAddBg', label: 'Track Add Background', group: 'Timeline & Tracks', icon: Icons.palette_outlined, defaultColor: Colors.purpleAccent),
    StudioIconDef(id: 'trackAddMedia', label: 'Track Add Media', group: 'Timeline & Tracks', icon: Icons.add_photo_alternate_outlined, defaultColor: Color(0xFF60A5FA)),
    StudioIconDef(id: 'trackDelete', label: 'Track Delete', group: 'Timeline & Tracks', icon: Icons.delete_outline, defaultColor: Color(0xFFEF4444)),
  ];
}

class StudioThemeColors {
  final String presetName; // 'default', 'black', 'custom'
  final Color topPanelColor;
  final Color leftPanelColor;
  final Color rightPanelColor;
  final Color viewportColor;
  final Color viewportControlsColor;
  final Color timelineColor;
  final Color textColor;
  final Color buttonColor;
  final Color playheadColor;
  final Color exportColor;
  final Color rangeColor;
  final Color waveformColor;
  final Color clipColor;
  final Color textTrackColor;
  final Color cardSurfaceColor;
  final Color borderColor;
  final Color secondaryTextColor;
  final Color selectionBorderColor;
  final Color buttonTextColor;
  final Color errorColor;
  final Color underlayColor;
  final Color successColor;
  final Color warningColor;

  /// Optional overrides. When null they are derived from other theme colours,
  /// so every preset gets a matching value without listing it explicitly.
  final Color? accentColorOverride;
  final Color? mutedTextColorOverride;
  final Color? dialogColorOverride;
  final Color? hoverColorOverride;
  final Map<String, Color> iconColors;

  const StudioThemeColors({
    required this.presetName,
    required this.topPanelColor,
    required this.leftPanelColor,
    required this.rightPanelColor,
    required this.viewportColor,
    required this.viewportControlsColor,
    required this.timelineColor,
    required this.textColor,
    required this.buttonColor,
    required this.playheadColor,
    required this.exportColor,
    this.rangeColor = const Color(0xFF8B5CF6),
    this.waveformColor = const Color(0xFFFF6600),
    this.clipColor = const Color(0xFF2563EB),
    this.textTrackColor = const Color(0xFFF59E0B),
    this.cardSurfaceColor = const Color(0xFF181B24),
    this.borderColor = const Color(0xFF282D3C),
    this.secondaryTextColor = const Color(0xFF9CA3AF),
    this.selectionBorderColor = const Color(0xFF3B82F6),
    this.buttonTextColor = const Color(0xFFFFFFFF),
    this.errorColor = const Color(0xFFEF4444),
    this.underlayColor = const Color(0xFFA855F7),
    this.successColor = const Color(0xFF10B981),
    this.warningColor = const Color(0xFFEAB308),
    this.accentColorOverride,
    this.mutedTextColorOverride,
    this.dialogColorOverride,
    this.hoverColorOverride,
    this.iconColors = const {},
  });

  Color iconColor(String id, Color fallback) => iconColors[id] ?? themedDefault(fallback);

  /// Maps the stock catalog colours onto this theme's matching roles so icons
  /// that were never customised still follow the theme (e.g. stay readable on
  /// a light theme). Any other colour is returned unchanged.
  Color themedDefault(Color c) {
    switch (c.toARGB32()) {
      case 0xFFF3F4F6:
        return textColor;
      case 0xFF9CA3AF:
        return secondaryTextColor;
      case 0xFFFFFFFF:
        return buttonTextColor;
      case 0xFFFF6600:
        return buttonColor;
      case 0xFF8B5CF6:
        return rangeColor;
      case 0xFF2563EB:
        return clipColor;
      case 0xFF60A5FA:
        return clipColor;
      case 0xFFF59E0B:
        return textTrackColor;
      case 0xFFEF4444:
        return errorColor;
      case 0xFFEAB308:
      case 0xFFFFC107: // Colors.amber
        return warningColor;
      case 0xFF6366F1:
      case 0xFF818CF8:
        return accentColor;
      case 0xFFE040FB: // Colors.purpleAccent
        return underlayColor;
      case 0xFF18FFFF: // Colors.cyanAccent
        return accentColor;
      default:
        return c;
    }
  }

  /// Secondary highlight colour (selected chips, checkboxes, info icons, dialog accents).
  Color get accentColor => accentColorOverride ?? selectionBorderColor;

  /// Faint text for hints, captions and disabled labels.
  Color get mutedTextColor =>
      mutedTextColorOverride ?? (Color.lerp(secondaryTextColor, cardSurfaceColor, 0.35) ?? secondaryTextColor);

  /// Background of dialogs, popup windows and menus.
  Color get dialogColor => dialogColorOverride ?? cardSurfaceColor;

  /// Raised surface used for hovered rows, inactive tabs and input wells.
  Color get hoverColor => hoverColorOverride ?? (Color.lerp(cardSurfaceColor, textColor, 0.06) ?? cardSurfaceColor);

  static const StudioThemeColors defaultTheme = StudioThemeColors(
    presetName: 'default',
    topPanelColor: Color(0xFF13151C),
    leftPanelColor: Color(0xFF13151C),
    rightPanelColor: Color(0xFF13151C),
    viewportColor: Color(0xFF0C0D11),
    viewportControlsColor: Color(0xFF13151C),
    timelineColor: Color(0xFF0C0D11),
    textColor: Color(0xFFF3F4F6),
    buttonColor: Color(0xFFFF6600),
    playheadColor: Color(0xFFFF6600),
    exportColor: Color(0xFF10B981),
    rangeColor: Color(0xFF8B5CF6),
    waveformColor: Color(0xFFFF6600),
    clipColor: Color(0xFF2563EB),
    textTrackColor: Color(0xFFF59E0B),
    cardSurfaceColor: Color(0xFF181B24),
    borderColor: Color(0xFF282D3C),
    secondaryTextColor: Color(0xFF9CA3AF),
    selectionBorderColor: Color(0xFF3B82F6),
    iconColors: {},
  );

  static const StudioThemeColors blackTheme = StudioThemeColors(
    presetName: 'black',
    topPanelColor: Color(0xFF050505),
    leftPanelColor: Color(0xFF050505),
    rightPanelColor: Color(0xFF050505),
    viewportColor: Color(0xFF000000),
    viewportControlsColor: Color(0xFF050505),
    timelineColor: Color(0xFF000000),
    textColor: Color(0xFFFFFFFF),
    buttonColor: Color(0xFFFF6600),
    playheadColor: Color(0xFFFF6600),
    exportColor: Color(0xFF16A34A),
    rangeColor: Color(0xFFA78BFA),
    waveformColor: Color(0xFFFF6600),
    clipColor: Color(0xFF3B82F6),
    textTrackColor: Color(0xFFF59E0B),
    cardSurfaceColor: Color(0xFF0B0B0B),
    borderColor: Color(0xFF1F1F1F),
    secondaryTextColor: Color(0xFF9CA3AF),
    selectionBorderColor: Color(0xFF3B82F6),
    iconColors: {},
  );

  static const StudioThemeColors indigoTheme = StudioThemeColors(
    presetName: 'indigo',
    topPanelColor: Color(0xFF0F1629),
    leftPanelColor: Color(0xFF0F1629),
    rightPanelColor: Color(0xFF0F1629),
    viewportColor: Color(0xFF080C17),
    viewportControlsColor: Color(0xFF0F1629),
    timelineColor: Color(0xFF080C17),
    textColor: Color(0xFFF1F5F9),
    buttonColor: Color(0xFF6366F1),
    playheadColor: Color(0xFF22D3EE),
    exportColor: Color(0xFF0EA5E9),
    rangeColor: Color(0xFFA855F7),
    waveformColor: Color(0xFF38BDF8),
    clipColor: Color(0xFF4F46E5),
    textTrackColor: Color(0xFF818CF8),
    cardSurfaceColor: Color(0xFF162038),
    borderColor: Color(0xFF243252),
    secondaryTextColor: Color(0xFF94A3B8),
    selectionBorderColor: Color(0xFF6366F1),
    iconColors: {},
  );

  static const StudioThemeColors emeraldTheme = StudioThemeColors(
    presetName: 'emerald',
    topPanelColor: Color(0xFF0E1B17),
    leftPanelColor: Color(0xFF0E1B17),
    rightPanelColor: Color(0xFF0E1B17),
    viewportColor: Color(0xFF08110E),
    viewportControlsColor: Color(0xFF0E1B17),
    timelineColor: Color(0xFF08110E),
    textColor: Color(0xFFECFDF5),
    buttonColor: Color(0xFF10B981),
    playheadColor: Color(0xFF34D399),
    exportColor: Color(0xFF059669),
    rangeColor: Color(0xFF14B8A6),
    waveformColor: Color(0xFF34D399),
    clipColor: Color(0xFF0D9488),
    textTrackColor: Color(0xFF2DD4BF),
    cardSurfaceColor: Color(0xFF132620),
    borderColor: Color(0xFF1F3D34),
    secondaryTextColor: Color(0xFF86EFAC),
    selectionBorderColor: Color(0xFF34D399),
    iconColors: {},
  );

  static const StudioThemeColors crimsonTheme = StudioThemeColors(
    presetName: 'crimson',
    topPanelColor: Color(0xFF1A1014),
    leftPanelColor: Color(0xFF1A1014),
    rightPanelColor: Color(0xFF1A1014),
    viewportColor: Color(0xFF0E080A),
    viewportControlsColor: Color(0xFF1A1014),
    timelineColor: Color(0xFF0E080A),
    textColor: Color(0xFFFDF2F8),
    buttonColor: Color(0xFFEF4444),
    playheadColor: Color(0xFFFB7185),
    exportColor: Color(0xFFBE123C),
    rangeColor: Color(0xFFEC4899),
    waveformColor: Color(0xFFF87171),
    clipColor: Color(0xFFDC2626),
    textTrackColor: Color(0xFFFB7185),
    cardSurfaceColor: Color(0xFF24161C),
    borderColor: Color(0xFF3D222D),
    secondaryTextColor: Color(0xFFD1A3B3),
    selectionBorderColor: Color(0xFFFB7185),
    iconColors: {},
  );

  static const StudioThemeColors mochaTheme = StudioThemeColors(
    presetName: 'mocha',
    topPanelColor: Color(0xFF1B1512),
    leftPanelColor: Color(0xFF1B1512),
    rightPanelColor: Color(0xFF1B1512),
    viewportColor: Color(0xFF100C0A),
    viewportControlsColor: Color(0xFF1B1512),
    timelineColor: Color(0xFF100C0A),
    textColor: Color(0xFFFEF3C7),
    buttonColor: Color(0xFFF59E0B),
    playheadColor: Color(0xFFFF7A1A),
    exportColor: Color(0xFFD97706),
    rangeColor: Color(0xFFC084FC),
    waveformColor: Color(0xFFFBBF24),
    clipColor: Color(0xFFD97706),
    textTrackColor: Color(0xFFFBBF24),
    cardSurfaceColor: Color(0xFF261E19),
    borderColor: Color(0xFF3F3128),
    secondaryTextColor: Color(0xFFC4B09B),
    selectionBorderColor: Color(0xFFF59E0B),
    iconColors: {},
  );

  static const StudioThemeColors cyberpunkTheme = StudioThemeColors(
    presetName: 'cyberpunk',
    topPanelColor: Color(0xFF140F24),
    leftPanelColor: Color(0xFF140F24),
    rightPanelColor: Color(0xFF140F24),
    viewportColor: Color(0xFF0B0816),
    viewportControlsColor: Color(0xFF140F24),
    timelineColor: Color(0xFF0B0816),
    textColor: Color(0xFFFAF5FF),
    buttonColor: Color(0xFFEC4899),
    playheadColor: Color(0xFF06B6D4),
    exportColor: Color(0xFF06B6D4),
    rangeColor: Color(0xFFA855F7),
    waveformColor: Color(0xFF22D3EE),
    clipColor: Color(0xFF8B5CF6),
    textTrackColor: Color(0xFFF472B6),
    cardSurfaceColor: Color(0xFF1E1736),
    borderColor: Color(0xFF33275C),
    secondaryTextColor: Color(0xFFC4B5FD),
    selectionBorderColor: Color(0xFF22D3EE),
    iconColors: {},
  );

  static const StudioThemeColors arcticTheme = StudioThemeColors(
    presetName: 'arctic',
    topPanelColor: Color(0xFF0E1722),
    leftPanelColor: Color(0xFF0E1722),
    rightPanelColor: Color(0xFF0E1722),
    viewportColor: Color(0xFF070D14),
    viewportControlsColor: Color(0xFF0E1722),
    timelineColor: Color(0xFF070D14),
    textColor: Color(0xFFF0F9FF),
    buttonColor: Color(0xFF0EA5E9),
    playheadColor: Color(0xFF38BDF8),
    exportColor: Color(0xFF0284C7),
    rangeColor: Color(0xFF818CF8),
    waveformColor: Color(0xFF38BDF8),
    clipColor: Color(0xFF0284C7),
    textTrackColor: Color(0xFF7DD3FC),
    cardSurfaceColor: Color(0xFF152233),
    borderColor: Color(0xFF233852),
    secondaryTextColor: Color(0xFF93C5FD),
    selectionBorderColor: Color(0xFF38BDF8),
    iconColors: {},
  );

  static const StudioThemeColors royalTheme = StudioThemeColors(
    presetName: 'royal',
    topPanelColor: Color(0xFF181123),
    leftPanelColor: Color(0xFF181123),
    rightPanelColor: Color(0xFF181123),
    viewportColor: Color(0xFF0E0916),
    viewportControlsColor: Color(0xFF181123),
    timelineColor: Color(0xFF0E0916),
    textColor: Color(0xFFFAF5FF),
    buttonColor: Color(0xFF9333EA),
    playheadColor: Color(0xFFFBBF24),
    exportColor: Color(0xFF7E22CE),
    rangeColor: Color(0xFFC084FC),
    waveformColor: Color(0xFFE879F9),
    clipColor: Color(0xFF7E22CE),
    textTrackColor: Color(0xFFFDE047),
    cardSurfaceColor: Color(0xFF241A36),
    borderColor: Color(0xFF3D2B59),
    secondaryTextColor: Color(0xFFC4B5FD),
    selectionBorderColor: Color(0xFFC084FC),
    iconColors: {},
  );

  static const StudioThemeColors sunsetTheme = StudioThemeColors(
    presetName: 'sunset',
    topPanelColor: Color(0xFF1D1315),
    leftPanelColor: Color(0xFF1D1315),
    rightPanelColor: Color(0xFF1D1315),
    viewportColor: Color(0xFF110B0C),
    viewportControlsColor: Color(0xFF1D1315),
    timelineColor: Color(0xFF110B0C),
    textColor: Color(0xFFFFF1F2),
    buttonColor: Color(0xFFF43F5E),
    playheadColor: Color(0xFFFB923C),
    exportColor: Color(0xFFE11D48),
    rangeColor: Color(0xFFF472B6),
    waveformColor: Color(0xFFFB923C),
    clipColor: Color(0xFFE11D48),
    textTrackColor: Color(0xFFFDBA74),
    cardSurfaceColor: Color(0xFF291B1E),
    borderColor: Color(0xFF452B31),
    secondaryTextColor: Color(0xFFFDA4AF),
    selectionBorderColor: Color(0xFFFB7185),
    iconColors: {},
  );

  static const StudioThemeColors oliveTheme = StudioThemeColors(
    presetName: 'olive',
    topPanelColor: Color(0xFF141812),
    leftPanelColor: Color(0xFF141812),
    rightPanelColor: Color(0xFF141812),
    viewportColor: Color(0xFF0B0E0A),
    viewportControlsColor: Color(0xFF141812),
    timelineColor: Color(0xFF0B0E0A),
    textColor: Color(0xFFF7FEE7),
    buttonColor: Color(0xFF65A30D),
    playheadColor: Color(0xFFA3E635),
    exportColor: Color(0xFF4D7C0F),
    rangeColor: Color(0xFF14B8A6),
    waveformColor: Color(0xFF84CC16),
    clipColor: Color(0xFF4D7C0F),
    textTrackColor: Color(0xFFBEF264),
    cardSurfaceColor: Color(0xFF1E241B),
    borderColor: Color(0xFF323D2D),
    secondaryTextColor: Color(0xFFA3B899),
    selectionBorderColor: Color(0xFFA3E635),
    iconColors: {},
  );

  static const StudioThemeColors graphiteTheme = StudioThemeColors(
    presetName: 'graphite',
    topPanelColor: Color(0xFF18181B),
    leftPanelColor: Color(0xFF18181B),
    rightPanelColor: Color(0xFF18181B),
    viewportColor: Color(0xFF0F0F12),
    viewportControlsColor: Color(0xFF18181B),
    timelineColor: Color(0xFF0F0F12),
    textColor: Color(0xFFFAFAFA),
    buttonColor: Color(0xFF3B82F6),
    playheadColor: Color(0xFF60A5FA),
    exportColor: Color(0xFF2563EB),
    rangeColor: Color(0xFF8B5CF6),
    waveformColor: Color(0xFF60A5FA),
    clipColor: Color(0xFF2563EB),
    textTrackColor: Color(0xFF93C5FD),
    cardSurfaceColor: Color(0xFF222226),
    borderColor: Color(0xFF37373D),
    secondaryTextColor: Color(0xFFA1A1AA),
    selectionBorderColor: Color(0xFF60A5FA),
    iconColors: {},
  );

  static StudioThemeColors? presetByName(String name) {
    switch (name) {
      case 'default':
        return defaultTheme;
      case 'black':
        return blackTheme;
      case 'indigo':
        return indigoTheme;
      case 'emerald':
        return emeraldTheme;
      case 'crimson':
        return crimsonTheme;
      case 'mocha':
        return mochaTheme;
      case 'cyberpunk':
        return cyberpunkTheme;
      case 'arctic':
        return arcticTheme;
      case 'royal':
        return royalTheme;
      case 'sunset':
        return sunsetTheme;
      case 'olive':
        return oliveTheme;
      case 'graphite':
        return graphiteTheme;
      default:
        return null;
    }
  }

  StudioThemeColors copyWith({
    String? presetName,
    Color? topPanelColor,
    Color? leftPanelColor,
    Color? rightPanelColor,
    Color? viewportColor,
    Color? viewportControlsColor,
    Color? timelineColor,
    Color? textColor,
    Color? buttonColor,
    Color? playheadColor,
    Color? exportColor,
    Color? rangeColor,
    Color? waveformColor,
    Color? clipColor,
    Color? textTrackColor,
    Color? cardSurfaceColor,
    Color? borderColor,
    Color? secondaryTextColor,
    Color? selectionBorderColor,
    Color? buttonTextColor,
    Color? errorColor,
    Color? underlayColor,
    Color? successColor,
    Color? warningColor,
    Color? accentColor,
    Color? mutedTextColor,
    Color? dialogColor,
    Color? hoverColor,
    Map<String, Color>? iconColors,
  }) {
    return StudioThemeColors(
      presetName: presetName ?? this.presetName,
      topPanelColor: topPanelColor ?? this.topPanelColor,
      leftPanelColor: leftPanelColor ?? this.leftPanelColor,
      rightPanelColor: rightPanelColor ?? this.rightPanelColor,
      viewportColor: viewportColor ?? this.viewportColor,
      viewportControlsColor: viewportControlsColor ?? this.viewportControlsColor,
      timelineColor: timelineColor ?? this.timelineColor,
      textColor: textColor ?? this.textColor,
      buttonColor: buttonColor ?? this.buttonColor,
      playheadColor: playheadColor ?? this.playheadColor,
      exportColor: exportColor ?? this.exportColor,
      rangeColor: rangeColor ?? this.rangeColor,
      waveformColor: waveformColor ?? this.waveformColor,
      clipColor: clipColor ?? this.clipColor,
      textTrackColor: textTrackColor ?? this.textTrackColor,
      cardSurfaceColor: cardSurfaceColor ?? this.cardSurfaceColor,
      borderColor: borderColor ?? this.borderColor,
      secondaryTextColor: secondaryTextColor ?? this.secondaryTextColor,
      selectionBorderColor: selectionBorderColor ?? this.selectionBorderColor,
      buttonTextColor: buttonTextColor ?? this.buttonTextColor,
      errorColor: errorColor ?? this.errorColor,
      underlayColor: underlayColor ?? this.underlayColor,
      successColor: successColor ?? this.successColor,
      warningColor: warningColor ?? this.warningColor,
      accentColorOverride: accentColor ?? accentColorOverride,
      mutedTextColorOverride: mutedTextColor ?? mutedTextColorOverride,
      dialogColorOverride: dialogColor ?? dialogColorOverride,
      hoverColorOverride: hoverColor ?? hoverColorOverride,
      iconColors: iconColors ?? this.iconColors,
    );
  }

  Map<String, dynamic> toMap() => {
        'presetName': presetName,
        'topPanelColor': topPanelColor.toARGB32(),
        'leftPanelColor': leftPanelColor.toARGB32(),
        'rightPanelColor': rightPanelColor.toARGB32(),
        'viewportColor': viewportColor.toARGB32(),
        'viewportControlsColor': viewportControlsColor.toARGB32(),
        'timelineColor': timelineColor.toARGB32(),
        'textColor': textColor.toARGB32(),
        'buttonColor': buttonColor.toARGB32(),
        'playheadColor': playheadColor.toARGB32(),
        'exportColor': exportColor.toARGB32(),
        'rangeColor': rangeColor.toARGB32(),
        'waveformColor': waveformColor.toARGB32(),
        'clipColor': clipColor.toARGB32(),
        'textTrackColor': textTrackColor.toARGB32(),
        'cardSurfaceColor': cardSurfaceColor.toARGB32(),
        'borderColor': borderColor.toARGB32(),
        'secondaryTextColor': secondaryTextColor.toARGB32(),
        'selectionBorderColor': selectionBorderColor.toARGB32(),
        'buttonTextColor': buttonTextColor.toARGB32(),
        'errorColor': errorColor.toARGB32(),
        'underlayColor': underlayColor.toARGB32(),
        'successColor': successColor.toARGB32(),
        'warningColor': warningColor.toARGB32(),
        if (accentColorOverride != null) 'accentColor': accentColorOverride!.toARGB32(),
        if (mutedTextColorOverride != null) 'mutedTextColor': mutedTextColorOverride!.toARGB32(),
        if (dialogColorOverride != null) 'dialogColor': dialogColorOverride!.toARGB32(),
        if (hoverColorOverride != null) 'hoverColor': hoverColorOverride!.toARGB32(),
        'iconColors': iconColors.map((k, v) => MapEntry(k, v.toARGB32())),
      };

  factory StudioThemeColors.fromMap(Map<String, dynamic> map) {
    Color c(String key, Color fallback) {
      final v = map[key];
      return v is int ? Color(v) : fallback;
    }

    Color? opt(String key) {
      final v = map[key];
      return v is int ? Color(v) : null;
    }

    final rawIcons = map['iconColors'] as Map<String, dynamic>? ?? const {};
    final parsedIcons = <String, Color>{};
    for (final e in rawIcons.entries) {
      if (e.value is int) {
        parsedIcons[e.key] = Color(e.value as int);
      }
    }

    return StudioThemeColors(
      presetName: map['presetName'] as String? ?? 'default',
      topPanelColor: c('topPanelColor', defaultTheme.topPanelColor),
      leftPanelColor: c('leftPanelColor', defaultTheme.leftPanelColor),
      rightPanelColor: c('rightPanelColor', defaultTheme.rightPanelColor),
      viewportColor: c('viewportColor', defaultTheme.viewportColor),
      viewportControlsColor: c('viewportControlsColor', defaultTheme.viewportControlsColor),
      timelineColor: c('timelineColor', defaultTheme.timelineColor),
      textColor: c('textColor', defaultTheme.textColor),
      buttonColor: c('buttonColor', defaultTheme.buttonColor),
      playheadColor: c('playheadColor', defaultTheme.playheadColor),
      exportColor: c('exportColor', defaultTheme.exportColor),
      rangeColor: c('rangeColor', defaultTheme.rangeColor),
      waveformColor: c('waveformColor', defaultTheme.waveformColor),
      clipColor: c('clipColor', defaultTheme.clipColor),
      textTrackColor: c('textTrackColor', defaultTheme.textTrackColor),
      cardSurfaceColor: c('cardSurfaceColor', defaultTheme.cardSurfaceColor),
      borderColor: c('borderColor', defaultTheme.borderColor),
      secondaryTextColor: c('secondaryTextColor', defaultTheme.secondaryTextColor),
      selectionBorderColor: c('selectionBorderColor', defaultTheme.selectionBorderColor),
      buttonTextColor: c('buttonTextColor', defaultTheme.buttonTextColor),
      errorColor: c('errorColor', defaultTheme.errorColor),
      underlayColor: c('underlayColor', defaultTheme.underlayColor),
      successColor: c('successColor', defaultTheme.successColor),
      warningColor: c('warningColor', defaultTheme.warningColor),
      accentColorOverride: opt('accentColor'),
      mutedTextColorOverride: opt('mutedTextColor'),
      dialogColorOverride: opt('dialogColor'),
      hoverColorOverride: opt('hoverColor'),
      iconColors: parsedIcons,
    );
  }
}

class SavedCustomTheme {
  final String id;
  final String name;
  final StudioThemeColors colors;

  const SavedCustomTheme({
    required this.id,
    required this.name,
    required this.colors,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'colors': colors.toMap(),
      };

  factory SavedCustomTheme.fromMap(Map<String, dynamic> map) {
    return SavedCustomTheme(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? 'Custom Theme',
      colors: StudioThemeColors.fromMap(map['colors'] as Map<String, dynamic>? ?? const {}),
    );
  }
}

class ThemeNotifier extends StateNotifier<StudioThemeColors> {
  static const _prefsKey = 'frameflow_studio_theme_v1';

  ThemeNotifier() : super(StudioThemeColors.defaultTheme) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final loaded = StudioThemeColors.fromMap(decoded);
        state = StudioThemeColors.presetByName(loaded.presetName) ?? loaded;
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(state.toMap()));
    } catch (_) {}
  }

  void applyDefaultTheme() {
    state = StudioThemeColors.defaultTheme;
    _save();
  }

  void applyBlackTheme() {
    state = StudioThemeColors.blackTheme;
    _save();
  }

  void applyPresetTheme(StudioThemeColors preset) {
    state = preset;
    _save();
  }

  void applyGeneratedTheme(StudioThemeColors generated, {bool persist = false}) {
    state = generated;
    if (persist) {
      _save();
    }
  }

  void applySavedTheme(SavedCustomTheme saved) {
    state = saved.colors.copyWith(presetName: 'saved:${saved.id}');
    _save();
  }

  void updateIconColor(String iconId, Color color) {
    final next = Map<String, Color>.from(state.iconColors);
    next[iconId] = color;
    state = state.copyWith(presetName: 'custom', iconColors: next);
    _save();
  }

  void resetIconColors() {
    state = state.copyWith(presetName: 'custom', iconColors: const {});
    _save();
  }

  void updateColor(String key, Color color) {
    switch (key) {
      case 'topPanel':
        state = state.copyWith(presetName: 'custom', topPanelColor: color);
        break;
      case 'leftPanel':
        state = state.copyWith(presetName: 'custom', leftPanelColor: color);
        break;
      case 'rightPanel':
        state = state.copyWith(presetName: 'custom', rightPanelColor: color);
        break;
      case 'viewport':
        state = state.copyWith(presetName: 'custom', viewportColor: color);
        break;
      case 'viewportControls':
        state = state.copyWith(presetName: 'custom', viewportControlsColor: color);
        break;
      case 'timeline':
        state = state.copyWith(presetName: 'custom', timelineColor: color);
        break;
      case 'text':
        state = state.copyWith(presetName: 'custom', textColor: color);
        break;
      case 'button':
        state = state.copyWith(presetName: 'custom', buttonColor: color);
        break;
      case 'playhead':
        state = state.copyWith(presetName: 'custom', playheadColor: color);
        break;
      case 'export':
        state = state.copyWith(presetName: 'custom', exportColor: color);
        break;
      case 'range':
        state = state.copyWith(presetName: 'custom', rangeColor: color);
        break;
      case 'waveform':
        state = state.copyWith(presetName: 'custom', waveformColor: color);
        break;
      case 'clip':
        state = state.copyWith(presetName: 'custom', clipColor: color);
        break;
      case 'textTrack':
        state = state.copyWith(presetName: 'custom', textTrackColor: color);
        break;
      case 'cardSurface':
        state = state.copyWith(presetName: 'custom', cardSurfaceColor: color);
        break;
      case 'border':
        state = state.copyWith(presetName: 'custom', borderColor: color);
        break;
      case 'secondaryText':
        state = state.copyWith(presetName: 'custom', secondaryTextColor: color);
        break;
      case 'selectionBorder':
        state = state.copyWith(presetName: 'custom', selectionBorderColor: color);
        break;
      case 'buttonText':
        state = state.copyWith(presetName: 'custom', buttonTextColor: color);
        break;
      case 'error':
        state = state.copyWith(presetName: 'custom', errorColor: color);
        break;
      case 'underlay':
        state = state.copyWith(presetName: 'custom', underlayColor: color);
        break;
      case 'success':
        state = state.copyWith(presetName: 'custom', successColor: color);
        break;
      case 'warning':
        state = state.copyWith(presetName: 'custom', warningColor: color);
        break;
      case 'accent':
        state = state.copyWith(presetName: 'custom', accentColor: color);
        break;
      case 'mutedText':
        state = state.copyWith(presetName: 'custom', mutedTextColor: color);
        break;
      case 'dialog':
        state = state.copyWith(presetName: 'custom', dialogColor: color);
        break;
      case 'hover':
        state = state.copyWith(presetName: 'custom', hoverColor: color);
        break;
    }
    _save();
  }
}

class SavedThemesNotifier extends StateNotifier<List<SavedCustomTheme>> {
  static const _prefsKey = 'frameflow_saved_custom_themes_v1';

  SavedThemesNotifier() : super(const []) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        state = list.map((e) => SavedCustomTheme.fromMap(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(state.map((t) => t.toMap()).toList()));
    } catch (_) {}
  }

  SavedCustomTheme saveTheme(String name, StudioThemeColors colors) {
    final trimmed = name.trim();
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final item = SavedCustomTheme(
      id: id,
      name: trimmed.isEmpty ? 'Custom ${state.length + 1}' : trimmed,
      colors: colors.copyWith(presetName: 'saved:$id'),
    );
    state = [...state, item];
    _save();
    return item;
  }

  void deleteTheme(String id) {
    state = state.where((t) => t.id != id).toList();
    _save();
  }
}

class RecommendedColorsNotifier extends StateNotifier<List<Color>> {
  static const _prefsKey = 'frameflow_recommended_colors_v1';

  static const List<Color> defaultRecommended = [
    Color(0xFFFF6600), // Studio Orange
    Color(0xFF10B981), // Emerald Green
    Color(0xFF3B82F6), // Electric Blue
    Color(0xFF8B5CF6), // Violet
    Color(0xFFEC4899), // Rose Pink
    Color(0xFFEF4444), // Crimson Red
    Color(0xFFEAB308), // Amber Gold
    Color(0xFF000000), // Pure Black
    Color(0xFF13151C), // Studio Charcoal
    Color(0xFFF3F4F6), // Crisp White
  ];

  RecommendedColorsNotifier() : super(defaultRecommended) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        state = list.whereType<int>().map((v) => Color(v)).toList();
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(state.map((c) => c.toARGB32()).toList()));
    } catch (_) {}
  }

  void addColor(Color color) {
    if (state.any((c) => c.toARGB32() == color.toARGB32())) return;
    state = [...state, color];
    _save();
  }

  void removeColor(Color color) {
    state = state.where((c) => c.toARGB32() != color.toARGB32()).toList();
    _save();
  }
}

final themeProvider = StateNotifierProvider<ThemeNotifier, StudioThemeColors>((ref) {
  return ThemeNotifier();
});

final savedThemesProvider = StateNotifierProvider<SavedThemesNotifier, List<SavedCustomTheme>>((ref) {
  return SavedThemesNotifier();
});

final recommendedColorsProvider = StateNotifierProvider<RecommendedColorsNotifier, List<Color>>((ref) {
  return RecommendedColorsNotifier();
});
