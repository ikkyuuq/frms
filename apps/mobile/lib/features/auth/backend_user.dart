/// Backend user model representing the server-side user with role.
/// This is separate from Firebase Auth User — it stores the 4-tier RBAC role
/// and the server-generated UUID.
class BackendUser {
  final String id;
  final String firebaseUid;
  final String role;
  final String? email;
  final String? displayName;

  const BackendUser({
    required this.id,
    required this.firebaseUid,
    required this.role,
    this.email,
    this.displayName,
  });

  factory BackendUser.fromJson(Map<String, dynamic> json) {
    return BackendUser(
      id: json['id'] as String,
      firebaseUid: json['firebase_uid'] as String,
      // Backend defaults unknown/missing roles to user for least-privilege
      // behavior in client gating.
      role: json['role'] as String? ?? 'user',
      email: json['email'] as String?,
      displayName: json['display_name'] as String?,
    );
  }

  /// Whether the user has any authority role (responder, responder_admin, admin).
  bool get isAuthority =>
      role == 'responder' || role == 'responder_admin' || role == 'admin';

  /// Whether the user is a normal user (no authority role).
  bool get isNormalUser => role == 'user';

  /// Whether the user is a responder admin or admin.
  bool get isAdmin => role == 'responder_admin' || role == 'admin';
}
