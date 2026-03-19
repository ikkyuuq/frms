/// Barrel export for core services.
///
/// Import this file to access all service classes and their Riverpod providers:
/// ```dart
/// import 'package:fms/core/services/services.dart';
/// ```
///
/// Exports:
/// - [AuthApiService] — backend auth API communication
/// - [LocationService] — geolocation tracking and backend sync
/// - [NotificationService] — FCM + awesome_notifications
/// - [SocialAuthService] — Google / Facebook / Apple sign-in
/// - [TokenStorage] — secure local token & user data persistence
library;

export 'auth_api_service.dart';
export 'background_location_service.dart';
export 'location_service.dart';
export 'notification_service.dart';
export 'social_auth_service.dart';
export 'token_storage.dart';
