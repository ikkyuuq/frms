import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/features/auth/auth.dart';

import 'package:fms/features/emergency/emergency_model.dart';
import 'package:fms/features/emergency/emergency_repository.dart';
import 'package:fms/features/team/team_model.dart';
import 'package:fms/features/team/team_provider.dart';

/// Provider that fetches emergencies assigned to the current user's teams.
/// This is used for the team emergency inbox on the home page.
/// Server automatically filters based on user role:
/// - responder: only sees emergencies assigned to their teams
/// - responder_admin: sees all emergencies they can manage (including pending)
final teamEmergencyInboxProvider = FutureProvider<List<Emergency>>((ref) async {
  final backendUser = ref.watch(currentBackendUserProvider);
  if (kDebugMode)
    debugPrint(
      '[INBOX] backendUser: ${backendUser?.id}, role: ${backendUser?.role}, isAuthority: ${backendUser?.isAuthority}',
    );

  if (backendUser == null) return [];

  // Only fetch for authority users (responder or responder_admin)
  if (!backendUser.isAuthority) {
    if (kDebugMode)
      debugPrint('[INBOX] User is not authority, returning empty');
    return [];
  }

  try {
    final repo = ref.read(emergencyRepositoryProvider);
    // Fetch all emergencies visible to this user
    // Server handles role-based filtering
    final emergencies = await repo.getNearbyEmergencies();
    if (kDebugMode)
      debugPrint('[INBOX] API returned ${emergencies.length} emergencies');
    for (final e in emergencies) {
      if (kDebugMode)
        debugPrint(
          '[INBOX] Emergency ${e.id}: status=${e.status}, teamAssignments=${e.teamAssignments.length}',
        );
    }

    // For responder_admin: show all active emergencies they can manage
    // For responder: server already filters to team-assigned only
    return emergencies;
  } catch (e, stack) {
    if (kDebugMode) debugPrint('[INBOX] Failed to fetch team emergencies: $e');
    if (kDebugMode) debugPrint('[INBOX] Stack trace: $stack');
    return [];
  }
});

/// Combines emergency stream with team data to ensure proper filtering
final filteredEmergenciesProvider = Provider<AsyncValue<List<Emergency>>>((
  ref,
) {
  final backendUser = ref.watch(currentBackendUserProvider);
  final emergenciesAsync = ref.watch(nearbyEmergenciesStreamProvider);
  final teamsAsync = ref.watch(myTeamsProvider);

  if (kDebugMode) debugPrint('[MAP] filteredEmergenciesProvider building...');
  if (kDebugMode)
    debugPrint(
      '[MAP] backendUser: ${backendUser?.id}, role: ${backendUser?.role}',
    );
  if (kDebugMode)
    debugPrint(
      '[MAP] emergenciesAsync: loading=${emergenciesAsync.isLoading}, value.count=${emergenciesAsync.value?.length}',
    );
  if (kDebugMode)
    debugPrint(
      '[MAP] teamsAsync: loading=${teamsAsync.isLoading}, value.count=${teamsAsync.value?.length}',
    );

  if (backendUser == null) {
    if (kDebugMode) debugPrint('[MAP] No backendUser, returning empty');
    return const AsyncValue.data([]);
  }

  // Wait for both to load
  if (emergenciesAsync.isLoading || teamsAsync.isLoading) {
    // Keep map filtering deterministic by waiting for both data sources.
    if (kDebugMode) debugPrint('[MAP] Still loading, returning loading state');
    return const AsyncValue.loading();
  }

  if (emergenciesAsync.hasError) {
    if (kDebugMode)
      debugPrint('[MAP] emergenciesAsync has error: ${emergenciesAsync.error}');
    return AsyncValue.error(
      emergenciesAsync.error!,
      emergenciesAsync.stackTrace!,
    );
  }

  final allEmergencies = emergenciesAsync.value ?? [];
  final teams = teamsAsync.value ?? [];
  final myTeamIds = teams.map((t) => t.id).toSet();

  if (kDebugMode)
    debugPrint('[MAP] allEmergencies count: ${allEmergencies.length}');
  if (kDebugMode) debugPrint('[MAP] myTeamIds: $myTeamIds');
  if (kDebugMode)
    debugPrint(
      '[MAP] isAuthority: ${backendUser.isAuthority}, isAdmin: ${backendUser.isAdmin}',
    );

  // Apply filtering
  final filtered = allEmergencies.where((e) {
    // Never show terminal emergencies on map
    if (e.isTerminal) {
      if (kDebugMode)
        debugPrint('[MAP FILTER] Emergency ${e.id} rejected: isTerminal');
      return false;
    }

    // Never show expired pending emergencies
    if (e.isExpired) {
      if (kDebugMode)
        debugPrint('[MAP FILTER] Emergency ${e.id} rejected: isExpired');
      return false;
    }

    // Never show the user's own emergency as a map annotation
    if (e.requesterId == backendUser.id ||
        e.requesterId == backendUser.firebaseUid) {
      if (kDebugMode)
        debugPrint('[MAP FILTER] Emergency ${e.id} rejected: isOwnEmergency');
      return false;
    }

    // Pending: visible to ALL users (community awareness)
    if (e.status == EmergencyStatus.pending) {
      if (kDebugMode)
        debugPrint('[MAP FILTER] Emergency ${e.id} accepted: isPending');
      return true;
    }

    // Beyond pending: role-based visibility

    // Admin authority / admin: see ALL active emergencies (no area limit)
    if (backendUser.isAdmin) {
      if (kDebugMode)
        debugPrint('[MAP FILTER] Emergency ${e.id} accepted: isAdmin');
      return true;
    }

    // Authority members (responder): see emergencies assigned to any of their teams
    if (backendUser.isAuthority && !backendUser.isAdmin) {
      final hasTeamMatch = e.teamAssignments.any(
        (ta) => myTeamIds.contains(ta.teamId),
      );
      if (kDebugMode)
        debugPrint(
          '[MAP FILTER] Emergency ${e.id}: teamAssignments=${e.teamAssignments.length}, myTeamIds=$myTeamIds, hasTeamMatch=$hasTeamMatch',
        );
      if (e.teamAssignments.isNotEmpty && hasTeamMatch) {
        if (kDebugMode)
          debugPrint('[MAP FILTER] Emergency ${e.id} accepted: team match');
        return true;
      }
      if (kDebugMode)
        debugPrint('[MAP FILTER] Emergency ${e.id} rejected: no team match');
      return false;
    }

    // Normal user: cannot see accepted+ emergencies
    if (kDebugMode)
      debugPrint('[MAP FILTER] Emergency ${e.id} rejected: normal user');
    return false;
  }).toList();

  if (kDebugMode)
    debugPrint('[MAP] Filtered result: ${filtered.length} emergencies');
  return AsyncValue.data(filtered);
});

/// Real-time stream of nearby emergencies from Firebase RTDB (raw, unfiltered)
final nearbyEmergenciesStreamProvider = StreamProvider<List<Emergency>>((ref) {
  // Persist stream subscription across navigation to reduce reconnect churn.
  ref.keepAlive();
  final repo = ref.watch(emergencyRepositoryProvider);
  return repo.watchAllEmergencies();
});

/// Convenience: just the list (empty on loading/error).
/// Use this in the mapview build method to get the current filtered list.
final nearbyEmergencyListProvider = Provider<List<Emergency>>((ref) {
  return ref.watch(filteredEmergenciesProvider).value ?? [];
});

/// Provider that returns only emergencies assigned to teams the user belongs to
/// (for the authority dashboard view)
final myTeamEmergenciesProvider = Provider<List<Emergency>>((ref) {
  final allEmergencies = ref.watch(nearbyEmergencyListProvider);
  final myTeamIds = ref.watch(myTeamIdsProvider);

  return allEmergencies.where((e) {
    // Only include emergencies assigned to user's teams
    if (e.teamAssignments.isEmpty) return false;
    return e.teamAssignments.any((ta) => myTeamIds.contains(ta.teamId));
  }).toList();
});

/// Provider that returns emergencies where the user is a LEAD
/// (can take action on these)
final leadEmergenciesProvider = Provider<List<Emergency>>((ref) {
  final myTeamEmergencies = ref.watch(myTeamEmergenciesProvider);
  final myTeamRoles = ref.watch(myTeamRolesProvider);

  return myTeamEmergencies.where((e) {
    // Only include if user is a lead in any assigned team
    return e.teamAssignments.any(
      (ta) => myTeamRoles[ta.teamId] == TeamMemberRole.lead,
    );
  }).toList();
});

/// Provider that returns emergencies where the user is a MEMBER (not lead)
/// (view-only access)
final memberEmergenciesProvider = Provider<List<Emergency>>((ref) {
  final myTeamEmergencies = ref.watch(myTeamEmergenciesProvider);
  final myTeamRoles = ref.watch(myTeamRolesProvider);

  return myTeamEmergencies.where((e) {
    // Only include if user is a member (not lead) in any assigned team
    return e.teamAssignments.any(
      (ta) => myTeamRoles[ta.teamId] == TeamMemberRole.member,
    );
  }).toList();
});

/// Provider to get the user's role in a specific team
final teamRoleForEmergencyProvider =
    Provider.family<TeamMemberRole?, Emergency>((ref, emergency) {
      final myTeamRoles = ref.watch(myTeamRolesProvider);
      // Find the first team assignment where the user has a role
      // (single emergency can involve multiple teams).
      for (final ta in emergency.teamAssignments) {
        final role = myTeamRoles[ta.teamId];
        if (role != null) return role;
      }
      return null;
    });

/// Provider to check if user can resolve a specific emergency
final canResolveEmergencyProvider = Provider.family<bool, Emergency>((
  ref,
  emergency,
) {
  // Only leads can resolve
  final role = ref.watch(teamRoleForEmergencyProvider(emergency));
  return role == TeamMemberRole.lead;
});

/// Provider to check if user can only view (not resolve) a specific emergency
final canOnlyViewEmergencyProvider = Provider.family<bool, Emergency>((
  ref,
  emergency,
) {
  final role = ref.watch(teamRoleForEmergencyProvider(emergency));
  return role == TeamMemberRole.member;
});

// --- Responder Admin Management Providers ---

/// Provider to check if current user is an responder admin
final isAdminAuthorityProvider = Provider<bool>((ref) {
  final backendUser = ref.watch(currentBackendUserProvider);
  return backendUser?.isAdmin ?? false;
});

/// Provider to get pending emergencies that can be accepted by responder admin
final pendingEmergenciesForAdminProvider = Provider<List<Emergency>>((ref) {
  final allEmergencies = ref.watch(nearbyEmergencyListProvider);
  return allEmergencies
      .where((e) => e.status == EmergencyStatus.pending)
      .toList();
});

/// Provider to get emergencies accepted by the admin's authority but not yet assigned to a team
final acceptedEmergenciesForAdminProvider =
    Provider<AsyncValue<List<Emergency>>>((ref) {
      final allEmergencies = ref.watch(filteredEmergenciesProvider);

      return allEmergencies.when(
        data: (emergencies) {
          final filtered = emergencies.where((e) {
            if (e.status != EmergencyStatus.accepted) return false;
            // Check if this emergency is accepted but not assigned to a team yet
            return e.teamAssignments.isEmpty;
          }).toList();
          return AsyncValue.data(filtered);
        },
        loading: () => const AsyncValue.loading(),
        error: (err, stack) => AsyncValue.error(err, stack),
      );
    });

/// Provider to get emergencies that need team assignment (accepted but no team assigned)
final emergenciesNeedingAssignmentProvider = Provider<List<Emergency>>((ref) {
  final allEmergencies = ref.watch(nearbyEmergencyListProvider);

  return allEmergencies.where((e) {
    return e.status == EmergencyStatus.accepted && e.teamAssignments.isEmpty;
  }).toList();
});

/// Provider to get emergencies ready for dispatch (assigned but not dispatched)
final emergenciesReadyForDispatchProvider = Provider<List<Emergency>>((ref) {
  final allEmergencies = ref.watch(nearbyEmergencyListProvider);

  return allEmergencies.where((e) {
    return e.status == EmergencyStatus.assigned ||
        (e.status == EmergencyStatus.accepted && e.teamAssignments.isNotEmpty);
  }).toList();
});

// --- Pending Team Assignment Detection (for force dialog) ---

/// Provider that returns emergencies awaiting team acceptance for the current user.
/// These are emergencies where:
///   - status == 'assigned'
///   - assigned_to_team is one of the user's teams
///   - team_accepted_by is null (team lead hasn't accepted yet)
///   - user is a lead in that team
///
/// Used by ScaffoldWithNavBar to show a force dialog when a new assignment arrives.
final pendingTeamAssignmentsProvider = Provider<List<Emergency>>((ref) {
  final backendUser = ref.watch(currentBackendUserProvider);
  if (backendUser == null || !backendUser.isAuthority) return [];

  final allEmergencies = ref.watch(nearbyEmergencyListProvider);
  final myTeamRoles = ref.watch(myTeamRolesProvider);

  final pending = allEmergencies.where((e) {
    // Must be in 'assigned' state and awaiting team acceptance
    if (!e.isAwaitingTeamAcceptance) return false;

    // Only team leads in a pending-assigned team get the force dialog
    return e.teamAssignments.any(
      (ta) => ta.isPending && myTeamRoles[ta.teamId] == TeamMemberRole.lead,
    );
  }).toList();

  if (pending.isNotEmpty) {
    if (kDebugMode)
      debugPrint(
        '[ASSIGNMENT] Found ${pending.length} pending team assignments for user ${backendUser.id}',
      );
    for (final e in pending) {
      if (kDebugMode)
        debugPrint(
          '[ASSIGNMENT]   Emergency ${e.id}: teamAssignments=${e.teamAssignments.length}, hasTeamAccepted=${e.hasTeamAccepted}',
        );
    }
  }

  return pending;
});
