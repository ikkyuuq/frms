/// Shared UI components used across authentication screens.
///
/// Provides reusable widgets for social login buttons, text fields,
/// form cards, error messages, headers, and navigation elements
/// consistent with the FRMS design system.
library;

import 'package:flutter/material.dart';
import 'package:fms/core/theme/app_theme.dart';

/// Social login provider types.
enum SocialProvider { google, facebook }

/// Full-width social login button showing the provider icon and label.
///
/// Displays a loading spinner when [isLoading] is true and disables
/// interaction during the authentication process.
class SocialLoginButton extends StatelessWidget {
  const SocialLoginButton({
    super.key,
    required this.provider,
    required this.onPressed,
    this.isLoading = false,
  });

  final SocialProvider provider;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final config = _providerConfig(provider, isDark);

    return SizedBox(
      height: 54,
      child: OutlinedButton(
        onPressed: isLoading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: isDark
              ? AppColors.darkSurfaceElevated
              : AppColors.neutral0,
          side: BorderSide(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24),
        ),
        child: isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  config.icon,
                  const SizedBox(width: 12),
                  Text(
                    config.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: context.textPrimary,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Compact icon-only social login button.
///
/// Takes less horizontal space than [SocialLoginButton]; suitable for
/// side-by-side layouts with multiple providers.
class SocialLoginIconButton extends StatelessWidget {
  const SocialLoginIconButton({
    super.key,
    required this.provider,
    required this.onPressed,
    this.isLoading = false,
  });

  final SocialProvider provider;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 70,
          height: 56,
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? AppColors.darkBorder.withOpacity(0.3)
                  : AppColors.neutral200,
            ),
          ),
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  )
                : _providerIcon(provider, isDark),
          ),
        ),
      ),
    );
  }
}

/// Horizontal divider with centered text (e.g., 'or continue with').
class OrDivider extends StatelessWidget {
  const OrDivider({super.key, this.text = 'or'});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Row(
      children: [
        Expanded(
          child: Container(
            height: 1,
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.2)
                : AppColors.neutral200,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.textTertiary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 1,
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.2)
                : AppColors.neutral200,
          ),
        ),
      ],
    );
  }
}

/// Styled text field used in authentication forms.
///
/// Supports prefix icons, suffix actions, password obscuring,
/// validation, and autofill hints.
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.validator,
    this.onFieldSubmitted,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? Function(String?)? validator;
  final void Function(String)? onFieldSubmitted;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      autofillHints: autofillHints,
      style: theme.textTheme.bodyLarge?.copyWith(
        fontWeight: FontWeight.w500,
        color: context.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: prefixIcon != null
            ? Icon(prefixIcon, size: 22, color: context.textTertiary)
            : null,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: isDark
            ? AppColors.darkSurfaceHigh.withOpacity(0.4)
            : AppColors.neutral100.withOpacity(0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.alert),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.alert, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 18,
        ),
        labelStyle: theme.textTheme.bodyMedium?.copyWith(
          color: context.textTertiary,
        ),
        hintStyle: theme.textTheme.bodyMedium?.copyWith(
          color: context.textTertiary.withOpacity(0.6),
        ),
      ),
    );
  }
}

/// Full-width primary action button for auth form submission.
///
/// Shows a loading spinner when [isLoading] is true.
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: FilledButton(
        onPressed: isLoading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
        ),
        child: isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
      ),
    );
  }
}

/// Alert-styled error message container for form validation errors.
class AuthErrorMessage extends StatelessWidget {
  const AuthErrorMessage({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.alert.withOpacity(isDark ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.alert.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.alert,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.alert,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Centered title and subtitle header used at the top of auth screens.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Text(
          title,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: context.textPrimary,
            letterSpacing: -0.5,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: context.textTertiary,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// Segmented tab selector for switching between login methods (e.g., Email / Phone).
class AuthMethodTabs extends StatelessWidget {
  const AuthMethodTabs({
    super.key,
    required this.selectedIndex,
    required this.onTabChanged,
    required this.tabs,
  });

  final int selectedIndex;
  final ValueChanged<int> onTabChanged;
  final List<String> tabs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceHigh.withOpacity(0.5)
            : AppColors.neutral100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: List.generate(tabs.length, (index) {
          final isSelected = index == selectedIndex;
          return Expanded(
            child: GestureDetector(
              onTap: () => onTabChanged(index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark
                            ? AppColors.darkSurfaceElevated
                            : AppColors.neutral0)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Text(
                    tabs[index],
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: isSelected
                          ? context.textPrimary
                          : context.textTertiary,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Phone number input field with a tappable country code prefix.
class PhoneInputField extends StatelessWidget {
  const PhoneInputField({
    super.key,
    required this.controller,
    this.countryCode = '+1',
    this.onCountryCodeTap,
    this.validator,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final String countryCode;
  final VoidCallback? onCountryCodeTap;
  final String? Function(String?)? validator;
  final void Function(String)? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.phone,
      textInputAction: TextInputAction.done,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      style: theme.textTheme.bodyLarge?.copyWith(
        fontWeight: FontWeight.w500,
        color: context.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: 'Phone Number',
        hintText: '12-345-6789',
        prefixIcon: GestureDetector(
          onTap: onCountryCodeTap,
          child: Container(
            width: 70,
            margin: const EdgeInsets.only(left: 8, top: 4, bottom: 4),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.darkSurfaceHigh.withOpacity(0.6)
                  : AppColors.neutral100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  countryCode,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: context.textTertiary,
                ),
              ],
            ),
          ),
        ),
        filled: true,
        fillColor: isDark
            ? AppColors.darkSurfaceHigh.withOpacity(0.4)
            : AppColors.neutral100.withOpacity(0.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.alert),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.alert, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 18,
        ),
        labelStyle: theme.textTheme.bodyMedium?.copyWith(
          color: context.textTertiary,
        ),
      ),
    );
  }
}

/// Rounded back button displayed at the top of auth screens.
class AuthBackButton extends StatelessWidget {
  const AuthBackButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;

    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark
                  ? AppColors.darkBorder.withOpacity(0.3)
                  : AppColors.neutral200,
            ),
          ),
          child: Icon(
            Icons.arrow_back_rounded,
            size: 20,
            color: context.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Circular app logo icon displayed on auth screens.
class AuthLogo extends StatelessWidget {
  const AuthLogo({super.key, this.icon = Icons.water_drop_outlined});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;

    return Center(
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: AppColors.primary.withOpacity(isDark ? 0.15 : 0.08),
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.primary.withOpacity(0.2),
            width: 2,
          ),
        ),
        child: const Icon(
          Icons.water_drop_outlined,
          color: AppColors.primary,
          size: 26,
        ),
      ),
    );
  }
}

/// Informational card shown on auth screens (e.g., explaining next steps).
class AuthInfoCard extends StatelessWidget {
  const AuthInfoCard({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.info.withOpacity(isDark ? 0.1 : 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.info.withOpacity(0.15)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.info),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Card container wrapping auth form fields with consistent padding and styling.
class AuthFormCard extends StatelessWidget {
  const AuthFormCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? AppColors.darkBorder.withOpacity(0.3)
              : AppColors.neutral200,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.04),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: child,
    );
  }
}

// =============================================================================
// Helpers
// =============================================================================

/// Internal configuration holder for social provider label and icon.
class _ProviderConfig {
  final String label;
  final Widget icon;

  const _ProviderConfig({required this.label, required this.icon});
}

/// Returns the display configuration (label and icon) for the given [provider].
_ProviderConfig _providerConfig(SocialProvider provider, bool isDark) {
  switch (provider) {
    case SocialProvider.google:
      return _ProviderConfig(
        label: 'Continue with Google',
        icon: Image.network(
          'https://www.google.com/favicon.ico',
          width: 20,
          height: 20,
          errorBuilder: (_, __, ___) => Icon(
            Icons.g_mobiledata,
            size: 24,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
      );
    case SocialProvider.facebook:
      return _ProviderConfig(
        label: 'Continue with Facebook',
        icon: const Icon(Icons.facebook, size: 24, color: Color(0xFF1877F2)),
      );
  }
}

/// Returns the icon widget for the given [provider] in the compact button layout.
Widget _providerIcon(SocialProvider provider, bool isDark) {
  switch (provider) {
    case SocialProvider.google:
      return Image.network(
        'https://www.google.com/favicon.ico',
        width: 24,
        height: 24,
        errorBuilder: (_, __, ___) => Icon(
          Icons.g_mobiledata,
          size: 28,
          color: isDark ? Colors.white : Colors.black87,
        ),
      );
    case SocialProvider.facebook:
      return const Icon(Icons.facebook, size: 28, color: Color(0xFF1877F2));
  }
}
