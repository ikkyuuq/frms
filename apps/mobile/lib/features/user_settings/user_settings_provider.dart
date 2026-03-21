import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth.dart';
import 'user_settings_repository.dart';
import 'user_settings_state.dart';

/// User settings provider with auto-save functionality.
///
/// V2 changes:
/// - No longer passes firebase_uid to repository methods
/// - Uses updateNotificationChannels instead of updateNotification
/// - Removed updateEmail (managed via Firebase Auth)
///
/// Usage:
/// ```dart
/// // Watch settings
/// final settings = ref.watch(userSettingsProvider);
///
/// // Update display name (auto-saves)
/// ref.read(userSettingsProvider.notifier).updateDisplayName('New Name');
///
/// // Toggle notification (auto-saves)
/// ref.read(userSettingsProvider.notifier).togglePushNotification(true);
///
/// // Update radius (auto-saves with debounce)
/// ref.read(userSettingsProvider.notifier).updateNotifyRadius(25.0);
/// ```
class UserSettingsNotifier extends AsyncNotifier<UserSettingsState> {
  /// Debounce timer for slider values
  Timer? _debounceTimer;

  /// Debounce duration for continuous changes (like sliders)
  static const _debounceDuration = Duration(milliseconds: 500);

  UserSettingsRepository get _repository =>
      ref.read(userSettingsRepositoryProvider);

  @override
  Future<UserSettingsState> build() async {
    // Cancel debounce timer when provider is disposed
    ref.onDispose(() {
      _debounceTimer?.cancel();
    });

    // Load settings
    return _loadSettings();
  }

  /// Load settings from repository.
  /// No longer passes firebase_uid — server uses auth context from token.
  Future<UserSettingsState> _loadSettings() async {
    final authState = ref.watch(authProvider);

    if (authState is! Authenticated) {
      // Keep provider deterministic for signed-out sessions and app startup;
      // callers can render defaults without branching on auth state.
      return const UserSettingsState();
    }

    try {
      final settings = await _repository.fetchSettings();

      // Get display name from Firebase Auth if not set in backend
      final currentAuth = ref.read(authProvider);
      if (currentAuth is Authenticated && settings.displayName.isEmpty) {
        final displayName = currentAuth.user.displayName ?? '';
        if (displayName.isNotEmpty) {
          return settings.copyWith(displayName: displayName);
        }
      }

      return settings;
    } catch (e) {
      // Fail soft so settings UI still renders and can retry manually.
      return const UserSettingsState();
    }
  }

  /// Update display name with auto-save.
  /// Display name is managed through Firebase Auth profile,
  /// synced to backend on next token refresh.
  Future<void> updateDisplayName(String displayName) async {
    final currentState = state.value;
    if (currentState == null) return;

    // Skip if unchanged
    if (currentState.displayName == displayName) return;

    // Update state immediately (optimistic update)
    state = AsyncValue.data(
      currentState.copyWith(displayName: displayName, clearError: true),
    );

    try {
      await _repository.updateDisplayName(displayName);

      // Also update Firebase Auth display name
      final authState = ref.read(authProvider);
      if (authState is Authenticated) {
        await ref.read(authRepositoryProvider).updateDisplayName(displayName);
      }
    } catch (e) {
      // Revert on error
      state = AsyncValue.data(
        currentState.copyWith(error: 'Failed to update display name'),
      );
    }
  }

  /// Toggle push notifications with auto-save
  Future<void> togglePushNotification(bool enabled) async {
    await _updateNotificationType('push', enabled, (notifications) {
      return notifications.copyWith(pushEnabled: enabled);
    });
  }

  /// Toggle email notifications with auto-save
  Future<void> toggleEmailNotification(bool enabled) async {
    await _updateNotificationType('email', enabled, (notifications) {
      return notifications.copyWith(emailEnabled: enabled);
    });
  }

  /// Generic notification type update.
  /// Uses updateNotificationChannels (V2 API).
  Future<void> _updateNotificationType(
    String channel,
    bool enabled,
    NotificationSettings Function(NotificationSettings) updater,
  ) async {
    final currentState = state.value;
    if (currentState == null) return;

    final newNotifications = updater(currentState.notifications);

    // Skip if unchanged
    if (newNotifications == currentState.notifications) return;

    // Optimistic update
    state = AsyncValue.data(
      currentState.copyWith(notifications: newNotifications, clearError: true),
    );

    try {
      await _repository.updateNotificationChannels(newNotifications);
    } catch (e) {
      // Revert on error
      state = AsyncValue.data(
        currentState.copyWith(error: 'Failed to update $channel notifications'),
      );
    }
  }

  /// Update notify radius with debounced auto-save.
  ///
  /// This method debounces the save to avoid excessive API calls
  /// when the user is dragging a slider.
  void updateNotifyRadius(double radius) {
    final currentState = state.value;
    if (currentState == null) return;

    // Clamp radius to valid range
    final clampedRadius = radius.clamp(
      UserSettingsState.minNotifyRadius,
      UserSettingsState.maxNotifyRadius,
    );

    // Update state immediately for responsive UI
    state = AsyncValue.data(
      currentState.copyWith(notifyRadius: clampedRadius, clearError: true),
    );

    // Cancel previous debounce timer
    _debounceTimer?.cancel();

    // Start new debounce timer
    _debounceTimer = Timer(_debounceDuration, () {
      // Fire-and-forget save: UI already reflects optimistic value and any
      // persistence failure is surfaced through the state's error field.
      _saveNotifyRadius(clampedRadius);
    });
  }

  /// Actually save the notify radius after debounce
  Future<void> _saveNotifyRadius(double radius) async {
    final currentState = state.value;
    if (currentState == null) return;

    try {
      await _repository.updateNotifyRadius(radius);
    } catch (e) {
      state = AsyncValue.data(
        state.value!.copyWith(error: 'Failed to update notify radius'),
      );
    }
  }

  /// Clear any error message
  void clearError() {
    final currentState = state.value;
    if (currentState != null) {
      state = AsyncValue.data(currentState.copyWith(clearError: true));
    }
  }

  /// Refresh settings from server
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_loadSettings);
  }

  /// Clear settings (for logout)
  Future<void> clearSettings() async {
    await _repository.clearLocalSettings();
    state = const AsyncValue.data(UserSettingsState());
  }
}

/// Main user settings provider
final userSettingsProvider =
    AsyncNotifierProvider<UserSettingsNotifier, UserSettingsState>(
      UserSettingsNotifier.new,
    );

/// Convenience provider for settings error
final settingsErrorProvider = Provider<String?>((ref) {
  return ref.watch(userSettingsProvider).value?.error;
});

/// Convenience provider for display name
final displayNameProvider = Provider<String>((ref) {
  final settings = ref.watch(userSettingsProvider).value;
  if (settings != null && settings.displayName.isNotEmpty) {
    return settings.displayName;
  }

  // Fallback to auth display name
  final authState = ref.watch(authProvider);
  if (authState is Authenticated) {
    return authState.displayName;
  }

  return 'User';
});

/// Convenience provider for notify radius
final notifyRadiusProvider = Provider<double>((ref) {
  return ref.watch(userSettingsProvider).value?.notifyRadius ?? 10.0;
});
