import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/features/dashboard/dashboard.dart';
import 'package:fms/features/weather/weather.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    final dashboardAsync = ref.watch(dashboardWeatherProvider);
    final selectedLocation = ref.watch(selectedLocationProvider);

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(dashboardWeatherProvider.notifier).refresh();
      },
      child: CustomScrollView(
        slivers: [
          // Minimal App Bar
          SliverAppBar(
            expandedHeight: 80,
            floating: true,
            pinned: true,
            backgroundColor: isDark ? scheme.surface : Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsets.only(left: 20, bottom: 14),
              title: Text(
                selectedLocation?.fullName ?? 'Dashboard',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isDark ? scheme.onSurface : Colors.black87,
                ),
              ),
            ),
            actions: [
              IconButton(
                onPressed: () {
                  ref.read(dashboardWeatherProvider.notifier).refresh();
                },
                icon: Icon(
                  Icons.refresh_rounded,
                  size: 22,
                  color: isDark ? scheme.onSurface : Colors.black87,
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),

          // Content
          dashboardAsync.when(
            loading: () => const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, stack) => SliverFillRemaining(
              child: _buildErrorState(context, scheme, isDark, error, ref),
            ),
            data: (state) {
              if (!state.hasData) {
                return SliverFillRemaining(
                  child: _buildEmptyState(context, scheme, isDark),
                );
              }
              return _buildContent(context, scheme, isDark, state);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
  ) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.location_off_rounded,
            size: 48,
            color: scheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'No Location Selected',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: isDark ? scheme.onSurface : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Select a location from Home',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    Object error,
    WidgetRef ref,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded, size: 48, color: scheme.error),
            const SizedBox(height: 16),
            Text(
              'Failed to load data',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () {
                ref.read(dashboardWeatherProvider.notifier).refresh();
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  SliverList _buildContent(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    DashboardWeatherState state,
  ) {
    final current = state.current;
    final hourly = state.hourly ?? [];
    final daily = state.daily ?? [];

    return SliverList(
      delegate: SliverChildListDelegate([
        // Current Weather Card - Compact
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: _buildCurrentWeatherCard(context, scheme, isDark, current),
        ),

        // Flood Risk Indicators
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: _buildFloodRiskCard(context, scheme, isDark, current, hourly),
        ),

        // Hourly Rain Forecast
        if (hourly.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              'Hourly Rain Forecast',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: scheme.onSurface.withValues(alpha: 0.7),
                letterSpacing: 0.5,
              ),
            ),
          ),
          SizedBox(
            height: 120,
            child: _buildHourlyRainSlider(context, scheme, isDark, hourly),
          ),
          const SizedBox(height: 20),
        ],

        // Daily Forecast
        if (daily.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              '7-Day Forecast',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: scheme.onSurface.withValues(alpha: 0.7),
                letterSpacing: 0.5,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _buildDailyForecastList(context, scheme, isDark, daily),
          ),
        ],

        // Last Updated
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Text(
            'Updated ${_formatLastUpdated(state.lastUpdated)}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.4),
            ),
          ),
        ),

        const SizedBox(height: 100),
      ]),
    );
  }

  Widget _buildCurrentWeatherCard(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    Current? current,
  ) {
    final theme = Theme.of(context);
    final temp = current?.temperature.round() ?? 0;
    final description = current?.weatherDescription ?? '';
    final humidity = current?.humidity.round() ?? 0;
    final rain = current?.rain ?? 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? scheme.surfaceContainerHigh : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? scheme.outlineVariant.withValues(alpha: 0.3)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        children: [
          // Weather Icon
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? scheme.primary.withValues(alpha: 0.15)
                  : scheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
            ),
            child: _getWeatherIcon(current?.weatherIcon, 32, scheme.primary),
          ),
          const SizedBox(width: 16),

          // Temperature & Description
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$temp',
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w300,
                        color: isDark ? scheme.onSurface : Colors.black87,
                        height: 1,
                      ),
                    ),
                    Text(
                      '°C',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w300,
                        color: scheme.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),

          // Quick Stats
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _buildMiniStat(
                context,
                scheme,
                isDark,
                Icons.water_drop_outlined,
                '$humidity%',
              ),
              const SizedBox(height: 8),
              _buildMiniStat(
                context,
                scheme,
                isDark,
                Icons.grain_rounded,
                '${rain.toStringAsFixed(1)}mm',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    IconData icon,
    String value,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: scheme.onSurface.withValues(alpha: 0.5)),
        const SizedBox(width: 4),
        Text(
          value,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w500,
            color: scheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }

  Widget _buildFloodRiskCard(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    Current? current,
    List<Hourly> hourly,
  ) {
    final theme = Theme.of(context);

    // Calculate flood risk indicators based on WMO rainfall intensity standards
    // Current rain intensity (mm/h equivalent from last hour data)
    final currentRainIntensity = current?.rain ?? 0;

    // Accumulated rain expected in next 6 hours (mm)
    final next6HoursRain = hourly
        .take(6)
        .fold<double>(0, (sum, h) => sum + h.rain);

    // Find max hourly rain intensity expected in next 12 hours (mm/h)
    final maxHourlyIntensity = hourly
        .take(12)
        .fold<double>(0, (max, h) => h.rain > max ? h.rain : max);

    // Determine risk level using meteorological thresholds
    final riskLevel = _calculateFloodRisk(
      currentRainIntensity,
      next6HoursRain,
      maxHourlyIntensity,
    );
    final riskColor = _getRiskColor(riskLevel, scheme);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: riskColor.withValues(alpha: isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: riskColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: riskColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_getRiskIcon(riskLevel), color: riskColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Flood Risk: ${_getRiskLabel(riskLevel)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: riskColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Next 6h: ${next6HoursRain.toStringAsFixed(1)}mm expected',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${maxHourlyIntensity.toStringAsFixed(1)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: riskColor,
                ),
              ),
              Text(
                'mm/h peak',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.5),
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHourlyRainSlider(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    List<Hourly> hourly,
  ) {
    // Take next 24 hours
    final hours = hourly.take(24).toList();

    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: hours.length,
      itemBuilder: (context, index) {
        final hour = hours[index];
        final isNow = index == 0;
        final time = DateFormat('HH:mm').format(hour.timestamp);
        final rain = hour.rain;
        final pop = hour.precipitationProbability;

        // Rain intensity (0-1 scale for visual)
        final intensity = (rain).clamp(0.0, 1.0);
        final rainColor = _getRainIntensityColor(intensity, scheme);

        return Container(
          width: 56,
          margin: EdgeInsets.only(right: index < hours.length - 1 ? 8 : 0),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: isNow
                ? (isDark
                      ? scheme.primary.withValues(alpha: 0.15)
                      : scheme.primary.withValues(alpha: 0.1))
                : (isDark ? scheme.surfaceContainerHigh : Colors.white),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isNow
                  ? scheme.primary.withValues(alpha: 0.3)
                  : (isDark
                        ? scheme.outlineVariant.withValues(alpha: 0.2)
                        : Colors.black.withValues(alpha: 0.05)),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                isNow ? 'Now' : time,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: isNow ? FontWeight.w600 : FontWeight.w500,
                  fontSize: 10,
                  color: isNow
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              _getWeatherIcon(
                hour.weather.first.icon,
                20,
                scheme.onSurface.withValues(alpha: 0.7),
              ),
              // Rain bar
              Container(
                height: 24,
                width: 6,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    height: 24 * intensity.clamp(0.1, 1.0),
                    decoration: BoxDecoration(
                      color: rainColor,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
              Text(
                '${(pop * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  fontSize: 9,
                  color: pop > 0.5
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDailyForecastList(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    List<Daily> daily,
  ) {
    // Take next 7 days
    final days = daily.take(7).toList();

    return Container(
      decoration: BoxDecoration(
        color: isDark ? scheme.surfaceContainerHigh : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? scheme.outlineVariant.withValues(alpha: 0.2)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        children: days.asMap().entries.map((entry) {
          final index = entry.key;
          final day = entry.value;
          final isLast = index == days.length - 1;
          final isToday = index == 0;

          return _buildDailyRow(context, scheme, isDark, day, isToday, isLast);
        }).toList(),
      ),
    );
  }

  Widget _buildDailyRow(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    Daily day,
    bool isToday,
    bool isLast,
  ) {
    final theme = Theme.of(context);
    final dayName = isToday ? 'Today' : DateFormat('EEE').format(day.timestamp);
    final date = DateFormat('d MMM').format(day.timestamp);
    final tempMin = day.temperature.min.round();
    final tempMax = day.temperature.max.round();
    final pop = day.precipitationProbability;
    final rain = day.rain;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.2),
                ),
              ),
      ),
      child: Row(
        children: [
          // Day name
          SizedBox(
            width: 70,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dayName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isToday ? FontWeight.w600 : FontWeight.w500,
                    color: isToday ? scheme.primary : scheme.onSurface,
                  ),
                ),
                Text(
                  date,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.5),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),

          // Weather icons (day/night representation)
          Row(
            children: [
              _getWeatherIcon(
                day.weather.first.icon,
                22,
                scheme.onSurface.withValues(alpha: 0.7),
              ),
            ],
          ),

          const Spacer(),

          // Rain probability with icon
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: pop > 0.5
                  ? scheme.primary.withValues(alpha: isDark ? 0.2 : 0.1)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.water_drop_outlined,
                  size: 12,
                  color: pop > 0.5
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: 0.4),
                ),
                const SizedBox(width: 4),
                Text(
                  '${(pop * 100).round()}%',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: pop > 0.5
                        ? scheme.primary
                        : scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // Expected rain amount
          SizedBox(
            width: 45,
            child: Text(
              rain > 0 ? '${rain.toStringAsFixed(1)}mm' : '-',
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
                color: rain > 5
                    ? scheme.error
                    : scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),

          const Spacer(),

          // Temperature range
          SizedBox(
            width: 70,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  '$tempMin°',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                Text(
                  ' / ',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.3),
                  ),
                ),
                Text(
                  '$tempMax°',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Calculate flood risk based on WMO rainfall intensity standards:
  /// - Light rain: < 2.5 mm/h
  /// - Moderate rain: 2.5 - 7.5 mm/h
  /// - Heavy rain: 7.5 - 50 mm/h
  /// - Violent rain: > 50 mm/h
  String _calculateFloodRisk(
    double currentRainIntensity,
    double next6HoursRain,
    double maxHourlyIntensity,
  ) {
    // High risk: Violent rain or heavy accumulation
    // > 50mm in 6h can cause flash floods in urban areas
    // > 15mm/h is heavy rain approaching violent
    if (next6HoursRain >= 50 ||
        currentRainIntensity >= 15 ||
        maxHourlyIntensity >= 20) {
      return 'High';
    }

    // Moderate risk: Heavy rain
    // 30-50mm in 6h may cause localized flooding
    // 7.5-15mm/h is heavy rain
    if (next6HoursRain >= 30 ||
        currentRainIntensity >= 7.5 ||
        maxHourlyIntensity >= 10) {
      return 'Moderate';
    }

    // Low risk: Moderate rain
    // 10-30mm in 6h - drainage systems may struggle
    // 2.5-7.5mm/h is moderate rain
    if (next6HoursRain >= 10 ||
        currentRainIntensity >= 2.5 ||
        maxHourlyIntensity >= 5) {
      return 'Low';
    }

    // Minimal risk: Light rain or dry
    return 'None';
  }

  Color _getRiskColor(String risk, ColorScheme scheme) {
    switch (risk) {
      case 'high':
        return Colors.red;
      case 'moderate':
        return Colors.orange;
      case 'low':
        return scheme.primary;
      default:
        return Colors.green;
    }
  }

  IconData _getRiskIcon(String risk) {
    switch (risk) {
      case 'high':
        return Symbols.warning_rounded;
      case 'moderate':
        return Symbols.flood_rounded;
      case 'low':
        return Symbols.water_drop_rounded;
      default:
        return Symbols.check_circle_rounded;
    }
  }

  String _getRiskLabel(String risk) {
    switch (risk) {
      case 'high':
        return 'High';
      case 'moderate':
        return 'Moderate';
      case 'low':
        return 'Low';
      default:
        return 'Minimal';
    }
  }

  Color _getRainIntensityColor(double intensity, ColorScheme scheme) {
    if (intensity > 0.7) return Colors.red;
    if (intensity > 0.4) return Colors.orange;
    if (intensity > 0.1) return scheme.primary;
    return scheme.primary.withValues(alpha: 0.5);
  }

  String _formatLastUpdated(DateTime? time) {
    if (time == null) return 'Unknown';
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('d MMM, HH:mm').format(time);
  }

  Icon _getWeatherIcon(String? code, double size, Color color) {
    switch (code) {
      case "01d":
        return Icon(Symbols.sunny_rounded, size: size, color: color);
      case "01n":
        return Icon(Symbols.dark_mode_rounded, size: size, color: color);
      case "02d":
        return Icon(
          Symbols.partly_cloudy_day_rounded,
          size: size,
          color: color,
        );
      case "02n":
        return Icon(
          Symbols.partly_cloudy_night_rounded,
          size: size,
          color: color,
        );
      case "03d":
      case "03n":
        return Icon(Symbols.cloud_rounded, size: size, color: color);
      case "04d":
      case "04n":
        return Icon(Symbols.filter_drama_rounded, size: size, color: color);
      case "09d":
      case "09n":
        return Icon(Symbols.rainy_rounded, size: size, color: color);
      case "10d":
      case "10n":
        return Icon(Symbols.rainy_heavy_rounded, size: size, color: color);
      case "11d":
      case "11n":
        return Icon(Symbols.thunderstorm_rounded, size: size, color: color);
      case "13d":
      case "13n":
        return Icon(Symbols.weather_snowy_rounded, size: size, color: color);
      case "50d":
      case "50n":
        return Icon(Symbols.mist_rounded, size: size, color: color);
      default:
        return Icon(Symbols.cloud_rounded, size: size, color: color);
    }
  }
}
