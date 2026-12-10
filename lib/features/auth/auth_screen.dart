import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../core/widgets/theme_gradient_mask.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool _isSignUp = false;
  final _formKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    ref.read(authProvider.notifier).clearError();
    if (!_formKey.currentState!.validate()) return;

    if (_isSignUp) {
      if (_passwordCtrl.text != _confirmPasswordCtrl.text) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: ThemeGradientMask(role: 'text', child: Text('Passwords do not match')),
            backgroundColor: AppColors.errorRed,
          ),
        );
        return;
      }

      await ref.read(authProvider.notifier).signUp(
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
            displayName: _nameCtrl.text.isEmpty
                ? _emailCtrl.text.split('@').first
                : _nameCtrl.text,
          );
    } else {
      await ref.read(authProvider.notifier).signIn(
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: 440,
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).dividerColor, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black87,
                  blurRadius: 30,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // App Brand Logo & Title
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          'assets/images/app_logo.jpg',
                          width: 36,
                          height: 36,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Theme.of(context).colorScheme.primary, width: 1),
                            ),
                            child: ThemeGradientMask(role: 'button', child: Icon(
                              Icons.movie_creation_outlined,
                              color: Theme.of(context).colorScheme.primary,
                              size: 26,
                            )),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ThemeGradientMask(role: 'text', child: Text(
                        AppConstants.appName,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                          letterSpacing: 0.5,
                        ),
                      )),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ThemeGradientMask(role: 'secondaryText', child: Text(
                    _isSignUp
                        ? 'Create an account to start editing'
                        : 'Sign in to access your projects and studio',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  )),
                  const SizedBox(height: 24),

                  // Tab Switcher (Sign In vs Create Account)
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setState(() => _isSignUp = false);
                              ref.read(authProvider.notifier).clearError();
                            },
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: !_isSignUp ? Theme.of(context).colorScheme.primary : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: ThemeGradientMask(role: 'secondaryText', child: Text(
                                'Sign In',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: !_isSignUp ? AppColors.textPrimary : AppColors.textSecondary,
                                ),
                              )),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setState(() => _isSignUp = true);
                              ref.read(authProvider.notifier).clearError();
                            },
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _isSignUp ? Theme.of(context).colorScheme.primary : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: ThemeGradientMask(role: 'secondaryText', child: Text(
                                'Create Account',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: _isSignUp ? AppColors.textPrimary : AppColors.textSecondary,
                                ),
                              )),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Error Banner
                  if (authState.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.errorRed.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.errorRed, width: 0.8),
                      ),
                      child: Row(
                        children: [
                          ThemeGradientMask(role: 'error', child: Icon(Icons.error_outline, size: 16, color: AppColors.errorRed)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ThemeGradientMask(role: 'error', child: Text(
                              authState.errorMessage!,
                              style: TextStyle(fontSize: 11, color: AppColors.errorRed),
                            )),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Form Fields
                  if (_isSignUp) ...[
                    TextFormField(
                      controller: _nameCtrl,
                      style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
                      decoration: _inputDecoration(
                        label: 'Display Name / Full Name',
                        icon: Icons.person_outline,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
                    decoration: _inputDecoration(
                      label: 'Email Address',
                      icon: Icons.email_outlined,
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Please enter your email';
                      if (!v.contains('@') || !v.contains('.')) return 'Please enter a valid email';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  TextFormField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePassword,
                    style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
                    decoration: _inputDecoration(
                      label: 'Password',
                      icon: Icons.lock_outline,
                      suffixIcon: IconButton(
                        icon: ThemeGradientMask(role: 'secondaryText', child: Icon(
                          _obscurePassword ? Icons.visibility_off : Icons.visibility,
                          size: 16,
                          color: AppColors.textSecondary,
                        )),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.length < 6) {
                        return 'Password must be at least 6 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  if (_isSignUp) ...[
                    TextFormField(
                      controller: _confirmPasswordCtrl,
                      obscureText: _obscureConfirm,
                      style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
                      decoration: _inputDecoration(
                        label: 'Confirm Password',
                        icon: Icons.lock_clock_outlined,
                        suffixIcon: IconButton(
                          icon: ThemeGradientMask(role: 'secondaryText', child: Icon(
                            _obscureConfirm ? Icons.visibility_off : Icons.visibility,
                            size: 16,
                            color: AppColors.textSecondary,
                          )),
                          onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                        ),
                      ),
                      validator: (v) {
                        if (v != _passwordCtrl.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    // Free Beta Notice
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.exportGreen.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.exportGreen.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          ThemeGradientMask(role: 'success', child: Icon(Icons.verified, size: 14, color: AppColors.exportGreen)),
                          SizedBox(width: 8),
                          Expanded(
                            child: ThemeGradientMask(role: 'text', child: Text(
                              'Free Early Access Plan is automatically enabled for all new accounts.',
                              style: TextStyle(fontSize: 10.5, color: AppColors.textPrimary.withValues(alpha: 0.7)),
                            )),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    const SizedBox(height: 4),
                  ],

                  // Action Button
                  SizedBox(
                    height: 42,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor: AppColors.onAccent,
                        elevation: 4,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: authState.isLoading ? null : _submit,
                      child: authState.isLoading
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: ThemeGradientMask(role: 'text', child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.textPrimary,
                              )),
                            )
                          : ThemeGradientMask(role: 'text', child: Text(
                              _isSignUp ? 'Create Account & Start' : 'Sign In',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                            )),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // "OR" Divider
                  Row(
                    children: [
                      Expanded(
                        child: ThemeGradientMask(role: 'border', child: Divider(color: Theme.of(context).dividerColor, thickness: 1)),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: ThemeGradientMask(role: 'secondaryText', child: Text(
                          'OR',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary.withValues(alpha: 0.8),
                          ),
                        )),
                      ),
                      Expanded(
                        child: ThemeGradientMask(role: 'border', child: Divider(color: Theme.of(context).dividerColor, thickness: 1)),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Continue with Google Button
                  SizedBox(
                    height: 42,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                        foregroundColor: AppColors.onAccent,
                        side: BorderSide(color: Theme.of(context).dividerColor, width: 1.2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: authState.isLoading
                          ? null
                          : () async {
                              ref.read(authProvider.notifier).clearError();
                              await ref.read(authProvider.notifier).signInWithGoogle(isSignUp: _isSignUp);
                            },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.textPrimary,
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'G',
                              style: TextStyle(
                                color: Color(0xFF4285F4),
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ThemeGradientMask(role: 'text', child: Text(
                            _isSignUp ? 'Sign up with Google' : 'Continue with Google',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          )),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(fontSize: 12, color: AppColors.textSecondary),
      prefixIcon: ThemeGradientMask(role: 'secondaryText', child: Icon(icon, size: 16, color: AppColors.textSecondary)),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Theme.of(context).dividerColor, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: AppColors.errorRed, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: AppColors.errorRed, width: 1.5),
      ),
    );
  }
}
