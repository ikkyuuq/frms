/// Unified notification service for the FRMS mobile app.
///
/// Combines **Firebase Cloud Messaging** (FCM) for push delivery with
/// **awesome_notifications** for local presentation, action buttons, and
/// foreground display.
///
/// ### Key responsibilities
/// - Initialize the `awesome_notifications` plugin and FCM listeners.
/// - Show local notifications when a push arrives in the foreground.
/// - Add **Accept / Reject** action buttons to team-assignment notifications.
/// - Broadcast emergency-related notification data on
///   [emergencyNotificationStream] so the map view can focus on the location.
/// - Expose [actionStream] for handling user taps and button presses globally.
///
/// This is a singleton — use `NotificationService()` to obtain the instance.
library;

import 'dart:async';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Manages local and push notifications.
///
/// Implemented as a singleton because awesome_notifications requires a single
/// global listener registration. Obtain the instance with `NotificationService()`.
class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  bool _isInitialized = false;

  /// Notification channel key
  static const String _channelKey = 'flood_alerts';

  /// Stream controller for emergency notification events (foreground).
  /// Broadcasts for ANY notification containing an emergency_id,
  /// so the UI can navigate to the map and focus on the emergency location.
  final _emergencyNotificationController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get emergencyNotificationStream =>
      _emergencyNotificationController.stream;

  /// Stream controller for notification actions (taps, accept/reject buttons)
  static final StreamController<ReceivedAction> _actionStreamController =
      StreamController<ReceivedAction>.broadcast();
  static Stream<ReceivedAction> get actionStream =>
      _actionStreamController.stream;

  /// Initialize the notification service
  Future<void> initialize() async {
    if (_isInitialized) return;

    debugPrint('NotificationService: Initializing...');

    // Initialize awesome_notifications
    await AwesomeNotifications().initialize(
      // Use default app icon (null uses the app's launcher icon)
      null,
      [
        NotificationChannel(
          channelKey: _channelKey,
          channelName: 'Flood Alerts',
          channelDescription: 'High priority notifications for flood alerts',
          defaultColor: const Color(0xFF2196F3),
          ledColor: Colors.blue,
          importance: NotificationImportance.High,
          playSound: true,
          enableVibration: true,
          enableLights: true,
        ),
      ],
      debug: kDebugMode,
    );

    // Set up listeners for notification events
    await AwesomeNotifications().setListeners(
      onActionReceivedMethod: _onActionReceivedMethod,
      onNotificationCreatedMethod: _onNotificationCreatedMethod,
      onNotificationDisplayedMethod: _onNotificationDisplayedMethod,
      onDismissActionReceivedMethod: _onDismissActionReceivedMethod,
    );

    // Set up FCM message handlers
    _setupMessageHandlers();

    // Set foreground notification presentation options (iOS)
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    _isInitialized = true;
    debugPrint('NotificationService: Initialized successfully');
  }

  /// Handle notification action (tap)
  @pragma("vm:entry-point")
  static Future<void> _onActionReceivedMethod(
    ReceivedAction receivedAction,
  ) async {
    debugPrint(
      'NotificationService: Notification tapped - ${receivedAction.title}',
    );
    debugPrint('  Payload: ${receivedAction.payload}');

    _actionStreamController.add(receivedAction);
  }

  /// Handle notification created
  @pragma("vm:entry-point")
  static Future<void> _onNotificationCreatedMethod(
    ReceivedNotification receivedNotification,
  ) async {
    debugPrint(
      'NotificationService: Notification created - ${receivedNotification.title}',
    );
  }

  /// Handle notification displayed
  @pragma("vm:entry-point")
  static Future<void> _onNotificationDisplayedMethod(
    ReceivedNotification receivedNotification,
  ) async {
    debugPrint(
      'NotificationService: Notification displayed - ${receivedNotification.title}',
    );
  }

  /// Handle notification dismissed
  @pragma("vm:entry-point")
  static Future<void> _onDismissActionReceivedMethod(
    ReceivedAction receivedAction,
  ) async {
    debugPrint(
      'NotificationService: Notification dismissed - ${receivedAction.title}',
    );
  }

  /// Set up FCM message handlers
  void _setupMessageHandlers() {
    // Handle foreground messages
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Handle when user taps notification (app was in background)
    FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

    // Check if app was opened from a notification
    _checkInitialMessage();
  }

  /// Handle foreground messages - show local notification
  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    debugPrint('NotificationService: Foreground message received');
    debugPrint('  Title: ${message.notification?.title}');
    debugPrint('  Body: ${message.notification?.body}');
    debugPrint('  Data: ${message.data}');

    final notification = message.notification;

    // Try notification payload first, fallback to data payload
    String title;
    String body;

    if (notification != null) {
      title = notification.title ?? 'Alert';
      body = notification.body ?? '';
    } else if (message.data.isNotEmpty) {
      // Fallback to data payload (for data-only messages)
      title = (message.data['title'] as String?) ?? 'Alert';
      body = (message.data['body'] as String?) ?? '';
    } else {
      debugPrint('NotificationService: No notification content to display');
      return;
    }

    // Check if this notification is related to an emergency
    final hasEmergencyId = message.data['emergency_id'] != null;
    final isTeamAssignment =
        message.data['type'] == 'emergency_assignment' ||
        message.data['type'] == 'team_assignment';

    if (hasEmergencyId) {
      // Broadcast so the UI can navigate to map + focus on location
      _emergencyNotificationController.add(message.data);
    }

    // Show notification using awesome_notifications
    // Only team assignments get Accept/Reject action buttons
    await _showLocalNotification(
      id: message.hashCode,
      title: title,
      body: body,
      payload: message.data.map((k, v) => MapEntry(k, v.toString())),
      isTeamAssignment: isTeamAssignment,
    );
  }

  /// Show a local notification using awesome_notifications
  Future<void> _showLocalNotification({
    required int id,
    required String title,
    required String body,
    Map<String, String>? payload,
    bool isTeamAssignment = false,
  }) async {
    List<NotificationActionButton>? actionButtons;

    // Only team assignment notifications get Accept/Reject buttons
    if (isTeamAssignment) {
      actionButtons = [
        NotificationActionButton(
          key: 'ACCEPT_ASSIGNMENT',
          label: 'Accept',
          color: Colors.green,
        ),
        NotificationActionButton(
          key: 'REJECT_ASSIGNMENT',
          label: 'Reject',
          color: Colors.red,
        ),
      ];
    }

    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: _channelKey,
        title: title,
        body: body,
        payload: payload,
        wakeUpScreen: true,
        criticalAlert: true,
      ),
      actionButtons: actionButtons,
    );

    debugPrint('NotificationService: Local notification shown - $title');
  }

  /// Handle notification tap (app was in background)
  void _handleNotificationTap(RemoteMessage message) {
    debugPrint('NotificationService: Notification tapped (from background)');
    debugPrint('  Data: ${message.data}');

    // Any notification with emergency_id → broadcast so UI navigates to map
    final hasEmergencyId = message.data['emergency_id'] != null;
    if (hasEmergencyId) {
      _emergencyNotificationController.add(message.data);
    }
  }

  /// Check if app was opened from a terminated state via notification
  Future<void> _checkInitialMessage() async {
    final initialMessage = await _messaging.getInitialMessage();

    if (initialMessage != null) {
      debugPrint('NotificationService: App opened from terminated state');
      debugPrint('  Data: ${initialMessage.data}');

      final hasEmergencyId = initialMessage.data['emergency_id'] != null;

      if (hasEmergencyId) {
        // We delay slightly to let the app initialize before broadcasting
        Future.delayed(const Duration(milliseconds: 500), () {
          _emergencyNotificationController.add(initialMessage.data);
        });
      }
    }
  }

  /// Get the current FCM token
  Future<String?> getToken() async {
    return _messaging.getToken();
  }

  /// Subscribe to a topic
  Future<void> subscribeToTopic(String topic) async {
    await _messaging.subscribeToTopic(topic);
    debugPrint('NotificationService: Subscribed to topic: $topic');
  }

  /// Unsubscribe from a topic
  Future<void> unsubscribeFromTopic(String topic) async {
    await _messaging.unsubscribeFromTopic(topic);
    debugPrint('NotificationService: Unsubscribed from topic: $topic');
  }

  /// Request notification permission
  Future<bool> requestPermission() async {
    final isAllowed = await AwesomeNotifications().isNotificationAllowed();
    if (!isAllowed) {
      return AwesomeNotifications().requestPermissionToSendNotifications();
    }
    return true;
  }
}

/// Provider for NotificationService
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});
