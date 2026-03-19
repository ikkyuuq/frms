/// Immutable representation of a geographic coordinate (latitude / longitude).
///
/// Used throughout the app to represent device locations, flood monitoring
/// points, and emergency positions.
///
/// ```dart
/// const loc = Location(latitude: 14.5995, longitude: 120.9842);
/// ```
class Location {
  /// Latitude in decimal degrees (positive = North).
  final double latitude;

  /// Longitude in decimal degrees (positive = East).
  final double longitude;

  const Location({required this.latitude, required this.longitude});

  /// Creates a [Location] from a generic JSON map (e.g. Firebase Realtime DB).
  factory Location.fromJson(Map<dynamic, dynamic> json) {
    return Location(
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Creates a [Location] from a backend REST API response.
  ///
  /// Expects a [Map] with typed string keys (`Map<String, dynamic>`)
  /// as returned by the FMS backend.
  factory Location.fromApiJson(Map<String, dynamic> json) {
    return Location(
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Serializes this location to a JSON-compatible map.
  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
  };
}
