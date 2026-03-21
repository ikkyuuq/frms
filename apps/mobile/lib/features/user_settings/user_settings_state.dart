import 'package:flutter/foundation.dart';

/// User notification channel preferences.
/// Maps to server model.NotificationsChannels.
@immutable
class NotificationSettings {
  final bool pushEnabled;
  final bool emailEnabled;

  const NotificationSettings({
    // Default to push on / email off to match current product behavior and
    // avoid surprising existing users with new email traffic.
    this.pushEnabled = true,
    this.emailEnabled = false,
  });

  NotificationSettings copyWith({bool? pushEnabled, bool? emailEnabled}) {
    return NotificationSettings(
      pushEnabled: pushEnabled ?? this.pushEnabled,
      emailEnabled: emailEnabled ?? this.emailEnabled,
    );
  }

  Map<String, dynamic> toJson() {
    return {'push_enabled': pushEnabled, 'email_enabled': emailEnabled};
  }

  factory NotificationSettings.fromJson(Map<String, dynamic> json) {
    return NotificationSettings(
      pushEnabled: json['push_enabled'] as bool? ?? true,
      emailEnabled: json['email_enabled'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NotificationSettings &&
        other.pushEnabled == pushEnabled &&
        other.emailEnabled == emailEnabled;
  }

  @override
  int get hashCode => Object.hash(pushEnabled, emailEnabled);
}

/// Complete user settings state.
/// Maps to server model.NotificationPreference response shape:
/// {
///   "display_name": "...",
///   "notifications": { "push_enabled": ..., "email_enabled": ... },
///   "alert_severity": "info",
///   "notify_radius": 10.0
/// }
@immutable
class UserSettingsState {
  /// User's display name
  final String displayName;

  /// Backend user UUID
  final String userId;

  /// User's email address from the server settings response
  final String email;

  /// Whether the user's email is verified
  final bool emailVerified;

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
    this.userId = '',
    this.email = '',
    this.emailVerified = false,
    this.notifications = const NotificationSettings(),
    this.alertSeverity = 'info',
    this.notifyRadius = 10.0,
    this.error,
  });

  UserSettingsState copyWith({
    String? displayName,
    String? userId,
    String? email,
    bool? emailVerified,
    NotificationSettings? notifications,
    String? alertSeverity,
    double? notifyRadius,
    String? error,
    bool clearError = false,
  }) {
    return UserSettingsState(
      displayName: displayName ?? this.displayName,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      emailVerified: emailVerified ?? this.emailVerified,
      notifications: notifications ?? this.notifications,
      alertSeverity: alertSeverity ?? this.alertSeverity,
      notifyRadius: notifyRadius ?? this.notifyRadius,
      // clearError allows optimistic updates to reset stale failure banners.
      error: clearError ? null : (error ?? this.error),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'display_name': displayName,
      'user_id': userId,
      'email': email,
      'email_verified': emailVerified,
      'notifications': notifications.toJson(),
      'notify_radius': notifyRadius,
      'alert_severity': alertSeverity,
    };
  }

  factory UserSettingsState.fromJson(Map<String, dynamic> json) {
    return UserSettingsState(
      displayName: json['display_name'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      email: json['email'] as String? ?? '',
      emailVerified: json['email_verified'] as bool? ?? false,
      notifications: json['notifications'] != null
          ? NotificationSettings.fromJson(
              json['notifications'] as Map<String, dynamic>,
            )
          : const NotificationSettings(),
      notifyRadius: (json['notify_radius'] as num?)?.toDouble() ?? 10.0,
      // Keep permissive default for backward compatibility with older payloads
      // that may not include alert severity yet.
      alertSeverity: json['alert_severity'] as String? ?? 'info',
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserSettingsState &&
        other.displayName == displayName &&
        other.userId == userId &&
        other.email == email &&
        other.emailVerified == emailVerified &&
        other.notifications == notifications &&
        other.notifyRadius == notifyRadius &&
        other.alertSeverity == alertSeverity;
  }

  @override
  int get hashCode => Object.hash(
    displayName,
    userId,
    email,
    emailVerified,
    notifications,
    notifyRadius,
    alertSeverity,
  );
}
