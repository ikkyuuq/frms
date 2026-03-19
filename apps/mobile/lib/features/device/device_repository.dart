import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/network/api_client.dart';
import 'package:fms/core/providers/providers.dart';

import 'device_model.dart';

/// Repository for all device data operations.
///
/// Uses a dual-source strategy:
/// - **Backend API** ([ApiClient]): static device info, locations, and metadata
///   (fast, fetched once).
/// - **Firebase RTDB** ([FirebaseDatabase]): real-time sensor readings
///   (continuous stream).
///
/// This separation ensures fast initial load while maintaining live data updates.
class DeviceRepository {
  DeviceRepository({
    required ApiClient apiClient,
    required FirebaseDatabase database,
  }) : _apiClient = apiClient,
       _database = database;

  final ApiClient _apiClient;
  final FirebaseDatabase _database;

  DatabaseReference get _devicesRef => _database.ref('devices');

  // ---------------------------------------------------------------------------
  // STATIC DATA (from Backend API) - Device info, locations, metadata
  // ---------------------------------------------------------------------------

  /// Fetch all devices from backend (fast)
  Future<List<DeviceInfo>> fetchAllDevices() async {
    final response = await _apiClient.get<Map<String, dynamic>>(
      '/api/v1/devices',
    );

    final data = response['data'] as List<dynamic>?;
    if (data == null) return [];

    return data
        .map((e) => DeviceInfo.fromApiJson(e as Map<String, dynamic>))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // REALTIME DATA (from Firebase RTDB) - Sensor readings only
  // ---------------------------------------------------------------------------

  /// Stream all device readings (real-time)
  Stream<Map<String, DeviceReading>> watchAllReadings() {
    return _devicesRef.onValue.map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null) return <String, DeviceReading>{};

      final readings = <String, DeviceReading>{};
      data.forEach((deviceId, deviceData) {
        if (deviceData is Map) {
          final latestData = deviceData['latest'] as Map<dynamic, dynamic>?;
          if (latestData != null) {
            readings[deviceId as String] = DeviceReading.fromJson(latestData);
          }
        }
      });
      return readings;
    });
  }

  /// Stream single device reading (real-time)
  Stream<DeviceReading?> watchReading(String deviceId) {
    return _devicesRef.child(deviceId).child('latest').onValue.map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null) return null;
      return DeviceReading.fromJson(data);
    });
  }

  /// Stream complete device data (info from RTDB for bottom sheet)
  Stream<Device?> watchDevice(String deviceId) {
    return _devicesRef.child(deviceId).onValue.map((event) {
      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null) return null;

      final infoData = data['info'] as Map<dynamic, dynamic>?;
      final latestData = data['latest'] as Map<dynamic, dynamic>?;
      if (infoData == null) return null;

      return Device(
        info: DeviceInfo.fromJson(infoData),
        latestReading: latestData != null
            ? DeviceReading.fromJson(latestData)
            : null,
      );
    });
  }
}

// =============================================================================
// PROVIDERS
// =============================================================================

/// Device Repository (single instance)
final deviceRepositoryProvider = Provider<DeviceRepository>((ref) {
  return DeviceRepository(
    apiClient: ref.watch(apiClientProvider),
    database: ref.watch(firebaseDatabaseProvider),
  );
});
