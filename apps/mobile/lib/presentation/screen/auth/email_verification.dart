/// Email verification waiting screen displayed after user registration.
///
/// Periodically polls Firebase to check if the user's email has been verified.
/// Provides a resend button with a 60-second cooldown and step-by-step
/// instructions for completing verification.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/router.dart';
import '../../../features/auth/auth.dart';
import 'auth_components.dart';

/// Screen shown after registration, waiting for the user to verify their email.
///
/// Automatically checks verification status every 3 seconds and redirects
/// to the home screen once verified.
class EmailVerificationScreen extends ConsumerStatefulWidget {
  /// The email address awaiting verification.
  final String email;

  const EmailVerificationScreen({super.key, required this.email});

  @override
  ConsumerState<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

/// State for [EmailVerificationScreen] managing polling, resend countdown,
/// and verification status checks.
class _EmailVerificationScreenState
    extends ConsumerState<EmailVerificationScreen> {
  bool _isResending = false;

  /// Whether a verification status check is currently in progress.
  bool _isChecking = false;

  String? _errorMessage;

  /// Seconds remaining before the user can resend the verification email.
  int _resendCountdown = 0;

  /// Timer for the resend cooldown countdown.
  Timer? _resendTimer;

  /// Periodic timer that polls Firebase for email verification status.
  Timer? _checkTimer;

  @override
  void initState() {
    super.initState();
    _startCheckTimer();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _checkTimer?.cancel();
    super.dispose();
  }

  /// Starts periodic polling (every 3 seconds) to check email verification status.
  void _startCheckTimer() {
    _checkTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _checkVerificationStatus();
    });
  }

  /// Starts a 60-second countdown timer for the resend button cooldown.
  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendCountdown = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCountdown > 0) {
        setState(() => _resendCountdown--);
      } else {
        timer.cancel();
      }
    });
  }

  /// Checks Firebase for the user's email verification status.
  /// Redirects to the home screen if verified.
  Future<void> _checkVerificationStatus() async {
    if (_isChecking) return;
    setState(() => _isChecking = true);
    try {
      final authRepo = ref.read(authRepositoryProvider);
      await authRepo.reloadUser();
      if (authRepo.isEmailVerified) {
        _checkTimer?.cancel();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Email verified successfully!'),
              backgroundColor: AppColors.success,
            ),
          );
          await Future.delayed(const Duration(milliseconds: 500));
          if (mounted) context.go(AppRoutes.home);
        }
      }
    } catch (e) {
      debugPrint('Error checking verification: $e');
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  /// Resends the email verification link via [AuthRepository].
  Future<void> _resendEmail() async {
    if (_resendCountdown > 0 || _isResending) return;
    setState(() {
      _isResending = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendEmailVerification();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verification email resent'),
            backgroundColor: AppColors.success,
          ),
        );
        _startResendTimer();
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Failed to resend email: ${e.toString()}',
        );
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  /// Signs out and navigates back to the login screen.
  Future<void> _goBackToLogin() async {
    await ref.read(authRepositoryProvider).signOut();
    if (mounted) context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Scaffold(
      backgroundColor: context.surfaceColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 32),
              AuthBackButton(onPressed: _goBackToLogin),
              const SizedBox(height: 40),

              // Email icon
              Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(isDark ? 0.15 : 0.08),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.primary.withOpacity(0.2),
                      width: 2,
                    ),
                  ),
                  child: const Icon(
                    Icons.mark_email_unread_outlined,
                    size: 36,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 28),

              const AuthHeader(
                title: 'Verify Your Email',
                subtitle:
                    "We've sent a verification link to your email. Check your inbox and click the link to verify.",
              ),
              const SizedBox(height: 24),

              // Email display
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(isDark ? 0.1 : 0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primary.withOpacity(0.15),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.email_outlined,
                      color: AppColors.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.email,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: context.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              if (_errorMessage != null) ...[
                AuthErrorMessage(message: _errorMessage!),
                const SizedBox(height: 16),
              ],

              // Steps
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.neutral0,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkBorder.withOpacity(0.3)
                        : AppColors.neutral200,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Next steps:',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _Step(number: '1', text: 'Check your email inbox'),
                    const SizedBox(height: 10),
                    _Step(number: '2', text: 'Click the verification link'),
                    const SizedBox(height: 10),
                    _Step(
                      number: '3',
                      text: "You'll be automatically redirected",
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Resend
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    "Didn't receive the email?",
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: context.textTertiary,
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (_resendCountdown > 0)
                    Text(
                      'Resend in ${_resendCountdown}s',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: context.textTertiary,
                      ),
                    )
                  else
                    TextButton(
                      onPressed: _isResending ? null : _resendEmail,
                      child: _isResending
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'Resend',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                "Check your spam folder if you don't see the email",
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.textTertiary,
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}

/// Numbered step indicator used in the verification instructions.
class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  /// Step number text (e.g., '1', '2', '3').
  final String number;

  /// Instruction text for this step.
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(isDark ? 0.15 : 0.08),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              number,
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: context.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
