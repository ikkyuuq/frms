import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/navigation/navigation.dart';
import 'package:fms/core/router/router_provider.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/emergency/emergency.dart';
import 'package:fms/features/emergency/nearby_emergency_provider.dart';
import 'package:fms/features/emergency/widgets/admin_emergency_management_sheet.dart';
import 'package:fms/features/emergency/widgets/team_assigned_emergency_sheet.dart';
import 'package:fms/features/mapview/map_focus_provider.dart';
import 'package:fms/features/notifications/notifications.dart';
import 'package:fms/presentation/widgets/app_card.dart';
import 'package:go_router/go_router.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final backendUser = ref.watch(currentBackendUserProvider);

    // Check if user is authority (member_authority or admin_authority)
    final isAuthority = backendUser?.isAuthority ?? false;

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            // App Bar
            SliverAppBar(
              floating: true,
              pinned: true,
              backgroundColor: isDark ? scheme.surface : Colors.white,
              surfaceTintColor: Colors.transparent,
              title: Row(
                children: [
                  IconButton(
                    onPressed: () => context.go(AppRoutes.home),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isAuthority ? 'Inbox' : 'Notifications',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? scheme.onSurface : Colors.black87,
                    ),
                  ),
                ],
              ),
              actions: [
                // Only show "Mark all read" in notifications tab
                if (!isAuthority || _tabController.index == 0)
                  TextButton(
                    onPressed: () {
                      ref.read(notificationProvider.notifier).markAllAsRead();
                    },
                    child: Text(
                      'Mark all read',
                      style: TextStyle(color: scheme.primary),
                    ),
                  ),
              ],
              bottom: isAuthority
                  ? PreferredSize(
                      preferredSize: const Size.fromHeight(48),
                      child: Container(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: TabBar(
                          controller: _tabController,
                          indicator: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          labelColor: scheme.onPrimary,
                          unselectedLabelColor: scheme.onSurface.withValues(
                            alpha: 0.6,
                          ),
                          labelStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          unselectedLabelStyle: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          tabs: const [
                            Tab(
                              icon: Icon(
                                Icons.notifications_outlined,
                                size: 18,
                              ),
                              text: 'Notifications',
                              iconMargin: EdgeInsets.only(bottom: 2),
                            ),
                            Tab(
                              icon: Icon(Icons.emergency_outlined, size: 18),
                              text: 'Emergency Tasks',
                              iconMargin: EdgeInsets.only(bottom: 2),
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
            ),
          ];
        },
        body: isAuthority
            ? TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Notifications
                  _buildNotificationsTab(ref),
                  // Tab 2: Emergency Tasks
                  _buildEmergencyTasksTab(ref, scheme),
                ],
              )
            : _buildNotificationsTab(ref),
      ),
    );
  }

  Widget _buildNotificationsTab(WidgetRef ref) {
    final notificationState = ref.watch(notificationProvider);

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(notificationProvider.notifier).refresh();
      },
      child: notificationState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: error.toString(),
          onRetry: () => ref.read(notificationProvider.notifier).refresh(),
        ),
        data: (state) {
          final notifications = state.notifications;

          if (notifications.isEmpty) {
            return const _EmptyState(
              icon: Icons.notifications_off_outlined,
              title: 'No notifications',
              subtitle: 'You\'re all caught up!',
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: notifications.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _NotificationCard(
                item: notifications[index],
                onTap: () =>
                    _handleNotificationTap(context, ref, notifications[index]),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmergencyTasksTab(WidgetRef ref, ColorScheme scheme) {
    final backendUser = ref.watch(currentBackendUserProvider);
    final isAdmin = backendUser?.isAdmin ?? false;
    final teamEmergenciesAsync = ref.watch(teamEmergencyInboxProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(teamEmergencyInboxProvider);
      },
      child: teamEmergenciesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ErrorState(
          message: error.toString(),
          onRetry: () => ref.invalidate(teamEmergencyInboxProvider),
        ),
        data: (emergencies) {
          // Filter emergencies based on user role
          List<Emergency> activeEmergencies;

          if (isAdmin) {
            // Admin authority: show all active emergencies they can manage
            // (pending, accepted, assigned, dispatched - not terminal)
            activeEmergencies = emergencies
                .where(
                  (e) => !e.isTerminal && e.status != EmergencyStatus.resolved,
                )
                .toList();
          } else {
            // Team member: show only emergencies assigned to their teams
            activeEmergencies = emergencies
                .where(
                  (e) =>
                      !e.isTerminal &&
                      e.status != EmergencyStatus.resolved &&
                      e.acceptedByTeam != null,
                )
                .toList();
          }

          if (activeEmergencies.isEmpty) {
            return _EmptyState(
              icon: Icons.inbox_outlined,
              title: 'No emergency tasks',
              subtitle: isAdmin
                  ? 'No pending or active emergencies in your area'
                  : 'No emergencies currently assigned to your teams',
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: activeEmergencies.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _EmergencyTaskCard(
                emergency: activeEmergencies[index],
                onTap: () => _showEmergencyDetail(
                  context,
                  ref,
                  activeEmergencies[index],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showEmergencyDetail(
    BuildContext context,
    WidgetRef ref,
    Emergency emergency,
  ) {
    final backendUser = ref.read(currentBackendUserProvider);
    final isAdmin = backendUser?.isAdmin ?? false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        // Admin authority users get the full management sheet
        // Team members get the team detail sheet
        if (isAdmin) {
          return AdminEmergencyManagementSheet(emergency: emergency);
        } else {
          return TeamAssignedEmergencySheet(emergency: emergency);
        }
      },
    );
  }

  void _handleNotificationTap(
    BuildContext context,
    WidgetRef ref,
    NotificationItem notification,
  ) {
    // Mark as read
    if (!notification.isRead) {
      ref.read(notificationProvider.notifier).markAsRead(notification.id);
    }

    // If notification has alert with location, navigate to map
    final alert = notification.alert;
    if (alert?.location != null) {
      // Set the focus location for the map
      ref
          .read(mapFocusLocationProvider.notifier)
          .setLocation(
            MapFocusLocation(
              latitude: alert!.location!.latitude,
              longitude: alert.location!.longitude,
              label: alert.message,
            ),
          );

      // Navigate to mapview
      context.go(AppRoutes.mapview);
    }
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
          Icon(icon, size: 64, color: scheme.onSurface.withValues(alpha: 0.3)),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.4),
            ),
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
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 64,
              color: scheme.error.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 16),
            Text(
              'Failed to load',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Notification Card ---
class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item, required this.onTap});

  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    // Determine icon and color based on alert severity
    final (icon, color) = _getIconAndColor(scheme);

    return AppCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),

          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _getTitle(),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: item.isRead
                              ? FontWeight.w500
                              : FontWeight.bold,
                          color: isDark ? scheme.onSurface : Colors.black87,
                        ),
                      ),
                    ),
                    if (!item.isRead)
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _getBody(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      _formatTime(item.createdAt),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    if (item.alert?.location != null) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'View on map',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (IconData, Color) _getIconAndColor(ColorScheme scheme) {
    final severity = item.alert?.severity.toLowerCase() ?? 'info';
    return switch (severity) {
      'critical' || 'danger' => (Icons.error_rounded, Colors.red),
      'warning' => (Icons.warning_rounded, Colors.orange),
      'success' || 'resolved' => (Icons.check_circle_rounded, Colors.green),
      _ => (Icons.info_rounded, scheme.primary),
    };
  }

  String _getTitle() {
    final alert = item.alert;
    if (alert != null) {
      return alert.event;
    }
    return 'Notification';
  }

  String _getBody() {
    final alert = item.alert;
    if (alert != null) {
      return alert.message;
    }
    return 'You have a new notification';
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }
}

// --- Emergency Task Card ---
class _EmergencyTaskCard extends StatelessWidget {
  final Emergency emergency;
  final VoidCallback onTap;

  const _EmergencyTaskCard({required this.emergency, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    final statusColor = _getStatusColor(emergency.status);
    final timeAgo = _formatTimeAgo(emergency.createdAt);
    final assignedTeam =
        emergency.acceptedByTeamName ?? emergency.acceptedByTeam;

    return AppCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status indicator
          Container(
            width: 4,
            height: 60,
            decoration: BoxDecoration(
              color: statusColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 14),

          // Icon
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _getEmergencyIcon(emergency.emergencyType),
              color: statusColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),

          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        emergency.emergencyType.displayLabel,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isDark ? scheme.onSurface : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        emergency.status.displayLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${emergency.numberOfPeople} people • $timeAgo',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                if (assignedTeam != null && assignedTeam.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.people_outline,
                        size: 14,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          assignedTeam,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w500,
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

          // Arrow
          Icon(
            Icons.chevron_right,
            color: scheme.onSurface.withValues(alpha: 0.3),
            size: 20,
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(EmergencyStatus status) {
    switch (status) {
      case EmergencyStatus.pending:
        return Colors.orange;
      case EmergencyStatus.accepted:
        return Colors.blue;
      case EmergencyStatus.assigned:
        return Colors.purple;
      case EmergencyStatus.onScene:
        return Colors.green;
      case EmergencyStatus.resolved:
        return Colors.green.shade700;
      case EmergencyStatus.expired:
      case EmergencyStatus.cancelled:
        return Colors.grey;
    }
  }

  IconData _getEmergencyIcon(EmergencyType type) {
    switch (type) {
      case EmergencyType.activeFlood:
        return Icons.water_drop;
      case EmergencyType.normalTrapped:
        return Icons.block;
      case EmergencyType.medicalSupport:
        return Icons.local_hospital;
      case EmergencyType.evacuation:
        return Icons.directions_run;
      case EmergencyType.others:
        return Icons.warning;
    }
  }

  String _formatTimeAgo(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    return '${diff.inDays}d ago';
  }
}
