import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/features/auth/auth.dart';

import 'package:fms/features/emergency/emergecy_model.dart';
import 'package:fms/features/emergency/emergency_repository.dart';
import 'package:fms/features/team/team_model.dart';
import 'package:fms/features/team/team_provider.dart';

/// Provider that fetches emergencies assigned to the current user's teams.
/// This is used for the team emergency inbox on the home page.
/// Server automatically filters based on user role:
/// - member_authority: only sees emergencies assigned to their teams
/// - admin_authority: sees all emergencies they can manage (including pending)
final teamEmergencyInboxProvider = FutureProvider<List<Emergency>>((ref) async {
  final backendUser = ref.watch(currentBackendUserProvider);
  debugPrint(
    '[INBOX] backendUser: ${backendUser?.id}, role: ${backendUser?.role}, isAuthority: ${backendUser?.isAuthority}',
  );

  if (backendUser == null) return [];

  // Only fetch for authority users (member_authority or admin_authority)
  if (!backendUser.isAuthority) {
    debugPrint('[INBOX] User is not authority, returning empty');
    return [];
  }

  try {
    final repo = ref.read(emergencyRepositoryProvider);
    // Fetch all emergencies visible to this user
    // Server handles role-based filtering
    final emergencies = await repo.getNearbyEmergencies();
    debugPrint('[INBOX] API returned ${emergencies.length} emergencies');
    for (final e in emergencies) {
      debugPrint(
        '[INBOX] Emergency ${e.id}: status=${e.status}, assignedToTeam=${e.assignedToTeam}',
      );
    }

    // For admin_authority: show all active emergencies they can manage
    // For member_authority: server already filters to team-assigned only
    return emergencies;
  } catch (e, stack) {
    debugPrint('[INBOX] Failed to fetch team emergencies: $e');
    debugPrint('[INBOX] Stack trace: $stack');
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

  debugPrint('[MAP] filteredEmergenciesProvider building...');
  debugPrint(
    '[MAP] backendUser: ${backendUser?.id}, role: ${backendUser?.role}',
  );
  debugPrint(
    '[MAP] emergenciesAsync: loading=${emergenciesAsync.isLoading}, value.count=${emergenciesAsync.value?.length}',
  );
  debugPrint(
    '[MAP] teamsAsync: loading=${teamsAsync.isLoading}, value.count=${teamsAsync.value?.length}',
  );

  if (backendUser == null) {
    debugPrint('[MAP] No backendUser, returning empty');
    return const AsyncValue.data([]);
  }

  // Wait for both to load
  if (emergenciesAsync.isLoading || teamsAsync.isLoading) {
    debugPrint('[MAP] Still loading, returning loading state');
    return const AsyncValue.loading();
  }

  if (emergenciesAsync.hasError) {
    debugPrint('[MAP] emergenciesAsync has error: ${emergenciesAsync.error}');
    return AsyncValue.error(
      emergenciesAsync.error!,
      emergenciesAsync.stackTrace!,
    );
  }

  final allEmergencies = emergenciesAsync.value ?? [];
  final teams = teamsAsync.value ?? [];
  final myTeamIds = teams.map((t) => t.id).toSet();

  debugPrint('[MAP] allEmergencies count: ${allEmergencies.length}');
  debugPrint('[MAP] myTeamIds: $myTeamIds');
  debugPrint(
    '[MAP] isAuthority: ${backendUser.isAuthority}, isAdmin: ${backendUser.isAdmin}',
  );

  // Apply filtering
  final filtered = allEmergencies.where((e) {
    // Never show terminal emergencies on map
    if (e.isTerminal) {
      debugPrint('[MAP FILTER] Emergency ${e.id} rejected: isTerminal');
      return false;
    }

    // Never show expired pending emergencies
    if (e.isExpired) {
      debugPrint('[MAP FILTER] Emergency ${e.id} rejected: isExpired');
      return false;
    }

    // Never show the user's own emergency as a map annotation
    if (e.requesterId == backendUser.id ||
        e.requesterId == backendUser.firebaseUid) {
      debugPrint('[MAP FILTER] Emergency ${e.id} rejected: isOwnEmergency');
      return false;
    }

    // Pending: visible to ALL users (community awareness)
    if (e.status == EmergencyStatus.pending) {
      debugPrint('[MAP FILTER] Emergency ${e.id} accepted: isPending');
      return true;
    }

    // Beyond pending: role-based visibility

    // Admin authority / super admin: see ALL active emergencies (no area limit)
    if (backendUser.isAdmin) {
      debugPrint('[MAP FILTER] Emergency ${e.id} accepted: isAdmin');
      return true;
    }

    // Authority members (member_authority): see emergencies assigned to any of their teams
    // Migration 002: use assigned_to_team (renamed from accepted_by_team)
    if (backendUser.isAuthority && !backendUser.isAdmin) {
      final assignedTeam = e.assignedToTeam;
      final contains = myTeamIds.contains(assignedTeam);
      debugPrint(
        '[MAP FILTER] Emergency ${e.id}: assignedTeam=$assignedTeam, myTeamIds=$myTeamIds, contains=$contains',
      );
      if (assignedTeam != null && contains) {
        debugPrint('[MAP FILTER] Emergency ${e.id} accepted: team match');
        return true;
      }
      debugPrint('[MAP FILTER] Emergency ${e.id} rejected: no team match');
      return false;
    }

    // Normal user: cannot see accepted+ emergencies
    debugPrint('[MAP FILTER] Emergency ${e.id} rejected: normal user');
    return false;
  }).toList();

  debugPrint('[MAP] Filtered result: ${filtered.length} emergencies');
  return AsyncValue.data(filtered);
});

/// Real-time stream of nearby emergencies from Firebase RTDB (raw, unfiltered)
final nearbyEmergenciesStreamProvider = StreamProvider<List<Emergency>>((ref) {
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
    // Migration 002: assigned_to_team (renamed from accepted_by_team)
    if (e.assignedToTeam == null) return false;
    return myTeamIds.contains(e.assignedToTeam);
  }).toList();
});

/// Provider that returns emergencies where the user is a LEAD
/// (can take action on these)
final leadEmergenciesProvider = Provider<List<Emergency>>((ref) {
  final myTeamEmergencies = ref.watch(myTeamEmergenciesProvider);
  final myTeamRoles = ref.watch(myTeamRolesProvider);

  return myTeamEmergencies.where((e) {
    final teamId = e.assignedToTeam;
    if (teamId == null) return false;
    // Only include if user is a lead in that team
    return myTeamRoles[teamId] == TeamMemberRole.lead;
  }).toList();
});

/// Provider that returns emergencies where the user is a MEMBER (not lead)
/// (view-only access)
final memberEmergenciesProvider = Provider<List<Emergency>>((ref) {
  final myTeamEmergencies = ref.watch(myTeamEmergenciesProvider);
  final myTeamRoles = ref.watch(myTeamRolesProvider);

  return myTeamEmergencies.where((e) {
    final teamId = e.assignedToTeam;
    if (teamId == null) return false;
    // Only include if user is a member (not lead) in that team
    return myTeamRoles[teamId] == TeamMemberRole.member;
  }).toList();
});

/// Provider to get the user's role in a specific team
final teamRoleForEmergencyProvider =
    Provider.family<TeamMemberRole?, Emergency>((ref, emergency) {
      final myTeamRoles = ref.watch(myTeamRolesProvider);
      final teamId = emergency.assignedToTeam;
      if (teamId == null) return null;
      return myTeamRoles[teamId];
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

// --- Admin Authority Management Providers ---

/// Provider to check if current user is an admin authority
final isAdminAuthorityProvider = Provider<bool>((ref) {
  final backendUser = ref.watch(currentBackendUserProvider);
  return backendUser?.isAdmin ?? false;
});

/// Provider to get pending emergencies that can be accepted by admin authority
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
            return e.assignedToTeam == null || e.assignedToTeam!.isEmpty;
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
    return e.status == EmergencyStatus.accepted &&
        (e.assignedToTeam == null || e.assignedToTeam!.isEmpty);
  }).toList();
});

/// Provider to get emergencies ready for dispatch (assigned but not dispatched)
final emergenciesReadyForDispatchProvider = Provider<List<Emergency>>((ref) {
  final allEmergencies = ref.watch(nearbyEmergencyListProvider);

  return allEmergencies.where((e) {
    return e.status == EmergencyStatus.assigned ||
        (e.status == EmergencyStatus.accepted && e.assignedToTeam != null);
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

    final teamId = e.assignedToTeam;
    if (teamId == null) return false;

    // Only team leads get the force dialog
    return myTeamRoles[teamId] == TeamMemberRole.lead;
  }).toList();

  if (pending.isNotEmpty) {
    debugPrint(
      '[ASSIGNMENT] Found ${pending.length} pending team assignments for user ${backendUser.id}',
    );
    for (final e in pending) {
      debugPrint(
        '[ASSIGNMENT]   Emergency ${e.id}: assignedToTeam=${e.assignedToTeam}, teamAcceptedBy=${e.teamAcceptedBy}',
      );
    }
  }

  return pending;
});
