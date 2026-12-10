import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../core/widgets/theme_gradient_mask.dart';

class UpgradeRequiredScreen extends ConsumerStatefulWidget {
  const UpgradeRequiredScreen({super.key});

  @override
  ConsumerState<UpgradeRequiredScreen> createState() => _UpgradeRequiredScreenState();
}

class _UpgradeRequiredScreenState extends ConsumerState<UpgradeRequiredScreen> {
  bool _isChecking = false;

  Future<void> _refreshStatus() async {
    setState(() => _isChecking = true);
    await ref.read(authProvider.notifier).refreshProfile();
    if (mounted) setState(() => _isChecking = false);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Brand Icon & Alert
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                    border: Border.all(color: Theme.of(context).colorScheme.primary, width: 1.5),
                  ),
                  child: ThemeGradientMask(role: 'button', child: Icon(
                    Icons.lock_outline_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 32,
                  )),
                ),
                const SizedBox(height: 16),
                ThemeGradientMask(role: 'text', child: Text(
                  'Software Update & Upgrade Required',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                    letterSpacing: 0.5,
                  ),
                )),
                const SizedBox(height: 8),
                ThemeGradientMask(role: 'secondaryText', child: Text(
                  'Your free beta access period has concluded for account: ${user?.email ?? ""}.\nTo continue using FrameFlow Studio and export videos, please choose a plan or update your license.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                )),
                const SizedBox(height: 32),

                // Pricing Chart (3 Columns)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Tier 1: Free Starter
                    Expanded(
                      child: _buildPricingCard(
                        title: 'Starter',
                        price: '\$0',
                        period: 'forever',
                        badge: 'LIMITED',
                        badgeColor: AppColors.textMuted,
                        features: const [
                          '720p Export Resolution',
                          'Standard Watermark',
                          'Up to 2 Timeline Tracks',
                          'Basic Animations',
                        ],
                        buttonText: 'Downgrade to Starter',
                        isHighlighted: false,
                        onTap: () {},
                      ),
                    ),
                    const SizedBox(width: 16),

                    // Tier 2: Pro Creator (Highlighted)
                    Expanded(
                      child: _buildPricingCard(
                        title: 'Pro Creator',
                        price: '\$19',
                        period: '/ month',
                        badge: 'MOST POPULAR',
                        badgeColor: Theme.of(context).colorScheme.primary,
                        features: const [
                          '1080p & 4K UHD 60 FPS Export',
                          'No Watermarks',
                          'Unlimited Timeline Tracks',
                          'Advanced Audio Trimming & Split',
                          'All Pan, Zoom & Fade Presets',
                          'Hardware GPU Acceleration',
                          'Priority Support',
                        ],
                        buttonText: 'Upgrade to Pro',
                        isHighlighted: true,
                        onTap: () {},
                      ),
                    ),
                    const SizedBox(width: 16),

                    // Tier 3: Lifetime Studio
                    Expanded(
                      child: _buildPricingCard(
                        title: 'Lifetime Studio',
                        price: '\$299',
                        period: 'one-time',
                        badge: 'BEST VALUE',
                        badgeColor: AppColors.accentPurple,
                        features: const [
                          'Everything in Pro Creator',
                          'Pay once, keep forever',
                          'All future major version updates',
                          'Commercial Studio License',
                          'Early Access to new features',
                        ],
                        buttonText: 'Get Lifetime License',
                        isHighlighted: false,
                        onTap: () {},
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),

                // Action Bar (Refresh Check & Sign Out)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.onAccent,
                        side: BorderSide(color: Theme.of(context).dividerColor),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      icon: _isChecking
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textPrimary),
                            )
                          : ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.refresh, size: 16)),
                      label: ThemeGradientMask(role: 'buttonText', child: const Text('Check Status Again', style: TextStyle(fontSize: 12))),
                      onPressed: _isChecking ? null : _refreshStatus,
                    ),
                    const SizedBox(width: 14),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textMuted,
                      ),
                      icon: ThemeGradientMask(role: 'buttonText', child: const Icon(Icons.logout, size: 14)),
                      label: ThemeGradientMask(role: 'buttonText', child: const Text('Sign Out', style: TextStyle(fontSize: 12))),
                      onPressed: () => ref.read(authProvider.notifier).signOut(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPricingCard({
    required String title,
    required String price,
    required String period,
    required String badge,
    required Color badgeColor,
    required List<String> features,
    required String buttonText,
    required bool isHighlighted,
    required VoidCallback onTap,
  }) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isHighlighted
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : Theme.of(context).cardColor.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighlighted ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor,
          width: isHighlighted ? 2.0 : 1.0,
        ),
        boxShadow: isHighlighted
            ? [
                BoxShadow(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ThemeGradientMask(role: 'text', child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              )),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: badgeColor, width: 0.8),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              ThemeGradientMask(role: 'text', child: Text(
                price,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              )),
              const SizedBox(width: 4),
              ThemeGradientMask(role: 'secondaryText', child: Text(
                period,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              )),
            ],
          ),
          const SizedBox(height: 18),
          ThemeGradientMask(role: 'border', child: Divider(height: 1, color: Theme.of(context).dividerColor)),
          const SizedBox(height: 16),
          ...features.map(
            (f) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                children: [
                  ThemeGradientMask(role: 'success', child: Icon(
                    Icons.check_circle,
                    size: 14,
                    color: isHighlighted ? Theme.of(context).colorScheme.primary : AppColors.exportGreen,
                  )),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ThemeGradientMask(role: 'text', child: Text(
                      f,
                      style: TextStyle(fontSize: 11, color: AppColors.textPrimary.withValues(alpha: 0.7)),
                    )),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isHighlighted ? Theme.of(context).colorScheme.primary : Theme.of(context).dividerColor,
              foregroundColor: AppColors.onAccent,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            onPressed: onTap,
            child: ThemeGradientMask(role: 'text', child: Text(
              buttonText,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
            )),
          ),
        ],
      ),
    );
  }
}
