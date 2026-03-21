import 'package:fms/core/constants/constants.dart';

/// Emergency statuses matching server-side state machine.
/// Workflow after migration 004 (multi-team):
///   pending -> accepted -> assigned -> dispatched -> resolved
/// Valid transitions:
///   pending -> accepted, expired, cancelled
///   accepted -> assigned, cancelled
///   assigned -> dispatched, cancelled
///   dispatched -> resolved, cancelled
enum EmergencyStatus {
  pending,
  accepted,
  assigned,
  dispatched,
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
      case 'resolved':
        return EmergencyStatus.resolved;
      case 'expired':
        return EmergencyStatus.expired;
      case 'cancelled':
        return EmergencyStatus.cancelled;
      default:
        throw FormatException('Unknown emergency status: $value');
    }
  }

  /// Convert to server JSON string.
  String toJson() => name;

  /// Whether this is a terminal (final) state.
  bool get isTerminal =>
      this == EmergencyStatus.resolved ||
      this == EmergencyStatus.expired ||
      this == EmergencyStatus.cancelled;

  /// Whether help is actively dispatched.
  bool get isActive => this == EmergencyStatus.dispatched;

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

/// A team assignment for an emergency (from emergency_team_assignments table).
class TeamAssignment {
  final String id;
  final String emergencyId;
  final String teamId;
  final String teamName;
  final String status; // 'pending', 'accepted', 'rejected'
  final String? assignedBy;
  final DateTime assignedAt;
  final String? acceptedBy;
  final DateTime? acceptedAt;
  final DateTime? rejectedAt;
  final String? rejectionReason;

  const TeamAssignment({
    required this.id,
    required this.emergencyId,
    required this.teamId,
    this.teamName = '',
    required this.status,
    this.assignedBy,
    required this.assignedAt,
    this.acceptedBy,
    this.acceptedAt,
    this.rejectedAt,
    this.rejectionReason,
  });

  bool get isAccepted => status == 'accepted';
  bool get isRejected => status == 'rejected';
  bool get isPending => status == 'pending';

  factory TeamAssignment.fromJson(Map<String, dynamic> json) {
    return TeamAssignment(
      id: json['id'] as String? ?? '',
      emergencyId: json['emergency_id'] as String? ?? '',
      teamId: json['team_id'] as String? ?? '',
      teamName: json['team_name'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      assignedBy: json['assigned_by'] as String?,
      // Keep the model usable when historical payloads omit assigned_at.
      // We prefer "best effort" rendering over hard parse failures in inbox UI.
      assignedAt: _parseDateTime(json['assigned_at']) ?? DateTime.now(),
      acceptedBy: json['accepted_by'] as String?,
      acceptedAt: _parseDateTime(json['accepted_at']),
      rejectedAt: _parseDateTime(json['rejected_at']),
      rejectionReason: json['rejection_reason'] as String?,
    );
  }

  factory TeamAssignment.fromRtdb(Map<dynamic, dynamic> json) {
    final map = <String, dynamic>{
      for (final entry in json.entries) entry.key.toString(): entry.value,
    };
    return TeamAssignment.fromJson(map);
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}

/// Full emergency model matching the server schema after migration 004.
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

  // Acceptance (by responder admin)
  final String? acceptedByUser;
  final DateTime? acceptedAt;

  // Assignment tracking
  final String? assignedByUser;
  final DateTime? assignedAt;

  // Multi-team assignments
  final List<TeamAssignment> teamAssignments;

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
    this.assignedByUser,
    this.assignedAt,
    this.teamAssignments = const [],
    this.dispatchedAt,
    this.resolvedAt,
    this.resolutionNotes,
    required this.createdAt,
    required this.updatedAt,
    required this.expiresAt,
    this.events = const [],
  });

  /// Parse from API JSON response.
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
      authorityId: json['authority_id'] as String?,
      authorityName: json['authority_name'] as String?,
      acceptedByUser: json['accepted_by_user'] as String?,
      acceptedAt: _parseDateTime(json['accepted_at']),
      assignedByUser: json['assigned_by_user'] as String?,
      assignedAt: _parseDateTime(json['assigned_at']),
      teamAssignments: _parseTeamAssignments(json['team_assignments']),
      dispatchedAt: _parseDateTime(json['dispatched_at']),
      resolvedAt: _parseDateTime(json['resolved_at']),
      resolutionNotes: json['resolution_notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      expiresAt: DateTime.parse(json['expires_at'] as String),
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
    if (map['location'] is Map) {
      map['location'] = <String, dynamic>{
        for (final entry in (map['location'] as Map).entries)
          entry.key.toString(): entry.value,
      };
    }
    // Convert team_assignments from RTDB format
    if (map['team_assignments'] is List) {
      map['team_assignments'] = (map['team_assignments'] as List).map((item) {
        if (item is Map) {
          return <String, dynamic>{
            for (final entry in item.entries) entry.key.toString(): entry.value,
          };
        }
        return item;
      }).toList();
    }
    return Emergency.fromJson(map);
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  static List<TeamAssignment> _parseTeamAssignments(dynamic value) {
    if (value == null) return const [];
    if (value is List) {
      return value
          .map((item) {
            if (item is Map<String, dynamic>) {
              return TeamAssignment.fromJson(item);
            }
            if (item is Map) {
              return TeamAssignment.fromRtdb(item);
            }
            // Ignore malformed entries instead of failing the entire emergency;
            // server data can contain mixed RTDB/API shapes during migrations.
            return null;
          })
          .whereType<TeamAssignment>()
          .toList();
    }
    return const [];
  }

  /// Whether any team assignment is awaiting acceptance.
  bool get isAwaitingTeamAcceptance =>
      (status == EmergencyStatus.assigned ||
          status == EmergencyStatus.dispatched) &&
      teamAssignments.any((ta) => ta.isPending);

  /// Whether any team has rejected.
  bool get hasTeamRejection => teamAssignments.any((ta) => ta.isRejected);

  /// Whether any team has accepted.
  bool get hasTeamAccepted => teamAssignments.any((ta) => ta.isAccepted);

  /// Get team assignment for a specific team.
  TeamAssignment? getAssignmentForTeam(String teamId) {
    try {
      return teamAssignments.firstWhere((ta) => ta.teamId == teamId);
    } catch (_) {
      return null;
    }
  }

  /// Calculate remaining time before emergency expires.
  Duration get remainingTime {
    // Compare in UTC to avoid negative jumps when device timezone changes while
    // the countdown is visible.
    final expiresAtUtc = expiresAt.isUtc ? expiresAt : expiresAt.toUtc();
    final nowUtc = DateTime.now().toUtc();
    if (nowUtc.isAfter(expiresAtUtc)) return Duration.zero;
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

  /// Whether help is actively on the way.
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
