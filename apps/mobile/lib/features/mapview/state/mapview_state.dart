import 'package:flutter/material.dart';

/// Alert severity levels for device markers on the map.
///
/// Maps to visual colors: critical → red, danger → orange,
/// warning → amber, info → blue, none → grey/white.
enum MarkerAlertSeverity {
  none,
  info,
  warning,
  danger,
  critical;

  /// Get color for this alert severity
  Color getColor(Brightness brightness) {
    return switch (this) {
      MarkerAlertSeverity.critical => Colors.red,
      MarkerAlertSeverity.danger => Colors.orange,
      MarkerAlertSeverity.warning => Colors.amber,
      MarkerAlertSeverity.info => Colors.blue,
      MarkerAlertSeverity.none =>
        brightness == Brightness.dark ? Colors.white70 : Colors.grey.shade700,
    };
  }

  /// Parse from string
  static MarkerAlertSeverity fromString(String severity) {
    return switch (severity) {
      'critical' => MarkerAlertSeverity.critical,
      'danger' => MarkerAlertSeverity.danger,
      'warning' => MarkerAlertSeverity.warning,
      'info' => MarkerAlertSeverity.info,
      _ => MarkerAlertSeverity.none,
    };
  }
}
