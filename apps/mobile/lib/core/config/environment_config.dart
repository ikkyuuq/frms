/// Environment configuration for the FMS app
///
/// This class provides centralized access to environment-specific configuration
/// including API endpoints, feature flags, and third-party service configurations.
///
/// Usage:
/// ```dart
/// final apiUrl = AppEnvironment.current.apiBaseUrl;
/// ```
///
/// To switch environments, set the `APP_ENV` environment variable:
/// - dev: Development environment (local/development server)
/// - staging: Staging environment (pre-production testing)
/// - prod: Production environment (live app)
///
/// Default is 'dev' if no environment is specified.
library;

import 'package:flutter/foundation.dart';

/// Environment types supported by the app
enum Environment {
  /// Development environment for local testing
  dev,

  /// Staging environment for pre-production testing
  staging,

  /// Production environment for live users
  prod,
}

/// Extension to get string representation of environment
extension EnvironmentExtension on Environment {
  String get name {
    switch (this) {
      case Environment.dev:
        return 'dev';
      case Environment.staging:
        return 'staging';
      case Environment.prod:
        return 'prod';
    }
  }
}

/// Configuration class containing all environment-specific settings
class EnvironmentConfig {
  const EnvironmentConfig({
    required this.environment,
    required this.apiBaseUrl,
    required this.firebaseDatabaseUrl,
    required this.enableDebugLogging,
    required this.enableAnalytics,
    required this.enableCrashReporting,
    required this.apiTimeoutSeconds,
    required this.cacheTTLMinutes,
  });

  /// Current environment type
  final Environment environment;

  /// Base URL for API requests
  final String apiBaseUrl;

  /// Firebase Realtime Database URL
  final String firebaseDatabaseUrl;

  /// Whether to enable debug logging
  final bool enableDebugLogging;

  /// Whether to enable analytics collection
  final bool enableAnalytics;

  /// Whether to enable crash reporting
  final bool enableCrashReporting;

  /// API request timeout in seconds
  final int apiTimeoutSeconds;

  /// Default cache TTL in minutes
  final int cacheTTLMinutes;

  /// Predefined configurations for each environment
  static const EnvironmentConfig dev = EnvironmentConfig(
    environment: Environment.dev,
    apiBaseUrl: 'https://fms.thekittipongpras.work',
    firebaseDatabaseUrl:
        'https://frms-1231f-default-rtdb.asia-southeast1.firebasedatabase.app',
    enableDebugLogging: true,
    enableAnalytics: false,
    enableCrashReporting: false,
    apiTimeoutSeconds: 30,
    cacheTTLMinutes: 5,
  );

  static const EnvironmentConfig staging = EnvironmentConfig(
    environment: Environment.staging,
    apiBaseUrl: 'https://fms-staging.thekittipongpras.work',
    firebaseDatabaseUrl:
        'https://frms-1231f-default-rtdb.asia-southeast1.firebasedatabase.app',
    enableDebugLogging: true,
    enableAnalytics: true,
    enableCrashReporting: true,
    apiTimeoutSeconds: 30,
    cacheTTLMinutes: 10,
  );

  static const EnvironmentConfig prod = EnvironmentConfig(
    environment: Environment.prod,
    apiBaseUrl: 'https://fms.thekittipongpras.work',
    firebaseDatabaseUrl:
        'https://frms-1231f-default-rtdb.asia-southeast1.firebasedatabase.app',
    enableDebugLogging: false,
    enableAnalytics: true,
    enableCrashReporting: true,
    apiTimeoutSeconds: 30,
    cacheTTLMinutes: 15,
  );

  /// Get configuration for a specific environment
  factory EnvironmentConfig.forEnvironment(Environment env) {
    switch (env) {
      case Environment.dev:
        return dev;
      case Environment.staging:
        return staging;
      case Environment.prod:
        return prod;
    }
  }

  /// Get configuration from environment variable or default to dev
  ///
  /// In production builds, this should be overridden to return prod config
  static EnvironmentConfig get current {
    if (kReleaseMode) {
      // Always use production config in release mode
      return prod;
    }

    // In debug/profile mode, check for environment override
    const envString = String.fromEnvironment('APP_ENV', defaultValue: 'dev');

    switch (envString.toLowerCase()) {
      case 'staging':
        return staging;
      case 'prod':
      case 'production':
        return prod;
      case 'dev':
      case 'development':
      default:
        return dev;
    }
  }
}

/// Global accessor for current environment configuration
///
/// Usage: `AppEnvironment.current.apiBaseUrl`
class AppEnvironment {
  AppEnvironment._();

  /// Current environment configuration
  static EnvironmentConfig get current => EnvironmentConfig.current;

  /// Check if running in development mode
  static bool get isDev => current.environment == Environment.dev;

  /// Check if running in staging mode
  static bool get isStaging => current.environment == Environment.staging;

  /// Check if running in production mode
  static bool get isProd => current.environment == Environment.prod;

  /// Check if debug logging is enabled
  static bool get enableDebugLogging => current.enableDebugLogging;
}
