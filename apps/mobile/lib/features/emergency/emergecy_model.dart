import 'package:fms/core/constants/constants.dart';

/// Emergency statuses matching server-side state machine.
/// Workflow after migration 002:
///   pending -> accepted -> assigned -> dispatched -> on_scene -> resolved
/// Valid transitions:
///   pending -> accepted, expired, cancelled
///   accepted -> assigned, cancelled
///   assigned -> dispatched, cancelled
///   dispatched -> on_scene, cancelled
///   on_scene -> resolved, cancelled
enum EmergencyStatus {
  pending,
  accepted,
  assigned,
  dispatched,
  onScene,
  resolved,
  expired,
  cancelled;

  /// Parse from server JSON string.
  static EmergencyStatus fromString(String value) {
    switch (value) {
      case 'pending':
        return EmergencyStatus.pending;
      case 'accepted':
        return EmergencyStatus.accepted;
      case 'assigned':
        return EmergencyStatus.assigned;
      case 'dispatched':
        return EmergencyStatus.dispatched;
      case 'on_scene':
        return EmergencyStatus.onScene;
      case 'resolved':
        return EmergencyStatus.resolved;
      case 'expired':
        return EmergencyStatus.expired;
      case 'cancelled':
        return EmergencyStatus.cancelled;
      default:
        return EmergencyStatus.pending;
    }
  }

  /// Convert to server JSON string.
  String toJson() {
    switch (this) {
      case EmergencyStatus.onScene:
        return 'on_scene';
      default:
        return name;
    }
  }

  /// Whether this is a terminal (final) state.
  bool get isTerminal =>
      this == EmergencyStatus.resolved ||
      this == EmergencyStatus.expired ||
      this == EmergencyStatus.cancelled;

  /// Whether help is on scene (active response).
  bool get isActive =>
      this == EmergencyStatus.onScene || this == EmergencyStatus.dispatched;

  /// Human-readable display label.
  String get displayLabel {
    switch (this) {
      case EmergencyStatus.pending:
        return 'Pending';
      case EmergencyStatus.accepted:
        return 'Accepted';
      case EmergencyStatus.assigned:
        return 'Assigned';
      case EmergencyStatus.dispatched:
        return 'Dispatched';
      case EmergencyStatus.onScene:
        return 'On Scene';
      case EmergencyStatus.resolved:
        return 'Resolved';
      case EmergencyStatus.expired:
        return 'Expired';
      case EmergencyStatus.cancelled:
        return 'Cancelled';
    }
  }
}

/// Emergency priority levels.
enum EmergencyPriority {
  low,
  medium,
  high,
  critical;

  static EmergencyPriority fromString(String value) {
    switch (value) {
      case 'low':
        return EmergencyPriority.low;
      case 'medium':
        return EmergencyPriority.medium;
      case 'high':
        return EmergencyPriority.high;
      case 'critical':
        return EmergencyPriority.critical;
      default:
        return EmergencyPriority.medium;
    }
  }

  String toJson() => name;
}

/// Emergency type categories.
enum EmergencyType {
  activeFlood,
  normalTrapped,
  medicalSupport,
  evacuation,
  others;

  static EmergencyType fromString(String value) {
    switch (value) {
      case 'active_flood':
        return EmergencyType.activeFlood;
      case 'normal_trapped':
        return EmergencyType.normalTrapped;
      case 'medical_support':
        return EmergencyType.medicalSupport;
      case 'evacuation':
        return EmergencyType.evacuation;
      case 'others':
        return EmergencyType.others;
      default:
        return EmergencyType.others;
    }
  }

  String toJson() {
    switch (this) {
      case EmergencyType.activeFlood:
        return 'active_flood';
      case EmergencyType.normalTrapped:
        return 'normal_trapped';
      case EmergencyType.medicalSupport:
        return 'medical_support';
      case EmergencyType.evacuation:
        return 'evacuation';
      case EmergencyType.others:
        return 'others';
    }
  }

  String get displayLabel {
    switch (this) {
      case EmergencyType.activeFlood:
        return 'Active Flood';
      case EmergencyType.normalTrapped:
        return 'Trapped';
      case EmergencyType.medicalSupport:
        return 'Medical Support';
      case EmergencyType.evacuation:
        return 'Evacuation';
      case EmergencyType.others:
        return 'Other';
    }
  }
}

/// Immutable audit log entry for an emergency event.
class EmergencyEvent {
  final String id;
  final String emergencyId;
  final String? actorId;
  final String eventType;
  final String? oldStatus;
  final String? newStatus;
  final Map<String, dynamic>? metadata;
  final DateTime createdAt;

  const EmergencyEvent({
    required this.id,
    required this.emergencyId,
    this.actorId,
    required this.eventType,
    this.oldStatus,
    this.newStatus,
    this.metadata,
    required this.createdAt,
  });

  factory EmergencyEvent.fromJson(Map<String, dynamic> json) {
    return EmergencyEvent(
      id: json['id'] as String,
      emergencyId: json['emergency_id'] as String,
      actorId: json['actor_id'] as String?,
      eventType: json['event_type'] as String,
      oldStatus: json['old_status'] as String?,
      newStatus: json['new_status'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

/// Full emergency model matching the server schema after migration 002.
///
/// Key column renames from migration 002:
///   accepted_by_team  -> assigned_to_team   (admin assigns team)
///   assigned_to_user  -> team_accepted_by   (team lead accepts)
///
/// New columns from migration 002:
///   team_accepted_at, team_rejected_at, team_rejection_reason
class Emergency {
  final String id;
  final String requesterId;
  final String? requesterName;
  final String? requesterPhone;
  final String? requesterCountryCode;
  final String? alertId;
  final EmergencyType emergencyType;
  final EmergencyPriority priority;
  final int numberOfPeople;
  final Location? location;
  final String message;
  final EmergencyStatus status;

  // Authority Assignment
  final String? authorityId;
  final String? authorityName;

  // Acceptance (by authority admin)
  final String? acceptedByUser;
  final DateTime? acceptedAt;

  // Team Assignment (admin_authority assigns a team)
  // Migration 002: renamed from accepted_by_team -> assigned_to_team
  final String? assignedToTeam;
  final String? assignedToTeamName;

  // Assignment tracking
  final String? assignedByUser;
  final DateTime? assignedAt;

  // Team Acceptance/Rejection (team lead accepts/rejects the assignment)
  // Migration 002: renamed from assigned_to_user -> team_accepted_by
  // Migration 002: added team_accepted_at, team_rejected_at, team_rejection_reason
  final String? teamAcceptedBy;
  final DateTime? teamAcceptedAt;
  final DateTime? teamRejectedAt;
  final String? teamRejectionReason;

  // Dispatch and resolution
  final DateTime? dispatchedAt;
  final DateTime? resolvedAt;
  final String? resolutionNotes;

  // Timestamps
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime expiresAt;

  // Event log (populated on detail view)
  final List<EmergencyEvent> events;

  const Emergency({
    required this.id,
    required this.requesterId,
    this.requesterName,
    this.requesterPhone,
    this.requesterCountryCode,
    this.alertId,
    required this.emergencyType,
    required this.priority,
    required this.numberOfPeople,
    this.location,
    required this.message,
    required this.status,
    this.authorityId,
    this.authorityName,
    this.acceptedByUser,
    this.acceptedAt,
    this.assignedToTeam,
    this.assignedToTeamName,
    this.assignedByUser,
    this.assignedAt,
    this.teamAcceptedBy,
    this.teamAcceptedAt,
    this.teamRejectedAt,
    this.teamRejectionReason,
    this.dispatchedAt,
    this.resolvedAt,
    this.resolutionNotes,
    required this.createdAt,
    required this.updatedAt,
    required this.expiresAt,
    this.events = const [],
  });

  /// Parse from API JSON response (data field).
  /// JSON keys match the server model json tags after migration 002.
  factory Emergency.fromJson(Map<String, dynamic> json) {
    return Emergency(
      id: json['id'] as String,
      requesterId: json['requester_id'] as String,
      requesterName: json['requester_name'] as String?,
      requesterPhone: json['requester_phone'] as String?,
      requesterCountryCode: json['requester_country_code'] as String?,
      alertId: json['alert_id'] as String?,
      emergencyType: EmergencyType.fromString(
        json['type'] as String? ?? 'others',
      ),
      priority: EmergencyPriority.fromString(
        json['priority'] as String? ?? 'medium',
      ),
      numberOfPeople: json['number_of_people'] as int? ?? 1,
      location: json['location'] != null
          ? Location.fromApiJson(json['location'] as Map<String, dynamic>)
          : null,
      message: json['message'] as String? ?? '',
      status: EmergencyStatus.fromString(
        json['status'] as String? ?? 'pending',
      ),
      // Authority
      authorityId: json['authority_id'] as String?,
      authorityName: json['authority_name'] as String?,
      // Authority acceptance
      acceptedByUser: json['accepted_by_user'] as String?,
      acceptedAt: _parseDateTime(json['accepted_at']),
      // Team assignment (migration 002: assigned_to_team)
      assignedToTeam: json['assigned_to_team'] as String?,
      assignedToTeamName: json['assigned_to_team_name'] as String?,
      // Assignment tracking
      assignedByUser: json['assigned_by_user'] as String?,
      assignedAt: _parseDateTime(json['assigned_at']),
      // Team acceptance (migration 002: team_accepted_by, team_accepted_at, etc.)
      teamAcceptedBy: json['team_accepted_by'] as String?,
      teamAcceptedAt: _parseDateTime(json['team_accepted_at']),
      teamRejectedAt: _parseDateTime(json['team_rejected_at']),
      teamRejectionReason: json['team_rejection_reason'] as String?,
      // Dispatch and resolution
      dispatchedAt: _parseDateTime(json['dispatched_at']),
      resolvedAt: _parseDateTime(json['resolved_at']),
      resolutionNotes: json['resolution_notes'] as String?,
      // Timestamps
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      expiresAt: DateTime.parse(json['expires_at'] as String),
      // Events
      events:
          (json['events'] as List<dynamic>?)
              ?.map((e) => EmergencyEvent.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }

  /// Parse from Firebase RTDB (Map<dynamic, dynamic>).
  factory Emergency.fromRtdb(Map<dynamic, dynamic> json) {
    final map = <String, dynamic>{
      for (final entry in json.entries) entry.key.toString(): entry.value,
    };
    // Recursively convert nested maps
    if (map['location'] is Map) {
      map['location'] = <String, dynamic>{
        for (final entry in (map['location'] as Map).entries)
          entry.key.toString(): entry.value,
      };
    }
    return Emergency.fromJson(map);
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is String) return DateTime.parse(value);
    return null;
  }

  /// Whether the emergency is assigned to a team but not yet accepted by team lead.
  /// This is the state where a force dialog should be shown to team leads.
  bool get isAwaitingTeamAcceptance =>
      status == EmergencyStatus.assigned &&
      assignedToTeam != null &&
      teamAcceptedBy == null &&
      teamAcceptedAt == null;

  /// Whether the team lead has rejected this assignment.
  bool get isTeamRejected => teamRejectedAt != null;

  /// Whether the team lead has accepted this assignment (status transitions to dispatched).
  bool get isTeamAccepted => teamAcceptedAt != null && teamAcceptedBy != null;

  /// Calculate remaining time before emergency expires.
  /// Uses server-provided `expires_at` instead of client-side calculation.
  Duration get remainingTime {
    final expiresAtUtc = expiresAt.isUtc ? expiresAt : expiresAt.toUtc();
    final nowUtc = DateTime.now().toUtc();

    if (nowUtc.isAfter(expiresAtUtc)) {
      return Duration.zero;
    }
    return expiresAtUtc.difference(nowUtc);
  }

  /// Whether the emergency has expired.
  bool get isExpired {
    if (status == EmergencyStatus.expired) return true;
    if (status != EmergencyStatus.pending) return false;
    return remainingTime == Duration.zero;
  }

  /// Whether the emergency is in a terminal state.
  bool get isTerminal => status.isTerminal;

  /// Whether help is actively on the way or on scene.
  bool get isActive => status.isActive;

  /// Get progress value (0.0 to 1.0) for the countdown timer.
  double get progress {
    final createdAtUtc = createdAt.isUtc ? createdAt : createdAt.toUtc();
    final expiresAtUtc = expiresAt.isUtc ? expiresAt : expiresAt.toUtc();
    final totalDuration = expiresAtUtc.difference(createdAtUtc);
    if (totalDuration.inMilliseconds <= 0) return 1.0;

    final elapsed = DateTime.now().toUtc().difference(createdAtUtc);
    if (elapsed >= totalDuration) return 1.0;
    return elapsed.inMilliseconds / totalDuration.inMilliseconds;
  }

  /// Format remaining time as MM:SS.
  String get formattedRemainingTime {
    final remaining = remainingTime;
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}
