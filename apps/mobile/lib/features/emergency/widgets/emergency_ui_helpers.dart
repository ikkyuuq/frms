import 'package:flutter/material.dart';
import 'package:fms/features/emergency/emergency_model.dart';

/// Shared emergency UI helpers.
///
/// Consolidates duplicated color/icon/time formatting functions
/// previously scattered across emergency sheet widgets.

/// Maps [EmergencyStatus] to a display color.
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
    case EmergencyStatus.resolved:
      return const Color(0xFF1B5E20); // Dark Green
    case EmergencyStatus.expired:
    case EmergencyStatus.cancelled:
      return const Color(0xFF9E9E9E); // Grey
  }
}

/// Maps [EmergencyPriority] to a display color.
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

/// Maps [EmergencyType] to an [IconData] for display.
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

/// Returns a human-readable relative time string (e.g. "5m ago", "Yesterday").
String formatTimeAgo(DateTime dateTime) {
  final diff = DateTime.now().difference(dateTime);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  return '${diff.inDays}d ago';
}
