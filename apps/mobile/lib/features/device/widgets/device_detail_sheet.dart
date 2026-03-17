import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/features/device/device.dart';

/// Bottom sheet showing device details - REACTIVE to real-time updates
class DeviceDetailSheet extends ConsumerWidget {
  const DeviceDetailSheet({super.key, required this.deviceId});

  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    // Watch the device stream for real-time updates
    final deviceAsync = ref.watch(deviceStreamProvider(deviceId));

    return DraggableScrollableSheet(
      initialChildSize: 0.45,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: deviceAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (device) {
              if (device == null) {
                return const Center(child: Text('Device not found'));
              }
              return _DeviceDetailContent(
                device: device,
                scrollController: scrollController,
              );
            },
          ),
        );
      },
    );
  }
}

/// The actual content of the device detail sheet
class _DeviceDetailContent extends StatelessWidget {
  const _DeviceDetailContent({
    required this.device,
    required this.scrollController,
  });

  final Device device;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Column(
      children: [
        // Drag handle
        Container(
          margin: const EdgeInsets.only(top: 12),
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: scheme.outlineVariant,
            borderRadius: BorderRadius.circular(2),
          ),
        ),

        // Content
        Expanded(
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(20),
            children: [
              _buildHeader(context, theme, scheme, isDark),
              const SizedBox(height: 20),
              if (device.hasAlert) ...[
                _buildAlertCard(scheme),
                const SizedBox(height: 16),
              ],
              _buildReadingsSection(theme, scheme, isDark),
              const SizedBox(height: 20),
              _buildInfoSection(theme, scheme, isDark),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
    bool isDark,
  ) {
    final statusColor = device.isActive ? Colors.green : Colors.grey;

    return Row(
      children: [
        // Device icon with status indicator
        Stack(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.sensors_rounded,
                color: scheme.primary,
                size: 28,
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 2),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 16),

        // Device ID and status
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                device.deviceId,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  device.status.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Close button
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: Icon(Icons.close_rounded, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildAlertCard(ColorScheme scheme) {
    final (alertColor, alertIcon, alertLabel) = _getAlertStyle();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: alertColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: alertColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: alertColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(alertIcon, color: alertColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alertLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: alertColor,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Water level at ${device.waterLevel?.toStringAsFixed(2) ?? '-'} m '
                  '(threshold: ${device.threshold.toStringAsFixed(1)} m)',
                  style: TextStyle(
                    fontSize: 13,
                    color: alertColor.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (Color, IconData, String) _getAlertStyle() {
    return switch (device.alertSeverity) {
      'critical' => (Colors.red, Icons.error_rounded, 'Critical Alert'),
      'danger' => (Colors.orange, Icons.warning_rounded, 'Danger Alert'),
      'warning' => (
        Colors.amber.shade700,
        Icons.warning_amber_rounded,
        'Warning',
      ),
      'info' => (Colors.blue, Icons.info_rounded, 'Info'),
      _ => (Colors.grey, Icons.info_outline, 'Normal'),
    };
  }

  Widget _buildReadingsSection(
    ThemeData theme,
    ColorScheme scheme,
    bool isDark,
  ) {
    final reading = device.latestReading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Current Readings',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const Spacer(),
            // Live indicator
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'LIVE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.green,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Dual-sensor view: Sensor A and Sensor B help cross-check conditions.',
          style: TextStyle(
            fontSize: 11,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 12),

        // Readings grid
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _ReadingTile(
                      icon: Icons.water_drop_rounded,
                      iconColor: Colors.blue,
                      label: 'Water Level',
                      value: reading?.waterLevel.toStringAsFixed(2) ?? '-',
                      unit: 'm',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ReadingTile(
                      icon: Icons.thermostat_rounded,
                      iconColor: Colors.orange,
                      label: 'Temp (Sensor A)',
                      value: reading?.temperatureBme.toStringAsFixed(2) ?? '-',
                      unit: '°C',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ReadingTile(
                      icon: Icons.water_outlined,
                      iconColor: Colors.teal,
                      label: 'Humidity (Sensor A)',
                      value: reading?.humidityBme.toStringAsFixed(2) ?? '-',
                      unit: '%',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ReadingTile(
                      icon: Icons.speed_rounded,
                      iconColor: Colors.purple,
                      label: 'Pressure',
                      value: reading?.pressure.toStringAsFixed(2) ?? '-',
                      unit: 'hPa',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ReadingTile(
                      icon: Icons.thermostat_rounded,
                      iconColor: Colors.deepOrange,
                      label: 'Temp (Sensor B)',
                      value: reading?.temperatureDht.toStringAsFixed(2) ?? '-',
                      unit: '°C',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ReadingTile(
                      icon: Icons.water_outlined,
                      iconColor: Colors.cyan,
                      label: 'Humidity (Sensor B)',
                      value: reading?.humidityDht.toStringAsFixed(2) ?? '-',
                      unit: '%',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _ReadingTile(
                icon: Icons.air_rounded,
                iconColor: _getAirQualityColor(reading?.airQuality),
                label: 'Air Quality',
                value: _formatAirQuality(reading?.airQuality),
                unit: '',
                fullWidth: true,
              ),
              if (device.metadata.rainDetectionEnabled) ...[
                const SizedBox(height: 12),
                _ReadingTile(
                  icon: reading?.rainDetected == true
                      ? Icons.umbrella_rounded
                      : Icons.wb_sunny_rounded,
                  iconColor: reading?.rainDetected == true
                      ? Colors.blue
                      : Colors.amber,
                  label: 'Rain Detection',
                  value: reading?.rainDetected == true ? 'Raining' : 'Clear',
                  unit: '',
                  fullWidth: true,
                ),
              ],
            ],
          ),
        ),

        // Last updated
        if (reading?.parsedTimestamp != null) ...[
          const SizedBox(height: 8),
          Text(
            'Last updated: ${_formatTimestamp(reading!.parsedTimestamp!)}',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildInfoSection(ThemeData theme, ColorScheme scheme, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Device Information',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              _InfoRow(
                label: 'Location',
                value:
                    '${device.latitude.toStringAsFixed(5)}, ${device.longitude.toStringAsFixed(5)}',
              ),
              const Divider(height: 20),
              _InfoRow(
                label: 'Alert Threshold',
                value: '${device.threshold.toStringAsFixed(1)} m',
              ),
              const Divider(height: 20),
              _InfoRow(
                label: 'Notify Radius',
                value: '${device.notifyRadius.toStringAsFixed(1)} km',
              ),
              if (device.metadata.rainDetectionEnabled) ...[
                const Divider(height: 20),
                const _InfoRow(label: 'Rain Detection', value: 'Enabled'),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final diff = now.difference(timestamp);

    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Color _getAirQualityColor(String? airQuality) {
    return switch (airQuality) {
      'moderate' => Colors.amber.shade700,
      'unhealthy' => Colors.orange,
      'very unhealthy' => Colors.red,
      _ => Colors.green,
    };
  }

  String _formatAirQuality(String? airQuality) {
    if (airQuality == null || airQuality.isEmpty) return 'Normal';
    return airQuality
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join(' ');
  }
}

/// Single reading tile widget
class _ReadingTile extends StatelessWidget {
  const _ReadingTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.unit,
    this.fullWidth = false,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String unit;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 2),
                RichText(
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    children: [
                      TextSpan(text: value),
                      if (unit.isNotEmpty)
                        TextSpan(
                          text: ' $unit',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.normal,
                            color: scheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Info row for device details
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
      ],
    );
  }
}
