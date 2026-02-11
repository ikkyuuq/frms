import 'package:flutter/material.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/emergency/emergecy_model.dart';
import 'package:fms/features/emergency/widgets/modern_sheet_components.dart';

/// Bottom sheet displayed when a user taps a nearby emergency annotation on the map.
///
/// Shows:
/// - Emergency type + status badge
/// - Number of people involved
/// - Message from the requester
/// - Time since request
/// - Distance (if available)
///
/// For pending emergencies, normal users see this as community awareness —
/// they can go help before authority arrives.
class NearbyEmergencySheet extends StatelessWidget {
  const NearbyEmergencySheet({super.key, required this.emergency});

  final Emergency emergency;

  @override
  Widget build(BuildContext context) {
    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          // Header with warning icon and status
          _buildHeader(context),
          const SizedBox(height: 24),
          // Emergency details
          _buildDetailsCard(context),
          const SizedBox(height: 16),
          // Message from requester
          if (emergency.message.isNotEmpty) ...[
            _buildMessageCard(context),
            const SizedBox(height: 16),
          ],
          // Time info
          _buildTimeInfo(context),
          const SizedBox(height: 24),
          // Safety notice
          _buildSafetyNotice(context),
          const SizedBox(height: 24),
          // Close button
          ModernActionButton(
            label: 'Close',
            onPressed: () => Navigator.pop(context),
            icon: Icons.close,
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final statusColor = _getStatusColor(emergency.status);
    final statusLabel = emergency.status.displayLabel;

    return Row(
      children: [
        // Warning icon
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.red.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.warning_amber_rounded,
            color: Colors.red,
            size: 32,
          ),
        ),
        const SizedBox(width: 16),
        // Title + status
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Emergency Request',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  statusLabel,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDetailsCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(
        children: [
          _detailRow(
            context,
            icon: Icons.category,
            label: 'Type',
            value: emergency.emergencyType.displayLabel,
          ),
          const SizedBox(height: 12),
          _detailRow(
            context,
            icon: Icons.people,
            label: 'People',
            value:
                '${emergency.numberOfPeople} ${emergency.numberOfPeople == 1 ? 'person' : 'people'}',
          ),
          const SizedBox(height: 12),
          _detailRow(
            context,
            icon: Icons.priority_high,
            label: 'Priority',
            value: emergency.priority.name.toUpperCase(),
            valueColor: _getPriorityColor(emergency.priority),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: context.textSecondary),
        const SizedBox(width: 10),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.textSecondary),
        ),
        const Spacer(),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Widget _buildMessageCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.message, size: 16, color: context.textSecondary),
              const SizedBox(width: 8),
              Text(
                'Message',
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: context.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            emergency.message,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  Widget _buildTimeInfo(BuildContext context) {
    final elapsed = DateTime.now().difference(emergency.createdAt);
    final timeAgo = _formatElapsed(elapsed);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          const Icon(Icons.access_time, size: 18, color: Colors.orange),
          const SizedBox(width: 10),
          Text(
            'Requested $timeAgo',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.orange[800],
              fontWeight: FontWeight.w500,
            ),
          ),
          if (emergency.status == EmergencyStatus.pending) ...[
            const Spacer(),
            Text(
              emergency.formattedRemainingTime,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSafetyNotice(BuildContext context) {
    final isPending = emergency.status == EmergencyStatus.pending;
    final message = isPending
        ? 'If you are nearby and can safely assist, approach with caution. Emergency responders have been notified.'
        : 'Emergency responders are handling this situation. Please keep the area clear.';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.scheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: context.scheme.primary.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isPending ? Icons.health_and_safety : Icons.info_outline,
            color: context.scheme.primary,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: context.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  String _formatElapsed(Duration elapsed) {
    if (elapsed.inMinutes < 1) return 'just now';
    if (elapsed.inMinutes < 60) return '${elapsed.inMinutes}m ago';
    if (elapsed.inHours < 24) return '${elapsed.inHours}h ago';
    return '${elapsed.inDays}d ago';
  }

  Color _getStatusColor(EmergencyStatus status) {
    switch (status) {
      case EmergencyStatus.pending:
        return Colors.orange;
      case EmergencyStatus.accepted:
      case EmergencyStatus.assigned:
        return Colors.blue;
      case EmergencyStatus.onScene:
        return Colors.green;
      case EmergencyStatus.resolved:
        return Colors.green;
      case EmergencyStatus.expired:
        return Colors.grey;
      case EmergencyStatus.cancelled:
        return Colors.grey;
    }
  }

  Color _getPriorityColor(EmergencyPriority priority) {
    switch (priority) {
      case EmergencyPriority.low:
        return Colors.green;
      case EmergencyPriority.medium:
        return Colors.orange;
      case EmergencyPriority.high:
        return Colors.deepOrange;
      case EmergencyPriority.critical:
        return Colors.red;
    }
  }
}
