import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/emergency/emergency_model.dart';
import 'package:fms/features/emergency/emergency_repository.dart';
import 'package:fms/features/emergency/nearby_emergency_provider.dart';

/// Notifier for the current user's active emergency.
///
/// Fetches the user's most recent emergency from the API and
/// subscribes to real-time updates via [emergencyStreamProvider].
/// Automatically clears the state when the emergency reaches a
/// terminal status or expires.
///
/// Uses a countdown timer to automatically refresh the provider
/// when the emergency's expiration time is reached.
class EmergencyNotifier extends AsyncNotifier<Emergency?> {
  EmergencyRepository get _repository => ref.watch(emergencyRepositoryProvider);
  Timer? _expiryTimer;

  @override
  Future<Emergency?> build() async {
    final authState = ref.watch(authProvider);
    if (authState is! Authenticated) {
      _expiryTimer?.cancel();
      return null;
    }

    // Keep alive to prevent state loss when navigating away
    ref.keepAlive();

    // Cancel any existing timer when rebuilding
    _expiryTimer?.cancel();

    final emergency = await _repository.getMyEmergency();
    if (emergency == null) return null;

    ref.listen<AsyncValue<Emergency?>>(emergencyStreamProvider(emergency.id), (
      prev,
      next,
    ) {
      final live = next.asData?.value;
      if (live == null || live.status.isTerminal) {
        ref.invalidateSelf();
      }
    });

    if (emergency.isExpired) {
      if (kDebugMode)
        debugPrint(
          '[EMERGENCY PROVIDER] Emergency ${emergency.id} is expired (status: ${emergency.status}), treating as null',
        );
      return null;
    }

    // Set up a timer to automatically refresh when the emergency expires
    _setupExpiryTimer(emergency);

    return emergency;
  }

  void _setupExpiryTimer(Emergency emergency) {
    final remainingTime = emergency.remainingTime;
    if (remainingTime > Duration.zero) {
      _expiryTimer = Timer(remainingTime, () {
        // When timer expires, refresh the state to check if it's really expired
        ref.invalidateSelf();
      });
    }
  }

  Future<void> cancelEmergency() async {
    _expiryTimer?.cancel();
    await _repository.cancelEmergency();
    state = const AsyncValue.data(null);
  }
}

final emergencyProvider = AsyncNotifierProvider<EmergencyNotifier, Emergency?>(
  EmergencyNotifier.new,
);

final currentEmergencyProvider = Provider<Emergency?>((ref) {
  final emergencyAsync = ref.watch(emergencyProvider);

  return emergencyAsync.when(
    data: (emergency) => emergency,
    loading: () => null,
    error: (error, stackTrace) => null,
  );
});

final emergencyStreamProvider = StreamProvider.family<Emergency?, String?>((
  ref,
  emergencyId,
) {
  // Keep alive to maintain real-time connection when navigating
  ref.keepAlive();

  final repo = ref.watch(emergencyRepositoryProvider);
  if (emergencyId == null) return Stream.value(null);
  return repo.watchEmergency(emergencyId);
});

final emergencyDetailProvider = FutureProvider.family<Emergency?, String>((
  ref,
  emergencyId,
) async {
  final repo = ref.watch(emergencyRepositoryProvider);
  return repo.getEmergencyById(emergencyId);
});

/// Provider for resolving an emergency (team lead action).
///
/// Calls the resolve API and invalidates related providers to
/// refresh the inbox and remove the map annotation.
final resolveEmergencyProvider =
    Provider<Future<void> Function(String emergencyId, {String? notes})>((ref) {
      return (String emergencyId, {String? notes}) async {
        final repo = ref.read(emergencyRepositoryProvider);
        await repo.resolveEmergency(emergencyId, notes: notes);
        // Invalidate providers to refresh inbox and remove map indicator
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
      };
    });

final addEmergencyNoteProvider =
    Provider<Future<void> Function(String emergencyId, String note)>((ref) {
      return (String emergencyId, String note) async {
        final repo = ref.read(emergencyRepositoryProvider);
        await repo.addNote(emergencyId, note);
        ref.invalidate(emergencyDetailProvider(emergencyId));
      };
    });

// --- Responder Admin Emergency Action Providers ---

/// Provider for accepting an emergency on behalf of authority (admin only)
final acceptEmergencyAsAuthorityProvider =
    Provider<Future<void> Function(String emergencyId, String authorityId)>((
      ref,
    ) {
      return (String emergencyId, String authorityId) async {
        final repo = ref.read(emergencyRepositoryProvider);
        await repo.acceptEmergencyAsAuthority(emergencyId, authorityId);
        // Invalidate the team inbox to refresh the list
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
      };
    });

/// Provider for canceling authority acceptance (admin only)
final cancelAuthorityAcceptanceProvider =
    Provider<Future<void> Function(String emergencyId)>((ref) {
      return (String emergencyId) async {
        final repo = ref.read(emergencyRepositoryProvider);
        await repo.cancelAuthorityAcceptance(emergencyId);
        // Invalidate the team inbox to refresh the list
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
      };
    });

/// Provider for assigning a team to an emergency (admin only)
final assignTeamProvider =
    Provider<Future<void> Function(String emergencyId, String teamId)>((ref) {
      return (String emergencyId, String teamId) async {
        final repo = ref.read(emergencyRepositoryProvider);
        await repo.assignTeam(emergencyId, teamId);
        // Invalidate the team inbox to refresh the list
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
      };
    });

/// Provider for accepting a team assignment (team lead only)
final acceptTeamAssignmentProvider =
    Provider<Future<void> Function(String emergencyId, String teamId)>((ref) {
      return (String emergencyId, String teamId) async {
        final repo = ref.read(emergencyRepositoryProvider);
        await repo.acceptTeamAssignment(emergencyId, teamId);
        // Refresh all relevant providers after acceptance
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
      };
    });

/// Provider for rejecting a team assignment (team lead only)
final rejectTeamAssignmentProvider =
    Provider<
      Future<void> Function(String emergencyId, String teamId, String reason)
    >((ref) {
      return (String emergencyId, String teamId, String reason) async {
        final repo = ref.read(emergencyRepositoryProvider);
        await repo.rejectTeamAssignment(emergencyId, teamId, reason);
        // Refresh all relevant providers after rejection
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
      };
    });

/// Provider for updating emergency status (authority+)
final updateEmergencyStatusProvider =
    Provider<Future<void> Function(String emergencyId, String status)>((ref) {
      return (String emergencyId, String status) async {
        final repo = ref.read(emergencyRepositoryProvider);
        await repo.updateStatus(emergencyId, status);
        // Invalidate the team inbox to refresh the list
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
      };
    });
