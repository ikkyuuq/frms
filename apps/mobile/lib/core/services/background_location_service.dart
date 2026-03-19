library;

import 'dart:async';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:fms/firebase_options.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs resilient background location tracking on Android using a foreground
/// service that survives task removal and can auto-start after reboot.
class BackgroundLocationService {
  static const String _trackingEnabledKey = 'bg_location_tracking_enabled';
  static const String _minDistanceKey = 'bg_location_min_distance_meters';
  static const String _apiBaseUrlKey = 'bg_location_api_base_url';
  static const String _jwtTokenKey = 'jwt_token';
  static const String _lastSentLatKey = 'bg_location_last_sent_lat';
  static const String _lastSentLngKey = 'bg_location_last_sent_lng';
  static const String _eventStartTracking = 'startTracking';
  static const String _eventStopService = 'stopService';
  static const String _eventServiceReady = 'serviceReady';
  static const String _notificationChannelId = 'frms_location_tracking';
  static const int _foregroundNotificationId = 1200;
  static const double _defaultMinDistanceMeters = 100;

  static final FlutterBackgroundService _service = FlutterBackgroundService();

  /// Configures the service. Must be called from `main()` on every app launch.
  static Future<void> configure({required String apiBaseUrl}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiBaseUrlKey, apiBaseUrl);

    await _service.configure(
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: _onServiceStart,
        onBackground: _onIosBackground,
      ),
      androidConfiguration: AndroidConfiguration(
        onStart: _onServiceStart,
        autoStart: false,
        isForegroundMode: true,
        foregroundServiceTypes: [AndroidForegroundType.location],
        notificationChannelId: _notificationChannelId,
        initialNotificationTitle: 'FRMS location tracking',
        initialNotificationContent: 'Preparing background tracking',
        foregroundServiceNotificationId: _foregroundNotificationId,
      ),
    );
  }

  /// Starts resilient background tracking.
  static Future<void> startTracking({
    double minDistanceMeters = _defaultMinDistanceMeters,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_trackingEnabledKey, true);
    await prefs.setDouble(_minDistanceKey, minDistanceMeters);

    final isRunning = await _service.isRunning();
    if (!isRunning) {
      await _service.startService();
      return;
    }

    _service.invoke(_eventStartTracking, {
      'minDistanceMeters': minDistanceMeters,
    });
  }

  /// Stops the background service and tracking.
  static Future<void> stopTracking() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_trackingEnabledKey, false);

    final isRunning = await _service.isRunning();
    if (!isRunning) {
      return;
    }

    _service.invoke(_eventStopService);
  }

  /// Returns whether background tracking is enabled.
  static Future<bool> isTrackingEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_trackingEnabledKey) ?? false;
  }

  @pragma('vm:entry-point')
  static Future<bool> _onIosBackground(ServiceInstance service) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    return true;
  }

  @pragma('vm:entry-point')
  static Future<void> _onServiceStart(ServiceInstance service) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();

    await _initializeFirebaseIfNeeded();

    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_trackingEnabledKey) ?? false;

    if (service is AndroidServiceInstance) {
      await service.setAsForegroundService();
      await service.setForegroundNotificationInfo(
        title: 'FRMS location tracking',
        content: enabled
            ? 'Tracking location in background'
            : 'Tracking disabled',
      );
    }

    StreamSubscription<Position>? positionSubscription;

    Future<void> stopPositionSubscription() async {
      await positionSubscription?.cancel();
      positionSubscription = null;
    }

    Future<void> startPositionSubscription() async {
      await stopPositionSubscription();

      final trackingEnabled = prefs.getBool(_trackingEnabledKey) ?? false;
      if (!trackingEnabled) {
        return;
      }

      if (!await Geolocator.isLocationServiceEnabled()) {
        if (service is AndroidServiceInstance) {
          await service.setForegroundNotificationInfo(
            title: 'FRMS location tracking',
            content: 'Enable location services to continue tracking',
          );
        }
        return;
      }

      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always) {
        if (service is AndroidServiceInstance) {
          await service.setForegroundNotificationInfo(
            title: 'FRMS location tracking',
            content: 'Grant "Allow all the time" location permission',
          );
        }
        return;
      }

      final minDistanceMeters =
          prefs.getDouble(_minDistanceKey) ?? _defaultMinDistanceMeters;

      final locationSettings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: (minDistanceMeters / 2).round(),
        intervalDuration: const Duration(seconds: 20),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'FRMS location tracking',
          notificationText:
              'Location sharing is active for emergency monitoring',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );

      positionSubscription =
          Geolocator.getPositionStream(
            locationSettings: locationSettings,
          ).listen(
            (position) async {
              await _uploadIfSignificant(
                prefs: prefs,
                position: position,
                service: service,
                forceUpdate: false,
              );
            },
            onError: (Object error) async {
              debugPrint(
                'BackgroundLocationService: Position stream error: $error',
              );
              if (service is AndroidServiceInstance) {
                await service.setForegroundNotificationInfo(
                  title: 'FRMS location tracking',
                  content: 'Waiting for location updates',
                );
              }
            },
          );

      try {
        final initialPosition = await Geolocator.getCurrentPosition(
          locationSettings: locationSettings,
        );
        await _uploadIfSignificant(
          prefs: prefs,
          position: initialPosition,
          service: service,
          forceUpdate: true,
        );
      } catch (error) {
        debugPrint('BackgroundLocationService: Initial position error: $error');
      }
    }

    service.on(_eventStartTracking).listen((payload) async {
      final minDistanceMeters =
          (payload?['minDistanceMeters'] as num?)?.toDouble() ??
          _defaultMinDistanceMeters;

      await prefs.setBool(_trackingEnabledKey, true);
      await prefs.setDouble(_minDistanceKey, minDistanceMeters);
      await startPositionSubscription();
    });

    service.on(_eventStopService).listen((_) async {
      await prefs.setBool(_trackingEnabledKey, false);
      await stopPositionSubscription();
      await service.stopSelf();
    });

    if (!enabled) {
      await service.stopSelf();
      return;
    }

    await startPositionSubscription();
    service.invoke(_eventServiceReady);
  }

  static Future<void> _uploadIfSignificant({
    required SharedPreferences prefs,
    required Position position,
    required ServiceInstance service,
    required bool forceUpdate,
  }) async {
    final minDistanceMeters =
        prefs.getDouble(_minDistanceKey) ?? _defaultMinDistanceMeters;

    final lastLat = prefs.getDouble(_lastSentLatKey);
    final lastLng = prefs.getDouble(_lastSentLngKey);

    if (!forceUpdate && lastLat != null && lastLng != null) {
      final distance = Geolocator.distanceBetween(
        lastLat,
        lastLng,
        position.latitude,
        position.longitude,
      );

      if (distance < minDistanceMeters) {
        return;
      }
    }

    final uploadSucceeded = await _uploadLocation(
      prefs: prefs,
      latitude: position.latitude,
      longitude: position.longitude,
    );

    if (!uploadSucceeded) {
      return;
    }

    await prefs.setDouble(_lastSentLatKey, position.latitude);
    await prefs.setDouble(_lastSentLngKey, position.longitude);

    if (service is AndroidServiceInstance) {
      final now = DateTime.now();
      final hh = now.hour.toString().padLeft(2, '0');
      final mm = now.minute.toString().padLeft(2, '0');
      await service.setForegroundNotificationInfo(
        title: 'FRMS location tracking',
        content: 'Last update at $hh:$mm',
      );
    }
  }

  static Future<bool> _uploadLocation({
    required SharedPreferences prefs,
    required double latitude,
    required double longitude,
  }) async {
    final baseUrl = prefs.getString(_apiBaseUrlKey);
    if (baseUrl == null || baseUrl.isEmpty) {
      debugPrint('BackgroundLocationService: Missing API base URL');
      return false;
    }

    String? token = await _resolveAuthToken(prefs, forceRefresh: false);
    if (token == null || token.isEmpty) {
      debugPrint('BackgroundLocationService: Missing auth token');
      return false;
    }

    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ),
    );

    Future<void> upload() {
      return dio.put<Map<String, dynamic>>(
        '/api/v1/user/location',
        data: {'latitude': latitude, 'longitude': longitude},
      );
    }

    try {
      await upload();
      return true;
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) {
        debugPrint(
          'BackgroundLocationService: Upload failed (${error.response?.statusCode}): ${error.message}',
        );
        return false;
      }

      token = await _resolveAuthToken(prefs, forceRefresh: true);
      if (token == null || token.isEmpty) {
        return false;
      }

      dio.options.headers['Authorization'] = 'Bearer $token';

      try {
        await upload();
        return true;
      } on DioException catch (retryError) {
        debugPrint(
          'BackgroundLocationService: Retry upload failed (${retryError.response?.statusCode}): ${retryError.message}',
        );
        return false;
      }
    }
  }

  static Future<void> _initializeFirebaseIfNeeded() async {
    try {
      Firebase.app();
    } catch (_) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  }

  static Future<String?> _resolveAuthToken(
    SharedPreferences prefs, {
    required bool forceRefresh,
  }) async {
    try {
      await _initializeFirebaseIfNeeded();
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final token = await user.getIdToken(forceRefresh);
        if (token != null && token.isNotEmpty) {
          await prefs.setString(_jwtTokenKey, token);
          return token;
        }
      }
    } catch (error) {
      debugPrint('BackgroundLocationService: Token refresh failed: $error');
    }

    return prefs.getString(_jwtTokenKey);
  }
}
