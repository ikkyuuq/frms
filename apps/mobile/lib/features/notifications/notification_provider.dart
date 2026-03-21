import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/features/auth/auth.dart';
import 'notification_model.dart';
import 'notification_repository.dart';

/// State for notifications
class NotificationState {
  final List<NotificationItem> notifications;
  final int unreadCount;

  const NotificationState({
    this.notifications = const [],
    this.unreadCount = 0,
  });

  NotificationState copyWith({
    List<NotificationItem>? notifications,
    int? unreadCount,
  }) {
    return NotificationState(
      notifications: notifications ?? this.notifications,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }
}

/// Notification notifier using AsyncNotifier pattern.
/// No longer passes firebase_uid — all endpoints use auth context from token.
class NotificationNotifier extends AsyncNotifier<NotificationState> {
  @override
  Future<NotificationState> build() async {
    final authState = ref.watch(authProvider);

    if (authState is! Authenticated) {
      return const NotificationState();
    }

    final repository = ref.read(notificationRepositoryProvider);

    try {
      final notifications = await repository.getNotifications();
      // Compute unread locally from fetched list to keep badge and list snapshot
      // consistent even if unread-count endpoint lags briefly.
      final unreadCount = notifications.where((n) => !n.isRead).length;

      return NotificationState(
        notifications: notifications,
        unreadCount: unreadCount,
      );
    } catch (e) {
      // Return empty state on error, error will be in AsyncValue
      rethrow;
    }
  }

  /// Refresh notifications
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => build());
  }

  /// Mark a single notification as read
  Future<void> markAsRead(String notificationId) async {
    final repository = ref.read(notificationRepositoryProvider);

    try {
      await repository.markAsRead(notificationId);

      // Apply optimistic local update after server success to avoid full refetch
      // and keep swipe/tap interactions snappy.
      final currentState = state.value;
      if (currentState != null) {
        final updatedNotifications = currentState.notifications.map((n) {
          if (n.id == notificationId) {
            return n.copyWith(isRead: true);
          }
          return n;
        }).toList();

        state = AsyncValue.data(
          currentState.copyWith(
            notifications: updatedNotifications,
            unreadCount: updatedNotifications.where((n) => !n.isRead).length,
          ),
        );
      }
    } catch (e) {
      debugPrint('NotificationNotifier: Failed to mark as read: $e');
    }
  }

  /// Mark all notifications as read.
  /// No longer passes firebase_uid — server uses auth context.
  Future<void> markAllAsRead() async {
    final authState = ref.read(authProvider);
    if (authState is! Authenticated) return;

    final repository = ref.read(notificationRepositoryProvider);

    try {
      await repository.markAllAsRead();

      // Update local state
      final currentState = state.value;
      if (currentState != null) {
        final updatedNotifications = currentState.notifications
            .map((n) => n.copyWith(isRead: true))
            .toList();

        state = AsyncValue.data(
          currentState.copyWith(
            notifications: updatedNotifications,
            unreadCount: 0,
          ),
        );
      }
    } catch (e) {
      debugPrint('NotificationNotifier: Failed to mark all as read: $e');
    }
  }
}

/// Provider for notifications
final notificationProvider =
    AsyncNotifierProvider<NotificationNotifier, NotificationState>(
      NotificationNotifier.new,
    );

/// Provider for unread count only (for badge display)
final unreadNotificationCountProvider = Provider<int>((ref) {
  return ref.watch(notificationProvider).value?.unreadCount ?? 0;
});
