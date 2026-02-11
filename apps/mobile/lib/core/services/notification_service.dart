import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Service for handling push notifications using awesome_notifications
class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  bool _isInitialized = false;

  /// Notification channel key
  static const String _channelKey = 'flood_alerts';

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
      debug: true,
    );

    // Set up listeners for notification events
    AwesomeNotifications().setListeners(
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
    // TODO: Navigate to relevant screen based on payload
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

    // Show notification using awesome_notifications
    await _showLocalNotification(
      id: message.hashCode,
      title: title,
      body: body,
      payload: message.data.map((k, v) => MapEntry(k, v.toString())),
    );
  }

  /// Show a local notification using awesome_notifications
  Future<void> _showLocalNotification({
    required int id,
    required String title,
    required String body,
    Map<String, String>? payload,
  }) async {
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        channelKey: _channelKey,
        title: title,
        body: body,
        payload: payload,
        notificationLayout: NotificationLayout.Default,
        wakeUpScreen: true,
        criticalAlert: true,
      ),
    );

    debugPrint('NotificationService: Local notification shown - $title');
  }

  /// Handle notification tap (app was in background)
  void _handleNotificationTap(RemoteMessage message) {
    debugPrint('NotificationService: Notification tapped (from background)');
    debugPrint('  Data: ${message.data}');
    // TODO: Navigate to relevant screen based on message data
  }

  /// Check if app was opened from a terminated state via notification
  Future<void> _checkInitialMessage() async {
    final initialMessage = await _messaging.getInitialMessage();

    if (initialMessage != null) {
      debugPrint('NotificationService: App opened from terminated state');
      debugPrint('  Data: ${initialMessage.data}');
      // TODO: Navigate to relevant screen based on message data
    }
  }

  /// Get the current FCM token
  Future<String?> getToken() async {
    return await _messaging.getToken();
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
      return await AwesomeNotifications()
          .requestPermissionToSendNotifications();
    }
    return true;
  }
}

/// Provider for NotificationService
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});
