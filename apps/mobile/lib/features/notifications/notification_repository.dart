import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/network/api_client.dart';
import 'notification_model.dart';

/// Repository for notification API operations.
///
/// All endpoints use the auth context from the token — no user ID
/// is passed in the request path or body.
class NotificationRepository {
  NotificationRepository(this._api);

  final ApiClient _api;

  /// Fetch all notifications with alerts for the authenticated user.
  /// NEW: GET /api/v1/notifications (no firebase_uid — server uses auth context).
  Future<List<NotificationItem>> getNotifications() async {
    final response = await _api.get<Map<String, dynamic>>(
      '/api/v1/notifications',
    );

    final data = response['data'] as List<dynamic>?;
    if (data == null) return [];

    return data
        .map((json) => NotificationItem.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Get unread notifications count for the authenticated user.
  /// NEW: GET /api/v1/notifications/unread-count (no firebase_uid).
  Future<int> getUnreadCount() async {
    final response = await _api.get<Map<String, dynamic>>(
      '/api/v1/notifications/unread-count',
    );

    final data = response['data'] as Map<String, dynamic>?;
    return data?['unread_count'] as int? ?? 0;
  }

  /// Mark a single notification as read.
  /// PUT /api/v1/notifications/{id}/read (unchanged).
  Future<void> markAsRead(String notificationId) async {
    await _api.put<Map<String, dynamic>>(
      '/api/v1/notifications/$notificationId/read',
    );
  }

  /// Mark all notifications as read for the authenticated user.
  /// NEW: PUT /api/v1/notifications/mark-all-read (no firebase_uid).
  Future<void> markAllAsRead() async {
    await _api.put<Map<String, dynamic>>('/api/v1/notifications/mark-all-read');
  }
}

/// Provider for NotificationRepository
final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final api = ref.watch(apiClientProvider);
  return NotificationRepository(api);
});
