import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Target location for the map camera to fly to.
///
/// Set via [mapFocusLocationProvider] before navigating to the map view.
/// Should be cleared after focusing to prevent re-focusing on revisit.
class MapFocusLocation {
  final double latitude;
  final double longitude;
  final String? label;

  const MapFocusLocation({
    required this.latitude,
    required this.longitude,
    this.label,
  });
}

/// Notifier for the map camera focus location.
class MapFocusNotifier extends Notifier<MapFocusLocation?> {
  @override
  MapFocusLocation? build() => null;

  void setLocation(MapFocusLocation location) {
    state = location;
  }

  void clear() {
    state = null;
  }
}

/// Provider to pass a focus location to the map view
/// Set this before navigating to mapview, then the map will fly to this location
/// After focusing, it should be cleared to avoid re-focusing on subsequent visits
final mapFocusLocationProvider =
    NotifierProvider<MapFocusNotifier, MapFocusLocation?>(MapFocusNotifier.new);
