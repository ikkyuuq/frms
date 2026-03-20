import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/router/router.dart';
import 'package:fms/core/services/services.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/firebase_options.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Background message handler - must be top-level function
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Firebase will automatically show notification for background messages
  // that contain a notification payload
  debugPrint('Background message received: ${message.messageId}');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables
  await _setupEnvironment();

  // Initialize SharedPreferences
  final sharedPreferences = await SharedPreferences.getInstance();

  // Initialize Firebase before accessing any Firebase services
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Run app wrapped in ProviderScope for Riverpod
  runApp(
    ProviderScope(
      overrides: [
        // Override the SharedPreferences provider with the initialized instance
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
      ],
      child: const App(),
    ),
  );

  // Keep startup non-blocking on slower devices.
  // These services are still initialized with the same behavior.
  _bootstrapStartupServices(sharedPreferences);
}

void _bootstrapStartupServices(SharedPreferences sharedPreferences) {
  final messaging = FirebaseMessaging.instance;

  messaging.onTokenRefresh.listen(
    (newToken) => _cacheFcmToken(sharedPreferences, newToken, refreshed: true),
    onError: (Object error, StackTrace stackTrace) {
      debugPrint('FCM token refresh listener error: $error');
    },
  );

  unawaited(_requestLocationPermissionSafely());
  unawaited(_initializeNotificationStack(messaging, sharedPreferences));
}

Future<void> _requestLocationPermissionSafely() async {
  try {
    await Geolocator.requestPermission().timeout(const Duration(seconds: 10));
  } on TimeoutException {
    debugPrint('Location permission request timed out');
  } catch (e) {
    debugPrint('Location permission request failed: $e');
  }
}

Future<void> _initializeNotificationStack(
  FirebaseMessaging messaging,
  SharedPreferences sharedPreferences,
) async {
  final notificationService = NotificationService();

  try {
    await notificationService.initialize().timeout(const Duration(seconds: 10));
  } on TimeoutException {
    debugPrint('Notification service initialization timed out');
    return;
  } catch (e) {
    debugPrint('Notification service initialization failed: $e');
    return;
  }

  try {
    await notificationService.requestPermission().timeout(
      const Duration(seconds: 10),
    );
  } on TimeoutException {
    debugPrint('Notification permission request timed out');
  } catch (e) {
    debugPrint('Notification permission request failed: $e');
  }

  try {
    await messaging
        .requestPermission(
          alert: true,
          announcement: true,
          badge: true,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
          sound: true,
        )
        .timeout(const Duration(seconds: 10));
  } on TimeoutException {
    debugPrint('FCM permission request timed out');
  } catch (e) {
    debugPrint('FCM permission request failed: $e');
  }

  try {
    final fcmToken = await messaging.getToken().timeout(
      const Duration(seconds: 10),
    );
    if (fcmToken != null) {
      await _cacheFcmToken(sharedPreferences, fcmToken);
    }
  } on TimeoutException {
    debugPrint('FCM token retrieval timed out');
  } catch (e) {
    debugPrint('FCM token retrieval failed: $e');
  }
}

Future<void> _cacheFcmToken(
  SharedPreferences sharedPreferences,
  String token, {
  bool refreshed = false,
}) async {
  await sharedPreferences.setString('fcm_device_token', token);
  final event = refreshed ? 'refreshed' : 'cached';
  debugPrint('FCM Token $event: ${token.substring(0, 20)}...');
}

Future<void> _setupEnvironment() async {
  // Load environment-specific .env file:
  // - Release builds always load .env.prod
  // - Debug/profile builds load .env.dev (or override with --dart-define=APP_ENV=prod)
  const envOverride = String.fromEnvironment('APP_ENV', defaultValue: '');
  final String envFile;
  if (kReleaseMode) {
    envFile = '.env.prod';
  } else if (envOverride == 'prod' || envOverride == 'production') {
    envFile = '.env.prod';
  } else {
    envFile = '.env.dev';
  }

  await dotenv.load(fileName: envFile);
  debugPrint('Loaded environment: $envFile');

  // Setup Mapbox access token
  final mapboxToken = dotenv.env['MAPBOX_ACCESS_TOKEN'];
  if (mapboxToken != null && mapboxToken.isNotEmpty) {
    MapboxOptions.setAccessToken(mapboxToken);
  }
}

/// Main App widget
///
/// Uses ConsumerWidget to access the router provider which handles:
/// - Auth-based redirects (login required for protected routes)
/// - Navigation bar visibility (hidden on auth screens)
/// - Automatic refresh when auth state changes
class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'FMS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
