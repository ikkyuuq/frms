/// An authority is an organization that manages [Team]s and responds to emergencies.
///
/// Each authority has a geographic center and response radius defining its
/// operational area. Responder admins manage teams within their authority.
///
/// Fields map 1:1 to the server `authorities` table schema.
class Authority {
  final String id;
  final String name;
  final String? description;
  final String? contactEmail;
  final String? contactPhone;
  final double? centerLatitude;
  final double? centerLongitude;
  final double responseRadiusKm;
  final bool isActive;
  final String? adminUserId;
  final int? teamCount;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Authority({
    required this.id,
    required this.name,
    this.description,
    this.contactEmail,
    this.contactPhone,
    this.centerLatitude,
    this.centerLongitude,
    this.responseRadiusKm = 10.0,
    required this.isActive,
    this.adminUserId,
    this.teamCount,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Authority.fromJson(Map<String, dynamic> json) {
    return Authority(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      contactEmail: json['contact_email'] as String?,
      contactPhone: json['contact_phone'] as String?,
      centerLatitude: json['center_latitude'] != null
          ? (json['center_latitude'] as num).toDouble()
          : null,
      centerLongitude: json['center_longitude'] != null
          ? (json['center_longitude'] as num).toDouble()
          : null,
      responseRadiusKm:
          (json['response_radius_km'] as num?)?.toDouble() ?? 10.0,
      isActive: json['is_active'] as bool? ?? true,
      adminUserId: json['admin_user_id'] as String?,
      teamCount: json['team_count'] as int?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'contact_email': contactEmail,
      'contact_phone': contactPhone,
      'center_latitude': centerLatitude,
      'center_longitude': centerLongitude,
      'response_radius_km': responseRadiusKm,
      'is_active': isActive,
      'admin_user_id': adminUserId,
      'team_count': teamCount,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}
