import 'package:flutter/foundation.dart';

/// Represents a geographic location point with metadata.
///
/// This model is used to share location data between pages,
/// allowing the Home page to pass selected location to Dashboard.
@immutable
class LocationPoint {
  final double latitude;
  final double longitude;
  final String name;
  final String? country;

  const LocationPoint({
    required this.latitude,
    required this.longitude,
    required this.name,
    this.country,
  });

  /// Full display name including country if available
  String get fullName {
    if (country != null && country!.isNotEmpty) {
      return '$name, $country';
    }
    return name;
  }

  /// Creates a copy with optional field overrides
  LocationPoint copyWith({
    double? latitude,
    double? longitude,
    String? name,
    String? country,
  }) {
    // `country` uses null as "keep current", so this helper cannot explicitly
    // clear country to null; construct a new instance when clearing is needed.
    return LocationPoint(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      name: name ?? this.name,
      country: country ?? this.country,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocationPoint &&
        other.latitude == latitude &&
        other.longitude == longitude &&
        other.name == name &&
        other.country == country;
  }

  @override
  int get hashCode => Object.hash(latitude, longitude, name, country);

  @override
  String toString() {
    return 'LocationPoint(lat: $latitude, lon: $longitude, name: $name, country: $country)';
  }
}
