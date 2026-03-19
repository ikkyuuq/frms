/// Minimal floating bottom navigation bar with a frosted glass effect.
///
/// Renders a pill-shaped, blurred backdrop bar with [NavButton] items for
/// Home, Map, Dashboard, and Profile. Highlights the active route based
/// on the current [GoRouter] location.
library;

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:fms/presentation/widgets/nav_button.dart';
import 'package:go_router/go_router.dart';

/// Frosted-glass bottom navigation bar with four primary destinations.
///
/// Uses [BackdropFilter] for the blur effect and [GoRouter] state for
/// active route detection. Constrained to a max width of 420px for
/// tablet responsiveness.
class MinimalNavigation extends StatelessWidget {
  const MinimalNavigation({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final barColor = (isDark ? scheme.surface : scheme.surfaceContainerHigh)
        .withValues(alpha: isDark ? 0.80 : 0.92);
    final borderColor = scheme.outlineVariant.withValues(
      alpha: isDark ? 0.35 : 0.70,
    );
    final shadowColor = Colors.black.withValues(alpha: isDark ? 0.22 : 0.12);
    final currentRoute = GoRouterState.of(context).uri.toString();

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: borderColor, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: shadowColor,
                        blurRadius: 18,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        NavButton(
                          tooltip: 'Home',
                          icon: Icons.dashboard_outlined,
                          background: currentRoute == '/'
                              ? scheme.primary
                              : (isDark
                                    ? scheme.primaryContainer
                                    : scheme.secondaryContainer),
                          foreground: currentRoute == '/'
                              ? (isDark ? scheme.onPrimary : scheme.onSecondary)
                              : (isDark
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSecondaryContainer),
                          onPressed: () {
                            if (currentRoute != '/') {
                              context.go('/');
                            }
                          },
                        ),
                        NavButton(
                          tooltip: 'Map',
                          icon: Icons.map_outlined,
                          background: currentRoute == '/mapview'
                              ? scheme.primary
                              : (isDark
                                    ? scheme.primaryContainer
                                    : scheme.secondaryContainer),
                          foreground: currentRoute == '/mapview'
                              ? (isDark ? scheme.onPrimary : scheme.onSecondary)
                              : (isDark
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSecondaryContainer),
                          onPressed: () {
                            if (currentRoute != '/mapview') {
                              context.go('/mapview');
                            }
                          },
                        ),
                        NavButton(
                          tooltip: 'Dashboard',
                          icon: Icons.analytics_outlined,
                          background: currentRoute == '/dashboard'
                              ? scheme.primary
                              : (isDark
                                    ? scheme.primaryContainer
                                    : scheme.secondaryContainer),
                          foreground: currentRoute == '/dashboard'
                              ? (isDark ? scheme.onPrimary : scheme.onSecondary)
                              : (isDark
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSecondaryContainer),
                          onPressed: () {
                            if (currentRoute != '/dashboard') {
                              context.go('/dashboard');
                            }
                          },
                        ),
                        // TODO: SOS Notch button, for only this button to create a notch effect and draw the user's attention.
                        NavButton(
                          tooltip: 'Profile',
                          icon: Icons.person_outline,
                          background: isDark
                              ? scheme.primaryContainer
                              : scheme.secondaryContainer,
                          foreground: isDark
                              ? scheme.onPrimaryContainer
                              : scheme.onSecondaryContainer,
                          onPressed: () {
                            context.go('/profile');
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
