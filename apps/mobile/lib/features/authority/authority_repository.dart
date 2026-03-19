import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/network/api_client.dart';
import 'package:fms/core/providers/providers.dart';
import 'package:fms/features/authority/authority_model.dart';

/// Repository for fetching [Authority] data from the backend API.
///
/// Provides methods to retrieve the current user's authority and
/// list all authorities (admin-only).
class AuthorityRepository {
  AuthorityRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  /// Get the current user's authority (for responder_admin users).
  /// Returns null if user is not assigned to any authority.
  Future<Authority?> getMyAuthority() async {
    try {
      final response = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/authorities/mine',
      );
      final data = response['data'];
      if (data == null) return null;
      return Authority.fromJson(data as Map<String, dynamic>);
    } catch (e) {
      debugPrint('AuthorityRepository.getMyAuthority error: $e');
      return null;
    }
  }

  /// Get all authorities (admin only).
  Future<List<Authority>> listAll() async {
    try {
      final response = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/authorities',
      );
      final data = response['data'] as List<dynamic>?;
      if (data == null) return [];
      return data
          .map((e) => Authority.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('AuthorityRepository.listAll error: $e');
      return [];
    }
  }
}

/// Provider for AuthorityRepository.
final authorityRepositoryProvider = Provider<AuthorityRepository>((ref) {
  return AuthorityRepository(apiClient: ref.watch(apiClientProvider));
});

/// Provider that fetches the current user's authority.
/// Only returns a value for responder_admin users.
final myAuthorityProvider = FutureProvider<Authority?>((ref) async {
  final repository = ref.watch(authorityRepositoryProvider);
  return repository.getMyAuthority();
});
