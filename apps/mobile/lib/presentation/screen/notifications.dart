import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fms/core/router/router_provider.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/emergency/emergency.dart';
import 'package:fms/features/emergency/nearby_emergency_provider.dart';
import 'package:fms/features/emergency/widgets/emergency_ui_helpers.dart';
import 'package:fms/features/mapview/map_focus_provider.dart';
import 'package:fms/features/notifications/notifications.dart';
import 'package:go_router/go_router.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: RefreshIndicator(
        color: scheme.primary,
        backgroundColor: scheme.surfaceContainerHighest,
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
            _buildModernAppBar(context, ref, scheme, isDark),
            _buildPriorityTasksSection(context, ref, scheme),
            _buildNotificationsHeader(context, scheme),
            _buildNotificationsList(context, ref, scheme),
            const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
          ],
        ),
      ),
    );
  }

  SliverAppBar _buildModernAppBar(
    BuildContext context,
    WidgetRef ref,
    ColorScheme scheme,
    bool isDark,
  ) {
    return SliverAppBar(
      expandedHeight: 140,
      pinned: true,
      stretch: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: false,
      flexibleSpace: ClipRRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: FlexibleSpaceBar(
            titlePadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 16,
            ),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Inbox',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
            background: Container(
              color: scheme.surface.withValues(alpha: 0.7),
              padding: const EdgeInsets.only(top: 48, left: 16, right: 16),
              alignment: Alignment.topLeft,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => context.go(AppRoutes.home),
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerHighest,
                      padding: const EdgeInsets.all(12),
                    ),
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: scheme.onSurface,
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      ref.read(notificationProvider.notifier).markAllAsRead();
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.primaryContainer,
                      padding: const EdgeInsets.all(12),
                    ),
                    icon: Icon(
                      Icons.done_all_rounded,
                      color: scheme.onPrimaryContainer,
                    ),
                    tooltip: 'Mark all as read',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPriorityTasksSection(
    BuildContext context,
    WidgetRef ref,
    ColorScheme scheme,
  ) {
    final emergenciesAsync = ref.watch(teamEmergencyInboxProvider);
    final backendUser = ref.watch(currentBackendUserProvider);
    final isAdmin = backendUser?.isAdmin ?? false;

    return emergenciesAsync.when(
      data: (emergencies) {
        final active = emergencies.where((e) {
          if (e.isTerminal || e.status == EmergencyStatus.resolved) {
            return false;
          }
          if (!isAdmin && e.assignedToTeam == null) {
            return false;
          }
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
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.redAccent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Action Required',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 220,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: active.length,
                  itemBuilder: (ctx, i) =>
                      _EmergencyModernCard(emergency: active[i]),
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

  Widget _buildNotificationsHeader(BuildContext context, ColorScheme scheme) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 8),
        child: Text(
          'Recent Updates',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationsList(
    BuildContext context,
    WidgetRef ref,
    ColorScheme scheme,
  ) {
    final notificationState = ref.watch(notificationProvider);

    return notificationState.when(
      loading: () => const SliverFillRemaining(
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => SliverFillRemaining(
        child: _ErrorState(
          message: error.toString(),
          onRetry: () => ref.read(notificationProvider.notifier).refresh(),
        ),
      ),
      data: (state) {
        final notifications = state.notifications;

        if (notifications.isEmpty) {
          return const SliverFillRemaining(
            hasScrollBody: false,
            child: _EmptyState(
              icon: Icons.done_all_rounded,
              title: 'All caught up',
              subtitle: 'You have no new notifications.',
            ),
          );
        }

        return SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) =>
                _NotificationModernTile(item: notifications[index]),
            childCount: notifications.length,
          ),
        );
      },
    );
  }
}

// --- Modern Emergency Task Card ---
class _EmergencyModernCard extends ConsumerWidget {
  final Emergency emergency;

  const _EmergencyModernCard({required this.emergency});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final statusColor = emergencyStatusColor(emergency.status);
    final timeAgo = formatTimeAgo(emergency.createdAt);
    final assignedTeam =
        emergency.assignedToTeamName ?? emergency.assignedToTeam;

    return GestureDetector(
      onTap: () {
        // Navigate to map and focus on the emergency location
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
        width: 300,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [statusColor, statusColor.withValues(alpha: 0.7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: statusColor.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    emergencyTypeIcon(emergency.emergencyType),
                    color: Colors.white,
                    size: 28,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    emergency.status.displayLabel.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              emergency.emergencyType.displayLabel,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: Colors.white,
                letterSpacing: -0.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.people_alt_rounded,
                  color: Colors.white70,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${emergency.numberOfPeople} people • $timeAgo',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (assignedTeam != null && assignedTeam.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.shield_rounded,
                    color: Colors.white70,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      assignedTeam,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.8),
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

// --- Compact Notification Tile ---
class _NotificationModernTile extends ConsumerWidget {
  final NotificationItem item;

  const _NotificationModernTile({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, color) = _getIconAndColor(scheme);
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
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: item.isRead
              ? Colors.transparent
              : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            // Severity dot + icon
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: item.isRead ? 0.08 : 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                color: item.isRead
                    ? scheme.onSurfaceVariant.withValues(alpha: 0.5)
                    : color,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title row: title + time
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
                          _getTitle(),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: item.isRead
                                ? FontWeight.w500
                                : FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _formatTime(item.createdAt),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  // Body — single line
                  Text(
                    _getBody(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            // Trailing: map chevron if has location
            if (hasLocation)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                ),
              ),
          ],
        ),
      ),
    );
  }

  (IconData, Color) _getIconAndColor(ColorScheme scheme) {
    final severity = item.alert?.severity.toLowerCase() ?? 'info';
    return switch (severity) {
      'critical' || 'danger' => (Icons.error_rounded, const Color(0xFFFF5252)),
      'warning' => (Icons.warning_rounded, const Color(0xFFFFB74D)),
      'success' ||
      'resolved' => (Icons.check_circle_rounded, const Color(0xFF69F0AE)),
      _ => (Icons.notifications_rounded, scheme.primary),
    };
  }

  String _getTitle() {
    final alert = item.alert;
    if (alert != null) return alert.event;
    return 'System Update';
  }

  String _getBody() {
    final alert = item.alert;
    if (alert != null) return alert.message;
    return 'You have a new system notification.';
  }

  String _formatTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${diff.inDays ~/ 7}w';
  }
}

// --- Empty State ---
class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 48,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

// --- Error State ---
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: scheme.onErrorContainer,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Connection Error',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(
                'Try Again',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
