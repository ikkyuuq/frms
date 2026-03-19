/// Geolocation tracking service that syncs the user's position with the
/// FMS backend.
///
/// Background tracking is delegated to [BackgroundLocationService], which runs
/// as an Android foreground service so tracking can continue after task removal
/// and device reboot.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../network/api_client.dart';
import '../network/api_exception.dart';
import 'background_location_service.dart';

/// Tracks the user's GPS position and pushes significant location changes
/// to the backend.
class LocationService {
  LocationService(this._apiClient);

  final ApiClient _apiClient;

  /// Minimum distance in meters before sending update to backend.
  static const double defaultMinDistanceMeters = 100;

  /// Last known position sent by manual update.
  Position? _lastSentPosition;

  /// Whether tracking is currently enabled.
  bool _isTracking = false;

  /// Whether tracking is active.
  bool get isTracking => _isTracking;

  /// Last sent position.
  Position? get lastSentPosition => _lastSentPosition;

  /// Start persistent background tracking.
  Future<void> startTracking({double? minDistanceMeters}) async {
    if (_isTracking) {
      debugPrint('LocationService: Already tracking');
      return;
    }

    final hasPermission = await _checkPermissions(requireAlways: true);
    if (!hasPermission) {
      debugPrint(
        'LocationService: Missing required permissions for background tracking',
      );
      return;
    }

    final minDistance = minDistanceMeters ?? defaultMinDistanceMeters;
    await BackgroundLocationService.startTracking(
      minDistanceMeters: minDistance,
    );
    _isTracking = true;

    debugPrint(
      'LocationService: Background tracking started (minDistance=${minDistance}m)',
    );
  }

  /// Stop persistent background tracking.
  void stopTracking() {
    debugPrint('LocationService: Stopping tracking');
    _isTracking = false;
    BackgroundLocationService.stopTracking();
  }

  /// Manually update location once.
  Future<void> updateLocationNow() async {
    final hasPermission = await _checkPermissions(requireAlways: false);
    if (!hasPermission) {
      debugPrint('LocationService: No permission for manual update');
      return;
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      await _updateLocationOnBackend(position.latitude, position.longitude);
      _lastSentPosition = position;

      debugPrint(
        'LocationService: Manual location updated: ${position.latitude}, ${position.longitude}',
      );
    } catch (error) {
      debugPrint('LocationService: Error in manual update: $error');
      rethrow;
    }
  }

  /// Update location on backend.
  Future<void> _updateLocationOnBackend(
    double latitude,
    double longitude,
  ) async {
    try {
      await _apiClient.put<Map<String, dynamic>>(
        '/api/v1/user/location',
        data: {'latitude': latitude, 'longitude': longitude},
      );
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException(message: 'Failed to update location: $error');
    }
  }

  /// Check and request permissions.
  ///
  /// When [requireAlways] is true, this enforces Android "Allow all the time"
  /// permission to guarantee background tracking stability after app removal and
  /// reboot.
  Future<bool> _checkPermissions({required bool requireAlways}) async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      debugPrint('LocationService: Location services disabled');
      return false;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        debugPrint('LocationService: Permission denied');
        return false;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      debugPrint('LocationService: Permission denied forever');
      return false;
    }

    if (requireAlways && permission != LocationPermission.always) {
      debugPrint(
        'LocationService: Background tracking requires "Allow all the time" permission',
      );
      return false;
    }

    return true;
  }

  /// Dispose resources.
  void dispose() {
    stopTracking();
  }
}

/// Provider for LocationService.
final locationServiceProvider = Provider<LocationService>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  final service = LocationService(apiClient);

  ref.onDispose(service.dispose);

  return service;
});

/// Provider to control location tracking state.
class LocationTrackingNotifier extends Notifier<bool> {
  @override
  bool build() {
    return false;
  }

  /// Start tracking.
  Future<void> startTracking({double? minDistanceMeters}) async {
    final service = ref.read(locationServiceProvider);
    await service.startTracking(minDistanceMeters: minDistanceMeters);
    state = service.isTracking;
  }

  /// Stop tracking.
  void stopTracking() {
    ref.read(locationServiceProvider).stopTracking();
    state = false;
  }

  /// Toggle tracking.
  Future<void> toggle({double? minDistanceMeters}) async {
    if (state) {
      stopTracking();
    } else {
      await startTracking(minDistanceMeters: minDistanceMeters);
    }
  }

  /// Force update location now.
  Future<void> updateNow() async {
    final service = ref.read(locationServiceProvider);
    await service.updateLocationNow();
  }
}

/// Provider for location tracking state.
final locationTrackingProvider =
    NotifierProvider<LocationTrackingNotifier, bool>(
      LocationTrackingNotifier.new,
    );
