/// Reusable card and badge widgets for the FRMS application.
///
/// Provides [AppCard], [AppBadge], [AppSectionHeader], and
/// [AppStatusIndicator] — all theme-aware and consistent with the
/// FRMS design system's status indicator color scheme.
library;

import 'package:flutter/material.dart';
import 'package:fms/core/theme/app_theme.dart';

/// Consistent card widget with optional tap handler, custom padding,
/// border radius, and [StatusType]-based color theming.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = 16,
    this.statusType,
  });

  /// The card's inner content.
  final Widget child;

  /// Optional tap handler; wrapping the card in [InkWell] when provided.
  final VoidCallback? onTap;

  /// Inner padding applied to the card content.
  final EdgeInsets padding;

  /// Corner radius of the card container.
  final double borderRadius;

  /// Optional status type for themed card background and border colors.
  final StatusType? statusType;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: statusType != null
            ? AppColors.statusIndicatorBg(isDark, statusType!)
            : AppColors.cardBackground(isDark),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: statusType != null
              ? AppColors.statusIndicatorBorder(isDark, statusType!)
              : AppColors.cardBorder(isDark),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.cardShadow(isDark),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );

    if (onTap == null) return card;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius),
        child: card,
      ),
    );
  }
}

/// Compact badge/chip widget with a [StatusType]-colored icon and label.
class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.icon,
    required this.label,
    this.statusType = StatusType.neutral,
  });

  final IconData icon;
  final String label;
  final StatusType statusType;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.statusIndicatorBg(isDark, statusType),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.statusIndicatorBorder(isDark, statusType),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: AppColors.statusIndicatorFg(isDark, statusType),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.statusIndicatorFg(isDark, statusType),
            ),
          ),
        ],
      ),
    );
  }
}

/// Section header text with standardized secondary text color and spacing.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
          color: AppColors.textSecondary(context.isDark),
        ),
      ),
    );
  }
}

/// Pill-shaped status indicator with icon and label, colored by [StatusType].
class AppStatusIndicator extends StatelessWidget {
  const AppStatusIndicator({
    super.key,
    required this.icon,
    required this.label,
    required this.statusType,
  });

  final IconData icon;
  final String label;
  final StatusType statusType;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.statusIndicatorBg(isDark, statusType),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.statusIndicatorBorder(isDark, statusType),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: AppColors.statusIndicatorFg(isDark, statusType),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.statusIndicatorFg(isDark, statusType),
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}
