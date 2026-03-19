import 'package:flutter/foundation.dart';

/// Safely convert dynamic value to double
double _toDouble(dynamic value) {
  if (value == null) return 0.0;
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0.0;
  return 0.0;
}

/// Safely convert dynamic value to int
int _toInt(dynamic value) {
  if (value == null) return 0;
  if (value is int) return value;
  if (value is double) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

class Weather {
  final int id;
  final String main;
  final String description;
  final String icon;

  Weather({
    required this.id,
    required this.main,
    required this.description,
    required this.icon,
  });

  factory Weather.fromJson(Map<String, dynamic> json) {
    return Weather(
      id: _toInt(json['id']),
      main: json['main']?.toString() ?? "",
      description: json['description']?.toString() ?? "",
      icon: json['icon']?.toString() ?? "",
    );
  }
}

/// Current weather conditions at a location.
///
/// Includes temperature, feels-like, humidity, pressure, wind,
/// visibility, UV index, clouds, rain, and weather description.
class Current {
  final double temperature;
  final double temperatureMin;
  final double temperatureMax;
  final double feelsLike;
  final double humidity;
  final double pressure;
  final double windSpeed;
  final int windDirection;
  final List<Weather> weather;
  final double visibility;
  final int uvIndex;
  final int sunrise;
  final int sunset;
  final int clouds;
  final double rain;
  final DateTime timestamp;

  Current({
    required this.temperature,
    required this.temperatureMin,
    required this.temperatureMax,
    required this.feelsLike,
    required this.humidity,
    required this.pressure,
    required this.windSpeed,
    required this.windDirection,
    required this.weather,
    required this.visibility,
    required this.uvIndex,
    required this.sunrise,
    required this.sunset,
    required this.clouds,
    required this.rain,
    required this.timestamp,
  });

  // Get weather title from Weather
  String get weatherTitle => weather.first.main;

  /// Get weather description from Weather
  String get weatherDescription => weather.first.description;

  /// Get weather icon name from Weather
  String get weatherIcon => weather.first.icon;

  factory Current.fromJson(Map<String, dynamic> json) {
    final values = json['current'] as Map<String, dynamic>? ?? json;

    // Parse weather array safely
    final weatherList = values['weather'] as List<dynamic>?;
    final parsedWeather = weatherList != null && weatherList.isNotEmpty
        ? weatherList
              .map((x) => Weather.fromJson(x as Map<String, dynamic>))
              .toList()
        : [
            Weather(
              id: 0,
              main: 'Unknown',
              description: 'No data',
              icon: '01d',
            ),
          ];

    // Parse rain safely - can be nested object {"1h": value} or null
    double rainValue = 0.0;
    final rainData = values['rain'];
    if (rainData is Map) {
      rainValue = _toDouble(rainData['1h']);
    } else if (rainData is num) {
      rainValue = rainData.toDouble();
    }

    return Current(
      temperature: _toDouble(values['temp']),
      temperatureMin: _toDouble(values['temp_min']),
      temperatureMax: _toDouble(values['temp_max']),
      feelsLike: _toDouble(values['feels_like']),
      humidity: _toDouble(values['humidity']),
      pressure: _toDouble(values['pressure']),
      windSpeed: _toDouble(values['wind_speed']),
      windDirection: _toInt(values['wind_deg']),
      weather: parsedWeather,
      visibility: _toDouble(values['visibility']),
      uvIndex: _toInt(values['uvi']),
      sunrise: _toInt(values['sunrise']),
      sunset: _toInt(values['sunset']),
      clouds: _toInt(values['clouds']),
      rain: rainValue,
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        _toInt(values['dt']) * 1000,
      ),
    );
  }
}

/// Hourly weather forecast entry.
///
/// Extends current conditions with precipitation probability.
class Hourly {
  final double temperature;
  final double temperatureMin;
  final double temperatureMax;
  final double feelsLike;
  final double humidity;
  final double pressure;
  final double windSpeed;
  final int windDirection;
  final List<Weather> weather;
  final double visibility;
  final int uvIndex;
  final int sunrise;
  final int sunset;
  final int clouds;
  final double rain;
  final double precipitationProbability;
  final DateTime timestamp;

  Hourly({
    required this.temperature,
    required this.temperatureMin,
    required this.temperatureMax,
    required this.feelsLike,
    required this.humidity,
    required this.pressure,
    required this.windSpeed,
    required this.windDirection,
    required this.weather,
    required this.visibility,
    required this.uvIndex,
    required this.sunrise,
    required this.sunset,
    required this.clouds,
    required this.rain,
    required this.precipitationProbability,
    required this.timestamp,
  });

  factory Hourly.fromJson(Map<String, dynamic> json) {
    final values = json;

    // Parse weather array safely
    final weatherList = values['weather'] as List<dynamic>?;
    final parsedWeather = weatherList != null && weatherList.isNotEmpty
        ? weatherList
              .map((x) => Weather.fromJson(x as Map<String, dynamic>))
              .toList()
        : [
            Weather(
              id: 0,
              main: 'Unknown',
              description: 'No data',
              icon: '01d',
            ),
          ];

    // Parse rain safely - can be nested object {"1h": value} or null
    double rainValue = 0.0;
    final rainData = values['rain'];
    if (rainData is Map) {
      rainValue = _toDouble(rainData['1h']);
    } else if (rainData is num) {
      rainValue = rainData.toDouble();
    }

    return Hourly(
      temperature: _toDouble(values['temp']),
      temperatureMin: _toDouble(values['temp_min']),
      temperatureMax: _toDouble(values['temp_max']),
      feelsLike: _toDouble(values['feels_like']),
      humidity: _toDouble(values['humidity']),
      pressure: _toDouble(values['pressure']),
      windSpeed: _toDouble(values['wind_speed']),
      windDirection: _toInt(values['wind_deg']),
      weather: parsedWeather,
      visibility: _toDouble(values['visibility']),
      uvIndex: _toInt(values['uvi']),
      sunrise: _toInt(values['sunrise']),
      sunset: _toInt(values['sunset']),
      clouds: _toInt(values['clouds']),
      rain: rainValue,
      precipitationProbability: _toDouble(values['pop']),
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        _toInt(values['dt']) * 1000,
      ),
    );
  }
}

/// Temperature breakdown for a daily forecast entry.
class DailyTemp {
  final double min;
  final double max;
  final double day;
  final double morning;
  final double evening;
  final double night;

  DailyTemp({
    required this.min,
    required this.max,
    required this.day,
    required this.morning,
    required this.evening,
    required this.night,
  });

  factory DailyTemp.fromJson(Map<String, dynamic> json) {
    return DailyTemp(
      min: _toDouble(json['min']),
      max: _toDouble(json['max']),
      day: _toDouble(json['day']),
      morning: _toDouble(json['morning']),
      evening: _toDouble(json['evening']),
      night: _toDouble(json['night']),
    );
  }
}

/// Feels-like temperature breakdown for a daily forecast entry.
class DailyFeels {
  final double day;
  final double morning;
  final double evening;
  final double night;

  DailyFeels({
    required this.day,
    required this.morning,
    required this.evening,
    required this.night,
  });

  factory DailyFeels.fromJson(Map<String, dynamic> json) {
    return DailyFeels(
      day: _toDouble(json['day']),
      morning: _toDouble(json['morning']),
      evening: _toDouble(json['evening']),
      night: _toDouble(json['night']),
    );
  }
}

/// Daily weather forecast entry.
///
/// Includes temperature ([DailyTemp]) and feels-like ([DailyFeels])
/// breakdowns, plus standard weather metrics.
class Daily {
  final DailyTemp temperature;
  final DailyFeels feelsLike;
  final double humidity;
  final double pressure;
  final double windSpeed;
  final int windDirection;
  final List<Weather> weather;
  final double visibility;
  final int uvIndex;
  final int sunrise;
  final int sunset;
  final int clouds;
  final double rain;
  final double precipitationProbability;
  final DateTime timestamp;

  Daily({
    required this.temperature,
    required this.feelsLike,
    required this.humidity,
    required this.pressure,
    required this.windSpeed,
    required this.windDirection,
    required this.weather,
    required this.visibility,
    required this.uvIndex,
    required this.sunrise,
    required this.sunset,
    required this.clouds,
    required this.rain,
    required this.precipitationProbability,
    required this.timestamp,
  });

  factory Daily.fromJson(Map<String, dynamic> json) {
    final values = json;

    // Parse weather array safely
    final weatherList = values['weather'] as List<dynamic>?;
    final parsedWeather = weatherList != null && weatherList.isNotEmpty
        ? weatherList
              .map((x) => Weather.fromJson(x as Map<String, dynamic>))
              .toList()
        : [
            Weather(
              id: 0,
              main: 'Unknown',
              description: 'No data',
              icon: '01d',
            ),
          ];

    // Parse rain safely - can be a number or nested object
    double rainValue = 0.0;
    final rainData = values['rain'];
    if (rainData is Map) {
      rainValue = _toDouble(rainData['1h']);
    } else if (rainData is num) {
      rainValue = rainData.toDouble();
    }

    return Daily(
      temperature: DailyTemp(
        min: _toDouble(values['temp']['min']),
        max: _toDouble(values['temp']['max']),
        day: _toDouble(values['temp']['day']),
        night: _toDouble(values['temp']['night']),
        evening: _toDouble(values['temp']['eve']),
        morning: _toDouble(values['temp']['morn']),
      ),
      feelsLike: DailyFeels(
        day: _toDouble(values['feels_like']['day']),
        night: _toDouble(values['feels_like']['night']),
        evening: _toDouble(values['feels_like']['eve']),
        morning: _toDouble(values['feels_like']['morn']),
      ),
      humidity: _toDouble(values['humidity']),
      pressure: _toDouble(values['pressure']),
      windSpeed: _toDouble(values['wind_speed']),
      windDirection: _toInt(values['wind_deg']),
      weather: parsedWeather,
      visibility: _toDouble(values['visibility']),
      uvIndex: _toInt(values['uvi']),
      sunrise: _toInt(values['sunrise']),
      sunset: _toInt(values['sunset']),
      clouds: _toInt(values['clouds']),
      rain: rainValue,
      precipitationProbability: _toDouble(values['pop']),
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        _toInt(values['dt']) * 1000,
      ),
    );
  }
}

/// Aggregated weather data container returned by the API.
///
/// Groups [Current], [Hourly], and [Daily] forecasts into a single object.
@immutable
class WeatherData {
  final Current current;
  final List<Hourly> hourly;
  final List<Daily> daily;

  const WeatherData({
    required this.current,
    required this.hourly,
    required this.daily,
  });

  factory WeatherData.fromJson(Map<String, dynamic> json) {
    // Handle API response format: { success, message, data: { current, hourly, daily } }
    final data = json['data'] as Map<String, dynamic>? ?? json;

    return WeatherData(
      current: Current.fromJson(data),
      hourly: (data['hourly'] as List<dynamic>? ?? [])
          .map((e) => Hourly.fromJson(e as Map<String, dynamic>))
          .toList(),
      daily: (data['daily'] as List<dynamic>? ?? [])
          .map((e) => Daily.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  // Get weather title from Weather
  String get weather => current.weather.first.main;

  /// Get weather description from Weather
  String get description => current.weather.first.description;

  /// Get weather icon name from Weather
  String get weatherIcon => current.weather.first.icon;

  WeatherData copyWith({
    double? latitude,
    double? longitude,
    Current? current,
    List<Hourly>? hourly,
    List<Daily>? daily,
  }) {
    return WeatherData(
      current: current ?? this.current,
      hourly: hourly ?? this.hourly,
      daily: daily ?? this.daily,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WeatherData &&
        other.current == current &&
        other.hourly == hourly &&
        other.daily == daily &&
        other.current.timestamp == current.timestamp;
  }

  @override
  int get hashCode => Object.hash(current, hourly, daily, current.timestamp);
}

/// Weather state consumed by the weather provider.
///
/// Carries current/hourly/daily forecast data alongside the resolved
/// location name, country, coordinates, and last update timestamp.
@immutable
class WeatherState {
  final Current? current;
  final List<Hourly>? hourly;
  final List<Daily>? daily;
  final String? locationName;
  final String? country;
  final double? latitude;
  final double? longitude;
  final DateTime? lastUpdated;

  const WeatherState({
    required this.current,
    required this.hourly,
    required this.daily,
    required this.locationName,
    required this.country,
    required this.latitude,
    required this.longitude,
    required this.lastUpdated,
  });

  /// Initial empty state
  const WeatherState.initial()
    : current = null,
      hourly = null,
      daily = null,
      locationName = null,
      country = null,
      latitude = null,
      longitude = null,
      lastUpdated = null;

  /// Check if we have weather data
  bool get hasData => current != null && hourly != null && daily != null;

  /// Check if we have location
  bool get hasLocation => latitude != null && longitude != null;

  /// Full location string
  String get fullLocation {
    if (locationName == null) return 'Unknown Location';
    if (country != null && country!.isNotEmpty) {
      return '$locationName, $country';
    }
    return locationName!;
  }

  WeatherState copyWith({
    Current? current,
    List<Hourly>? hourly,
    List<Daily>? daily,
    String? locationName,
    String? country,
    double? latitude,
    double? longitude,
    DateTime? lastUpdated,
  }) {
    return WeatherState(
      current: current ?? this.current,
      hourly: hourly ?? this.hourly,
      daily: daily ?? this.daily,
      locationName: locationName ?? this.locationName,
      country: country ?? this.country,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WeatherState &&
        other.current == current &&
        other.hourly == hourly &&
        other.daily == daily &&
        other.locationName == locationName &&
        other.lastUpdated == lastUpdated;
  }

  @override
  int get hashCode =>
      Object.hash(current, hourly, daily, locationName, lastUpdated);
}
