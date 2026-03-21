import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service for storing and retrieving JWT tokens locally
class TokenStorage {
  static const String _tokenKey = 'jwt_token';
  static const String _userIdKey = 'user_id';
  static const String _userEmailKey = 'user_email';
  static const String _userDisplayNameKey = 'user_display_name';
  static const String _userVerifiedKey = 'user_verified';
  static const String _deviceTokenKey = 'fcm_device_token';
  static const String _installationIdKey = 'push_installation_id_v1';

  final SharedPreferences _prefs;

  TokenStorage(this._prefs);

  /// Save JWT token
  Future<void> saveToken(String token) async {
    await _prefs.setString(_tokenKey, token);
  }

  /// Get JWT token
  String? getToken() {
    return _prefs.getString(_tokenKey);
  }

  /// Check if token exists
  bool hasToken() {
    return _prefs.containsKey(_tokenKey) && getToken()?.isNotEmpty == true;
  }

  /// Clear JWT token
  Future<void> clearToken() async {
    await _prefs.remove(_tokenKey);
  }

  /// Save user ID
  Future<void> saveUserId(String userId) async {
    await _prefs.setString(_userIdKey, userId);
  }

  /// Get user ID
  String? getUserId() {
    return _prefs.getString(_userIdKey);
  }

  /// Save user email
  Future<void> saveUserEmail(String email) async {
    await _prefs.setString(_userEmailKey, email);
  }

  /// Get user email
  String? getUserEmail() {
    return _prefs.getString(_userEmailKey);
  }

  /// Save user display name
  Future<void> saveUserDisplayName(String displayName) async {
    await _prefs.setString(_userDisplayNameKey, displayName);
  }

  /// Get user display name
  String? getUserDisplayName() {
    return _prefs.getString(_userDisplayNameKey);
  }

  /// Save user verified status
  Future<void> saveUserVerified(bool verified) async {
    await _prefs.setBool(_userVerifiedKey, verified);
  }

  /// Get user verified status
  bool getUserVerified() {
    return _prefs.getBool(_userVerifiedKey) ?? false;
  }

  /// Save FCM device token
  Future<void> saveDeviceToken(String deviceToken) async {
    await _prefs.setString(_deviceTokenKey, deviceToken);
  }

  /// Get FCM device token
  String? getDeviceToken() {
    return _prefs.getString(_deviceTokenKey);
  }

  /// Get push installation ID
  String? getInstallationId() {
    return _prefs.getString(_installationIdKey);
  }

  /// Save push installation ID
  Future<void> saveInstallationId(String installationId) async {
    await _prefs.setString(_installationIdKey, installationId);
  }

  /// Get existing installation ID or create a new one.
  Future<String> getOrCreateInstallationId() async {
    final existing = getInstallationId();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final random = Random.secure();
    final randomPart = List.generate(
      4,
      (_) => random.nextInt(1 << 16).toRadixString(16).padLeft(4, '0'),
    ).join();
    final installationId =
        '${DateTime.now().microsecondsSinceEpoch}-$randomPart';

    // Persist once and reuse across sessions so backend can treat this as a
    // stable push installation identity (independent from auth token refreshes).
    await saveInstallationId(installationId);
    return installationId;
  }

  /// Save all user data at once
  Future<void> saveUserData({
    required String userId,
    required String token,
    String? email,
    String? displayName,
    bool verified = false,
  }) async {
    await saveUserId(userId);
    await saveToken(token);
    if (email != null) await saveUserEmail(email);
    if (displayName != null) await saveUserDisplayName(displayName);
    await saveUserVerified(verified);
  }

  /// Clear all stored data
  Future<void> clearAll() async {
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_userIdKey);
    await _prefs.remove(_userEmailKey);
    await _prefs.remove(_userDisplayNameKey);
    await _prefs.remove(_userVerifiedKey);
    // Keep device token because FCM issues it per app installation; clearing it
    // on logout would force unnecessary re-registration churn.
  }
}

/// Provider for SharedPreferences instance
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in main.dart',
  );
});

/// Provider for TokenStorage
final tokenStorageProvider = Provider<TokenStorage>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return TokenStorage(prefs);
});
