import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/services/auth_api_service.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/auth/backend_user.dart';

/// Provides the backend user (with role) for the current authenticated session.
/// Fetches from GET /auth/me after Firebase auth succeeds.
class BackendUserNotifier extends AsyncNotifier<BackendUser?> {
  @override
  Future<BackendUser?> build() async {
    final authState = ref.watch(authProvider);

    if (authState is! Authenticated) {
      return null;
    }

    try {
      final authApi = ref.read(authApiServiceProvider);
      final response = await authApi.getMe();
      final data = response['data'] as Map<String, dynamic>?;
      if (data == null) return null;
      return BackendUser.fromJson(data);
    } catch (e) {
      debugPrint('BackendUserNotifier: Failed to fetch backend user: $e');
      return null;
    }
  }

  /// Force refresh the backend user data.
  Future<void> refresh() async {
    ref.invalidateSelf();
  }
}

/// Provider for the backend user with role info.
final backendUserProvider =
    AsyncNotifierProvider<BackendUserNotifier, BackendUser?>(
      BackendUserNotifier.new,
    );

/// Convenience: synchronous access to the current backend user (nullable).
final currentBackendUserProvider = Provider<BackendUser?>((ref) {
  return ref.watch(backendUserProvider).value;
});

/// Convenience: current user's role string.
final userRoleProvider = Provider<String>((ref) {
  return ref.watch(currentBackendUserProvider)?.role ?? 'user';
});

/// Convenience: whether current user has authority role.
final isAuthorityProvider = Provider<bool>((ref) {
  return ref.watch(currentBackendUserProvider)?.isAuthority ?? false;
});
