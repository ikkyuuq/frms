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
      // Start half-open to keep map context while surfacing key telemetry quickly.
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
    final statusLabel = device.status.toUpperCase();

    return Row(
      children: [
        // Device icon with status indicator
        Stack(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primaryContainer.withValues(alpha: 0.72),
                    scheme.primaryContainer.withValues(alpha: 0.44),
                  ],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.18),
                ),
                boxShadow: [
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.12),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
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
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 1.8),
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.24),
                  ),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                    letterSpacing: 0.35,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Close button
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          style: IconButton.styleFrom(
            backgroundColor: scheme.surfaceContainerHighest.withValues(
              alpha: isDark ? 0.24 : 0.55,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: Icon(
            Icons.close_rounded,
            color: scheme.onSurfaceVariant,
            size: 20,
          ),
        ),
      ],
    );
  }

  Widget _buildAlertCard(ColorScheme scheme) {
    final (alertColor, alertIcon, alertLabel) = _getAlertStyle();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            alertColor.withValues(alpha: 0.14),
            alertColor.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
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
                  'Water surface distance ${device.waterSurfaceDistance?.toStringAsFixed(2) ?? '-'} m '
                  '(safe: ${device.threshold.toStringAsFixed(1)} m, lower means higher risk)',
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
    final tempA = reading?.temperatureBme;
    final tempB = reading?.temperatureDht;
    final humidityA = reading?.humidityBme;
    final humidityB = reading?.humidityDht;

    // Prefer averaged values for quick-glance cards while preserving per-probe
    // readings below so calibration drift is still visible to operators.
    final avgTemp = _average(tempA, tempB);
    final avgHumidity = _average(humidityA, humidityB);

    final tempDetails = _buildProbeDetails(tempA, tempB, unit: '°C');
    final humidityDetails = _buildProbeDetails(humidityA, humidityB, unit: '%');
    final isRaining = reading?.rainDetected ?? false;
    final rainStatus = reading == null ? '--' : (isRaining ? 'Raining' : 'Dry');
    final pressure = reading?.pressure;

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
                color: Colors.green.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.withValues(alpha: 0.22)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.green.withValues(alpha: 0.6),
                          blurRadius: 6,
                          spreadRadius: 0.4,
                        ),
                      ],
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
        const SizedBox(height: 12),

        // Readings grid
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                (isDark ? scheme.surfaceContainerHigh : scheme.surfaceContainer)
                    .withValues(alpha: isDark ? 0.4 : 0.56),
                (isDark ? scheme.surfaceContainer : scheme.surface).withValues(
                  alpha: isDark ? 0.26 : 0.86,
                ),
              ],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      label: 'Water Surface Distance',
                      value: reading != null
                          ? '${reading.waterSurfaceDistance.toStringAsFixed(2)} m'
                          : '--',
                      icon: Icons.water_drop_rounded,
                      accentColor: Colors.blue,
                      supportText: 'Lower value = higher flood risk',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _MetricCard(
                label: 'Temperature',
                value: avgTemp != null
                    ? '${avgTemp.toStringAsFixed(2)} °C'
                    : '--',
                icon: Icons.thermostat_rounded,
                accentColor: Colors.orange,
                supportText: tempDetails,
              ),
              const SizedBox(height: 12),
              _MetricCard(
                label: 'Humidity',
                value: avgHumidity != null
                    ? '${avgHumidity.toStringAsFixed(2)} %'
                    : '--',
                icon: Icons.opacity_rounded,
                accentColor: Colors.cyan,
                supportText: humidityDetails,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      label: 'Rain Detection',
                      value: rainStatus,
                      icon: isRaining
                          ? Icons.umbrella_rounded
                          : Icons.wb_cloudy_rounded,
                      accentColor: isRaining ? Colors.blue : Colors.teal,
                      compact: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricCard(
                      label: 'Pressure',
                      value: pressure != null
                          ? '${pressure.toStringAsFixed(2)} hPa'
                          : '--',
                      icon: Icons.speed_rounded,
                      accentColor: Colors.deepPurple,
                      compact: true,
                    ),
                  ),
                ],
              ),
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
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                (isDark ? scheme.surfaceContainerHigh : scheme.surfaceContainer)
                    .withValues(alpha: isDark ? 0.34 : 0.58),
                (isDark ? scheme.surfaceContainer : scheme.surface).withValues(
                  alpha: isDark ? 0.24 : 0.48,
                ),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.28),
            ),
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
                label: 'Distance Thresholds',
                value:
                    'D ${device.dangerThreshold.toStringAsFixed(1)} • I ${device.infoThreshold.toStringAsFixed(1)} • S ${device.threshold.toStringAsFixed(1)} m',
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

  double? _average(double? a, double? b) {
    if (a == null && b == null) return null;
    if (a == null) return b;
    if (b == null) return a;
    return (a + b) / 2;
  }

  String? _buildProbeDetails(double? a, double? b, {required String unit}) {
    if (a == null && b == null) return null;

    final probeA = a?.toStringAsFixed(2) ?? '--';
    final probeB = b?.toStringAsFixed(2) ?? '--';
    // Include delta only when both probes are present to flag sensor divergence.
    final delta = (a != null && b != null)
        ? ' • Δ ${(a - b).abs().toStringAsFixed(2)}$unit'
        : '';

    return 'A $probeA$unit • B $probeB$unit$delta';
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.accentColor,
    this.supportText,
    this.compact = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accentColor;
  final String? supportText;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final gradientStart = isDark
        ? accentColor.withValues(alpha: 0.12)
        : scheme.surfaceContainerHigh.withValues(alpha: 0.8);
    final gradientEnd = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : scheme.surface.withValues(alpha: 0.97);
    final cardShadowColor = isDark
        ? accentColor.withValues(alpha: 0.05)
        : Colors.black.withValues(alpha: 0.04);
    final iconChipColor = isDark
        ? accentColor.withValues(alpha: 0.24)
        : accentColor.withValues(alpha: 0.1);
    final iconColor = isDark
        ? accentColor.withValues(alpha: 0.95)
        : accentColor.withValues(alpha: 0.82);
    final supportColor = isDark
        ? accentColor.withValues(alpha: 0.9)
        : scheme.onSurfaceVariant.withValues(alpha: 0.84);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: compact ? 12 : 14,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [gradientStart, gradientEnd],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: cardShadowColor,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(compact ? 6 : 7),
                decoration: BoxDecoration(
                  color: iconChipColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: compact ? 15 : 16, color: iconColor),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 12.6 : 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface.withValues(alpha: 0.76),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: compact ? 18 : 22,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          if (supportText != null) ...[
            const SizedBox(height: 6),
            Text(
              supportText!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: supportColor,
              ),
            ),
          ],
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
