/// Environment configuration for the FMS app
///
/// Reads most values from the loaded .env file (via flutter_dotenv) and
/// uses Firebase defaults from firebase_options.dart where available.
/// The correct .env file (.env.dev or .env.prod) is loaded in main.dart
/// based on build mode:
/// - Debug/profile: .env.dev (override with --dart-define=APP_ENV=prod)
/// - Release: .env.prod
///
/// Usage:
/// ```dart
/// final apiUrl = AppEnvironment.apiBaseUrl;
/// ```
library;

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:fms/firebase_options.dart';

/// Configuration class that reads general values from the loaded .env file
class EnvironmentConfig {
  const EnvironmentConfig._();

  /// Base URL for API requests
  static String get apiBaseUrl =>
      // Android emulator fallback keeps local onboarding working without .env.
      dotenv.env['API_BASE_URL'] ?? 'http://10.0.2.2:8080';

  /// Firebase Realtime Database URL
  static String get firebaseDatabaseUrl =>
      dotenv.env['FIREBASE_DATABASE_URL'] ??
      DefaultFirebaseOptions.currentPlatform.databaseURL ??
      '';

  /// Whether to enable debug logging
  static bool get enableDebugLogging =>
      dotenv.env['DEBUG_LOGGING']?.toLowerCase() == 'true';

  /// Whether to enable analytics collection
  static bool get enableAnalytics =>
      dotenv.env['ENABLE_ANALYTICS']?.toLowerCase() == 'true';

  /// Whether to enable crash reporting
  static bool get enableCrashReporting =>
      dotenv.env['ENABLE_CRASH_REPORTING']?.toLowerCase() == 'true';

  /// API request timeout in seconds
  static int get apiTimeoutSeconds =>
      int.tryParse(dotenv.env['API_TIMEOUT_SECONDS'] ?? '') ?? 30;

  /// Default cache TTL in minutes
  static int get cacheTTLMinutes =>
      int.tryParse(dotenv.env['CACHE_TTL_MINUTES'] ?? '') ?? 5;
}

/// Global accessor for current environment configuration
///
/// Usage: `AppEnvironment.apiBaseUrl`
class AppEnvironment {
  AppEnvironment._();

  /// Base URL for API requests
  static String get apiBaseUrl => EnvironmentConfig.apiBaseUrl;

  /// Firebase Realtime Database URL
  static String get firebaseDatabaseUrl =>
      EnvironmentConfig.firebaseDatabaseUrl;

  /// Whether debug logging is enabled
  static bool get enableDebugLogging => EnvironmentConfig.enableDebugLogging;

  /// API request timeout in seconds
  static int get apiTimeoutSeconds => EnvironmentConfig.apiTimeoutSeconds;

  /// Default cache TTL in minutes
  static int get cacheTTLMinutes => EnvironmentConfig.cacheTTLMinutes;
}
