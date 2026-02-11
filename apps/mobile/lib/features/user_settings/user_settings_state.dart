import 'package:flutter/foundation.dart';

/// User notification channel preferences.
/// Maps to server model.NotificationsChannels.
@immutable
class NotificationSettings {
  final bool pushEnabled;
  final bool emailEnabled;
  final bool smsEnabled;

  const NotificationSettings({
    this.pushEnabled = true,
    this.emailEnabled = false,
    this.smsEnabled = false,
  });

  NotificationSettings copyWith({
    bool? pushEnabled,
    bool? emailEnabled,
    bool? smsEnabled,
  }) {
    return NotificationSettings(
      pushEnabled: pushEnabled ?? this.pushEnabled,
      emailEnabled: emailEnabled ?? this.emailEnabled,
      smsEnabled: smsEnabled ?? this.smsEnabled,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'push_enabled': pushEnabled,
      'email_enabled': emailEnabled,
      'sms_enabled': smsEnabled,
    };
  }

  factory NotificationSettings.fromJson(Map<String, dynamic> json) {
    return NotificationSettings(
      pushEnabled: json['push_enabled'] as bool? ?? true,
      emailEnabled: json['email_enabled'] as bool? ?? false,
      smsEnabled: json['sms_enabled'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NotificationSettings &&
        other.pushEnabled == pushEnabled &&
        other.emailEnabled == emailEnabled &&
        other.smsEnabled == smsEnabled;
  }

  @override
  int get hashCode => Object.hash(pushEnabled, emailEnabled, smsEnabled);
}

/// Complete user settings state.
/// Maps to server model.NotificationPreference response shape:
/// {
///   "display_name": "...",
///   "notifications": { "push_enabled": ..., "email_enabled": ..., "sms_enabled": ... },
///   "alert_severity": "info",
///   "notify_radius": 10.0
/// }
@immutable
class UserSettingsState {
  /// User's display name
  final String displayName;

  /// User's email address (from Firebase, not stored in preferences)
  final String email;

  /// Notification channel preferences
  final NotificationSettings notifications;

  /// Alert severity threshold
  final String alertSeverity;

  /// Radius for location-based notifications (in km)
  final double notifyRadius;

  /// Minimum notify radius
  static const double minNotifyRadius = 1.0;

  /// Maximum notify radius
  static const double maxNotifyRadius = 100.0;

  /// Error message if save failed
  final String? error;

  const UserSettingsState({
    this.displayName = '',
    this.email = '',
    this.notifications = const NotificationSettings(),
    this.alertSeverity = 'info',
    this.notifyRadius = 10.0,
    this.error,
  });

  UserSettingsState copyWith({
    String? displayName,
    String? email,
    NotificationSettings? notifications,
    String? alertSeverity,
    double? notifyRadius,
    String? error,
    bool clearError = false,
  }) {
    return UserSettingsState(
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      notifications: notifications ?? this.notifications,
      alertSeverity: alertSeverity ?? this.alertSeverity,
      notifyRadius: notifyRadius ?? this.notifyRadius,
      error: clearError ? null : (error ?? this.error),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'display_name': displayName,
      'notifications': notifications.toJson(),
      'notify_radius': notifyRadius,
      'alert_severity': alertSeverity,
    };
  }

  factory UserSettingsState.fromJson(Map<String, dynamic> json) {
    return UserSettingsState(
      displayName: json['display_name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      notifications: json['notifications'] != null
          ? NotificationSettings.fromJson(
              json['notifications'] as Map<String, dynamic>,
            )
          : const NotificationSettings(),
      notifyRadius: (json['notify_radius'] as num?)?.toDouble() ?? 10.0,
      alertSeverity: json['alert_severity'] as String? ?? 'info',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserSettingsState &&
        other.displayName == displayName &&
        other.notifications == notifications &&
        other.notifyRadius == notifyRadius &&
        other.alertSeverity == alertSeverity;
  }

  @override
  int get hashCode =>
      Object.hash(displayName, notifications, notifyRadius, alertSeverity);
}
