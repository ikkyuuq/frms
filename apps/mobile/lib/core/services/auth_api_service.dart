import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import '../network/api_exception.dart';

/// Response model for auth API calls
class AuthApiResponse {
  final bool success;
  final String? message;
  final Map<String, dynamic>? data;

  AuthApiResponse({required this.success, this.message, this.data});

  factory AuthApiResponse.fromJson(Map<String, dynamic> json) {
    return AuthApiResponse(
      success: (json['success'] as bool?) ?? false,
      message: json['message'] as String?,
      data: json['data'] is Map<String, dynamic>
          ? json['data'] as Map<String, dynamic>
          : null,
    );
  }

  /// Get user ID from response data
  String? get userId => data?['id'] as String?;

  /// Get user email from response data
  String? get email => data?['email'] as String?;

  /// Get user display name from response data
  String? get displayName => data?['display_name'] as String?;

  /// Get user verified status from response data
  bool get verified => (data?['verified'] as bool?) ?? false;
}

/// Service for communicating with the backend auth API
class AuthApiService {
  final ApiClient _apiClient;

  AuthApiService(this._apiClient);

  /// Authenticate with Firebase ID token
  /// This syncs user data with the backend and creates user if not exists
  Future<AuthApiResponse> firebaseAuth({required String idToken}) async {
    try {
      final response = await _apiClient.post<Map<String, dynamic>>(
        '/api/v1/auth/firebase',
        data: {'id_token': idToken},
      );
      return AuthApiResponse.fromJson(response);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Firebase authentication failed: $e');
    }
  }

  /// Register device token for FCM push notifications
  Future<AuthApiResponse> registerDeviceToken({
    required String token,
    required String installationId,
    required String platform,
    String? appVersion,
  }) async {
    try {
      final response = await _apiClient.put<Map<String, dynamic>>(
        '/api/v1/auth/device-token',
        data: {
          'token': token,
          'installation_id': installationId,
          'platform': platform,
          if (appVersion != null && appVersion.isNotEmpty)
            'app_version': appVersion,
        },
      );
      return AuthApiResponse.fromJson(response);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to register device token: $e');
    }
  }

  /// Delete device token on logout
  Future<AuthApiResponse> deleteDeviceToken({
    required String installationId,
    required String platform,
  }) async {
    try {
      final response = await _apiClient.delete<Map<String, dynamic>>(
        '/api/v1/auth/device-token',
        data: {'installation_id': installationId, 'platform': platform},
      );
      return AuthApiResponse.fromJson(response);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to delete device token: $e');
    }
  }

  /// Get current user info from backend
  Future<Map<String, dynamic>> getMe() async {
    try {
      return await _apiClient.get<Map<String, dynamic>>('/api/v1/auth/me');
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to get user info: $e');
    }
  }
}

/// Provider for AuthApiService
final authApiServiceProvider = Provider<AuthApiService>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return AuthApiService(apiClient);
});
