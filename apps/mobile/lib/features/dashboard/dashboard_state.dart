import 'package:flutter/foundation.dart';
import 'package:fms/features/dashboard/location_point.dart';
import 'package:fms/features/weather/weather_state.dart';

/// Dashboard weather state - similar to WeatherState but specific to dashboard
@immutable
class DashboardWeatherState {
  final Current? current;
  final List<Hourly>? hourly;
  final List<Daily>? daily;
  final LocationPoint? location;
  final DateTime? lastUpdated;

  const DashboardWeatherState({
    this.current,
    this.hourly,
    this.daily,
    this.location,
    this.lastUpdated,
  });

  /// Initial empty state
  const DashboardWeatherState.initial()
    : current = null,
      hourly = null,
      daily = null,
      location = null,
      lastUpdated = null;

  /// Check if we have weather data (only require current weather to display)
  bool get hasData => current != null;

  /// Check if we have location
  bool get hasLocation => location != null;

  /// Full location string
  String get fullLocation => location?.fullName ?? 'No Location Selected';

  DashboardWeatherState copyWith({
    Current? current,
    List<Hourly>? hourly,
    List<Daily>? daily,
    LocationPoint? location,
    DateTime? lastUpdated,
  }) {
    return DashboardWeatherState(
      current: current ?? this.current,
      hourly: hourly ?? this.hourly,
      daily: daily ?? this.daily,
      // Keep location sticky across partial weather refreshes.
      location: location ?? this.location,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    // NOTE: List equality here is reference-based (not deep element equality).
    // This is intentional for now to keep comparison cheap, but callers should
    // avoid recreating equal-content lists unless they intend a new state signal.
    return other is DashboardWeatherState &&
        other.current == current &&
        other.hourly == hourly &&
        other.daily == daily &&
        other.location == location &&
        other.lastUpdated == lastUpdated;
  }

  @override
  int get hashCode =>
      Object.hash(current, hourly, daily, location, lastUpdated);
}
