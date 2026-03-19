/// Map and geolocation utility functions.
///
/// Provides helpers for obtaining the device's current GPS position
/// with proper permission handling via the [Geolocator] plugin.
library;

import 'package:geolocator/geolocator.dart';

/// Retrieves the device's current geographic position.
///
/// Checks that location services are enabled and that the app has
/// the necessary permissions, requesting them if needed. Throws an
/// [Exception] if services are disabled, permissions are denied,
/// or permissions are permanently denied.
///
/// Returns a [Position] containing latitude, longitude, and accuracy.
Future<Position> getCurrentPosition() async {
  final serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    throw Exception('Location services are disabled');
  }

  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied) {
      throw Exception('Location permission denied');
    }
  }

  if (permission == LocationPermission.deniedForever) {
    throw Exception('Location permission permanently denied');
  }

  return Geolocator.getCurrentPosition();
}
