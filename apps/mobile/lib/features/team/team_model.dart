/// A response team within an [Authority].
///
/// Each team has a list of [TeamMember]s with roles (lead or member).
/// The current user's role is populated when fetched via `/teams/mine`.
class Team {
  final String id;
  final String? authorityId;
  final String name;
  final String? description;
  final String? contactEmail;
  final String? contactPhone;
  final bool isActive;
  final int memberCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Current user's role in this team (if fetched via /teams/mine)
  final TeamMemberRole? myRole;

  const Team({
    required this.id,
    this.authorityId,
    required this.name,
    this.description,
    this.contactEmail,
    this.contactPhone,
    required this.isActive,
    this.memberCount = 0,
    required this.createdAt,
    required this.updatedAt,
    this.myRole,
  });

  factory Team.fromJson(Map<String, dynamic> json) {
    return Team(
      id: json['id'] as String,
      authorityId: json['authority_id'] as String?,
      name: json['name'] as String,
      description: json['description'] as String?,
      contactEmail: json['contact_email'] as String?,
      contactPhone: json['contact_phone'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      memberCount: json['member_count'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      myRole: json['my_role'] != null
          ? TeamMemberRole.fromString(json['my_role'] as String)
          : null,
    );
  }

  /// Whether the current user is a lead in this team
  bool get isLead => myRole == TeamMemberRole.lead;

  /// Whether the current user is a member (non-lead) in this team
  bool get isMember => myRole == TeamMemberRole.member;
}

/// Team member roles
enum TeamMemberRole {
  member, // Can view emergencies assigned to team
  lead; // Can resolve emergencies assigned to team

  static TeamMemberRole fromString(String value) {
    switch (value) {
      case 'lead':
        return TeamMemberRole.lead;
      case 'member':
      default:
        return TeamMemberRole.member;
    }
  }

  String toJson() => name;
}

/// A member of a [Team] with their assigned role and join date.
class TeamMember {
  final String id;
  final String teamId;
  final String userId;
  final TeamMemberRole role;
  final bool isActive;
  final DateTime joinedAt;

  const TeamMember({
    required this.id,
    required this.teamId,
    required this.userId,
    required this.role,
    required this.isActive,
    required this.joinedAt,
  });

  factory TeamMember.fromJson(Map<String, dynamic> json) {
    return TeamMember(
      id: json['id'] as String,
      teamId: json['team_id'] as String,
      userId: json['user_id'] as String,
      role: TeamMemberRole.fromString(json['role'] as String? ?? 'member'),
      isActive: json['is_active'] as bool? ?? true,
      joinedAt: DateTime.parse(json['joined_at'] as String),
    );
  }
}
