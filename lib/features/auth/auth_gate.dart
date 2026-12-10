import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../providers/auth_provider.dart';
import '../shell/main_layout_screen.dart';
import 'auth_screen.dart';
import 'upgrade_required_screen.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/theme_gradient_mask.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);

    // 1. Initial Session Loading / Signing In / Signing Up
    if (authState.isLoading) {
      final statusText = authState.loadingStatusText;
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  'assets/images/app_logo.jpg',
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ThemeGradientMask(role: 'button', child: Icon(
                    Icons.movie_creation_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    size: 40,
                  )),
                ),
              ),
              const SizedBox(height: 16),
              ThemeGradientMask(role: 'text', child: Text(
                AppConstants.appName,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              )),
              if (statusText != null) ...[
                const SizedBox(height: 10),
                ThemeGradientMask(role: 'text', child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary.withValues(alpha: 0.7),
                  ),
                )),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: 20,
                height: 20,
                child: ThemeGradientMask(role: 'button', child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).colorScheme.primary,
                )),
              ),
            ],
          ),
        ),
      );
    }

    // 2. Not Logged In -> Show Auth Screen
    if (!authState.isAuthenticated) {
      return const AuthScreen();
    }

    // 3. Logged In but Not Paid -> Show Upgrade / Pricing Screen
    if (!authState.isPaid) {
      return const UpgradeRequiredScreen();
    }

    // 4. Logged In & Paid -> Full FrameFlow Studio
    return const MainLayoutScreen();
  }
}
