import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth.dart';
import '../weather/weather.dart';

/// Subscribed location for weather tracking
class SubscribedLocation {
  final String locationName;
  final String country;
  final double latitude;
  final double longitude;

  const SubscribedLocation({
    required this.locationName,
    required this.country,
    required this.latitude,
    required this.longitude,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SubscribedLocation &&
        // Identity is coordinate-based; labels can change without affecting the
        // subscribed point itself.
        other.latitude == latitude &&
        other.longitude == longitude;
  }

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

/// Home-specific state
///
/// This state only contains data that is SPECIFIC to the home feature.
/// It does NOT duplicate data from other providers (auth, weather).
///
/// For user data: use `ref.watch(authProvider)` or `ref.watch(currentUserProvider)`
/// For weather data: use `ref.watch(weatherProvider)`
class HomeState {
  /// User's subscribed locations for weather tracking
  final List<SubscribedLocation> subscriptions;

  /// Whether the home screen is in edit mode
  final bool isEditMode;

  /// Selected subscription index for detailed view
  final int? selectedSubscriptionIndex;

  const HomeState({
    this.subscriptions = const [],
    this.isEditMode = false,
    this.selectedSubscriptionIndex,
  });

  HomeState copyWith({
    List<SubscribedLocation>? subscriptions,
    bool? isEditMode,
    int? selectedSubscriptionIndex,
  }) {
    return HomeState(
      subscriptions: subscriptions ?? this.subscriptions,
      isEditMode: isEditMode ?? this.isEditMode,
      selectedSubscriptionIndex:
          selectedSubscriptionIndex ?? this.selectedSubscriptionIndex,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HomeState &&
        other.isEditMode == isEditMode &&
        other.selectedSubscriptionIndex == selectedSubscriptionIndex &&
        _listEquals(other.subscriptions, subscriptions);
  }

  @override
  int get hashCode => Object.hash(
    isEditMode,
    selectedSubscriptionIndex,
    Object.hashAll(subscriptions),
  );

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Home notifier for home-specific logic
///
/// This notifier handles:
/// - Managing subscribed locations
/// - Home screen UI state (edit mode, selection)
///
/// It does NOT handle:
/// - Authentication (use authProvider)
/// - Weather data (use weatherProvider)
class HomeNotifier extends Notifier<HomeState> {
  @override
  HomeState build() {
    return const HomeState();
  }

  /// Toggle edit mode
  void toggleEditMode() {
    state = state.copyWith(isEditMode: !state.isEditMode);
  }

  /// Add a subscribed location
  void addSubscription(SubscribedLocation location) {
    // Contains() uses coordinate equality, so duplicate named aliases collapse
    // to one subscription entry.
    if (state.subscriptions.contains(location)) return;
    state = state.copyWith(subscriptions: [...state.subscriptions, location]);
  }

  /// Remove a subscribed location
  void removeSubscription(SubscribedLocation location) {
    state = state.copyWith(
      subscriptions: state.subscriptions.where((s) => s != location).toList(),
    );
  }

  /// Select a subscription for detailed view
  void selectSubscription(int index) {
    if (index >= 0 && index < state.subscriptions.length) {
      state = state.copyWith(selectedSubscriptionIndex: index);
    }
  }

  /// Clear subscription selection
  void clearSelection() {
    state = state.copyWith(selectedSubscriptionIndex: null);
  }

  /// Reorder subscriptions
  void reorderSubscriptions(int oldIndex, int newIndex) {
    final subscriptions = List<SubscribedLocation>.from(state.subscriptions);
    // Flutter's reorder callback reports the target index before removal.
    // Shift it back when moving downward to land in the expected slot.
    if (newIndex > oldIndex) newIndex--;
    final item = subscriptions.removeAt(oldIndex);
    subscriptions.insert(newIndex, item);
    state = state.copyWith(subscriptions: subscriptions);
  }
}

/// Main home provider for home-specific state
///
/// Usage:
/// ```dart
/// final homeState = ref.watch(homeProvider);
/// final subscriptions = homeState.subscriptions;
/// ```
final homeProvider = NotifierProvider<HomeNotifier, HomeState>(
  HomeNotifier.new,
);

// ============================================================================
// COMPOSED PROVIDERS
// These providers combine data from multiple sources for the home screen
// ============================================================================

/// Provider that checks if home screen data is ready
///
/// Usage:
/// ```dart
/// final isReady = ref.watch(isHomeReadyProvider);
/// if (isReady) {
///   // Show home content
/// } else {
///   // Show loading
/// }
/// ```
final isHomeReadyProvider = Provider<bool>((ref) {
  final authState = ref.watch(authProvider);
  final weatherAsync = ref.watch(weatherProvider);

  final isAuthenticated = authState is Authenticated;
  // `hasValue` is enough for readiness; weather may still background-refresh.
  final hasWeather = weatherAsync.hasValue;

  return isAuthenticated && hasWeather;
});

/// Provider that checks if home screen is loading
final isHomeLoadingProvider = Provider<bool>((ref) {
  final authState = ref.watch(authProvider);
  final weatherAsync = ref.watch(weatherProvider);

  // Either dependency loading blocks the composed home shell from stabilizing.
  return authState is AuthLoading || weatherAsync.isLoading;
});

/// Provider for home screen error message
final homeErrorProvider = Provider<String?>((ref) {
  final authState = ref.watch(authProvider);
  final weatherAsync = ref.watch(weatherProvider);

  if (authState is AuthError) {
    return authState.message;
  }

  if (weatherAsync.hasError) {
    return weatherAsync.error.toString();
  }

  return null;
});

/// Convenience provider for location display on home screen
final homeLocationProvider = Provider<String>((ref) {
  return ref.watch(weatherProvider).value?.fullLocation ?? 'Loading...';
});

/// Refresh all home data
///
/// Usage:
/// ```dart
/// await ref.read(refreshHomeProvider)();
/// ```
final refreshHomeProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    await ref.read(weatherProvider.notifier).refresh();
    // Keep profile-linked badges/counters fresh after pull-to-refresh without
    // forcing a user reload for signed-out sessions.
    final authState = ref.read(authProvider);
    if (authState is Authenticated) {
      await ref.read(authProvider.notifier).reloadUser();
    }
  };
});
