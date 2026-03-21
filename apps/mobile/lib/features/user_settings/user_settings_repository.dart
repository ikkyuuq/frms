import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../../core/network/api_client.dart';
import 'user_settings_state.dart';

/// Repository for user settings operations.
///
/// Handles both local persistence (SharedPreferences) and remote API sync.
/// Local storage provides offline support and faster initial load.
///
/// V2 changes:
/// - GET /api/v1/user/settings (no {uid} — server uses auth context)
/// - PUT /api/v1/user/settings/notifications sends NotificationsChannels body
/// - PUT /api/v1/user/settings/notify-radius sends notify_radius body
class UserSettingsRepository {
  UserSettingsRepository({
    required ApiClient apiClient,
    SharedPreferences? prefs,
  }) : _apiClient = apiClient,
       _prefs = prefs;

  final ApiClient _apiClient;
  final SharedPreferences? _prefs;

  static const String _localStorageKey = 'user_settings';

  /// Load settings from local storage
  Future<UserSettingsState?> loadLocalSettings() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_localStorageKey);
      if (jsonString != null) {
        final json = jsonDecode(jsonString) as Map<String, dynamic>;
        return UserSettingsState.fromJson(json);
      }
    } catch (e) {
      // Ignore local storage errors, will fetch from API
    }
    return null;
  }

  /// Save settings to local storage
  Future<void> saveLocalSettings(UserSettingsState settings) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      final jsonString = jsonEncode(settings.toJson());
      await prefs.setString(_localStorageKey, jsonString);
    } catch (e) {
      // Ignore local storage errors
    }
  }

  /// Fetch settings from the API.
  /// NEW: GET /api/v1/user/settings (no firebase_uid in URL — auth context).
  Future<UserSettingsState> fetchSettings() async {
    final response = await _apiClient.get<Map<String, dynamic>>(
      '/api/v1/user/settings',
    );

    final data = response['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw Exception('Invalid API response: missing data field');
    }

    final settings = UserSettingsState.fromJson(data);

    // Cache the server-validated shape so subsequent optimistic local updates
    // start from a complete payload (avoids dropping untouched fields).
    await saveLocalSettings(settings);

    return settings;
  }

  /// Update display name.
  /// Note: The server currently doesn't have a display-name endpoint,
  /// display name is managed through Firebase Auth + backend sync.
  /// Keeping this for local state management.
  Future<void> updateDisplayName(String displayName) async {
    // Display name is updated via Firebase Auth profile update
    // which gets synced to backend on next auth token refresh.
    await _updateLocalField('display_name', displayName);
  }

  /// Update notification channel preferences.
  /// PUT /api/v1/user/settings/notifications
  /// Body: { "push_enabled": bool, "email_enabled": bool }
  Future<void> updateNotificationChannels(NotificationSettings settings) async {
    await _apiClient.put(
      '/api/v1/user/settings/notifications',
      data: {
        'push_enabled': settings.pushEnabled,
        'email_enabled': settings.emailEnabled,
      },
    );

    await _updateLocalField('notifications', settings.toJson());
  }

  /// Update notify radius.
  /// PUT /api/v1/user/settings/notify-radius
  /// Body: { "notify_radius": double }
  Future<void> updateNotifyRadius(double radius) async {
    await _apiClient.put(
      '/api/v1/user/settings/notify-radius',
      data: {'notify_radius': radius},
    );

    await _updateLocalField('notify_radius', radius);
  }

  /// Helper to update a single field in local storage
  Future<void> _updateLocalField(String field, dynamic value) async {
    final localSettings = await loadLocalSettings();
    final currentJson = localSettings?.toJson() ?? {};
    // Patch individual keys to keep local cache in sync with optimistic edits
    // without requiring a full round-trip fetch.
    currentJson[field] = value;

    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setString(_localStorageKey, jsonEncode(currentJson));
  }

  /// Clear all local settings (for logout)
  Future<void> clearLocalSettings() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.remove(_localStorageKey);
    } catch (e) {
      // Ignore errors
    }
  }
}

/// Provider for UserSettingsRepository
final userSettingsRepositoryProvider = Provider<UserSettingsRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return UserSettingsRepository(apiClient: apiClient);
});
