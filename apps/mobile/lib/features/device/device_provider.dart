import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_model.dart';
import 'device_repository.dart';

// =============================================================================
// DEVICE PROVIDERS - Clean, simple, consistent
// =============================================================================

/// Static device info from backend API (locations, metadata)
/// This loads once and is fast
final deviceInfoProvider = FutureProvider<List<DeviceInfo>>((ref) {
  // Keep alive to prevent data loss when navigating away
  ref.keepAlive();

  final repo = ref.watch(deviceRepositoryProvider);
  return repo.fetchAllDevices();
});

/// Real-time readings from Firebase RTDB
/// This streams continuously for live updates
final deviceReadingsProvider = StreamProvider<Map<String, DeviceReading>>((
  ref,
) {
  // Keep alive to maintain real-time connection when navigating
  ref.keepAlive();

  final repo = ref.watch(deviceRepositoryProvider);
  return repo.watchAllReadings();
});

/// Combined device data (static info + live readings)
/// Use this for UI that needs complete device data
final devicesProvider = Provider<List<Device>>((ref) {
  final infoAsync = ref.watch(deviceInfoProvider);
  final readingsAsync = ref.watch(deviceReadingsProvider);

  return infoAsync.when(
    data: (infos) {
      final readings = readingsAsync.when(
        data: (r) => r,
        // Keep stale-friendly rendering: static device cards still show while
        // realtime stream reconnects.
        loading: () => <String, DeviceReading>{},
        error: (_, __) => <String, DeviceReading>{},
      );
      return infos.map((info) {
        return Device(info: info, latestReading: readings[info.deviceId]);
      }).toList();
    },
    loading: () => [],
    error: (_, __) => [],
  );
});

/// Active devices only
final activeDevicesProvider = Provider<List<Device>>((ref) {
  return ref.watch(devicesProvider).where((d) => d.isActive).toList();
});

/// Devices with alerts
final alertDevicesProvider = Provider<List<Device>>((ref) {
  return ref.watch(devicesProvider).where((d) => d.hasAlert).toList();
});

/// Single device stream (for bottom sheet - real-time complete data)
final deviceStreamProvider = StreamProvider.family<Device?, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(deviceRepositoryProvider);
  return repo.watchDevice(deviceId);
});

/// Single device reading stream
final deviceReadingProvider = StreamProvider.family<DeviceReading?, String>((
  ref,
  deviceId,
) {
  final repo = ref.watch(deviceRepositoryProvider);
  return repo.watchReading(deviceId);
});

/// Loading state helper
final isDevicesLoadingProvider = Provider<bool>((ref) {
  return ref.watch(deviceInfoProvider).isLoading;
});

/// Device count
final deviceCountProvider = Provider<int>((ref) {
  return ref.watch(activeDevicesProvider).length;
});

/// Alert count
final alertCountProvider = Provider<int>((ref) {
  return ref.watch(alertDevicesProvider).length;
});
