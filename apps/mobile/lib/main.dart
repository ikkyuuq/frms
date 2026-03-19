/// Application entry point for the Flood Risk Monitoring System (FRMS).
///
/// This file bootstraps the Flutter app by performing the following
/// initialization sequence:
///
/// 1. Load environment variables from `.env.dev` or `.env.prod` based on build mode
/// 2. Initialize [SharedPreferences] for local key-value storage
/// 3. Initialize Firebase with platform-specific options
/// 4. Register the FCM background message handler
/// 5. Request device location permissions via [Geolocator]
/// 6. Initialize the [NotificationService] (awesome_notifications + FCM)
/// 7. Retrieve and persist the FCM device token
/// 8. Set the Mapbox access token for map rendering
/// 9. Wrap the [App] widget in a [ProviderScope] for Riverpod state management
///
/// The [App] widget uses [MaterialApp.router] with [GoRouter] for declarative
/// navigation and auth-based route guards.
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/config/config.dart';
import 'package:fms/core/router/router.dart';
import 'package:fms/core/services/services.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/firebase_options.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Top-level handler invoked when a push notification arrives while the app
/// is in the background or terminated.
///
/// Must be annotated with `@pragma('vm:entry-point')` so the Dart VM can
/// locate it in a separate isolate. Firebase automatically displays the
/// notification payload when present.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Background message received: ${message.messageId}');
}

/// Application entry point.
///
/// Performs all required platform and plugin initialization before handing
/// control to the [App] widget via [runApp].
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables
  await _setupEnvironment();

  // Initialize SharedPreferences
  final sharedPreferences = await SharedPreferences.getInstance();

  // Initialize Firebase before accessing any Firebase services
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Configure persistent background location service
  await BackgroundLocationService.configure(
    apiBaseUrl: AppEnvironment.apiBaseUrl,
  );

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  FirebaseMessaging messaging = FirebaseMessaging.instance;

  // Request location permission early
  await Geolocator.requestPermission();

  // Initialize notification service for foreground notifications
  final notificationService = NotificationService();
  await notificationService.initialize();

  // Request notification permission (awesome_notifications handles this)
  await notificationService.requestPermission();

  // Also request FCM permission for iOS
  await messaging.requestPermission(
    alert: true,
    announcement: true,
    badge: true,
    carPlay: false,
    criticalAlert: false,
    provisional: false,
    sound: true,
  );

  // Get FCM token and store it
  final fcmToken = await messaging.getToken();
  if (fcmToken != null) {
    await sharedPreferences.setString('fcm_device_token', fcmToken);
    debugPrint('FCM Token: ${fcmToken.substring(0, 20)}...');
  }

  // Listen for token refresh
  messaging.onTokenRefresh.listen((newToken) async {
    await sharedPreferences.setString('fcm_device_token', newToken);
    debugPrint('FCM Token refreshed: ${newToken.substring(0, 20)}...');
  });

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
}

/// Loads the appropriate `.env` file and configures the Mapbox access token.
///
/// Environment selection logic:
/// - Release builds always use `.env.prod`.
/// - Debug/profile builds default to `.env.dev` unless overridden via
///   `--dart-define=APP_ENV=prod` (or `production`).
Future<void> _setupEnvironment() async {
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
