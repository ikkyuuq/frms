import 'package:flutter/foundation.dart';

/// Data source type for flood risk calculation
enum FloodDataSource {
  /// Weather-based prediction only
  weather,

  /// IoT sensor data only
  iot,

  /// Combined weather + IoT (most accurate)
  combined,
}

/// Alert severity levels from backend alert engine
enum AlertSeverity {
  none,
  advisory, // Be aware
  watch, // Be prepared
  warning, // Take action
  emergency, // Immediate danger
}

/// Represents a monitoring station/point (IoT device or virtual weather point)
@immutable
class MonitoringPoint {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final FloodDataSource dataSource;

  /// Current water surface distance from IoT sensor (null if weather-only)
  final double? waterLevelCm;

  /// Water level threshold for flooding (from backend config)
  final double? floodThresholdCm;

  /// Current rain intensity mm/h (from weather or IoT rain gauge)
  final double? rainIntensity;

  /// Accumulated rain in last 6 hours (mm)
  final double? rain6h;

  /// Flood risk level (0.0 - 1.0) calculated by backend
  final double riskScore;

  /// Alert from backend alert engine
  final AlertSeverity alertSeverity;

  /// Alert message from backend
  final String? alertMessage;

  /// Last data update timestamp
  final DateTime lastUpdated;

  /// Is the sensor/point online?
  final bool isOnline;

  const MonitoringPoint({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.dataSource,
    this.waterLevelCm,
    this.floodThresholdCm,
    this.rainIntensity,
    this.rain6h,
    required this.riskScore,
    required this.alertSeverity,
    this.alertMessage,
    required this.lastUpdated,
    this.isOnline = true,
  });

  /// Create from weather data only (no IoT)
  factory MonitoringPoint.fromWeather({
    required String id,
    required String name,
    required double latitude,
    required double longitude,
    required double rainIntensity,
    required double rain6h,
    required double riskScore,
    AlertSeverity alertSeverity = AlertSeverity.none,
    String? alertMessage,
  }) {
    return MonitoringPoint(
      id: id,
      name: name,
      latitude: latitude,
      longitude: longitude,
      dataSource: FloodDataSource.weather,
      rainIntensity: rainIntensity,
      rain6h: rain6h,
      riskScore: riskScore,
      alertSeverity: alertSeverity,
      alertMessage: alertMessage,
      lastUpdated: DateTime.now(),
    );
  }

  /// Create from API response (flexible for weather, IoT, or combined)
  factory MonitoringPoint.fromJson(Map<String, dynamic> json) {
    return MonitoringPoint(
      id: json['id'] as String,
      name: json['name'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      dataSource: _parseDataSource(json['data_source'] as String?),
      waterLevelCm: (json['water_level_cm'] as num?)?.toDouble(),
      floodThresholdCm: (json['flood_threshold_cm'] as num?)?.toDouble(),
      rainIntensity: (json['rain_intensity'] as num?)?.toDouble(),
      rain6h: (json['rain_6h'] as num?)?.toDouble(),
      riskScore: (json['risk_score'] as num?)?.toDouble() ?? 0.0,
      alertSeverity: _parseAlertSeverity(json['alert_severity'] as String?),
      alertMessage: json['alert_message'] as String?,
      lastUpdated: json['last_updated'] != null
          ? DateTime.parse(json['last_updated'] as String)
          : DateTime.now(),
      isOnline: json['is_online'] as bool? ?? true,
    );
  }

  static FloodDataSource _parseDataSource(String? source) {
    switch (source) {
      case 'iot':
        return FloodDataSource.iot;
      case 'combined':
        return FloodDataSource.combined;
      default:
        // Default to weather so unknown backend enum values degrade gracefully
        // instead of blocking map rendering.
        return FloodDataSource.weather;
    }
  }

  static AlertSeverity _parseAlertSeverity(String? severity) {
    switch (severity) {
      case 'advisory':
        return AlertSeverity.advisory;
      case 'watch':
        return AlertSeverity.watch;
      case 'warning':
        return AlertSeverity.warning;
      case 'emergency':
        return AlertSeverity.emergency;
      default:
        // Treat unknown severities as none to avoid false-positive alerts.
        return AlertSeverity.none;
    }
  }

  /// Risk level as string
  String get riskLevel {
    if (riskScore >= 0.75) return 'high';
    if (riskScore >= 0.5) return 'moderate';
    if (riskScore >= 0.25) return 'low';
    return 'minimal';
  }

  /// Water level percentage of threshold (for IoT sensors)
  double? get waterLevelPercent {
    if (waterLevelCm == null || floodThresholdCm == null) return null;
    if (floodThresholdCm == 0) return 0;
    return (waterLevelCm! / floodThresholdCm!).clamp(0.0, 2.0);
  }

  MonitoringPoint copyWith({
    String? id,
    String? name,
    double? latitude,
    double? longitude,
    FloodDataSource? dataSource,
    double? waterLevelCm,
    double? floodThresholdCm,
    double? rainIntensity,
    double? rain6h,
    double? riskScore,
    AlertSeverity? alertSeverity,
    String? alertMessage,
    DateTime? lastUpdated,
    bool? isOnline,
  }) {
    // Like other copyWith helpers in this codebase, null means "keep current".
    // Explicitly clearing optional fields requires constructing a new instance.
    return MonitoringPoint(
      id: id ?? this.id,
      name: name ?? this.name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      dataSource: dataSource ?? this.dataSource,
      waterLevelCm: waterLevelCm ?? this.waterLevelCm,
      floodThresholdCm: floodThresholdCm ?? this.floodThresholdCm,
      rainIntensity: rainIntensity ?? this.rainIntensity,
      rain6h: rain6h ?? this.rain6h,
      riskScore: riskScore ?? this.riskScore,
      alertSeverity: alertSeverity ?? this.alertSeverity,
      alertMessage: alertMessage ?? this.alertMessage,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      isOnline: isOnline ?? this.isOnline,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MonitoringPoint &&
        other.id == id &&
        other.riskScore == riskScore &&
        other.alertSeverity == alertSeverity &&
        // lastUpdated participates so Riverpod consumers repaint when new sensor
        // data arrives even if severity/score did not cross thresholds.
        other.lastUpdated == lastUpdated;
  }

  @override
  int get hashCode => Object.hash(id, riskScore, alertSeverity, lastUpdated);
}

/// Overall flood monitoring state for the map
@immutable
class FloodMonitorState {
  /// All monitoring points (weather + IoT)
  final List<MonitoringPoint> points;

  /// Current location weather data
  final MonitoringPoint? currentLocation;

  /// Overall region risk score (0.0 - 1.0)
  final double overallRiskScore;

  /// Highest active alert in the region
  final AlertSeverity highestAlert;

  /// Summary message for the region
  final String? regionSummary;

  /// Last full data refresh
  final DateTime? lastUpdated;

  const FloodMonitorState({
    this.points = const [],
    this.currentLocation,
    this.overallRiskScore = 0.0,
    this.highestAlert = AlertSeverity.none,
    this.regionSummary,
    this.lastUpdated,
  });

  const FloodMonitorState.initial()
    : points = const [],
      currentLocation = null,
      overallRiskScore = 0.0,
      highestAlert = AlertSeverity.none,
      regionSummary = null,
      lastUpdated = null;

  /// Check if we have any data
  bool get hasData => points.isNotEmpty || currentLocation != null;

  /// Get points with active alerts
  List<MonitoringPoint> get alertPoints =>
      points.where((p) => p.alertSeverity != AlertSeverity.none).toList();

  /// Get high risk points
  List<MonitoringPoint> get highRiskPoints =>
      points.where((p) => p.riskScore >= 0.75).toList();

  /// Overall risk level as string
  String get overallRiskLevel {
    if (overallRiskScore >= 0.75) return 'high';
    if (overallRiskScore >= 0.5) return 'moderate';
    if (overallRiskScore >= 0.25) return 'low';
    return 'minimal';
  }

  FloodMonitorState copyWith({
    List<MonitoringPoint>? points,
    MonitoringPoint? currentLocation,
    double? overallRiskScore,
    AlertSeverity? highestAlert,
    String? regionSummary,
    DateTime? lastUpdated,
  }) {
    return FloodMonitorState(
      points: points ?? this.points,
      // copyWith keeps currentLocation sticky; explicit reset should use
      // FloodMonitorState.initial() to avoid accidental nulling on partial updates.
      currentLocation: currentLocation ?? this.currentLocation,
      overallRiskScore: overallRiskScore ?? this.overallRiskScore,
      highestAlert: highestAlert ?? this.highestAlert,
      regionSummary: regionSummary ?? this.regionSummary,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FloodMonitorState &&
        listEquals(other.points, points) &&
        other.currentLocation == currentLocation &&
        other.overallRiskScore == overallRiskScore &&
        // highestAlert participates even when score is unchanged so alert badge
        // transitions still trigger reactive rebuilds.
        other.highestAlert == highestAlert;
  }

  @override
  int get hashCode =>
      Object.hash(points, currentLocation, overallRiskScore, highestAlert);
}
