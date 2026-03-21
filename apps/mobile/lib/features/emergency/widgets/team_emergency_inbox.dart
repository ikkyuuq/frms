import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/emergency/emergency_model.dart';
import 'package:fms/features/emergency/emergency.dart';
import 'package:fms/features/emergency/nearby_emergency_provider.dart';
import 'package:fms/features/emergency/widgets/admin_emergency_management_sheet.dart';
import 'package:fms/features/emergency/widgets/emergency_ui_helpers.dart';
import 'package:fms/features/emergency/widgets/team_assigned_emergency_sheet.dart';
import 'package:fms/presentation/widgets/app_card.dart';

/// Team Emergency Inbox Widget
///
/// Displays a list of emergencies assigned to the user's teams.
/// Only visible to authority users (responder or responder_admin).
/// Shows tabs to switch between active and resolved emergencies.
class TeamEmergencyInbox extends ConsumerStatefulWidget {
  const TeamEmergencyInbox({super.key});

  @override
  ConsumerState<TeamEmergencyInbox> createState() => _TeamEmergencyInboxState();
}

class _TeamEmergencyInboxState extends ConsumerState<TeamEmergencyInbox>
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
    final backendUser = ref.watch(currentBackendUserProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    // Only show for authority users
    if (backendUser == null || !backendUser.isAuthority) {
      // Hide entire widget for regular users to avoid empty/irrelevant dashboard chrome.
      return const SizedBox.shrink();
    }

    final teamEmergenciesAsync = ref.watch(teamEmergencyInboxProvider);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with title and badge
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.emergency_rounded,
                  color: scheme.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Team Inbox',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: isDark ? scheme.onSurface : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Emergency assignments for your teams',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              // Role badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: backendUser.isAdmin
                      ? Colors.orange.withValues(alpha: 0.15)
                      : Colors.blue.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  backendUser.isAdmin ? 'ADMIN' : 'MEMBER',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: backendUser.isAdmin ? Colors.orange : Colors.blue,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Tab bar
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              labelColor: scheme.onPrimary,
              unselectedLabelColor: scheme.onSurface.withValues(alpha: 0.6),
              labelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              unselectedLabelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              tabs: const [
                Tab(text: 'Active'),
                Tab(text: 'Resolved'),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Tab content
          SizedBox(
            // Fixed viewport keeps inbox compact inside the home screen card layout.
            height: 280,
            child: teamEmergenciesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _buildErrorState(error),
              data: (emergencies) {
                // Filter emergencies based on active tab
                final activeEmergencies = emergencies
                    .where(
                      (e) =>
                          !e.isTerminal && e.status != EmergencyStatus.resolved,
                    )
                    .toList();

                final resolvedEmergencies = emergencies
                    .where(
                      (e) =>
                          e.isTerminal || e.status == EmergencyStatus.resolved,
                    )
                    .toList();

                return TabBarView(
                  controller: _tabController,
                  children: [
                    _buildEmergencyList(
                      activeEmergencies,
                      isEmptyMessage:
                          'No active emergencies assigned to your teams',
                    ),
                    _buildEmergencyList(
                      resolvedEmergencies,
                      isEmptyMessage: 'No resolved emergencies',
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(Object error) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 48,
            color: Colors.red.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 12),
          Text(
            'Failed to load team emergencies',
            style: TextStyle(color: Colors.red.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () {
              ref.invalidate(teamEmergencyInboxProvider);
            },
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmergencyList(
    List<Emergency> emergencies, {
    required String isEmptyMessage,
  }) {
    if (emergencies.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inbox_outlined,
              size: 48,
              color: Colors.grey.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 12),
            Text(
              isEmptyMessage,
              style: TextStyle(
                color: Colors.grey.withValues(alpha: 0.6),
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 4),
      itemCount: emergencies.length,
      itemBuilder: (context, index) {
        final emergency = emergencies[index];
        return _EmergencyListItem(
          emergency: emergency,
          onTap: () => _showEmergencyDetail(context, ref, emergency),
        );
      },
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
}

class _EmergencyListItem extends StatelessWidget {
  final Emergency emergency;
  final VoidCallback onTap;

  const _EmergencyListItem({required this.emergency, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    final statusColor = emergencyStatusColor(emergency.status);
    final timeAgo = formatTimeAgo(emergency.createdAt);
    final assignedTeam = emergency.teamAssignments.isNotEmpty
        ? emergency.teamAssignments
              .map((ta) => ta.teamName)
              .where((n) => n.isNotEmpty)
              .join(', ')
        : null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: isDark
                ? scheme.surfaceContainerHighest.withValues(alpha: 0.5)
                : Colors.grey.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: statusColor.withValues(alpha: 0.2),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              // Status indicator
              Container(
                width: 4,
                height: 48,
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),

              // Icon
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  emergencyTypeIcon(emergency.emergencyType),
                  color: statusColor,
                  size: 20,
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
                        Expanded(
                          child: Text(
                            emergency.emergencyType.displayLabel,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: isDark ? scheme.onSurface : Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            emergency.status.displayLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${emergency.numberOfPeople} people • $timeAgo',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                    if (assignedTeam != null && assignedTeam.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Team: $assignedTeam',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
        ),
      ),
    );
  }
}
