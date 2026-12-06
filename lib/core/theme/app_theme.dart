import 'package:flutter/material.dart';
import '../../providers/theme_provider.dart';

/// Professional dark palette inspired by DaVinci Resolve, Premiere Pro & CapCut desktop.
/// Deep black & dark charcoal with vibrant orange highlights.
class AppColors {
  // Base Deep Black & Dark Charcoal Surfaces
  static const Color background = Color(0xFF0C0D11);
  static const Color surface = Color(0xFF13151C);
  static const Color cardSurface = Color(0xFF181B24);
  static const Color surfaceLight = Color(0xFF202430);
  static const Color surfaceBorder = Color(0xFF282D3C);
  static const Color surfaceBorderSubtle = Color(0xFF1C202B);
  static const Color surfaceBorderHover = Color(0xFF3E4559);

  // Vibrant Orange Primary Accent & Playhead
  static const Color accentOrange = Color(0xFFFF6600);
  static const Color accentOrangeHover = Color(0xFFFF7A1A);
  static const Color playheadNeedle = Color(0xFFFF6600);
  static const Color selectionOutline = Color(0xFFFF6600);
  static const Color activeTool = Color(0xFFFF6600);

  // Secondary Accents & Status
  static const Color accentBlue = Color(0xFF3B82F6);
  static const Color accentPurple = Color(0xFF8B5CF6); // Range / interval colour
  static const Color accentPurpleHover = Color(0xFFA78BFA);
  static const Color warningYellow = Color(0xFFEAB308);
  static const Color exportGreen = Color(0xFF10B981);
  static const Color exportGreenHover = Color(0xFF34D399);
  static const Color errorRed = Color(0xFFEF4444);

  // Clips & Waveforms (Deep charcoal base with clean colored rims)
  static const Color clipDefault = Color(0xFF1E232F);
  static const Color clipBlue = Color(0xFF2563EB);
  static const Color clipBlueLight = Color(0xFF60A5FA);
  static const Color waveform = Color(0xFFFF6600);

  // Marquee Selection Box
  static const Color selectionBox = Color(0x33FF6600);
  static const Color selectionBoxBorder = Color(0xFFFF6600);

  // Typography
  static const Color textPrimary = Color(0xFFF3F4F6);
  static const Color textSecondary = Color(0xFF9CA3AF);
  static const Color textMuted = Color(0xFF6B7280);
}

class AppTheme {
  static ThemeData get darkTheme => fromStudioColors(StudioThemeColors.defaultTheme);

  static ThemeData fromStudioColors(StudioThemeColors colors) {
    final borderSide = BorderSide(color: colors.borderColor, width: 1);
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(7),
      borderSide: BorderSide(color: colors.buttonColor, width: 1.4),
    );
    final enabledBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(7),
      borderSide: borderSide,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      visualDensity: VisualDensity.compact,
      scaffoldBackgroundColor: colors.viewportColor,
      cardColor: colors.cardSurfaceColor,
      dividerColor: colors.borderColor,
      dividerTheme: DividerThemeData(
        color: colors.borderColor,
        thickness: 1,
        space: 16,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.cardSurfaceColor,
        elevation: 24,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: borderSide,
        ),
        titleTextStyle: TextStyle(
          color: colors.textColor,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.cardSurfaceColor,
        elevation: 16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: borderSide,
        ),
        textStyle: TextStyle(color: colors.textColor, fontSize: 12),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 350),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: colors.cardSurfaceColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: colors.borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        textStyle: TextStyle(color: colors.textColor, fontSize: 11, fontWeight: FontWeight.w500),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.viewportColor,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        labelStyle: TextStyle(color: colors.secondaryTextColor, fontSize: 11.5),
        hintStyle: TextStyle(color: colors.secondaryTextColor.withValues(alpha: 0.6), fontSize: 11.5),
        border: enabledBorder,
        enabledBorder: enabledBorder,
        focusedBorder: focusedBorder,
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: BorderSide(color: colors.errorColor, width: 1.2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: colors.buttonColor,
          foregroundColor: colors.buttonTextColor,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.textColor,
          side: borderSide,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.secondaryTextColor,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.viewportColor,
        selectedColor: colors.buttonColor.withValues(alpha: 0.22),
        side: borderSide,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        labelStyle: TextStyle(color: colors.textColor, fontSize: 11.5),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
        activeTrackColor: colors.buttonColor,
        thumbColor: Colors.white,
        inactiveTrackColor: colors.borderColor,
        overlayColor: colors.buttonColor.withValues(alpha: 0.18),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return colors.secondaryTextColor;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.buttonColor;
          return colors.viewportColor;
        }),
        trackOutlineColor: WidgetStateProperty.all(colors.borderColor),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.buttonColor;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(colors.buttonTextColor),
        side: BorderSide(color: colors.secondaryTextColor.withValues(alpha: 0.6), width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      colorScheme: ColorScheme.dark(
        primary: colors.buttonColor,
        onPrimary: colors.buttonTextColor,
        secondary: colors.rangeColor,
        surface: colors.cardSurfaceColor,
        surfaceContainerHighest: Color.lerp(colors.cardSurfaceColor, Colors.white, 0.05) ?? colors.cardSurfaceColor,
        error: colors.errorColor,
      ),
      fontFamily: 'Segoe UI',
      iconTheme: IconThemeData(color: colors.textColor),
      textTheme: TextTheme(
        bodyMedium: TextStyle(color: colors.textColor, fontSize: 13),
        bodySmall: TextStyle(color: colors.secondaryTextColor, fontSize: 11),
        titleMedium: TextStyle(color: colors.textColor, fontWeight: FontWeight.w600, fontSize: 14),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(colors.borderColor),
        trackColor: WidgetStateProperty.all(colors.timelineColor),
        thickness: WidgetStateProperty.all(6),
        radius: const Radius.circular(3),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.cardSurfaceColor,
        contentTextStyle: TextStyle(color: colors.textColor, fontSize: 12.5, fontWeight: FontWeight.w500),
        actionTextColor: colors.buttonColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: colors.buttonColor.withValues(alpha: 0.65), width: 1.2),
        ),
      ),
    );
  }
}
