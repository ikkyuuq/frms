import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../network/api_client.dart';
import '../network/api_exception.dart';

/// Service for tracking user location and syncing with backend
/// Only sends updates when there's significant movement (default 100 meters)
class LocationService {
  final ApiClient _apiClient;

  /// Minimum distance in meters before sending update to backend
  static const double defaultMinDistanceMeters = 100.0;

  /// Last known position sent to backend
  Position? _lastSentPosition;

  /// Stream subscription for position updates
  StreamSubscription<Position>? _positionSubscription;

  /// Whether the service is currently tracking
  bool _isTracking = false;

  /// Minimum distance threshold (can be configured)
  double _minDistanceMeters = defaultMinDistanceMeters;

  LocationService(this._apiClient);

  /// Whether tracking is active
  bool get isTracking => _isTracking;

  /// Last sent position
  Position? get lastSentPosition => _lastSentPosition;

  /// Set the minimum distance threshold for updates
  void setMinDistance(double meters) {
    _minDistanceMeters = meters;
  }

  /// Start tracking location with significant movement detection
  Future<void> startTracking({
    double? minDistanceMeters,
    LocationAccuracy accuracy = LocationAccuracy.high,
  }) async {
    if (_isTracking) {
      debugPrint('LocationService: Already tracking');
      return;
    }

    if (minDistanceMeters != null) {
      _minDistanceMeters = minDistanceMeters;
    }

    // Check permissions
    final hasPermission = await _checkPermissions();
    if (!hasPermission) {
      debugPrint('LocationService: No permission to track location');
      return;
    }

    debugPrint(
      'LocationService: Starting tracking with minDistance=${_minDistanceMeters}m',
    );
    _isTracking = true;

    // Get initial position and send to backend
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(accuracy: accuracy),
      );
      await _handlePositionUpdate(position, forceUpdate: true);
    } catch (e) {
      debugPrint('LocationService: Error getting initial position: $e');
    }

    // Start listening to position changes
    // Using distanceFilter to reduce updates, but we do our own filtering too
    final locationSettings = LocationSettings(
      accuracy: accuracy,
      distanceFilter: (_minDistanceMeters / 2)
          .toInt(), // Get updates more often than threshold
    );

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
          _handlePositionUpdate,
          onError: (error) {
            debugPrint('LocationService: Position stream error: $error');
          },
        );
  }

  /// Stop tracking location
  void stopTracking() {
    debugPrint('LocationService: Stopping tracking');
    _isTracking = false;
    _positionSubscription?.cancel();
    _positionSubscription = null;
  }

  /// Handle position update - only send to backend if significant movement
  Future<void> _handlePositionUpdate(
    Position position, {
    bool forceUpdate = false,
  }) async {
    if (_lastSentPosition != null && !forceUpdate) {
      final distance = _calculateDistance(
        _lastSentPosition!.latitude,
        _lastSentPosition!.longitude,
        position.latitude,
        position.longitude,
      );

      debugPrint(
        'LocationService: Distance from last position: ${distance.toStringAsFixed(1)}m',
      );

      if (distance < _minDistanceMeters) {
        debugPrint(
          'LocationService: Movement not significant (< ${_minDistanceMeters}m), skipping update',
        );
        return;
      }
    }

    // Significant movement detected - send to backend
    debugPrint(
      'LocationService: Significant movement detected, updating backend',
    );

    try {
      await _updateLocationOnBackend(position.latitude, position.longitude);
      // Advance local baseline only after backend success so retries continue
      // from the last acknowledged coordinate.
      _lastSentPosition = position;
      debugPrint(
        'LocationService: Location updated on backend: ${position.latitude}, ${position.longitude}',
      );
    } catch (e) {
      debugPrint('LocationService: Failed to update location on backend: $e');
    }
  }

  /// Update location on backend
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
    } catch (e) {
      throw ApiException(message: 'Failed to update location: $e');
    }
  }

  /// Manually update location (useful for one-time updates)
  Future<void> updateLocationNow() async {
    final hasPermission = await _checkPermissions();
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
      await _handlePositionUpdate(position, forceUpdate: true);
    } catch (e) {
      debugPrint('LocationService: Error in manual update: $e');
      rethrow;
    }
  }

  /// Check and request permissions
  Future<bool> _checkPermissions() async {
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

    return true;
  }

  /// Calculate distance between two points using Haversine formula
  /// Returns distance in meters
  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadius = 6371000; // Earth radius in meters

    final double dLat = _toRadians(lat2 - lat1);
    final double dLon = _toRadians(lon2 - lon1);

    final double a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRadians(lat1)) *
            cos(_toRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return earthRadius * c;
  }

  double _toRadians(double degrees) {
    return degrees * pi / 180;
  }

  /// Dispose resources
  void dispose() {
    stopTracking();
  }
}

/// Provider for LocationService
final locationServiceProvider = Provider<LocationService>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  final service = LocationService(apiClient);

  ref.onDispose(() {
    service.dispose();
  });

  return service;
});

/// Provider to control location tracking state
class LocationTrackingNotifier extends Notifier<bool> {
  @override
  bool build() {
    return false;
  }

  /// Start tracking
  Future<void> startTracking({double? minDistanceMeters}) async {
    final service = ref.read(locationServiceProvider);
    await service.startTracking(minDistanceMeters: minDistanceMeters);
    state = service.isTracking;
  }

  /// Stop tracking
  void stopTracking() {
    final service = ref.read(locationServiceProvider);
    service.stopTracking();
    state = false;
  }

  /// Toggle tracking
  Future<void> toggle({double? minDistanceMeters}) async {
    if (state) {
      stopTracking();
    } else {
      await startTracking(minDistanceMeters: minDistanceMeters);
    }
  }

  /// Force update location now
  Future<void> updateNow() async {
    final service = ref.read(locationServiceProvider);
    await service.updateLocationNow();
  }
}

/// Provider for location tracking state
final locationTrackingProvider =
    NotifierProvider<LocationTrackingNotifier, bool>(
      LocationTrackingNotifier.new,
    );
