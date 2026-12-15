import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Wraps the app so EVERY notification (SnackBar) gets a cancel (X) icon,
/// just like the "Save Now" reminder has. One place, zero per-notification
/// edits: any code that calls `ScaffoldMessenger.of(context).showSnackBar`
/// automatically gets the close icon.
class AppSnackMessenger extends ScaffoldMessenger {
  const AppSnackMessenger({super.key, required super.child});

  /// The same SnackBar with a cancel (X) icon on the right. A notification
  /// that already sets `showCloseIcon` keeps its own choice (e.g. the Save
  /// Now reminder keeps its one snoozing X instead of getting a second one).
  static SnackBar addCloseIcon(SnackBar bar) {
    return SnackBar(
      key: bar.key,
      content: bar.content,
      backgroundColor: bar.backgroundColor,
      elevation: bar.elevation,
      shape: bar.shape,
      behavior: bar.behavior,
      duration: bar.duration,
      action: bar.action,
      actionOverflowThreshold: bar.actionOverflowThreshold,
      showCloseIcon: bar.showCloseIcon ?? true,
      closeIconColor: bar.closeIconColor ?? AppColors.textPrimary.withValues(alpha: 0.7),
      onVisible: bar.onVisible,
      dismissDirection: bar.dismissDirection,
      width: bar.width,
      margin: bar.margin,
      padding: bar.padding,
      animation: bar.animation,
    );
  }

  @override
  ScaffoldMessengerState createState() => _AppSnackMessengerState();
}

class _AppSnackMessengerState extends ScaffoldMessengerState {
  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    return super.showSnackBar(
      AppSnackMessenger.addCloseIcon(snackBar),
      snackBarAnimationStyle: snackBarAnimationStyle,
    );
  }
}
