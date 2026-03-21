import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/network.dart';
import 'weather_state.dart';

/// Repository for fetching weather data.
///
/// This is the DATA LAYER - it handles all API calls related to weather.
/// The repository pattern separates data fetching from business logic.
class WeatherRepository {
  WeatherRepository(this._apiClient);

  final ApiClient _apiClient;

  /// Get all weather by coordinates
  Future<WeatherData> getWeather({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final data = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/weather/$latitude/$longitude',
      );

      return WeatherData.fromJson(data);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to fetch weather: $e');
    }
  }

  /// Get all weather by coordinates
  Future<Current> getCurrentWeather({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final data = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/weather/current/$latitude/$longitude',
      );

      return Current.fromJson(data);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to fetch weather: $e');
    }
  }

  /// Get weather horly forecast
  Future<List<Hourly>> getWeatherHourly({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final response = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/weather/hourly/$latitude/$longitude',
      );

      // Support both enveloped ({data:{hourly:[...]}}) and direct payloads from
      // different backend handler generations.
      final data = response['data'] as Map<String, dynamic>? ?? response;
      final list = data['hourly'] as List<dynamic>? ?? [];
      return list
          .map((item) => Hourly.fromJson(item as Map<String, dynamic>))
          .toList();
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to fetch forecast: $e');
    }
  }

  /// Get weather horly forecast
  Future<List<Daily>> getWeatherDaily({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final response = await _apiClient.get<Map<String, dynamic>>(
        '/api/v1/weather/daily/$latitude/$longitude',
      );

      // Support both enveloped ({data:{daily:[...]}}) and direct payloads from
      // different backend handler generations.
      final data = response['data'] as Map<String, dynamic>? ?? response;
      final list = data['daily'] as List<dynamic>? ?? [];
      return list
          .map((item) => Daily.fromJson(item as Map<String, dynamic>))
          .toList();
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to fetch forecast: $e');
    }
  }
}

/// Provider for weather repository
///
/// Usage in providers:
/// ```dart
/// final repo = ref.watch(weatherRepositoryProvider);
/// final weather = await repo.getCurrentWeather(lat: 10.0, lng: 106.0);
/// ```
final weatherRepositoryProvider = Provider<WeatherRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return WeatherRepository(apiClient);
});
