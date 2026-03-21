import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/features/weather/weather.dart';

import 'flood_monitor_state.dart';

/// Flood Monitor Provider
///
/// This provider integrates multiple data sources for flood risk monitoring:
/// 1. Weather data (current) - rain intensity, accumulated rainfall
/// 2. IoT sensors (future) - water surface distance, flow rate from backend
/// 3. Backend alerts (future) - pre-calculated risk scores and alerts
///
/// The provider is designed to be flexible and can work with:
/// - Weather-only mode (current implementation)
/// - IoT-only mode (when sensors are available)
/// - Combined mode (weather + IoT for best accuracy)
class FloodMonitorNotifier extends AsyncNotifier<FloodMonitorState> {
  Timer? _refreshTimer;

  /// Refresh interval - 5 minutes to match weather TTL
  static const Duration _refreshInterval = Duration(minutes: 5);

  @override
  Future<FloodMonitorState> build() async {
    // Cancel timer on dispose
    ref.onDispose(_cancelTimer);

    // Watch weather provider for reactive updates
    final weatherAsync = ref.watch(weatherProvider);

    // Keep this provider aligned with weather cache lifetime to avoid serving
    // stale flood summaries after the weather layer refreshes.
    _startRefreshTimer();

    // Build state from available data
    return weatherAsync.when(
      loading: () => const FloodMonitorState.initial(),
      error: (_, __) => const FloodMonitorState.initial(),
      data: (weatherState) => _buildStateFromWeather(weatherState),
    );
  }

  void _cancelTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  void _startRefreshTimer() {
    _cancelTimer();
    // Timer only triggers a refresh request; actual state recomputation still
    // flows through weatherProvider updates for a single source of truth.
    _refreshTimer = Timer.periodic(_refreshInterval, (_) {
      _refreshData();
    });
  }

  /// Build flood monitor state from weather data
  FloodMonitorState _buildStateFromWeather(WeatherState weather) {
    if (!weather.hasData || weather.current == null) {
      return const FloodMonitorState.initial();
    }

    final current = weather.current!;
    final hourly = weather.hourly ?? [];

    // Calculate current location monitoring point from weather
    final currentRainIntensity = current.rain;
    final rain6h = hourly.take(6).fold<double>(0, (sum, h) => sum + h.rain);
    final maxHourlyIntensity = hourly
        .take(12)
        .fold<double>(0, (max, h) => h.rain > max ? h.rain : max);

    // Calculate risk score (0.0 - 1.0) based on WMO thresholds
    final riskScore = _calculateRiskScore(
      currentRainIntensity,
      rain6h,
      maxHourlyIntensity,
    );

    // Determine alert severity based on risk score
    final alertSeverity = _riskScoreToAlert(riskScore);

    final currentLocation = MonitoringPoint.fromWeather(
      id: 'current_location',
      name: weather.locationName ?? 'Current Location',
      latitude: weather.latitude ?? 0,
      longitude: weather.longitude ?? 0,
      rainIntensity: currentRainIntensity,
      rain6h: rain6h,
      riskScore: riskScore,
      alertSeverity: alertSeverity,
      alertMessage: _generateAlertMessage(
        riskScore,
        rain6h,
        maxHourlyIntensity,
      ),
    );

    // We intentionally keep this empty for weather-only mode so UI components
    // can distinguish "current location summary" from discrete station points.
    final points = <MonitoringPoint>[];

    return FloodMonitorState(
      points: points,
      currentLocation: currentLocation,
      overallRiskScore: riskScore,
      highestAlert: alertSeverity,
      regionSummary: _generateRegionSummary(riskScore, rain6h),
      lastUpdated: DateTime.now(),
    );
  }

  /// Calculate risk score (0.0 - 1.0) based on WMO rainfall thresholds
  ///
  /// Thresholds based on meteorological standards:
  /// - Light rain: < 2.5 mm/h
  /// - Moderate rain: 2.5 - 7.5 mm/h
  /// - Heavy rain: 7.5 - 50 mm/h
  /// - Violent rain: > 50 mm/h
  double _calculateRiskScore(
    double currentIntensity,
    double rain6h,
    double maxHourlyIntensity,
  ) {
    double score = 0.0;

    // Score based on 6h accumulated rain (max 0.4)
    // 50mm+ in 6h = flash flood territory
    if (rain6h >= 50) {
      score += 0.4;
    } else if (rain6h >= 30) {
      score += 0.3;
    } else if (rain6h >= 10) {
      score += 0.15;
    } else if (rain6h >= 5) {
      score += 0.05;
    }

    // Score based on current intensity (max 0.3)
    if (currentIntensity >= 15) {
      score += 0.3;
    } else if (currentIntensity >= 7.5) {
      score += 0.2;
    } else if (currentIntensity >= 2.5) {
      score += 0.1;
    }

    // Score based on max upcoming intensity (max 0.3)
    if (maxHourlyIntensity >= 20) {
      score += 0.3;
    } else if (maxHourlyIntensity >= 10) {
      score += 0.2;
    } else if (maxHourlyIntensity >= 5) {
      score += 0.1;
    }

    return score.clamp(0.0, 1.0);
  }

  /// Convert risk score to alert severity
  AlertSeverity _riskScoreToAlert(double riskScore) {
    // Thresholds are intentionally monotonic so UI badges and summaries always
    // move in one direction as score increases.
    if (riskScore >= 0.8) return AlertSeverity.emergency;
    if (riskScore >= 0.6) return AlertSeverity.warning;
    if (riskScore >= 0.4) return AlertSeverity.watch;
    if (riskScore >= 0.2) return AlertSeverity.advisory;
    return AlertSeverity.none;
  }

  /// Generate alert message based on conditions
  String? _generateAlertMessage(
    double riskScore,
    double rain6h,
    double maxIntensity,
  ) {
    if (riskScore >= 0.8) {
      return 'Severe flood risk. Seek higher ground immediately.';
    }
    if (riskScore >= 0.6) {
      return 'High flood risk. Avoid low-lying areas and waterways.';
    }
    if (riskScore >= 0.4) {
      return 'Moderate flood risk. Stay alert and monitor conditions.';
    }
    if (riskScore >= 0.2) {
      return 'Minor flood risk. Be aware of changing conditions.';
    }
    return null;
  }

  /// Generate summary for the region
  String _generateRegionSummary(double riskScore, double rain6h) {
    if (riskScore >= 0.6) {
      return 'Heavy rainfall expected. ${rain6h.toStringAsFixed(0)}mm in next 6h.';
    }
    if (riskScore >= 0.3) {
      return 'Moderate rainfall. ${rain6h.toStringAsFixed(0)}mm expected.';
    }
    if (rain6h > 0) {
      return 'Light rainfall expected. ${rain6h.toStringAsFixed(1)}mm in next 6h.';
    }
    return 'Conditions normal. No significant rainfall expected.';
  }

  /// Refresh data manually
  Future<void> refresh() async {
    // Refresh weather data
    await ref.read(weatherProvider.notifier).refresh();
  }

  /// Silently refresh data (for background updates)
  Future<void> _refreshData() async {
    // In the future, this will also fetch IoT data from backend
    // For now, weather provider handles its own refresh
    // Intentionally left as no-op to preserve timer cadence wiring until
    // additional data sources are introduced.
  }

  // ============================================================
  // Future IoT Integration Methods (to be implemented)
  // ============================================================

  /// Fetch monitoring points from backend API
  /// This will be called when IoT integration is ready
  // Future<List<MonitoringPoint>> _fetchMonitoringPoints() async {
  //   // TODO: Implement API call to fetch IoT sensor data
  //   // Example endpoint: GET /api/v1/flood/monitoring-points
  //   // Response: { "points": [...], "region_risk": 0.5, "alerts": [...] }
  //   return [];
  // }

  /// Subscribe to real-time IoT updates via WebSocket
  /// This will be called when real-time updates are needed
  // void _subscribeToRealtimeUpdates() {
  //   // TODO: Implement WebSocket connection for real-time IoT data
  //   // Example: wss://fms.thekittipongpras.work/ws/flood-monitor
  // }

  /// Combine weather and IoT data for final risk assessment
  // FloodMonitorState _combineDataSources(
  //   WeatherState weather,
  //   List<MonitoringPoint> iotPoints,
  //   BackendAlerts alerts,
  // ) {
  //   // Backend will handle the complex risk calculation
  //   // combining weather predictions with actual water surface distances
  //   return FloodMonitorState(...);
  // }
}

/// Main flood monitor provider
final floodMonitorProvider =
    AsyncNotifierProvider<FloodMonitorNotifier, FloodMonitorState>(
      FloodMonitorNotifier.new,
    );

/// Convenience provider for current location flood data
final currentLocationFloodProvider = Provider<MonitoringPoint?>((ref) {
  return ref.watch(floodMonitorProvider).value?.currentLocation;
});

/// Convenience provider for overall risk score
final overallFloodRiskProvider = Provider<double>((ref) {
  return ref.watch(floodMonitorProvider).value?.overallRiskScore ?? 0.0;
});

/// Convenience provider for highest alert
final highestAlertProvider = Provider<AlertSeverity>((ref) {
  return ref.watch(floodMonitorProvider).value?.highestAlert ??
      AlertSeverity.none;
});

/// Convenience provider for risk level string
final floodRiskLevelProvider = Provider<String>((ref) {
  return ref.watch(floodMonitorProvider).value?.overallRiskLevel ?? 'minimal';
});

/// Convenience provider for region summary
final regionSummaryProvider = Provider<String?>((ref) {
  return ref.watch(floodMonitorProvider).value?.regionSummary;
});

/// Convenience provider to check if data is loading
final isFloodDataLoadingProvider = Provider<bool>((ref) {
  return ref.watch(floodMonitorProvider).isLoading;
});

/// Convenience provider for monitoring points with alerts
final alertPointsProvider = Provider<List<MonitoringPoint>>((ref) {
  return ref.watch(floodMonitorProvider).value?.alertPoints ?? [];
});
