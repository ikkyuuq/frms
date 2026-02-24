import 'package:flutter/material.dart';
import 'package:fms/features/emergency/emergecy_model.dart';

// =============================================================================
// Shared emergency UI helpers.
//
// Consolidates duplicated _getStatusColor, _getEmergencyIcon,
// _getPriorityColor, and _formatTimeAgo from:
//   - admin_emergency_management_sheet.dart
//   - nearby_emergency_sheet.dart
//   - team_emergency_inbox.dart
//   - notifications.dart
// =============================================================================

/// Status → Color mapping used across all emergency UI.
Color emergencyStatusColor(EmergencyStatus status) {
  switch (status) {
    case EmergencyStatus.pending:
      return const Color(0xFFFF9800); // Orange
    case EmergencyStatus.accepted:
      return const Color(0xFF2196F3); // Blue
    case EmergencyStatus.assigned:
      return const Color(0xFF9C27B0); // Purple
    case EmergencyStatus.dispatched:
      return const Color(0xFF7B1FA2); // Deep Purple
    case EmergencyStatus.onScene:
      return const Color(0xFF00C853); // Green
    case EmergencyStatus.resolved:
      return const Color(0xFF1B5E20); // Dark Green
    case EmergencyStatus.expired:
    case EmergencyStatus.cancelled:
      return const Color(0xFF9E9E9E); // Grey
  }
}

/// Priority → Color mapping.
Color emergencyPriorityColor(EmergencyPriority priority) {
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

/// Emergency type → Icon mapping.
IconData emergencyTypeIcon(EmergencyType type) {
  switch (type) {
    case EmergencyType.activeFlood:
      return Icons.water_drop_rounded;
    case EmergencyType.normalTrapped:
      return Icons.warning_rounded;
    case EmergencyType.medicalSupport:
      return Icons.medical_services_rounded;
    case EmergencyType.evacuation:
      return Icons.directions_run_rounded;
    case EmergencyType.others:
      return Icons.emergency_rounded;
  }
}

/// Human-readable relative time string.
String formatTimeAgo(DateTime dateTime) {
  final diff = DateTime.now().difference(dateTime);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  return '${diff.inDays}d ago';
}
