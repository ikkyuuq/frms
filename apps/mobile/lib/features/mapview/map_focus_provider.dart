import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Location to focus on in the map view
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

/// Notifier for map focus location
class MapFocusNotifier extends Notifier<MapFocusLocation?> {
  @override
  MapFocusLocation? build() => null;

  void setLocation(MapFocusLocation location) {
    state = location;
  }

  void clear() {
    // Clear after first consumption to keep map revisits in user-controlled
    // position instead of forcing old deep-link focus.
    state = null;
  }
}

/// Provider to pass a focus location to the map view
/// Set this before navigating to mapview, then the map will fly to this location
/// After focusing, it should be cleared to avoid re-focusing on subsequent visits
/// This behaves like a one-shot navigation intent rather than persistent map state.
final mapFocusLocationProvider =
    NotifierProvider<MapFocusNotifier, MapFocusLocation?>(MapFocusNotifier.new);
