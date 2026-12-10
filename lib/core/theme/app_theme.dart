import 'package:flutter/material.dart';
import '../../models/gradient_spec.dart';
import '../../providers/theme_provider.dart';

/// ThemeExtension shared by app-level text/icon wrappers so custom gradients
/// follow the same saved StudioThemeColors as surfaces and buttons.
@immutable
class StudioThemeGradients extends ThemeExtension<StudioThemeGradients> {
  final StudioThemeColors colors;

  const StudioThemeGradients(this.colors);

  GradientSpec? gradientFor(String role) => colors.readableGradientFor(role);
  GradientSpec? iconGradientFor(String id) => colors.readableIconGradientFor(id);

  @override
  StudioThemeGradients copyWith({StudioThemeColors? colors}) =>
      StudioThemeGradients(colors ?? this.colors);

  @override
  StudioThemeGradients lerp(ThemeExtension<StudioThemeGradients>? other, double t) =>
      other is StudioThemeGradients && t >= 0.5 ? other : this;
}


/// Live colour tokens for the whole studio UI.
///
/// Every value is read from the active [StudioThemeColors], so anything that
/// uses `AppColors.*` follows the current theme and the Theme Customizer.
/// [FrameFlowApp] calls [apply] whenever the theme changes and then rebuilds
/// the widget tree. Do not use these for rendered video content (captions,
/// mattes, export): those colours belong to the project, not the UI theme.
class AppColors {
  AppColors._();

  static StudioThemeColors _t = StudioThemeColors.defaultTheme;

  /// The theme the tokens currently resolve against.
  static StudioThemeColors get current => _t;

  static void apply(StudioThemeColors theme) => _t = theme;

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t) ?? a;

  // Surfaces
  static Color get background => _t.viewportColor;
  static Color get surface => _t.leftPanelColor;
  static Color get cardSurface => _t.cardSurfaceColor;
  static Color get dialog => _t.dialogColor;
  static Color get surfaceLight => _t.hoverColor;
  static Color get surfaceBorder => _t.borderColor;
  static Color get surfaceBorderSubtle => _mix(_t.borderColor, _t.cardSurfaceColor, 0.45);
  static Color get surfaceBorderHover => _mix(_t.borderColor, _t.textColor, 0.18);

  // Primary accent & playhead
  static Color get accentOrange => _t.buttonColor;
  static Color get accentOrangeHover => _mix(_t.buttonColor, _t.textColor, 0.12);
  static Color get playheadNeedle => _t.playheadColor;
  static Color get selectionOutline => _t.buttonColor;
  static Color get activeTool => _t.buttonColor;

  // Secondary accents & status
  static Color get accentBlue => _t.accentColor;
  static Color get accentPurple => _t.rangeColor;
  static Color get accentPurpleHover => _mix(_t.rangeColor, _t.textColor, 0.2);
  static Color get warningYellow => _t.warningColor;
  static Color get exportGreen => _t.successColor;
  static Color get exportGreenHover => _mix(_t.successColor, _t.textColor, 0.2);
  static Color get errorRed => _t.errorColor;

  // Clips & waveforms
  static Color get clipDefault => _mix(_t.cardSurfaceColor, _t.clipColor, 0.12);
  static Color get clipBlue => _t.clipColor;
  static Color get clipBlueLight => _mix(_t.clipColor, _t.textColor, 0.3);
  static Color get waveform => _t.waveformColor;
  static Color get matte => _t.underlayColor;

  // Marquee selection box
  static Color get selectionBox => _t.buttonColor.withValues(alpha: 0.2);
  static Color get selectionBoxBorder => _t.buttonColor;

  // Typography
  static Color get textPrimary => _t.textColor;
  static Color get textSecondary => _t.secondaryTextColor;
  static Color get textMuted => _t.mutedTextColor;

  /// Text/icon colour that sits on top of a button-coloured fill.
  static Color get onAccent => _t.buttonForegroundColor;

  /// Readable foreground for an arbitrary background colour.
  static Color on(Color background) => _t.foregroundFor(background);
}

class AppTheme {
  static ThemeData get darkTheme => fromStudioColors(StudioThemeColors.defaultTheme);

  /// Applies a role-specific background gradient to an ElevatedButton while
  /// preserving the selected button-text color and any per-icon override.
  static ButtonStyle withRoleGradient(
    ButtonStyle style,
    StudioThemeColors colors,
    String role,
  ) {
    final gradient = colors.gradientFor(role);
    return style.copyWith(
      foregroundColor: WidgetStatePropertyAll<Color?>(colors.buttonForegroundColor),
      backgroundColor: gradient == null
          ? style.backgroundColor
          : const WidgetStatePropertyAll<Color?>(Colors.transparent),
      backgroundBuilder: gradient == null
          ? style.backgroundBuilder
          : (context, states, child) => DecoratedBox(
              decoration: BoxDecoration(gradient: gradient.toGradient()),
              child: child ?? const SizedBox.shrink(),
            ),
    );
  }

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
      extensions: <ThemeExtension<dynamic>>[StudioThemeGradients(colors)],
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
      canvasColor: colors.dialogColor,
      hoverColor: colors.hoverColor,
      dialogTheme: DialogThemeData(
        backgroundColor: colors.dialogColor,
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
        color: colors.dialogColor,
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
          color: colors.dialogColor,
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
          backgroundColor: colors.gradientFor('button') == null ? colors.buttonColor : Colors.transparent,
          foregroundColor: colors.buttonForegroundColor,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ).copyWith(
          backgroundBuilder: colors.gradientFor('button') == null ? null : (context, states, child) => DecoratedBox(
            decoration: BoxDecoration(gradient: colors.gradientFor('button')!.toGradient()),
            child: child ?? const SizedBox.shrink(),
          ),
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
      // Standalone IconButtons keep their own icon color/gradient. The play
      // control opts into the button-text role explicitly at its call site.
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          hoverColor: colors.buttonColor.withValues(alpha: 0.12),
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
        thumbColor: colors.buttonForegroundColor,
        inactiveTrackColor: colors.borderColor,
        overlayColor: colors.buttonColor.withValues(alpha: 0.18),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return colors.buttonForegroundColor;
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
        checkColor: WidgetStateProperty.all(colors.buttonForegroundColor),
        side: BorderSide(color: colors.secondaryTextColor.withValues(alpha: 0.6), width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      colorScheme: ColorScheme.dark(
        primary: colors.buttonColor,
        onPrimary: colors.buttonForegroundColor,
        secondary: colors.rangeColor,
        surface: colors.cardSurfaceColor,
        surfaceContainerHighest: colors.hoverColor,
        onSurface: colors.textColor,
        onSurfaceVariant: colors.secondaryTextColor,
        outline: colors.borderColor,
        tertiary: colors.accentColor,
        error: colors.errorColor,
      ),
      fontFamily: 'Segoe UI',
      iconTheme: IconThemeData(color: colors.textColor),
      listTileTheme: ListTileThemeData(textColor: colors.textColor, iconColor: colors.secondaryTextColor),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: TextStyle(color: colors.textColor, fontSize: 12),
        menuStyle: MenuStyle(backgroundColor: WidgetStatePropertyAll(colors.dialogColor)),
      ),
      textTheme: TextTheme(
        bodyMedium: TextStyle(color: colors.textColor, fontSize: 13),
        bodySmall: TextStyle(color: colors.secondaryTextColor, fontSize: 11),
        bodyLarge: TextStyle(color: colors.textColor, fontSize: 14),
        labelLarge: TextStyle(color: colors.textColor),
        labelMedium: TextStyle(color: colors.secondaryTextColor),
        labelSmall: TextStyle(color: colors.mutedTextColor),
        titleSmall: TextStyle(color: colors.textColor, fontWeight: FontWeight.w600),
        titleLarge: TextStyle(color: colors.textColor, fontWeight: FontWeight.w700),
        titleMedium: TextStyle(color: colors.textColor, fontWeight: FontWeight.w600, fontSize: 14),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(colors.borderColor),
        trackColor: WidgetStateProperty.all(colors.timelineColor),
        thickness: WidgetStateProperty.all(6),
        radius: const Radius.circular(3),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.dialogColor,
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
