/// MapView feature barrel file
///
/// This file exports all mapview-related modules for easy importing.
/// Keeping exports centralized helps avoid deep relative imports across screens.
/// Usage:
///   import 'package:fms/features/mapview/mapview.dart';

// Providers
export 'map_focus_provider.dart';
export 'mapview_provider.dart';

// State
export 'state/state.dart';

// Widgets are exported from screen-layer modules instead of this feature barrel
// to avoid coupling state helpers to presentation implementation details.
