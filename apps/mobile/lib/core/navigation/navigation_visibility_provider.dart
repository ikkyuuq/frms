/// Manages the visibility state of the bottom navigation bar.
///
/// The bottom nav is hidden on authentication screens (login, register,
/// verification) and shown on all main app screens. Widgets can reactively
/// watch [navigationVisibilityProvider] to animate the nav bar in or out.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// [Notifier] that holds a boolean indicating whether the bottom navigation
/// bar is currently visible.
///
/// Defaults to `true` (visible). Auth screens typically set this to `false`.
class NavigationVisilibityNotifier extends Notifier<bool> {
  @override
  bool build() {
    return true;
  }

  /// Toggles the current visibility state.
  void toggleVisibility() {
    state = !state;
  }

  /// Explicitly sets the visibility to [isVisible].
  set setVisibility(bool isVisible) {
    state = isVisible;
  }

  /// Whether the nav bar is currently hidden.
  bool get hidden => !state;

  /// Whether the nav bar is currently visible.
  bool get visible => state;
}

/// Riverpod provider for bottom navigation bar visibility.
///
/// Watch this provider in widgets to determine whether the nav bar should
/// be displayed:
/// ```dart
/// final isVisible = ref.watch(navigationVisibilityProvider);
/// ```
final navigationVisibilityProvider =
    NotifierProvider<NavigationVisilibityNotifier, bool>(
      NavigationVisilibityNotifier.new,
    );
