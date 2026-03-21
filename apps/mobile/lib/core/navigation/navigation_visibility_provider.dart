import 'package:flutter_riverpod/flutter_riverpod.dart';

class NavigationVisilibityNotifier extends Notifier<bool> {
  @override
  bool build() {
    // Navigation starts visible so first paint always has a way back/out.
    return true;
  }

  void toggleVisibility() {
    // Toggle remains useful for simple pages; complex flows should prefer the
    // explicit setter to avoid race conditions from stale UI assumptions.
    state = !state;
  }

  set setVisibility(bool isVisible) {
    // Explicit setter is used by full-screen flows (map/details) that need to
    // control nav visibility without toggling based on previous state.
    state = isVisible;
  }

  bool get hidden => !state;
  bool get visible => state;
}

final navigationVisibilityProvider =
    NotifierProvider<NavigationVisilibityNotifier, bool>(
      NavigationVisilibityNotifier.new,
    );
