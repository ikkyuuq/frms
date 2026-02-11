import 'package:flutter_riverpod/flutter_riverpod.dart';

class NavigationVisilibityNotifier extends Notifier<bool> {
  @override
  bool build() {
    return true;
  }

  void toggleVisibility() {
    state = !state;
  }

  set setVisibility(bool isVisible) {
    state = isVisible;
  }

  bool get hidden => !state;
  bool get visible => state;
}

final navigationVisibilityProvider =
    NotifierProvider<NavigationVisilibityNotifier, bool>(
      NavigationVisilibityNotifier.new,
    );
