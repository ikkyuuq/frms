import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/utils/map.dart';
import 'package:geocoding/geocoding.dart';

import '../../core/network/api_exception.dart';
import '../dashboard/dashboard_provider.dart';
import '../dashboard/location_point.dart';
import 'weather_repository.dart';
import 'weather_state.dart';

/// TTL durations matching backend cache settings
class WeatherTTL {
  /// Current weather TTL - 5 minutes
  static const Duration current = Duration(minutes: 5);

  /// Hourly forecast TTL - 1 hour
  static const Duration hourly = Duration(hours: 1);

  /// Daily forecast TTL - 12 hours
  static const Duration daily = Duration(hours: 12);
}

/// Weather Provider using AsyncNotifier pattern
///
/// This is the RECOMMENDED way to handle async state in Riverpod.
/// AsyncNotifier automatically handles:
/// - Loading state (AsyncValue.loading)
/// - Error state (AsyncValue.error)
/// - Data state (AsyncValue.data)
///
/// Usage in widgets:
/// ```dart
/// class MyWidget extends ConsumerWidget {
///   @override
///   Widget build(BuildContext context, WidgetRef ref) {
///     final weatherAsync = ref.watch(weatherProvider);
///
///     return weatherAsync.when(
///       loading: () => CircularProgressIndicator(),
///       error: (error, stack) => Text('Error: $error'),
///       data: (state) => Text('${state.currentWeather?.temperature}°'),
///     );
///   }
/// }
/// ```
class WeatherNotifier extends AsyncNotifier<WeatherState> {
  Timer? _currentTimer;
  Timer? _hourlyTimer;
  Timer? _dailyTimer;

  @override
  Future<WeatherState> build() async {
    // Keep provider alive when navigating away - prevents data loss
    ref.keepAlive();

    // Cancel timers when provider is disposed
    ref.onDispose(_cancelAllTimers);

    // Initial build - fetch weather for current location
    final initialState = await _fetchWeatherForCurrentLocation();

    // Auto-set selected location for dashboard if not already set
    _initializeSelectedLocation(initialState);

    // Start auto-refresh timers after initial fetch
    _startAutoRefreshTimers();

    return initialState;
  }

  /// Initialize the selected location provider with current location
  /// This ensures dashboard has data when first opened
  void _initializeSelectedLocation(WeatherState weatherState) {
    final currentSelected = ref.read(selectedLocationProvider);

    // Only set if no location is currently selected and we have valid data
    if (currentSelected == null &&
        weatherState.latitude != null &&
        weatherState.longitude != null) {
      ref
          .read(selectedLocationProvider.notifier)
          .setLocation(
            LocationPoint(
              latitude: weatherState.latitude!,
              longitude: weatherState.longitude!,
              name: weatherState.locationName ?? 'Current Location',
              country: weatherState.country,
            ),
          );
    }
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

    // Timers mirror backend cache TTLs to avoid redundant polling while keeping
    // data fresh enough for dashboard/home cards.

    // Timer for current weather (every 5 minutes)
    _currentTimer = Timer.periodic(WeatherTTL.current, (_) {
      _refreshCurrentWeather();
    });

    // Timer for hourly forecast (every 1 hour)
    _hourlyTimer = Timer.periodic(WeatherTTL.hourly, (_) {
      _refreshHourlyWeather();
    });

    // Timer for daily forecast (every 12 hours)
    _dailyTimer = Timer.periodic(WeatherTTL.daily, (_) {
      _refreshDailyWeather();
    });
  }

  /// Silently refresh current weather without showing loading state
  Future<void> _refreshCurrentWeather() async {
    final currentState = state.value;
    if (currentState == null || !currentState.hasLocation) return;

    try {
      final current = await _repository.getCurrentWeather(
        latitude: currentState.latitude!,
        longitude: currentState.longitude!,
      );

      // Only update if we still have valid state
      if (state.value != null) {
        state = AsyncValue.data(
          currentState.copyWith(current: current, lastUpdated: DateTime.now()),
        );
      }
    } catch (e) {
      // Silently fail for background refresh to avoid interrupting UI flow.
    }
  }

  /// Silently refresh hourly weather without showing loading state
  Future<void> _refreshHourlyWeather() async {
    final currentState = state.value;
    if (currentState == null || !currentState.hasLocation) return;

    try {
      final hourly = await _repository.getWeatherHourly(
        latitude: currentState.latitude!,
        longitude: currentState.longitude!,
      );

      if (state.value != null) {
        state = AsyncValue.data(currentState.copyWith(hourly: hourly));
      }
    } catch (e) {
      // Silent retry on next timer tick.
    }
  }

  /// Silently refresh daily weather without showing loading state
  Future<void> _refreshDailyWeather() async {
    final currentState = state.value;
    if (currentState == null || !currentState.hasLocation) return;

    try {
      final daily = await _repository.getWeatherDaily(
        latitude: currentState.latitude!,
        longitude: currentState.longitude!,
      );

      if (state.value != null) {
        state = AsyncValue.data(currentState.copyWith(daily: daily));
      }
    } catch (e) {
      // Silent retry on next timer tick.
    }
  }

  /// Fetch weather for current device location
  Future<WeatherState> _fetchWeatherForCurrentLocation() async {
    try {
      // Get current position
      // Permission prompts are handled by getCurrentPosition utility so this
      // provider can stay focused on data orchestration.
      final position = await getCurrentPosition();

      // Get location name from coordinates
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      String? locationName;
      String? country;

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        // Prefer locality for user-facing labels; fallback keeps rural areas named.
        locationName = place.locality ?? place.subAdministrativeArea;
        country = place.country;
      }

      // Fetch weather data
      final weatherData = await _repository.getWeather(
        latitude: position.latitude,
        longitude: position.longitude,
      );

      return WeatherState(
        current: weatherData.current,
        hourly: weatherData.hourly,
        daily: weatherData.daily,
        locationName: locationName,
        country: country,
        latitude: position.latitude,
        longitude: position.longitude,
        lastUpdated: DateTime.now(),
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to get weather: $e');
    }
  }

  /// Refresh weather data - call this from pull-to-refresh
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetchWeatherForCurrentLocation());

    // Restart timers after manual refresh
    if (state.hasValue) {
      _startAutoRefreshTimers();
      // Update selected location with refreshed data
      _initializeSelectedLocation(state.value!);
    }
  }

  /// Update location name (useful after geocoding)
  void updateLocationName(String name, {String? country}) {
    final currentState = state.value;
    if (currentState != null) {
      state = AsyncValue.data(
        currentState.copyWith(locationName: name, country: country),
      );
    }
  }
}

/// Main weather provider
///
/// This is the provider you'll use throughout your app.
/// It automatically handles loading, error, and success states.
///
/// Example usage:
/// ```dart
/// // In a ConsumerWidget or ConsumerStatefulWidget:
/// final weatherAsync = ref.watch(weatherProvider);
///
/// // Handle all states:
/// weatherAsync.when(
///   loading: () => LoadingWidget(),
///   error: (e, st) => ErrorWidget(e.toString()),
///   data: (state) => WeatherDisplay(state),
/// );
///
/// // Or use pattern matching:
/// switch (weatherAsync) {
///   AsyncLoading() => LoadingWidget(),
///   AsyncError(:final error) => ErrorWidget(error.toString()),
///   AsyncData(:final value) => WeatherDisplay(value),
/// }
///
/// // To refresh:
/// ref.read(weatherProvider.notifier).refresh();
///
/// // To fetch for specific location:
/// ref.read(weatherProvider.notifier).fetchWeatherForLocation(
///   latitude: 10.0,
///   longitude: 106.0,
///   locationName: 'Ho Chi Minh City',
/// );
/// ```
final weatherProvider = AsyncNotifierProvider<WeatherNotifier, WeatherState>(
  WeatherNotifier.new,
);

/// Convenience provider to get just the current weather
final currentWeatherProvider = Provider<Current?>((ref) {
  return ref.watch(weatherProvider).value?.current;
});

/// Convenience provider for dashboard hourly weather
final hourlyWeatherProvider = Provider<List<Hourly>?>((ref) {
  return ref.watch(weatherProvider).value?.hourly;
});

/// Convenience provider for dashboard daily weather
final dailyWeatherProvider = Provider<List<Daily>?>((ref) {
  return ref.watch(weatherProvider).value?.daily;
});

/// Convenience provider to get location name
final weatherLocationProvider = Provider<String>((ref) {
  return ref.watch(weatherProvider).value?.fullLocation ?? 'Loading...';
});

/// Provider to check if weather is loading
final isWeatherLoadingProvider = Provider<bool>((ref) {
  return ref.watch(weatherProvider).isLoading;
});

/// Provider to get weather error message if any
final weatherErrorProvider = Provider<String?>((ref) {
  final weatherState = ref.watch(weatherProvider);
  if (weatherState.hasError) {
    final error = weatherState.error;
    if (error is ApiException) {
      return error.message;
    }
    return error.toString();
  }
  return null;
});
