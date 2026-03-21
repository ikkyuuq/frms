import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/network/api_client.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/team/team_model.dart';

/// Provider for fetching teams the current user belongs to with their roles
final myTeamsProvider = FutureProvider<List<Team>>((ref) async {
  final backendUser = ref.watch(currentBackendUserProvider);
  if (kDebugMode)
    debugPrint('[TEAMS] myTeamsProvider called, user: ${backendUser?.id}');

  if (backendUser == null) {
    if (kDebugMode) debugPrint('[TEAMS] No backendUser, returning empty');
    return [];
  }

  try {
    final api = ref.read(apiClientProvider);
    if (kDebugMode) debugPrint('[TEAMS] Calling /api/v1/teams/mine...');
    final response = await api.get<Map<String, dynamic>>('/api/v1/teams/mine');
    final data = response['data'] as List<dynamic>?;
    if (kDebugMode) debugPrint('[TEAMS] API response data: $data');

    if (data == null) {
      if (kDebugMode) debugPrint('[TEAMS] No data in response');
      return [];
    }

    final teams = data
        .map((t) => Team.fromJson(t as Map<String, dynamic>))
        .toList();
    if (kDebugMode) debugPrint('[TEAMS] Parsed ${teams.length} teams:');
    for (final team in teams) {
      if (kDebugMode)
        debugPrint(
          '[TEAMS]   - ${team.id}: ${team.name}, myRole: ${team.myRole}',
        );
    }
    return teams;
  } catch (e, stack) {
    if (kDebugMode) debugPrint('[TEAMS] Failed to fetch teams: $e');
    if (kDebugMode) debugPrint('[TEAMS] Stack: $stack');
    // Fail soft: downstream screens can render empty-state UI and retry later.
    return [];
  }
});

/// Provider that returns a map of team ID to the user's role in that team
final myTeamRolesProvider = Provider<Map<String, TeamMemberRole>>((ref) {
  final teamsAsync = ref.watch(myTeamsProvider);

  return teamsAsync.when(
    data: (teams) {
      final Map<String, TeamMemberRole> roles = {};
      for (final team in teams) {
        if (team.myRole != null) {
          roles[team.id] = team.myRole!;
        }
      }
      return roles;
    },
    // Keep derived providers pure and non-throwing during load/error phases.
    loading: () => {},
    error: (_, __) => {},
  );
});

/// Provider that returns just the team IDs the user belongs to
final myTeamIdsProvider = Provider<Set<String>>((ref) {
  final teamsAsync = ref.watch(myTeamsProvider);

  return teamsAsync.when(
    data: (teams) => teams.map((t) => t.id).toSet(),
    loading: () => {},
    error: (_, __) => {},
  );
});

/// Provider to check if user is a lead in a specific team
final isLeadInTeamProvider = Provider.family<bool, String>((ref, teamId) {
  final roles = ref.watch(myTeamRolesProvider);
  return roles[teamId] == TeamMemberRole.lead;
});

/// Provider to check if user can resolve an emergency
/// (must be a lead in the team assigned to the emergency)
final canResolveEmergencyByTeamIdProvider = Provider.family<bool, String?>((
  ref,
  assignedToTeamId,
) {
  if (assignedToTeamId == null) return false;
  final roles = ref.watch(myTeamRolesProvider);
  return roles[assignedToTeamId] == TeamMemberRole.lead;
});
