import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show NetworkAssetBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/config/config.dart';

import 'state/mapview_state.dart';

/// API base URL for satellite images - reads from environment config
String get _apiBaseUrl => '${AppEnvironment.apiBaseUrl}/api/v1';

/// Precipitation tile layer URL
String get precipitationTileUrl =>
    '$_apiBaseUrl/weather/tiles/precipitation/{z}/{x}/{y}';

/// Satellite image cache state
class SatelliteImageCache {
  final Map<String, Uint8List> _cache;

  const SatelliteImageCache([this._cache = const {}]);

  /// Get cached image
  Uint8List? get(String deviceId) => _cache[deviceId];

  /// Check if image is cached
  bool has(String deviceId) => _cache.containsKey(deviceId);

  /// Create new cache with added image
  SatelliteImageCache add(String deviceId, Uint8List bytes) {
    return SatelliteImageCache({..._cache, deviceId: bytes});
  }

  /// Clear cache
  SatelliteImageCache clear() => const SatelliteImageCache();
}

/// Satellite Image Cache Provider
///
/// Manages caching of satellite images for device markers.
/// This cache persists across screen navigations to avoid re-fetching.
class SatelliteImageCacheNotifier extends Notifier<SatelliteImageCache> {
  @override
  SatelliteImageCache build() {
    return const SatelliteImageCache();
  }

  /// Get cached image for device
  Uint8List? getCachedImage(String deviceId) {
    return state.get(deviceId);
  }

  /// Check if image is cached
  bool hasImage(String deviceId) {
    return state.has(deviceId);
  }

  /// Cache an image
  void cacheImage(String deviceId, Uint8List bytes) {
    state = state.add(deviceId, bytes);
  }

  /// Fetch satellite image from backend (with caching)
  Future<Uint8List> fetchSatelliteImage(
    String deviceId,
    double lat,
    double lng,
  ) async {
    // Check cache first
    final cached = getCachedImage(deviceId);
    if (cached != null) return cached;

    // Cache is keyed by deviceId (not lat/lng) because markers are tied to a
    // fixed device location in current product flows.
    // Fetch from backend
    final thumbUrl = '$_apiBaseUrl/map/satellite/$lat/$lng?zoom=18&size=350';
    final bytes = await _fetchBytes(thumbUrl);

    // Cache the result
    cacheImage(deviceId, bytes);

    return bytes;
  }

  /// Clear all cached images
  void clearCache() {
    // Full clear is preferred over per-key eviction because marker sets are
    // typically refreshed in bulk after scope/location changes.
    state = state.clear();
  }

  Future<Uint8List> _fetchBytes(String url) async {
    final uri = Uri.parse(url);
    // NetworkAssetBundle gives a lightweight byte fetch without introducing
    // another HTTP client dependency inside this provider layer.
    final data = await NetworkAssetBundle(uri).load('');
    return data.buffer.asUint8List();
  }
}

/// Provider for satellite image cache
final satelliteImageCacheProvider =
    NotifierProvider<SatelliteImageCacheNotifier, SatelliteImageCache>(
      SatelliteImageCacheNotifier.new,
    );

/// Get alert color for a given severity string
Color getAlertColor(String severity, Brightness brightness) {
  return MarkerAlertSeverity.fromString(severity).getColor(brightness);
}
