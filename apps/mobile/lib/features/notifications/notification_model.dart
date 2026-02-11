/// Alert location data
class AlertLocation {
  final double latitude;
  final double longitude;

  const AlertLocation({required this.latitude, required this.longitude});

  factory AlertLocation.fromJson(Map<String, dynamic> json) {
    return AlertLocation(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
    );
  }
}

/// Alert data associated with a notification
class Alert {
  final String id;
  final String event;
  final String severity;
  final String source;
  final String message;
  final String status;
  final AlertLocation? location;
  final Map<String, dynamic>? metadata;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Alert({
    required this.id,
    required this.event,
    required this.severity,
    required this.source,
    required this.message,
    required this.status,
    this.location,
    this.metadata,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Alert.fromJson(Map<String, dynamic> json) {
    return Alert(
      id: json['id'] as String,
      event: json['event'] as String,
      severity: json['severity'] as String,
      source: json['source'] as String,
      message: json['message'] as String,
      status: json['status'] as String,
      location: json['location'] != null
          ? AlertLocation.fromJson(json['location'] as Map<String, dynamic>)
          : null,
      metadata: json['metadata'] as Map<String, dynamic>?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

/// Notification with associated alert
class NotificationItem {
  final String id;
  final String userId;
  final String alertId;
  final String channel;
  final String status;
  final bool isRead;
  final String? errorMessage;
  final DateTime? sentAt;
  final DateTime createdAt;
  final Alert? alert;

  const NotificationItem({
    required this.id,
    required this.userId,
    required this.alertId,
    required this.channel,
    required this.status,
    required this.isRead,
    this.errorMessage,
    this.sentAt,
    required this.createdAt,
    this.alert,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      alertId: json['alert_id'] as String,
      channel: json['channel'] as String,
      status: json['status'] as String,
      isRead: json['is_read'] as bool? ?? false,
      errorMessage: json['error_message'] as String?,
      sentAt: json['sent_at'] != null
          ? DateTime.parse(json['sent_at'] as String)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      alert: json['alert'] != null
          ? Alert.fromJson(json['alert'] as Map<String, dynamic>)
          : null,
    );
  }

  /// Create a copy with updated fields
  NotificationItem copyWith({bool? isRead}) {
    return NotificationItem(
      id: id,
      userId: userId,
      alertId: alertId,
      channel: channel,
      status: status,
      isRead: isRead ?? this.isRead,
      errorMessage: errorMessage,
      sentAt: sentAt,
      createdAt: createdAt,
      alert: alert,
    );
  }
}
