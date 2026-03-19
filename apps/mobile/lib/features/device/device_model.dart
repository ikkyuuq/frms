import 'package:fms/core/constants/constants.dart';

/// Metadata configuration for a flood monitoring device.
///
/// Contains rain detection preference and the notification radius
/// (in km) within which users receive alerts from this device.
class DeviceMetadata {
  final bool rainDetectionEnabled;
  final double notifyRadius;

  const DeviceMetadata({
    this.rainDetectionEnabled = false,
    this.notifyRadius = 10.0,
  });

  factory DeviceMetadata.fromJson(Map<dynamic, dynamic> json) {
    return DeviceMetadata(
      rainDetectionEnabled: json['rain_detection_enabled'] as bool? ?? false,
      notifyRadius: (json['notify_radius'] as num?)?.toDouble() ?? 10.0,
    );
  }

  /// Parse from backend API response
  factory DeviceMetadata.fromApiJson(Map<String, dynamic> json) {
    return DeviceMetadata(
      rainDetectionEnabled: json['rain_detection_enabled'] as bool? ?? false,
      notifyRadius: (json['notify_radius'] as num?)?.toDouble() ?? 10.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'rain_detection_enabled': rainDetectionEnabled,
    'notify_radius': notifyRadius,
  };
}

/// Threshold values for water surface distance alert levels.
///
/// Defines three levels: [danger], [info], and [safe].
/// A lower water surface distance means higher flood risk.
/// Values must satisfy `danger < info < safe` when [isConfigured] is true.
class DeviceThreshold {
  final double danger;
  final double info;
  final double safe;

  const DeviceThreshold({this.danger = 0.0, this.info = 0.0, this.safe = 0.0});

  factory DeviceThreshold.fromJson(Map<dynamic, dynamic> json) {
    return DeviceThreshold(
      danger: (json['danger'] as num?)?.toDouble() ?? 0.0,
      info: (json['info'] as num?)?.toDouble() ?? 0.0,
      safe: (json['safe'] as num?)?.toDouble() ?? 0.0,
    );
  }

  factory DeviceThreshold.fromApiJson(Map<String, dynamic> json) {
    return DeviceThreshold(
      danger: (json['danger'] as num?)?.toDouble() ?? 0.0,
      info: (json['info'] as num?)?.toDouble() ?? 0.0,
      safe: (json['safe'] as num?)?.toDouble() ?? 0.0,
    );
  }

  bool get isConfigured =>
      danger > 0 && info > 0 && safe > 0 && danger < info && info < safe;
}

/// Static device information from the backend API.
///
/// Contains device identity, location, threshold configuration,
/// and metadata. Supports parsing from both Firebase RTDB and API responses.
class DeviceInfo {
  final String id;
  final String deviceId;
  final String status;
  final Location location;
  final DeviceThreshold threshold;
  final DeviceMetadata metadata;

  const DeviceInfo({
    required this.id,
    required this.deviceId,
    required this.status,
    required this.location,
    required this.threshold,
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
      threshold: json['threshold'] != null
          ? DeviceThreshold.fromJson(json['threshold'] as Map<dynamic, dynamic>)
          : const DeviceThreshold(),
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
      threshold: json['threshold'] != null
          ? DeviceThreshold.fromApiJson(
              json['threshold'] as Map<String, dynamic>,
            )
          : const DeviceThreshold(),
      metadata: json['metadata'] != null
          ? DeviceMetadata.fromApiJson(json['metadata'] as Map<String, dynamic>)
          : const DeviceMetadata(),
    );
  }

  bool get isActive => status == 'active';
}

/// Latest sensor reading from a flood monitoring device.
///
/// Includes temperature, humidity, pressure, water surface distance,
/// and rain detection. Dual-probe fields (BME / DHT) allow averaging
/// for more reliable readings. Supports parsing from both Firebase
/// RTDB and API responses.
class DeviceReading {
  final String deviceId;
  final String? timestamp;
  final double temperatureBme;
  final double humidityBme;
  final double temperatureDht;
  final double humidityDht;
  final String airQuality;
  final double pressure;
  final double waterSurfaceDistance;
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
    this.waterSurfaceDistance = 0.0,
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
      waterSurfaceDistance:
          (json['water_surface_distance'] as num?)?.toDouble() ??
          (json['water_level'] as num?)?.toDouble() ??
          0.0,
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
      waterSurfaceDistance:
          (json['water_surface_distance'] as num?)?.toDouble() ??
          (json['water_level'] as num?)?.toDouble() ??
          0.0,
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

/// Combined device data model aggregating [DeviceInfo] and [DeviceReading].
///
/// Provides convenient accessors for alert status and severity.
/// Used by the UI layer to render device markers and detail sheets.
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
  DeviceThreshold get thresholdConfig => info.threshold;
  double get threshold => thresholdConfig.safe;
  double get dangerThreshold => thresholdConfig.danger;
  double get infoThreshold => thresholdConfig.info;

  double? get waterSurfaceDistance => latestReading?.waterSurfaceDistance;
  bool get hasAlert =>
      thresholdConfig.isConfigured &&
      waterSurfaceDistance != null &&
      waterSurfaceDistance! < threshold;

  /// Calculate alert severity based on water surface distance thresholds.
  String get alertSeverity {
    if (!thresholdConfig.isConfigured || waterSurfaceDistance == null) {
      return 'none';
    }

    final distance = waterSurfaceDistance!;
    if (distance < thresholdConfig.danger) return 'critical';
    if (distance < thresholdConfig.info) return 'danger';
    if (distance < thresholdConfig.safe) return 'info';
    return 'none';
  }
}
