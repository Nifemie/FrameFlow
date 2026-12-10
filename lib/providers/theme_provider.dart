import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/gradient_spec.dart';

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

    // Left Panel
    StudioIconDef(id: 'collapseLeftPanel', label: 'Collapse Left Panel', group: 'Left Panel', icon: Icons.chevron_left, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'assetViewToggle', label: 'Assets List / Grid Toggle', group: 'Left Panel', icon: Icons.grid_view_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'assetSelectAll', label: 'Select All Assets', group: 'Left Panel', icon: Icons.select_all, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'importVoiceOver', label: 'Import Voice-Over', group: 'Left Panel', icon: Icons.audio_file_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'captionStyleImport', label: 'Caption Style Import Button', group: 'Caption Styles', icon: Icons.download_for_offline_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'captionStyleShare', label: 'Caption Style Share Button', group: 'Caption Styles', icon: Icons.ios_share, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'timelineAddMedia', label: 'Timeline Add Media Button', group: 'Timeline & Tracks', icon: Icons.add_photo_alternate, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'timelineImportFolder', label: 'Timeline Import Folder Button', group: 'Timeline & Tracks', icon: Icons.folder_open, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'addColorMatte', label: 'Add Color Matte', group: 'Left Panel', icon: Icons.palette_outlined, defaultColor: Colors.purpleAccent),
    StudioIconDef(id: 'bulkTimestamps', label: 'Bulk Timestamps', group: 'Left Panel', icon: Icons.playlist_add_check, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'importFolder', label: 'Import Folder', group: 'Left Panel', icon: Icons.folder_open, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'addFolder', label: 'Import Assets Folder', group: 'Left Panel', icon: Icons.create_new_folder_outlined, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'assetPreview', label: 'Asset Preview', group: 'Left Panel', icon: Icons.preview_outlined, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'clipTrackBadge', label: 'Clip Track Badge (V1 / BG)', group: 'Left Panel', icon: Icons.label_outline, defaultColor: Color(0xFF2563EB)),
    StudioIconDef(id: 'rangeTimestamp', label: 'Range Timestamp', group: 'Timestamps', icon: Icons.linear_scale, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'endTimestamp', label: 'End Timestamp', group: 'Timestamps', icon: Icons.last_page, defaultColor: Color(0xFFEAB308)),

    // Viewport Controls
    StudioIconDef(id: 'prevCut', label: 'Previous Cut', group: 'Viewport Controls', icon: Icons.skip_previous, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'playPause', label: 'Play / Pause', group: 'Viewport Controls', icon: Icons.play_arrow, defaultColor: Color(0xFFFFFFFF)),
    StudioIconDef(id: 'nextCut', label: 'Next Cut', group: 'Viewport Controls', icon: Icons.skip_next, defaultColor: Color(0xFFF3F4F6)),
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

    // Remaining distinct Material glyphs used across FrameFlow, each with its own editable entry.
    StudioIconDef(id: 'glyph_add_a_photo_outlined', label: 'Add A Photo Outlined', group: 'Additional App Icons', icon: Icons.add_a_photo_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_add_circle_outline', label: 'Add Circle Outline', group: 'Additional App Icons', icon: Icons.add_circle_outline, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_add_photo_alternate', label: 'Add Photo Alternate', group: 'Additional App Icons', icon: Icons.add_photo_alternate, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_add_to_photos_outlined', label: 'Add To Photos Outlined', group: 'Additional App Icons', icon: Icons.add_to_photos_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_air', label: 'Air', group: 'Additional App Icons', icon: Icons.air, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_align_horizontal_center_rounded', label: 'Align Horizontal Center Rounded', group: 'Additional App Icons', icon: Icons.align_horizontal_center_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_align_horizontal_left_rounded', label: 'Align Horizontal Left Rounded', group: 'Additional App Icons', icon: Icons.align_horizontal_left_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_align_horizontal_right_rounded', label: 'Align Horizontal Right Rounded', group: 'Additional App Icons', icon: Icons.align_horizontal_right_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_align_vertical_bottom_rounded', label: 'Align Vertical Bottom Rounded', group: 'Additional App Icons', icon: Icons.align_vertical_bottom_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_align_vertical_center_rounded', label: 'Align Vertical Center Rounded', group: 'Additional App Icons', icon: Icons.align_vertical_center_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_align_vertical_top_rounded', label: 'Align Vertical Top Rounded', group: 'Additional App Icons', icon: Icons.align_vertical_top_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_animation', label: 'Animation', group: 'Additional App Icons', icon: Icons.animation, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_apps', label: 'Apps', group: 'Additional App Icons', icon: Icons.apps, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_arrow_back', label: 'Arrow Back', group: 'Additional App Icons', icon: Icons.arrow_back, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_arrow_downward', label: 'Arrow Downward', group: 'Additional App Icons', icon: Icons.arrow_downward, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_arrow_drop_down', label: 'Arrow Drop Down', group: 'Additional App Icons', icon: Icons.arrow_drop_down, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_arrow_forward', label: 'Arrow Forward', group: 'Additional App Icons', icon: Icons.arrow_forward, defaultColor: Color(0xFF6B7280)),
    StudioIconDef(id: 'glyph_arrow_upward', label: 'Arrow Upward', group: 'Additional App Icons', icon: Icons.arrow_upward, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_audiotrack', label: 'Audiotrack', group: 'Additional App Icons', icon: Icons.audiotrack, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_audiotrack_outlined', label: 'Audiotrack Outlined', group: 'Additional App Icons', icon: Icons.audiotrack_outlined, defaultColor: Color(0xFF10B981)),
    StudioIconDef(id: 'glyph_auto_awesome_mosaic_outlined', label: 'Auto Awesome Mosaic Outlined', group: 'Additional App Icons', icon: Icons.auto_awesome_mosaic_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_auto_fix_high', label: 'Auto Fix High', group: 'Additional App Icons', icon: Icons.auto_fix_high, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_blur_linear', label: 'Blur Linear', group: 'Additional App Icons', icon: Icons.blur_linear, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_blur_on_outlined', label: 'Blur On Outlined', group: 'Additional App Icons', icon: Icons.blur_on_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_bookmark', label: 'Bookmark', group: 'Additional App Icons', icon: Icons.bookmark, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_bookmark_add', label: 'Bookmark Add', group: 'Additional App Icons', icon: Icons.bookmark_add, defaultColor: Color(0xFFEAB308)),
    StudioIconDef(id: 'glyph_bookmark_remove', label: 'Bookmark Remove', group: 'Additional App Icons', icon: Icons.bookmark_remove, defaultColor: Color(0xFFEAB308)),
    StudioIconDef(id: 'glyph_broken_image', label: 'Broken Image', group: 'Additional App Icons', icon: Icons.broken_image, defaultColor: Color(0xFF6B7280)),
    StudioIconDef(id: 'glyph_broken_image_outlined', label: 'Broken Image Outlined', group: 'Additional App Icons', icon: Icons.broken_image_outlined, defaultColor: Color(0xFF6B7280)),
    StudioIconDef(id: 'glyph_call_split', label: 'Call Split', group: 'Additional App Icons', icon: Icons.call_split, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_casino_outlined', label: 'Casino Outlined', group: 'Additional App Icons', icon: Icons.casino_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_category_outlined', label: 'Category Outlined', group: 'Additional App Icons', icon: Icons.category_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_center_focus_strong_outlined', label: 'Center Focus Strong Outlined', group: 'Additional App Icons', icon: Icons.center_focus_strong_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_check', label: 'Check', group: 'Additional App Icons', icon: Icons.check, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_check_circle', label: 'Check Circle', group: 'Additional App Icons', icon: Icons.check_circle, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_check_circle_outline', label: 'Check Circle Outline', group: 'Additional App Icons', icon: Icons.check_circle_outline, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_chevron_right', label: 'Chevron Right', group: 'Additional App Icons', icon: Icons.chevron_right, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_clear', label: 'Clear', group: 'Additional App Icons', icon: Icons.clear, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_clear_all', label: 'Clear All', group: 'Additional App Icons', icon: Icons.clear_all, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_close', label: 'Close', group: 'Additional App Icons', icon: Icons.close, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_cloud_download_outlined', label: 'Cloud Download Outlined', group: 'Additional App Icons', icon: Icons.cloud_download_outlined, defaultColor: Color(0xFF6B7280)),
    StudioIconDef(id: 'glyph_color_lens_outlined', label: 'Color Lens Outlined', group: 'Additional App Icons', icon: Icons.color_lens_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_compare_arrows', label: 'Compare Arrows', group: 'Additional App Icons', icon: Icons.compare_arrows, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_compress', label: 'Compress', group: 'Additional App Icons', icon: Icons.compress, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_content_copy', label: 'Content Copy', group: 'Additional App Icons', icon: Icons.content_copy, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_content_cut', label: 'Content Cut', group: 'Additional App Icons', icon: Icons.content_cut, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_copy', label: 'Copy', group: 'Additional App Icons', icon: Icons.copy, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_crop_free', label: 'Crop Free', group: 'Additional App Icons', icon: Icons.crop_free, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_crop_free_outlined', label: 'Crop Free Outlined', group: 'Additional App Icons', icon: Icons.crop_free_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_delete_sweep_outlined', label: 'Delete Sweep Outlined', group: 'Additional App Icons', icon: Icons.delete_sweep_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_deselect', label: 'Deselect', group: 'Additional App Icons', icon: Icons.deselect, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_diamond_outlined', label: 'Diamond Outlined', group: 'Additional App Icons', icon: Icons.diamond_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_download', label: 'Download', group: 'Additional App Icons', icon: Icons.download, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_download_for_offline_outlined', label: 'Download For Offline Outlined', group: 'Additional App Icons', icon: Icons.download_for_offline_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_download_outlined', label: 'Download Outlined', group: 'Additional App Icons', icon: Icons.download_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_drag_indicator', label: 'Drag Indicator', group: 'Additional App Icons', icon: Icons.drag_indicator, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_edit', label: 'Edit', group: 'Additional App Icons', icon: Icons.edit, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_edit_note', label: 'Edit Note', group: 'Additional App Icons', icon: Icons.edit_note, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_edit_outlined', label: 'Edit Outlined', group: 'Additional App Icons', icon: Icons.edit_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_email_outlined', label: 'Email Outlined', group: 'Additional App Icons', icon: Icons.email_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_emoji_emotions_outlined', label: 'Emoji Emotions Outlined', group: 'Additional App Icons', icon: Icons.emoji_emotions_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_error_outline', label: 'Error Outline', group: 'Additional App Icons', icon: Icons.error_outline, defaultColor: Color(0xFFEF4444)),
    StudioIconDef(id: 'glyph_expand_less', label: 'Expand Less', group: 'Additional App Icons', icon: Icons.expand_less, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_expand_more', label: 'Expand More', group: 'Additional App Icons', icon: Icons.expand_more, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_fast_forward', label: 'Fast Forward', group: 'Additional App Icons', icon: Icons.fast_forward, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_favorite', label: 'Favorite', group: 'Additional App Icons', icon: Icons.favorite, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_favorite_border', label: 'Favorite Border', group: 'Additional App Icons', icon: Icons.favorite_border, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_file_download_outlined', label: 'File Download Outlined', group: 'Additional App Icons', icon: Icons.file_download_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_file_open', label: 'File Open', group: 'Additional App Icons', icon: Icons.file_open, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_file_upload', label: 'File Upload', group: 'Additional App Icons', icon: Icons.file_upload, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_file_upload_outlined', label: 'File Upload Outlined', group: 'Additional App Icons', icon: Icons.file_upload_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_filter_alt_outlined', label: 'Filter Alt Outlined', group: 'Additional App Icons', icon: Icons.filter_alt_outlined, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_filter_center_focus', label: 'Filter Center Focus', group: 'Additional App Icons', icon: Icons.filter_center_focus, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_fit_screen_outlined', label: 'Fit Screen Outlined', group: 'Additional App Icons', icon: Icons.fit_screen_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_flare', label: 'Flare', group: 'Additional App Icons', icon: Icons.flare, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_flash_on', label: 'Flash On', group: 'Additional App Icons', icon: Icons.flash_on, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_folder_special', label: 'Folder Special', group: 'Additional App Icons', icon: Icons.folder_special, defaultColor: Color(0xFF60A5FA)),
    StudioIconDef(id: 'glyph_font_download_outlined', label: 'Font Download Outlined', group: 'Additional App Icons', icon: Icons.font_download_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_format_align_center', label: 'Format Align Center', group: 'Additional App Icons', icon: Icons.format_align_center, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_format_align_right', label: 'Format Align Right', group: 'Additional App Icons', icon: Icons.format_align_right, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_format_color_text', label: 'Format Color Text', group: 'Additional App Icons', icon: Icons.format_color_text, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_format_list_numbered', label: 'Format List Numbered', group: 'Additional App Icons', icon: Icons.format_list_numbered, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_gradient', label: 'Gradient', group: 'Additional App Icons', icon: Icons.gradient, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_graphic_eq', label: 'Graphic Eq', group: 'Additional App Icons', icon: Icons.graphic_eq, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_horizontal_distribute_rounded', label: 'Horizontal Distribute Rounded', group: 'Additional App Icons', icon: Icons.horizontal_distribute_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_hourglass_top_rounded', label: 'Hourglass Top Rounded', group: 'Additional App Icons', icon: Icons.hourglass_top_rounded, defaultColor: Color(0xFF2563EB)),
    StudioIconDef(id: 'glyph_image', label: 'Image', group: 'Additional App Icons', icon: Icons.image, defaultColor: Color(0xFF6B7280)),
    StudioIconDef(id: 'glyph_image_outlined', label: 'Image Outlined', group: 'Additional App Icons', icon: Icons.image_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_image_rounded', label: 'Image Rounded', group: 'Additional App Icons', icon: Icons.image_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_info_outline', label: 'Info Outline', group: 'Additional App Icons', icon: Icons.info_outline, defaultColor: Color(0xFF10B981)),
    StudioIconDef(id: 'glyph_inventory_2_outlined', label: 'Inventory 2 Outlined', group: 'Additional App Icons', icon: Icons.inventory_2_outlined, defaultColor: Color(0xFF60A5FA)),
    StudioIconDef(id: 'glyph_ios_share', label: 'Ios Share', group: 'Additional App Icons', icon: Icons.ios_share, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_keyboard', label: 'Keyboard', group: 'Additional App Icons', icon: Icons.keyboard, defaultColor: Color(0xFF60A5FA)),
    StudioIconDef(id: 'glyph_keyboard_arrow_down', label: 'Keyboard Arrow Down', group: 'Additional App Icons', icon: Icons.keyboard_arrow_down, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_keyboard_arrow_right', label: 'Keyboard Arrow Right', group: 'Additional App Icons', icon: Icons.keyboard_arrow_right, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_keyboard_double_arrow_down', label: 'Keyboard Double Arrow Down', group: 'Additional App Icons', icon: Icons.keyboard_double_arrow_down, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_keyboard_double_arrow_left', label: 'Keyboard Double Arrow Left', group: 'Additional App Icons', icon: Icons.keyboard_double_arrow_left, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_keyboard_double_arrow_right', label: 'Keyboard Double Arrow Right', group: 'Additional App Icons', icon: Icons.keyboard_double_arrow_right, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_keyboard_double_arrow_up', label: 'Keyboard Double Arrow Up', group: 'Additional App Icons', icon: Icons.keyboard_double_arrow_up, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_layers_clear', label: 'Layers Clear', group: 'Additional App Icons', icon: Icons.layers_clear, defaultColor: Color(0xFFEF4444)),
    StudioIconDef(id: 'glyph_layers_outlined', label: 'Layers Outlined', group: 'Additional App Icons', icon: Icons.layers_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_library_music_outlined', label: 'Library Music Outlined', group: 'Additional App Icons', icon: Icons.library_music_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_lock', label: 'Lock', group: 'Additional App Icons', icon: Icons.lock, defaultColor: Color(0xFF6B7280)),
    StudioIconDef(id: 'glyph_lock_clock_outlined', label: 'Lock Clock Outlined', group: 'Additional App Icons', icon: Icons.lock_clock_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_lock_open', label: 'Lock Open', group: 'Additional App Icons', icon: Icons.lock_open, defaultColor: Color(0xFF6B7280)),
    StudioIconDef(id: 'glyph_lock_outline', label: 'Lock Outline', group: 'Additional App Icons', icon: Icons.lock_outline, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_lock_outline_rounded', label: 'Lock Outline Rounded', group: 'Additional App Icons', icon: Icons.lock_outline_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_logout', label: 'Logout', group: 'Additional App Icons', icon: Icons.logout, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_memory', label: 'Memory', group: 'Additional App Icons', icon: Icons.memory, defaultColor: Color(0xFFEAB308)),
    StudioIconDef(id: 'glyph_mic_none_outlined', label: 'Mic None Outlined', group: 'Additional App Icons', icon: Icons.mic_none_outlined, defaultColor: Color(0xFF2563EB)),
    StudioIconDef(id: 'glyph_movie', label: 'Movie', group: 'Additional App Icons', icon: Icons.movie, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_movie_creation', label: 'Movie Creation', group: 'Additional App Icons', icon: Icons.movie_creation, defaultColor: Color(0xFF10B981)),
    StudioIconDef(id: 'glyph_movie_creation_outlined', label: 'Movie Creation Outlined', group: 'Additional App Icons', icon: Icons.movie_creation_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_movie_creation_rounded', label: 'Movie Creation Rounded', group: 'Additional App Icons', icon: Icons.movie_creation_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_movie_filter', label: 'Movie Filter', group: 'Additional App Icons', icon: Icons.movie_filter, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_movie_filter_outlined', label: 'Movie Filter Outlined', group: 'Additional App Icons', icon: Icons.movie_filter_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_movie_outlined', label: 'Movie Outlined', group: 'Additional App Icons', icon: Icons.movie_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_music_note', label: 'Music Note', group: 'Additional App Icons', icon: Icons.music_note, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_music_note_rounded', label: 'Music Note Rounded', group: 'Additional App Icons', icon: Icons.music_note_rounded, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'glyph_my_location', label: 'My Location', group: 'Additional App Icons', icon: Icons.my_location, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_opacity', label: 'Opacity', group: 'Additional App Icons', icon: Icons.opacity, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_open_in_full', label: 'Open In Full', group: 'Additional App Icons', icon: Icons.open_in_full, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_palette', label: 'Palette', group: 'Additional App Icons', icon: Icons.palette, defaultColor: Color(0xFFA855F7)),
    StudioIconDef(id: 'glyph_pan_tool_alt', label: 'Pan Tool Alt', group: 'Additional App Icons', icon: Icons.pan_tool_alt, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_pause', label: 'Pause', group: 'Additional App Icons', icon: Icons.pause, defaultColor: Color(0xFFFFFFFF)),
    StudioIconDef(id: 'glyph_pause_circle_filled', label: 'Pause Circle Filled', group: 'Additional App Icons', icon: Icons.pause_circle_filled, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'glyph_perm_media_outlined', label: 'Perm Media Outlined', group: 'Additional App Icons', icon: Icons.perm_media_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_perm_media_rounded', label: 'Perm Media Rounded', group: 'Additional App Icons', icon: Icons.perm_media_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_person_outline', label: 'Person Outline', group: 'Additional App Icons', icon: Icons.person_outline, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_photo_library_outlined', label: 'Photo Library Outlined', group: 'Additional App Icons', icon: Icons.photo_library_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_play_circle_fill_rounded', label: 'Play Circle Fill Rounded', group: 'Additional App Icons', icon: Icons.play_circle_fill_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_play_circle_filled', label: 'Play Circle Filled', group: 'Additional App Icons', icon: Icons.play_circle_filled, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'glyph_play_for_work', label: 'Play For Work', group: 'Additional App Icons', icon: Icons.play_for_work, defaultColor: Color(0xFF10B981)),
    StudioIconDef(id: 'glyph_playlist_add', label: 'Playlist Add', group: 'Additional App Icons', icon: Icons.playlist_add, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_playlist_add_check_circle_outlined', label: 'Playlist Add Check Circle Outlined', group: 'Additional App Icons', icon: Icons.playlist_add_check_circle_outlined, defaultColor: Color(0xFFFF6600)),
    StudioIconDef(id: 'glyph_playlist_play', label: 'Playlist Play', group: 'Additional App Icons', icon: Icons.playlist_play, defaultColor: Color(0xFF6B7280)),
    StudioIconDef(id: 'glyph_playlist_play_rounded', label: 'Playlist Play Rounded', group: 'Additional App Icons', icon: Icons.playlist_play_rounded, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'glyph_radio_button_checked', label: 'Radio Button Checked', group: 'Additional App Icons', icon: Icons.radio_button_checked, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_radio_button_unchecked', label: 'Radio Button Unchecked', group: 'Additional App Icons', icon: Icons.radio_button_unchecked, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_refresh', label: 'Refresh', group: 'Additional App Icons', icon: Icons.refresh, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_remove', label: 'Remove', group: 'Additional App Icons', icon: Icons.remove, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_remove_circle_outline', label: 'Remove Circle Outline', group: 'Additional App Icons', icon: Icons.remove_circle_outline, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_rotate_90_degrees_ccw', label: 'Rotate 90 Degrees Ccw', group: 'Additional App Icons', icon: Icons.rotate_90_degrees_ccw, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_rotate_90_degrees_cw', label: 'Rotate 90 Degrees Cw', group: 'Additional App Icons', icon: Icons.rotate_90_degrees_cw, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_rotate_right', label: 'Rotate Right', group: 'Additional App Icons', icon: Icons.rotate_right, defaultColor: Color(0xFFFFFFFF)),
    StudioIconDef(id: 'glyph_save_alt', label: 'Save Alt', group: 'Additional App Icons', icon: Icons.save_alt, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_save_as_outlined', label: 'Save As Outlined', group: 'Additional App Icons', icon: Icons.save_as_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_schedule', label: 'Schedule', group: 'Additional App Icons', icon: Icons.schedule, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_search', label: 'Search', group: 'Additional App Icons', icon: Icons.search, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_send', label: 'Send', group: 'Additional App Icons', icon: Icons.send, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_smart_display_rounded', label: 'Smart Display Rounded', group: 'Additional App Icons', icon: Icons.smart_display_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_space_bar', label: 'Space Bar', group: 'Additional App Icons', icon: Icons.space_bar, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_sports_volleyball', label: 'Sports Volleyball', group: 'Additional App Icons', icon: Icons.sports_volleyball, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_stop', label: 'Stop', group: 'Additional App Icons', icon: Icons.stop, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_style_outlined', label: 'Style Outlined', group: 'Additional App Icons', icon: Icons.style_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_subtitles', label: 'Subtitles', group: 'Additional App Icons', icon: Icons.subtitles, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_subtitles_off_outlined', label: 'Subtitles Off Outlined', group: 'Additional App Icons', icon: Icons.subtitles_off_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_swap_horiz', label: 'Swap Horiz', group: 'Additional App Icons', icon: Icons.swap_horiz, defaultColor: Color(0xFF8B5CF6)),
    StudioIconDef(id: 'glyph_sync', label: 'Sync', group: 'Additional App Icons', icon: Icons.sync, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_table_chart_outlined', label: 'Table Chart Outlined', group: 'Additional App Icons', icon: Icons.table_chart_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_text_fields', label: 'Text Fields', group: 'Additional App Icons', icon: Icons.text_fields, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_text_snippet_outlined', label: 'Text Snippet Outlined', group: 'Additional App Icons', icon: Icons.text_snippet_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_timer', label: 'Timer', group: 'Additional App Icons', icon: Icons.timer, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_timer_outlined', label: 'Timer Outlined', group: 'Additional App Icons', icon: Icons.timer_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_title', label: 'Title', group: 'Additional App Icons', icon: Icons.title, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_tonality', label: 'Tonality', group: 'Additional App Icons', icon: Icons.tonality, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_tune', label: 'Tune', group: 'Additional App Icons', icon: Icons.tune, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_tune_rounded', label: 'Tune Rounded', group: 'Additional App Icons', icon: Icons.tune_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_upload_file', label: 'Upload File', group: 'Additional App Icons', icon: Icons.upload_file, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_verified', label: 'Verified', group: 'Additional App Icons', icon: Icons.verified, defaultColor: Color(0xFF10B981)),
    StudioIconDef(id: 'glyph_vertical_align_bottom', label: 'Vertical Align Bottom', group: 'Additional App Icons', icon: Icons.vertical_align_bottom, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_vertical_distribute_rounded', label: 'Vertical Distribute Rounded', group: 'Additional App Icons', icon: Icons.vertical_distribute_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_vibration', label: 'Vibration', group: 'Additional App Icons', icon: Icons.vibration, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_videocam', label: 'Videocam', group: 'Additional App Icons', icon: Icons.videocam, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_videocam_outlined', label: 'Videocam Outlined', group: 'Additional App Icons', icon: Icons.videocam_outlined, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_videocam_rounded', label: 'Videocam Rounded', group: 'Additional App Icons', icon: Icons.videocam_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_view_list', label: 'View List', group: 'Additional App Icons', icon: Icons.view_list, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_view_list_rounded', label: 'View List Rounded', group: 'Additional App Icons', icon: Icons.view_list_rounded, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_visibility_off', label: 'Visibility Off', group: 'Additional App Icons', icon: Icons.visibility_off, defaultColor: Color(0xFF9CA3AF)),
    StudioIconDef(id: 'glyph_volume_off', label: 'Volume Off', group: 'Additional App Icons', icon: Icons.volume_off, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_warning_amber_rounded', label: 'Warning Amber Rounded', group: 'Additional App Icons', icon: Icons.warning_amber_rounded, defaultColor: Color(0xFFEF4444)),
    StudioIconDef(id: 'glyph_waves', label: 'Waves', group: 'Additional App Icons', icon: Icons.waves, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_zoom_out', label: 'Zoom Out', group: 'Additional App Icons', icon: Icons.zoom_out, defaultColor: Color(0xFFF3F4F6)),
    StudioIconDef(id: 'glyph_zoom_out_map', label: 'Zoom Out Map', group: 'Additional App Icons', icon: Icons.zoom_out_map, defaultColor: Color(0xFFF3F4F6)),
  ];

  /// Finds the editable theme id for any app icon glyph. The icon catalog is
  /// generated from the application's Icons.* usage so wrapped UI icons can
  /// receive their own overrides without coupling them to button text colors.
  static String? idFor(IconData? icon) {
    if (icon == null) return null;
    for (final def in all) {
      if (def.icon == icon) return def.id;
    }
    return null;
  }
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
  /// Per-action button foreground solids, kept separate from global Button Text.
  final Map<String, Color> actionButtonColors;
  final Set<String> iconGradientDisabled;
  final Map<String, GradientSpec> colorGradients;
  final Map<String, GradientSpec> iconGradients;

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
    this.actionButtonColors = const {},
    this.iconGradientDisabled = const {},
    this.colorGradients = const {},
    this.iconGradients = const {},
  });

  Color iconColor(String id, Color fallback) => iconColors[id] ?? themedDefault(fallback);

  Color actionButtonColorFor(String key, Color fallback) => actionButtonColors[key] ?? fallback;

  /// Explicit per-icon solid override, if the user chose one in the Icons tab.
  Color? explicitIconColorFor(String id) => iconColors[id];

  double _contrastRatio(Color foreground, Color background) {
    final visible = foreground.a < 1 ? Color.alphaBlend(foreground, background) : foreground;
    final a = visible.computeLuminance();
    final b = background.computeLuminance();
    return ((a > b ? a : b) + 0.05) / ((a > b ? b : a) + 0.05);
  }

  Color _contrastAdjusted(Color chosen, List<Color> backgrounds, {double minimum = 4.5}) {
    double score(Color foreground) => backgrounds
        .map((background) => _contrastRatio(foreground, background))
        .reduce((a, b) => a < b ? a : b);
    if (score(chosen) >= minimum) return chosen;
    final target = score(Colors.white) >= score(Colors.black) ? Colors.white : Colors.black;
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 24; i++) {
      final amount = (low + high) / 2;
      if (score(Color.lerp(chosen, target, amount)!) >= minimum) {
        high = amount;
      } else {
        low = amount;
      }
    }
    return Color.lerp(chosen, target, high)!;
  }

  List<Color> _sampleGradient(GradientSpec? gradient, Color solid) {
    if (gradient == null) return [solid];
    final stops = gradient.sortedStops;
    final result = <Color>[];
    for (var i = 0; i <= 40; i++) {
      final t = i / 40;
      var rightIndex = stops.indexWhere((stop) => stop.position >= t);
      if (rightIndex < 0) rightIndex = stops.length - 1;
      final leftIndex = (rightIndex - 1).clamp(0, stops.length - 1);
      final left = stops[leftIndex];
      final right = stops[rightIndex];
      final span = right.position - left.position;
      final amount = span <= 0 ? 0.0 : ((t - left.position) / span).clamp(0.0, 1.0);
      result.add(Color.lerp(left.color, right.color, amount) ?? right.color);
    }
    return result;
  }

  List<Color> _surfaceBackdrops() => [
        topPanelColor,
        leftPanelColor,
        rightPanelColor,
        viewportColor,
        viewportControlsColor,
        timelineColor,
        cardSurfaceColor,
        dialogColor,
      ];

  List<Color> _foregroundBackdrops(String role) {
    final surfaces = _surfaceBackdrops();
    if (role == 'buttonText') {
      final fills = _sampleGradient(gradientFor('button'), buttonColor);
      return [
        for (final fill in fills)
          for (final surface in surfaces)
            Color.alphaBlend(fill, surface),
      ];
    }
    return surfaces;
  }

  Color foregroundFor(Color background) => _contrastAdjusted(buttonTextColor, [background]);

  Color foregroundForGradient(GradientSpec gradient) => _contrastAdjusted(
        buttonTextColor,
        [
          for (final fill in _sampleGradient(gradient, buttonColor))
            for (final surface in _surfaceBackdrops())
              Color.alphaBlend(fill, surface),
        ],
      );

  /// Button text is an explicit user choice. Preserve the selected solid colour
  /// exactly; the picker previews it against the active button backgrounds.
  Color get buttonForegroundColor => buttonTextColor;

  /// Contrast-corrected gradient for readable text or icon foregrounds. Each
  /// stop keeps its hue as far as possible while meeting WCAG AA on all
  /// relevant theme surfaces (or on the complete button fill for button labels).
  GradientSpec? readableGradientFor(String role) {
    final gradient = gradientFor(role);
    if (gradient == null) return null;
    // Button foreground gradients must match the user's selected stops exactly.
    if (role == 'buttonText') return gradient;
    final backdrops = _foregroundBackdrops(role);
    return gradient.copyWith(
      stops: gradient.stops
          .map((stop) => stop.copyWith(color: _contrastAdjusted(stop.color, backdrops)))
          .toList(),
    );
  }

  GradientSpec? gradientFor(String key) => colorGradients[key];
  /// Gradients on icons are per-icon overrides only. Global button-text
  /// gradients belong to button contents, never standalone icons.
  GradientSpec? iconGradientFor(String id) => iconGradientDisabled.contains(id) ? null : iconGradients[id];

  /// Icon gradients preserve the exact stops selected for that icon.
  GradientSpec? readableIconGradientFor(String id) => iconGradientFor(id);

  Widget iconWithGradient(String id, Widget icon) {
    final gradient = readableIconGradientFor(id);
    if (gradient == null) return icon;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: gradient.createShader,
      child: icon,
    );
  }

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
        return c; // Preserve pure-white icon defaults; button text has its own role.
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
    Map<String, Color>? actionButtonColors,
    Set<String>? iconGradientDisabled,
    Map<String, GradientSpec>? colorGradients,
    Map<String, GradientSpec>? iconGradients,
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
      actionButtonColors: actionButtonColors ?? this.actionButtonColors,
      iconGradientDisabled: iconGradientDisabled ?? this.iconGradientDisabled,
      colorGradients: colorGradients ?? this.colorGradients,
      iconGradients: iconGradients ?? this.iconGradients,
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
        'actionButtonColors': actionButtonColors.map((k, v) => MapEntry(k, v.toARGB32())),
        'iconGradientDisabled': iconGradientDisabled.toList(),
        'colorGradients': colorGradients.map((k, v) => MapEntry(k, v.toJson())),
        'iconGradients': iconGradients.map((k, v) => MapEntry(k, v.toJson())),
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
    final rawActionColors = map['actionButtonColors'] as Map<String, dynamic>? ?? const {};
    final parsedActionColors = <String, Color>{};
    for (final entry in rawActionColors.entries) {
      if (entry.value is int) parsedActionColors[entry.key] = Color(entry.value as int);
    }
    final disabledIcons = (map['iconGradientDisabled'] as List<dynamic>? ?? const []).map((e) => e.toString()).toSet();
    Map<String, GradientSpec> parseGradients(String key) {
      final raw = map[key];
      if (raw is! Map) return <String, GradientSpec>{};
      final result = <String, GradientSpec>{};
      for (final entry in raw.entries) {
        final gradient = GradientSpec.fromJson(entry.value);
        if (gradient != null) result[entry.key.toString()] = gradient;
      }
      return result;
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
      actionButtonColors: parsedActionColors,
      iconGradientDisabled: disabledIcons,
      colorGradients: parseGradients('colorGradients'),
      iconGradients: parseGradients('iconGradients'),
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
    final next = Map<String, Color>.from(state.iconColors)..[iconId] = color;
    final gradients = Map<String, GradientSpec>.from(state.iconGradients)..remove(iconId);
    final disabled = Set<String>.from(state.iconGradientDisabled)..add(iconId);
    state = state.copyWith(presetName: 'custom', iconColors: next, iconGradients: gradients, iconGradientDisabled: disabled);
    _save();
  }

  void updateIconGradient(String iconId, GradientSpec? gradient) {
    final next = Map<String, GradientSpec>.from(state.iconGradients);
    if (gradient == null) { next.remove(iconId); } else { next[iconId] = gradient; }
    final disabled = Set<String>.from(state.iconGradientDisabled)..remove(iconId);
    state = state.copyWith(presetName: 'custom', iconGradients: next, iconGradientDisabled: disabled);
    _save();
  }

  void resetIconColors() {
    state = state.copyWith(presetName: 'custom', iconColors: const {}, iconGradients: const {}, iconGradientDisabled: const {});
    _save();
  }

  void updateGradient(String key, GradientSpec? gradient) {
    final next = Map<String, GradientSpec>.from(state.colorGradients);
    if (gradient == null) { next.remove(key); } else { next[key] = gradient; }
    state = state.copyWith(presetName: 'custom', colorGradients: next);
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
      case 'captionStyleShare':
      case 'captionStyleImport':
      case 'voiceOverImport':
      case 'timelineAddMedia':
      case 'timelineImportFolder':
        state = state.copyWith(
          presetName: 'custom',
          actionButtonColors: {...state.actionButtonColors, key: color},
        );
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
    if (state.colorGradients.containsKey(key)) {
      final gradients = Map<String, GradientSpec>.from(state.colorGradients)..remove(key);
      state = state.copyWith(presetName: 'custom', colorGradients: gradients);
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
