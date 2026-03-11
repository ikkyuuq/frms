import 'package:fms/core/constants/constants.dart';

/// Device metadata including thresholds
class DeviceMetadata {
  final double waterLevelThreshold;
  final bool rainDetectionEnabled;
  final double notifyRadius;

  const DeviceMetadata({
    this.waterLevelThreshold = 0.0,
    this.rainDetectionEnabled = false,
    this.notifyRadius = 10.0,
  });

  factory DeviceMetadata.fromJson(Map<dynamic, dynamic> json) {
    return DeviceMetadata(
      waterLevelThreshold:
          (json['water_level_threshold'] as num?)?.toDouble() ?? 0.0,
      rainDetectionEnabled: json['rain_detection_enabled'] as bool? ?? false,
      notifyRadius: (json['notify_radius'] as num?)?.toDouble() ?? 10.0,
    );
  }

  /// Parse from backend API response
  factory DeviceMetadata.fromApiJson(Map<String, dynamic> json) {
    return DeviceMetadata(
      waterLevelThreshold:
          (json['water_level_threshold'] as num?)?.toDouble() ?? 0.0,
      rainDetectionEnabled: json['rain_detection_enabled'] as bool? ?? false,
      notifyRadius: (json['notify_radius'] as num?)?.toDouble() ?? 10.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'water_level_threshold': waterLevelThreshold,
    'rain_detection_enabled': rainDetectionEnabled,
    'notify_radius': notifyRadius,
  };
}

/// Device info - works with both Firebase RTDB and Backend API
class DeviceInfo {
  final String id;
  final String deviceId;
  final String status;
  final Location location;
  final DeviceMetadata metadata;

  const DeviceInfo({
    required this.id,
    required this.deviceId,
    required this.status,
    required this.location,
    required this.metadata,
  });

  /// Parse from Firebase RTDB
  factory DeviceInfo.fromJson(Map<dynamic, dynamic> json) {
    return DeviceInfo(
      id: json['id'] as String? ?? '',
      deviceId: json['device_id'] as String? ?? '',
      status: json['status'] as String? ?? 'inactive',
      location: json['location'] != null
          ? Location.fromJson(json['location'] as Map<dynamic, dynamic>)
          : const Location(latitude: 0, longitude: 0),
      metadata: json['metadata'] != null
          ? DeviceMetadata.fromJson(json['metadata'] as Map<dynamic, dynamic>)
          : const DeviceMetadata(),
    );
  }

  /// Parse from Backend API response
  factory DeviceInfo.fromApiJson(Map<String, dynamic> json) {
    return DeviceInfo(
      id: json['id'] as String? ?? '',
      deviceId: json['device_id'] as String? ?? '',
      status: json['status'] as String? ?? 'inactive',
      location: json['location'] != null
          ? Location.fromApiJson(json['location'] as Map<String, dynamic>)
          : const Location(latitude: 0, longitude: 0),
      metadata: json['metadata'] != null
          ? DeviceMetadata.fromApiJson(json['metadata'] as Map<String, dynamic>)
          : const DeviceMetadata(),
    );
  }

  bool get isActive => status == 'active';
}

/// Latest device reading - works with both Firebase RTDB and Backend API
class DeviceReading {
  final String deviceId;
  final String? timestamp;
  final double temperatureBme;
  final double humidityBme;
  final double temperatureDht;
  final double humidityDht;
  final String airQuality;
  final double pressure;
  final double waterLevel;
  final bool rainDetected;

  const DeviceReading({
    required this.deviceId,
    this.timestamp,
    this.temperatureBme = 0.0,
    this.humidityBme = 0.0,
    this.temperatureDht = 0.0,
    this.humidityDht = 0.0,
    this.airQuality = 'normal',
    this.pressure = 0.0,
    this.waterLevel = 0.0,
    this.rainDetected = false,
  });

  /// Parse from Firebase RTDB
  factory DeviceReading.fromJson(Map<dynamic, dynamic> json) {
    return DeviceReading(
      deviceId: json['device_id'] as String? ?? json['id'] as String? ?? '',
      timestamp: json['timestamp'] as String?,
      temperatureBme: (json['temperature_bme'] as num?)?.toDouble() ?? 0.0,
      humidityBme: (json['humidity_bme'] as num?)?.toDouble() ?? 0.0,
      temperatureDht: (json['temperature_dht'] as num?)?.toDouble() ?? 0.0,
      humidityDht: (json['humidity_dht'] as num?)?.toDouble() ?? 0.0,
      airQuality: json['air_quality'] as String? ?? 'normal',
      pressure: (json['pressure'] as num?)?.toDouble() ?? 0.0,
      waterLevel: (json['water_level'] as num?)?.toDouble() ?? 0.0,
      rainDetected: json['rain_detected'] as bool? ?? false,
    );
  }

  /// Parse from Backend API response
  factory DeviceReading.fromApiJson(Map<String, dynamic> json) {
    return DeviceReading(
      deviceId: json['device_id'] as String? ?? '',
      timestamp: json['timestamp'] as String?,
      temperatureBme: (json['temperature_bme'] as num?)?.toDouble() ?? 0.0,
      humidityBme: (json['humidity_bme'] as num?)?.toDouble() ?? 0.0,
      temperatureDht: (json['temperature_dht'] as num?)?.toDouble() ?? 0.0,
      humidityDht: (json['humidity_dht'] as num?)?.toDouble() ?? 0.0,
      airQuality: json['air_quality'] as String? ?? 'normal',
      pressure: (json['pressure'] as num?)?.toDouble() ?? 0.0,
      waterLevel: (json['water_level'] as num?)?.toDouble() ?? 0.0,
      rainDetected: json['rain_detected'] as bool? ?? false,
    );
  }

  DateTime? get parsedTimestamp {
    if (timestamp == null) return null;
    try {
      return DateTime.parse(timestamp!);
    } catch (_) {
      return null;
    }
  }
}

/// Combined device data (info + latest reading)
class Device {
  final DeviceInfo info;
  final DeviceReading? latestReading;

  const Device({required this.info, this.latestReading});

  String get deviceId => info.deviceId;
  String get id => info.id;
  String get status => info.status;
  bool get isActive => info.isActive;
  Location get location => info.location;
  DeviceMetadata get metadata => info.metadata;
  double get latitude => location.latitude;
  double get longitude => location.longitude;
  double get notifyRadius => metadata.notifyRadius;
  double get threshold => metadata.waterLevelThreshold;

  double? get waterLevel => latestReading?.waterLevel;
  bool get hasAlert =>
      waterLevel != null && waterLevel! >= threshold && threshold > 0;

  /// Calculate alert severity based on water level vs threshold
  String get alertSeverity {
    if (waterLevel == null || threshold <= 0) return 'none';
    final ratio = waterLevel! / threshold;
    if (ratio >= 1.5) return 'critical';
    if (ratio >= 1.25) return 'danger';
    if (ratio >= 1.1) return 'warning';
    if (ratio >= 1.0) return 'info';
    return 'none';
  }
}
