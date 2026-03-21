import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fms/core/network/api_exception.dart';
import 'package:fms/features/weather/weather.dart';
import 'dashboard_state.dart';
import 'location_point.dart';

/// TTL durations matching backend cache settings
class DashboardTTL {
  /// Current weather TTL - 5 minutes
  static const Duration current = Duration(minutes: 5);

  /// Hourly forecast TTL - 1 hour
  static const Duration hourly = Duration(hours: 1);

  /// Daily forecast TTL - 12 hours
  static const Duration daily = Duration(hours: 12);
}

/// Notifier for the currently selected location.
///
/// This is a shared state that allows the Home page to set
/// a location that the Dashboard page will use to fetch weather.
///
/// Usage in Home (when tapping a location card):
/// ```dart
/// ref.read(selectedLocationProvider.notifier).setLocation(
///   LocationPoint(
///     latitude: position.latitude,
///     longitude: position.longitude,
///     name: 'City Name',
///     country: 'Country',
///   ),
/// );
/// context.go('/dashboard');
/// ```
///
/// Usage in Dashboard:
/// ```dart
/// final location = ref.watch(selectedLocationProvider);
/// if (location != null) {
///   // Use location to fetch/display weather
/// }
/// ```
class SelectedLocationNotifier extends Notifier<LocationPoint?> {
  @override
  LocationPoint? build() => null;

  /// Set the selected location
  void setLocation(LocationPoint location) {
    state = location;
  }

  /// Clear the selected location
  void clear() {
    state = null;
  }
}

/// Provider for the currently selected location
final selectedLocationProvider =
    NotifierProvider<SelectedLocationNotifier, LocationPoint?>(
      SelectedLocationNotifier.new,
    );

/// Dashboard Weather Provider
///
/// This provider watches the selectedLocationProvider and automatically
/// fetches weather data when a location is selected.
///
/// Usage in Dashboard:
/// ```dart
/// class DashboardPage extends ConsumerWidget {
///   @override
///   Widget build(BuildContext context, WidgetRef ref) {
///     final dashboardAsync = ref.watch(dashboardWeatherProvider);
///
///     return dashboardAsync.when(
///       loading: () => LoadingWidget(),
///       error: (e, st) => ErrorWidget(e.toString()),
///       data: (state) => DashboardContent(state),
///     );
///   }
/// }
/// ```
class DashboardWeatherNotifier extends AsyncNotifier<DashboardWeatherState> {
  Timer? _currentTimer;
  Timer? _hourlyTimer;
  Timer? _dailyTimer;

  @override
  Future<DashboardWeatherState> build() async {
    // Location changes can rebuild this notifier; disposal cleanup prevents
    // orphaned periodic timers from continuing in the background.
    ref.onDispose(_cancelAllTimers);

    // Watch the selected location - this creates a dependency
    // When location changes, this provider will automatically rebuild
    final location = ref.watch(selectedLocationProvider);

    if (location == null) {
      // No location selected - cancel timers and return empty state
      _cancelAllTimers();
      return const DashboardWeatherState.initial();
    }

    // Fetch weather for the selected location
    final initialState = await _fetchWeatherForLocation(location);

    // Start auto-refresh timers after initial fetch
    _startAutoRefreshTimers();

    return initialState;
  }

  WeatherRepository get _repository => ref.read(weatherRepositoryProvider);

  /// Cancel all refresh timers
  void _cancelAllTimers() {
    _currentTimer?.cancel();
    _hourlyTimer?.cancel();
    _dailyTimer?.cancel();
    _currentTimer = null;
    _hourlyTimer = null;
    _dailyTimer = null;
  }

  /// Start auto-refresh timers based on TTL
  void _startAutoRefreshTimers() {
    _cancelAllTimers();

    // Timer for current weather (every 5 minutes)
    _currentTimer = Timer.periodic(DashboardTTL.current, (_) {
      _refreshCurrentWeather();
    });

    // Timer for hourly forecast (every 1 hour)
    _hourlyTimer = Timer.periodic(DashboardTTL.hourly, (_) {
      _refreshHourlyWeather();
    });

    // Timer for daily forecast (every 12 hours)
    _dailyTimer = Timer.periodic(DashboardTTL.daily, (_) {
      _refreshDailyWeather();
    });
    // Split timers mirror backend cache partitions so we avoid refetching full
    // payloads when only one section is stale.
  }

  /// Silently refresh current weather without showing loading state
  Future<void> _refreshCurrentWeather() async {
    final currentState = state.value;
    final location = ref.read(selectedLocationProvider);
    if (currentState == null || location == null) return;

    try {
      final current = await _repository.getCurrentWeather(
        latitude: location.latitude,
        longitude: location.longitude,
      );

      // Guard against race conditions where a slower request resolves after
      // location changed and state was reset/rebuilt.
      if (state.value != null) {
        state = AsyncValue.data(
          currentState.copyWith(current: current, lastUpdated: DateTime.now()),
        );
      }
    } catch (e) {
      // Silently fail - don't disrupt UI for background refresh
    }
  }

  /// Silently refresh hourly weather without showing loading state
  Future<void> _refreshHourlyWeather() async {
    final currentState = state.value;
    final location = ref.read(selectedLocationProvider);
    if (currentState == null || location == null) return;

    try {
      final hourly = await _repository.getWeatherHourly(
        latitude: location.latitude,
        longitude: location.longitude,
      );

      if (state.value != null) {
        state = AsyncValue.data(currentState.copyWith(hourly: hourly));
      }
    } catch (e) {
      // Silently fail for background refresh
    }
  }

  /// Silently refresh daily weather without showing loading state
  Future<void> _refreshDailyWeather() async {
    final currentState = state.value;
    final location = ref.read(selectedLocationProvider);
    if (currentState == null || location == null) return;

    try {
      final daily = await _repository.getWeatherDaily(
        latitude: location.latitude,
        longitude: location.longitude,
      );

      if (state.value != null) {
        state = AsyncValue.data(currentState.copyWith(daily: daily));
      }
    } catch (e) {
      // Silently fail for background refresh
    }
  }

  /// Fetch weather for a specific location
  Future<DashboardWeatherState> _fetchWeatherForLocation(
    LocationPoint location,
  ) async {
    try {
      final weather = await _repository.getWeather(
        latitude: location.latitude,
        longitude: location.longitude,
      );

      return DashboardWeatherState(
        current: weather.current,
        hourly: weather.hourly,
        daily: weather.daily,
        location: location,
        lastUpdated: DateTime.now(),
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to fetch weather: $e');
    }
  }

  /// Refresh weather data for current location
  Future<void> refresh() async {
    final location = ref.read(selectedLocationProvider);
    if (location == null) return;

    // Manual refresh intentionally surfaces a loading state so users get clear
    // feedback that an explicit action is in progress.
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetchWeatherForLocation(location));

    // Restart timers after manual refresh
    if (state.hasValue) {
      _startAutoRefreshTimers();
    }
  }

  /// Fetch forecast for current location
  Future<void> fetchWeatherHourly() async {
    final currentState = state.value;
    final location = ref.read(selectedLocationProvider);

    if (currentState == null || location == null) return;

    state = await AsyncValue.guard(() async {
      final hourly = await _repository.getWeatherHourly(
        latitude: location.latitude,
        longitude: location.longitude,
      );

      return currentState.copyWith(hourly: hourly);
    });
  }

  Future<void> fetchWeatherDaily() async {
    final currentState = state.value;
    final location = ref.read(selectedLocationProvider);

    if (currentState == null || location == null) return;

    state = await AsyncValue.guard(() async {
      final daily = await _repository.getWeatherDaily(
        latitude: location.latitude,
        longitude: location.longitude,
      );

      return currentState.copyWith(daily: daily);
    });
  }
}

/// Main dashboard weather provider
final dashboardWeatherProvider =
    AsyncNotifierProvider<DashboardWeatherNotifier, DashboardWeatherState>(
      DashboardWeatherNotifier.new,
    );

/// Convenience provider for dashboard location name
final dashboardLocationProvider = Provider<String>((ref) {
  return ref.watch(dashboardWeatherProvider).value?.fullLocation ??
      'No Location';
});

/// Convenience provider to check if dashboard is loading
final isDashboardLoadingProvider = Provider<bool>((ref) {
  return ref.watch(dashboardWeatherProvider).isLoading;
});

/// Convenience provider for dashboard current weather
final dashboardCurrentWeatherProvider = Provider<Current?>((ref) {
  return ref.watch(dashboardWeatherProvider).value?.current;
});

/// Convenience provider for dashboard hourly weather
final dashboardHourlyWeatherProvider = Provider<List<Hourly>?>((ref) {
  return ref.watch(dashboardWeatherProvider).value?.hourly;
});

/// Convenience provider for dashboard daily weather
final dashboardDailyWeatherProvider = Provider<List<Daily>?>((ref) {
  return ref.watch(dashboardWeatherProvider).value?.daily;
});
