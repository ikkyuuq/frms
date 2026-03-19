/// Notifications inbox screen displaying active emergency cards and a
/// chronological list of system and alert notifications.
///
/// Combines team emergency inbox data with the general notification feed.
/// Supports pull-to-refresh, mark-all-as-read, and deep-linking to
/// the map view when a notification has associated location data.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/router/router_provider.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/emergency/emergency.dart';
import 'package:fms/features/emergency/nearby_emergency_provider.dart';
import 'package:fms/features/emergency/widgets/emergency_ui_helpers.dart';
import 'package:fms/features/mapview/map_focus_provider.dart';
import 'package:fms/features/notifications/notifications.dart';
import 'package:go_router/go_router.dart';

/// Top-level notification inbox composing the header, active emergencies,
/// and notification list sections.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: context.surfaceColor,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          ref
            ..invalidate(notificationProvider)
            ..invalidate(teamEmergencyInboxProvider);
        },
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            // Header
            SliverToBoxAdapter(
              child: _InboxHeader(
                onBack: () => context.go(AppRoutes.home),
                onMarkAllRead: () =>
                    ref.read(notificationProvider.notifier).markAllAsRead(),
              ),
            ),

            // Active Emergencies
            _ActiveEmergenciesSection(),

            // Notifications
            const _NotificationsSection(),

            const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Header
// =============================================================================

/// Header bar with a back button, 'Inbox' title, and mark-all-as-read action.
class _InboxHeader extends StatelessWidget {
  const _InboxHeader({required this.onBack, required this.onMarkAllRead});

  final VoidCallback onBack;
  final VoidCallback onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Row(
          children: [
            // Back button
            GestureDetector(
              onTap: onBack,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.neutral0,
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
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Inbox',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: context.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            // Mark all read
            GestureDetector(
              onTap: onMarkAllRead,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(isDark ? 0.15 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.done_all_rounded,
                  size: 20,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Active Emergencies (horizontal cards)
// =============================================================================

/// Horizontal scrollable section of active emergency cards requiring user action.
class _ActiveEmergenciesSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final emergenciesAsync = ref.watch(teamEmergencyInboxProvider);
    final backendUser = ref.watch(currentBackendUserProvider);
    final isAdmin = backendUser?.isAdmin ?? false;

    return emergenciesAsync.when(
      data: (emergencies) {
        final active = emergencies.where((e) {
          if (e.isTerminal || e.status == EmergencyStatus.resolved) {
            return false;
          }
          if (!isAdmin && e.teamAssignments.isEmpty) return false;
          return true;
        }).toList();

        if (active.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }

        return SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 24, 20, 12),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.alert,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Action Required',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 190,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: active.length,
                  itemBuilder: (_, i) => _EmergencyCard(emergency: active[i]),
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
      error: (_, __) => const SliverToBoxAdapter(child: SizedBox.shrink()),
    );
  }
}

/// Individual emergency card showing type, status, people count, and team assignment.
/// Tapping navigates to the map view focused on the emergency location.
class _EmergencyCard extends ConsumerWidget {
  const _EmergencyCard({required this.emergency});

  final Emergency emergency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final statusColor = emergencyStatusColor(emergency.status);
    final timeAgo = formatTimeAgo(emergency.createdAt);
    final teamNames = emergency.teamAssignments
        .map((ta) => ta.teamName)
        .where((n) => n.isNotEmpty)
        .join(', ');

    return GestureDetector(
      onTap: () {
        if (emergency.location != null) {
          ref
              .read(mapFocusLocationProvider.notifier)
              .setLocation(
                MapFocusLocation(
                  latitude: emergency.location!.latitude,
                  longitude: emergency.location!.longitude,
                  label: emergency.emergencyType.displayLabel,
                ),
              );
        }
        context.go(AppRoutes.mapview);
      },
      child: Container(
        width: 280,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: statusColor.withOpacity(0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top row: icon + status badge
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(isDark ? 0.15 : 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    emergencyTypeIcon(emergency.emergencyType),
                    color: statusColor,
                    size: 22,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(isDark ? 0.15 : 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    emergency.status.displayLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),

            const Spacer(),

            // Type name
            Text(
              emergency.emergencyType.displayLabel,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),

            // People + time
            Row(
              children: [
                Icon(
                  Icons.people_alt_rounded,
                  size: 14,
                  color: context.textTertiary,
                ),
                const SizedBox(width: 5),
                Text(
                  '${emergency.numberOfPeople} people',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.textTertiary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    '\u2022',
                    style: TextStyle(color: context.textTertiary, fontSize: 8),
                  ),
                ),
                Text(
                  timeAgo,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.textTertiary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),

            // Team name
            if (teamNames.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.shield_rounded,
                    size: 14,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      teamNames,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Notifications List
// =============================================================================

/// Section rendering the list of notification items with loading/error/empty states.
class _NotificationsSection extends ConsumerWidget {
  const _NotificationsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationState = ref.watch(notificationProvider);

    // Section header
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 28, 20, 10),
            child: Text(
              'Recent Updates',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: context.textSecondary,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ),
        notificationState.when(
          loading: () => const SliverFillRemaining(
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (error, _) => SliverFillRemaining(
            child: _ErrorState(
              onRetry: () => ref.read(notificationProvider.notifier).refresh(),
            ),
          ),
          data: (state) {
            final items = state.notifications;
            if (items.isEmpty) {
              return const SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(),
              );
            }
            return SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => _NotificationTile(item: items[i]),
                childCount: items.length,
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Single notification tile with severity-based icon, read/unread styling,
/// and optional map navigation when the alert has a location.
class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.item});

  final NotificationItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final (icon, color) = _iconAndColor(item);
    final hasLocation = item.alert?.location != null;

    return GestureDetector(
      onTap: () {
        if (!item.isRead) {
          ref.read(notificationProvider.notifier).markAsRead(item.id);
        }
        final alert = item.alert;
        if (alert?.location != null) {
          ref
              .read(mapFocusLocationProvider.notifier)
              .setLocation(
                MapFocusLocation(
                  latitude: alert!.location!.latitude,
                  longitude: alert.location!.longitude,
                  label: alert.message,
                ),
              );
          context.go(AppRoutes.mapview);
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: item.isRead
              ? Colors.transparent
              : (isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0),
          borderRadius: BorderRadius.circular(16),
          border: item.isRead
              ? null
              : Border.all(
                  color: isDark
                      ? AppColors.darkBorder.withOpacity(0.2)
                      : AppColors.neutral200,
                ),
        ),
        child: Row(
          children: [
            // Icon
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withOpacity(
                  isDark
                      ? (item.isRead ? 0.08 : 0.15)
                      : (item.isRead ? 0.05 : 0.1),
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: item.isRead ? context.textTertiary : color,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (!item.isRead)
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          item.alert?.event ?? 'System Update',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: item.isRead
                                ? FontWeight.w500
                                : FontWeight.w700,
                            color: context.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatTime(item.createdAt),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: context.textTertiary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.alert?.message ??
                        'You have a new system notification.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.textTertiary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            if (hasLocation)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: context.textTertiary.withOpacity(0.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Empty & Error States
// =============================================================================

/// Displayed when there are no notifications to show.
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.success.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.done_all_rounded,
              size: 40,
              color: AppColors.success.withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'All caught up',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: context.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'You have no new notifications.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Displayed when notification data fails to load, with a retry action.
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.alert.withOpacity(0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: AppColors.alert,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Connection Error',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: context.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Helpers
// =============================================================================

/// Returns the appropriate icon and color for a [NotificationItem] based on its
/// alert severity level.
(IconData, Color) _iconAndColor(NotificationItem item) {
  final severity = item.alert?.severity.toLowerCase() ?? 'info';
  return switch (severity) {
    'critical' || 'danger' => (Icons.error_rounded, AppColors.alert),
    'warning' => (Icons.warning_rounded, AppColors.warning),
    'success' || 'resolved' => (Icons.check_circle_rounded, AppColors.success),
    _ => (Icons.notifications_rounded, AppColors.info),
  };
}

/// Formats a [DateTime] as a relative time string (e.g., '5m', '3h', '2d').
String _formatTime(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return '${diff.inDays ~/ 7}w';
}
