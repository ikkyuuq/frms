import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/constants/constants.dart';
import 'package:fms/core/network/api_client.dart';
import 'package:fms/core/providers/providers.dart';
import 'package:fms/features/emergency/emergency.dart';

/// Payload for triggering a new emergency.
/// The server identifies the user from the auth token — no user_id in body.
class EmergencyPayload {
  EmergencyPayload({
    required this.type,
    required this.numberOfPeople,
    required this.message,
    required this.location,
  });

  final String? type;
  final int numberOfPeople;
  final String message;
  final Location location;

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      'number_of_people': numberOfPeople,
      'message': message,
      'location': location.toJson(),
    };
  }
}

class EmergencyRepository {
  EmergencyRepository({
    required ApiClient apiClient,
    required FirebaseDatabase database,
  }) : _apiClient = apiClient,
       _database = database;

  final ApiClient _apiClient;
  final FirebaseDatabase _database;

  DatabaseReference get _emergencyRef => _database.ref().child('emergencies');

  /// Trigger a new emergency.
  /// Server identifies user from auth context — no user_id in payload.
  Future<void> trigger(EmergencyPayload payload) async {
    await _apiClient.post('/api/v1/emergency/trigger', data: payload.toJson());
  }

  /// Get the authenticated user's active/recent emergency.
  /// NEW: GET /api/v1/emergency/mine (no firebase_uid in URL).
  Future<Emergency?> getMyEmergency() async {
    try {
      final response = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/emergency/mine',
      );
      if (response == null) return null;
      final data = response['data'] as Map<String, dynamic>?;
      if (data == null) return null;
      return Emergency.fromJson(data);
    } catch (e) {
      debugPrint('EmergencyRepository.getMyEmergency error: $e');
      // Fail soft here so app startup can continue even if this optional call
      // races with token refresh/network transitions.
      return null;
    }
  }

  /// Cancel the authenticated user's pending emergency.
  /// NEW: POST /api/v1/emergency/cancel (no firebase_uid in URL).
  Future<void> cancelEmergency() async {
    await _apiClient.post('/api/v1/emergency/cancel');
  }

  /// Get nearby emergencies (visible to all authenticated users).
  Future<List<Emergency>> getNearbyEmergencies() async {
    debugPrint('[API] getNearbyEmergencies called');
    final response = await _apiClient.get<Map<String, dynamic>>(
      '/api/v1/emergency',
    );
    final data = response['data'] as List<dynamic>?;
    debugPrint('[API] Response data count: ${data?.length}');
    if (data == null) return [];
    final emergencies = data
        .map((e) => Emergency.fromJson(e as Map<String, dynamic>))
        .toList();
    debugPrint('[API] Parsed ${emergencies.length} emergencies');
    return emergencies;
  }

  /// Get emergencies assigned to the current user's teams.
  /// For responder users, server filters to only return team-assigned emergencies.
  /// For responder_admin users, returns all emergencies they can see.
  Future<List<Emergency>> getMyTeamEmergencies() async {
    try {
      final response = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/emergency',
      );
      final data = response['data'] as List<dynamic>?;
      if (data == null) return [];

      // Server endpoint is shared; client-side filter keeps responder inbox focused
      // on actionable team-linked incidents.
      final emergencies = data
          .map((e) => Emergency.fromJson(e as Map<String, dynamic>))
          .where((e) => e.teamAssignments.isNotEmpty)
          .toList();

      return emergencies;
    } catch (e) {
      debugPrint('EmergencyRepository.getMyTeamEmergencies error: $e');
      return [];
    }
  }

  /// Get emergency detail with event log.
  Future<Emergency?> getEmergencyById(String emergencyId) async {
    try {
      final response = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/emergency/$emergencyId',
      );
      final data = response['data'] as Map<String, dynamic>?;
      if (data == null) return null;
      return Emergency.fromJson(data);
    } catch (e) {
      debugPrint('EmergencyRepository.getEmergencyById error: $e');
      return null;
    }
  }

  /// Resolve an emergency (team lead only).
  /// Requires the user to be a lead of the team assigned to the emergency.
  Future<void> resolveEmergency(String emergencyId, {String? notes}) async {
    try {
      await _apiClient.post(
        '/api/v1/emergency/$emergencyId/resolve',
        data: notes != null ? {'notes': notes} : null,
      );
    } catch (e) {
      debugPrint('EmergencyRepository.resolveEmergency error: $e');
      rethrow;
    }
  }

  /// Add a note to the emergency event log (authority+ only).
  Future<void> addNote(String emergencyId, String note) async {
    try {
      await _apiClient.post(
        '/api/v1/emergency/$emergencyId/notes',
        data: {'note': note},
      );
    } catch (e) {
      debugPrint('EmergencyRepository.addNote error: $e');
      rethrow;
    }
  }

  /// Accept an emergency as a team member (responder).
  Future<void> acceptEmergency(String emergencyId, {String? teamId}) async {
    try {
      await _apiClient.post(
        '/api/v1/emergency/$emergencyId/accept',
        data: teamId != null ? {'team_id': teamId} : null,
      );
    } catch (e) {
      debugPrint('EmergencyRepository.acceptEmergency error: $e');
      rethrow;
    }
  }

  /// Accept an emergency on behalf of authority (responder_admin only).
  Future<void> acceptEmergencyAsAuthority(
    String emergencyId,
    String authorityId,
  ) async {
    try {
      await _apiClient.post(
        '/api/v1/emergency/$emergencyId/accept',
        data: {'authority_id': authorityId},
      );
    } catch (e) {
      debugPrint('EmergencyRepository.acceptEmergencyAsAuthority error: $e');
      rethrow;
    }
  }

  /// Cancel authority acceptance and return emergency to pending (responder_admin only).
  Future<void> cancelAuthorityAcceptance(String emergencyId) async {
    try {
      await _apiClient.post('/api/v1/emergency/$emergencyId/cancel-acceptance');
    } catch (e) {
      debugPrint('EmergencyRepository.cancelAuthorityAcceptance error: $e');
      rethrow;
    }
  }

  /// Assign a team to an already accepted emergency (responder_admin only).
  Future<void> assignTeam(String emergencyId, String teamId) async {
    try {
      await _apiClient.post(
        '/api/v1/emergency/$emergencyId/assign',
        data: {'team_id': teamId},
      );
    } catch (e) {
      debugPrint('EmergencyRepository.assignTeam error: $e');
      rethrow;
    }
  }

  /// Accept an emergency assignment by a team lead.
  Future<void> acceptTeamAssignment(String emergencyId, String teamId) async {
    try {
      await _apiClient.post(
        '/api/v1/emergency/$emergencyId/team-accept',
        data: {'team_id': teamId},
      );
    } catch (e) {
      debugPrint('EmergencyRepository.acceptTeamAssignment error: $e');
      rethrow;
    }
  }

  /// Reject an emergency assignment by a team lead.
  Future<void> rejectTeamAssignment(
    String emergencyId,
    String teamId,
    String reason,
  ) async {
    try {
      await _apiClient.post(
        '/api/v1/emergency/$emergencyId/team-reject',
        data: {'team_id': teamId, 'reason': reason},
      );
    } catch (e) {
      debugPrint('EmergencyRepository.rejectTeamAssignment error: $e');
      rethrow;
    }
  }

  // Simplified workflow: pending -> accepted -> assigned -> dispatched -> resolved

  /// Update emergency status (authority+ only).
  Future<void> updateStatus(String emergencyId, String status) async {
    try {
      await _apiClient.post(
        '/api/v1/emergency/$emergencyId/status',
        data: {'status': status},
      );
    } catch (e) {
      debugPrint('EmergencyRepository.updateStatus error: $e');
      rethrow;
    }
  }

  /// Stream ALL emergencies from Firebase RTDB for map annotations.
  /// Returns every emergency currently in RTDB — caller is responsible
  /// for filtering by role, status, and requester exclusion.
  Stream<List<Emergency>> watchAllEmergencies() {
    return _emergencyRef.onValue.map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null) return <Emergency>[];

      final emergencies = <Emergency>[];
      for (final entry in data.entries) {
        try {
          final node = entry.value as Map<dynamic, dynamic>?;
          if (node == null) continue;

          // Server sync format may store payload under `info`; support both shapes
          // so schema migrations do not break map streams.
          Map<dynamic, dynamic> emergencyData;
          if (node.containsKey('info')) {
            emergencyData = node['info'] as Map<dynamic, dynamic>;
          } else {
            emergencyData = node;
          }

          emergencies.add(Emergency.fromRtdb(emergencyData));
        } catch (e) {
          // Skip malformed nodes instead of dropping the full stream update.
          debugPrint('watchAllEmergencies: failed to parse entry: $e');
        }
      }

      return emergencies;
    });
  }

  /// Stream emergency updates from Firebase RTDB.
  Stream<Emergency?> watchEmergency(String emergencyId) {
    return _emergencyRef.child(emergencyId).onValue.map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null) return null;

      // RTDB may contain either direct payload or `{info: ...}` wrapper.
      Map<dynamic, dynamic> emergencyData;
      if (data.containsKey('info')) {
        emergencyData = data['info'] as Map<dynamic, dynamic>;
      } else {
        emergencyData = data;
      }

      final emergency = Emergency.fromRtdb(emergencyData);

      // If emergency is expired (only pending emergencies can expire),
      // treat it as null so user can create a new one
      // Non-pending emergencies (accepted, assigned, dispatched, etc.) should NEVER be treated as expired
      // even if they are past the original expires_at time
      if (emergency.isExpired) {
        debugPrint(
          '[EMERGENCY REPO] Emergency ${emergency.id} is expired (status: ${emergency.status}), returning null',
        );
        return null;
      }

      return emergency;
    });
  }
}

/// Provider for EmergencyRepository.
/// No longer depends on currentUserProvider — server uses auth context.
final emergencyRepositoryProvider = Provider<EmergencyRepository>((ref) {
  return EmergencyRepository(
    apiClient: ref.watch(apiClientProvider),
    database: ref.watch(firebaseDatabaseProvider),
  );
});
