/// Weather dashboard screen displaying current conditions, flood risk assessment,
/// hourly rain forecasts, and 7-day forecasts for the selected location.
///
/// Uses [dashboardWeatherProvider] for weather data and supports pull-to-refresh.
/// Renders loading, error, and empty states automatically via [AsyncValue.when].
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/dashboard/dashboard.dart';
import 'package:fms/features/weather/weather.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/material_symbols_icons.dart';

/// Main dashboard screen that aggregates weather data and flood risk indicators.
///
/// Displays a scrollable layout with:
/// - Current weather conditions card
/// - Flood risk assessment card
/// - Hourly rain forecast horizontal slider
/// - 7-day daily forecast list
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  /// Refreshes weather data by calling [DashboardWeatherNotifier.refresh].
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(dashboardWeatherProvider);
    final selectedLocation = ref.watch(selectedLocationProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(dashboardWeatherProvider.notifier).refresh(),
      color: AppColors.primary,
      child: CustomScrollView(
        slivers: [
          // Header
          SliverToBoxAdapter(
            child: _DashboardHeader(
              title: selectedLocation?.fullName ?? 'Dashboard',
              onRefresh: () =>
                  ref.read(dashboardWeatherProvider.notifier).refresh(),
            ),
          ),

          // Content
          dashboardAsync.when(
            loading: () => const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
            error: (error, _) => SliverFillRemaining(
              child: _ErrorState(
                onRetry: () =>
                    ref.read(dashboardWeatherProvider.notifier).refresh(),
              ),
            ),
            data: (state) {
              if (!state.hasData) {
                return const SliverFillRemaining(child: _EmptyState());
              }
              return _DashboardContent(state: state);
            },
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Header
// =============================================================================

/// Dashboard header showing the title, selected location, and a refresh button.
class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.title, required this.onRefresh});

  /// Display name of the selected location (falls back to 'Dashboard').
  final String title;

  /// Callback invoked when the refresh button is tapped.
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Weather Dashboard',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_rounded,
                        size: 13,
                        color: context.textTertiary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          title,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: context.textTertiary,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: onRefresh,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.isDark
                      ? AppColors.darkSurfaceElevated
                      : AppColors.neutral0,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: context.isDark
                        ? AppColors.darkBorder.withOpacity(0.3)
                        : AppColors.neutral200,
                  ),
                ),
                child: Icon(
                  Icons.refresh_rounded,
                  size: 20,
                  color: context.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Empty & Error States
// =============================================================================

/// Displayed when no location has been selected by the user.
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(
              Icons.location_off_rounded,
              size: 40,
              color: context.textTertiary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'No Location Selected',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: context.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Select a location from Home to view weather',
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Displayed when weather data fails to load, with a retry action.
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  /// Callback invoked when the user taps the retry button.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.alert.withOpacity(0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: AppColors.alert,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Failed to load data',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: context.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Dashboard Content
// =============================================================================

/// Renders the main dashboard sections: current weather, flood risk,
/// hourly rain slider, and daily forecast list.
class _DashboardContent extends StatelessWidget {
  const _DashboardContent({required this.state});

  /// Aggregated weather state containing current, hourly, and daily data.
  final DashboardWeatherState state;

  @override
  Widget build(BuildContext context) {
    final current = state.current;
    final hourly = state.hourly ?? [];
    final daily = state.daily ?? [];

    return SliverList(
      delegate: SliverChildListDelegate([
        const SizedBox(height: 16),

        // Current Weather Card
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _CurrentWeatherCard(current: current),
        ),

        const SizedBox(height: 16),

        // Flood Risk
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _FloodRiskCard(current: current, hourly: hourly),
        ),

        const SizedBox(height: 24),

        // Hourly Rain Forecast
        if (hourly.isNotEmpty) ...[
          _SectionHeader(title: 'Hourly Rain Forecast'),
          const SizedBox(height: 10),
          SizedBox(height: 120, child: _HourlyRainSlider(hourly: hourly)),
          const SizedBox(height: 24),
        ],

        // 7-Day Forecast
        if (daily.isNotEmpty) ...[
          _SectionHeader(title: '7-Day Forecast'),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _DailyForecastList(daily: daily),
          ),
        ],

        // Last Updated
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Text(
            'Updated ${_formatLastUpdated(state.lastUpdated)}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.textTertiary.withOpacity(0.7),
            ),
          ),
        ),

        const SizedBox(height: 100),
      ]),
    );
  }
}

// =============================================================================
// Section Header
// =============================================================================

/// Reusable section title used to label dashboard content groups.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 22, right: 20),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: context.textSecondary,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

// =============================================================================
// Current Weather Card
// =============================================================================

/// Card displaying the current temperature, weather description, and quick
/// stats (humidity and rainfall) for the selected location.
class _CurrentWeatherCard extends StatelessWidget {
  const _CurrentWeatherCard({this.current});

  final Current? current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final temp = current?.temperature.round() ?? 0;
    final description = current?.weatherDescription ?? '';
    final humidity = current?.humidity.round() ?? 0;
    final rain = current?.rain ?? 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? AppColors.darkBorder.withOpacity(0.3)
              : AppColors.neutral200,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Row(
        children: [
          // Weather Icon
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(isDark ? 0.15 : 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: _getWeatherIcon(current?.weatherIcon, 28, AppColors.primary),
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
                        color: context.textPrimary,
                        height: 1,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '°C',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w300,
                          color: context.textTertiary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description.isNotEmpty
                      ? description[0].toUpperCase() + description.substring(1)
                      : '',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.textSecondary,
                  ),
                ),
              ],
            ),
          ),

          // Quick Stats
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _MiniStat(icon: Icons.water_drop_outlined, value: '$humidity%'),
              const SizedBox(height: 8),
              _MiniStat(
                icon: Icons.grain_rounded,
                value: '${rain.toStringAsFixed(1)}mm',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact icon-value pair used in the current weather card.
class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.icon, required this.value});

  /// Icon representing the metric.
  final IconData icon;

  /// Formatted metric value (e.g., '75%', '2.3mm').
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: context.textTertiary),
        const SizedBox(width: 4),
        Text(
          value,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w500,
            color: context.textSecondary,
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// Flood Risk Card
// =============================================================================

/// Card that calculates and displays the current flood risk level based on
/// current rainfall, next-6-hour forecast, and peak rain intensity.
class _FloodRiskCard extends StatelessWidget {
  const _FloodRiskCard({this.current, required this.hourly});

  /// Current weather data for instantaneous rain measurement.
  final Current? current;

  /// Hourly forecast list used to derive 6-hour and 12-hour rain metrics.
  final List<Hourly> hourly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    final currentRain = current?.rain ?? 0;
    final next6HoursRain = hourly
        .take(6)
        .fold<double>(0, (sum, h) => sum + h.rain);
    final maxIntensity = hourly
        .take(12)
        .fold<double>(0, (max, h) => h.rain > max ? h.rain : max);

    final risk = _calculateFloodRisk(currentRain, next6HoursRain, maxIntensity);
    final riskColor = _getRiskColor(risk);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: riskColor.withOpacity(isDark ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: riskColor.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: riskColor.withOpacity(isDark ? 0.2 : 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(_getRiskIcon(risk), color: riskColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Flood Risk: ${_getRiskLabel(risk)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: riskColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Next 6h: ${next6HoursRain.toStringAsFixed(1)}mm expected',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                maxIntensity.toStringAsFixed(1),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: riskColor,
                ),
              ),
              Text(
                'mm/h peak',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.textTertiary,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Hourly Rain Slider
// =============================================================================

/// Horizontal scrollable list showing hourly rain intensity and precipitation
/// probability for the next 24 hours. Each item includes a rain bar chart.
class _HourlyRainSlider extends StatelessWidget {
  const _HourlyRainSlider({required this.hourly});

  /// Full hourly forecast list (only the first 24 entries are displayed).
  final List<Hourly> hourly;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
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
        final intensity = rain.clamp(0.0, 1.0);
        final rainColor = _getRainIntensityColor(intensity);

        return Container(
          width: 56,
          margin: EdgeInsets.only(right: index < hours.length - 1 ? 8 : 0),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: isNow
                ? AppColors.primary.withOpacity(isDark ? 0.15 : 0.08)
                : (isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isNow
                  ? AppColors.primary.withOpacity(0.3)
                  : (isDark
                        ? AppColors.darkBorder.withOpacity(0.2)
                        : AppColors.neutral200),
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
                  color: isNow ? AppColors.primary : context.textTertiary,
                ),
              ),
              _getWeatherIcon(
                hour.weather.first.icon,
                20,
                context.textSecondary,
              ),
              // Rain bar
              Container(
                height: 24,
                width: 6,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceHigh
                      : AppColors.neutral200,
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
                  color: pop > 0.5 ? AppColors.primary : context.textTertiary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// =============================================================================
// Daily Forecast List
// =============================================================================

/// Card containing a 7-day forecast with day name, weather icon, rain
/// probability, rain amount, and temperature range for each day.
class _DailyForecastList extends StatelessWidget {
  const _DailyForecastList({required this.daily});

  /// Full daily forecast list (only the first 7 entries are displayed).
  final List<Daily> daily;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final days = daily.take(7).toList();

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? AppColors.darkBorder.withOpacity(0.3)
              : AppColors.neutral200,
        ),
      ),
      child: Column(
        children: days.asMap().entries.map((entry) {
          final index = entry.key;
          final day = entry.value;
          return _DailyRow(
            day: day,
            isToday: index == 0,
            isLast: index == days.length - 1,
          );
        }).toList(),
      ),
    );
  }
}

/// Single row in the daily forecast list showing one day's weather summary.
class _DailyRow extends StatelessWidget {
  const _DailyRow({
    required this.day,
    required this.isToday,
    required this.isLast,
  });

  /// Daily forecast data for this row.
  final Daily day;

  /// Whether this row represents today (highlights the row).
  final bool isToday;

  /// Whether this is the last row (omits the bottom divider).
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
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
                  color: isDark
                      ? AppColors.darkBorder.withOpacity(0.15)
                      : AppColors.neutral200.withOpacity(0.7),
                ),
              ),
      ),
      child: Row(
        children: [
          // Day
          SizedBox(
            width: 70,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dayName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isToday ? FontWeight.w600 : FontWeight.w500,
                    color: isToday ? AppColors.primary : context.textPrimary,
                  ),
                ),
                Text(
                  date,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.textTertiary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),

          // Weather icon
          _getWeatherIcon(day.weather.first.icon, 22, context.textSecondary),

          const Spacer(),

          // Rain probability
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: pop > 0.5
                  ? AppColors.primary.withOpacity(isDark ? 0.15 : 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.water_drop_outlined,
                  size: 12,
                  color: pop > 0.5 ? AppColors.primary : context.textTertiary,
                ),
                const SizedBox(width: 4),
                Text(
                  '${(pop * 100).round()}%',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: pop > 0.5 ? AppColors.primary : context.textTertiary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // Rain amount
          SizedBox(
            width: 45,
            child: Text(
              rain > 0 ? '${rain.toStringAsFixed(1)}mm' : '-',
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
                color: rain > 5 ? AppColors.alert : context.textTertiary,
              ),
            ),
          ),

          const Spacer(),

          // Temp range
          SizedBox(
            width: 70,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  '$tempMin°',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: context.textTertiary,
                  ),
                ),
                Text(
                  ' / ',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: context.textTertiary.withOpacity(0.5),
                  ),
                ),
                Text(
                  '$tempMax°',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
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

// =============================================================================
// Shared Helpers
// =============================================================================

/// Calculates the flood risk level based on rainfall metrics.
///
/// Returns one of 'high', 'moderate', 'low', or 'none' based on:
/// - [currentRain]: instantaneous rain in mm
/// - [next6HoursRain]: accumulated rain over the next 6 hours in mm
/// - [maxIntensity]: peak hourly rain intensity in mm/h over the next 12 hours
String _calculateFloodRisk(
  double currentRain,
  double next6HoursRain,
  double maxIntensity,
) {
  if (next6HoursRain >= 50 || currentRain >= 15 || maxIntensity >= 20) {
    return 'high';
  }
  if (next6HoursRain >= 30 || currentRain >= 7.5 || maxIntensity >= 10) {
    return 'moderate';
  }
  if (next6HoursRain >= 10 || currentRain >= 2.5 || maxIntensity >= 5) {
    return 'low';
  }
  return 'none';
}

/// Returns the color associated with the given flood [risk] level.
Color _getRiskColor(String risk) {
  switch (risk) {
    case 'high':
      return AppColors.alert;
    case 'moderate':
      return AppColors.warning;
    case 'low':
      return AppColors.info;
    default:
      return AppColors.success;
  }
}

/// Returns the icon representing the given flood [risk] level.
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

/// Returns a human-readable label for the given flood [risk] level.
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

/// Maps a normalized rain [intensity] (0.0-1.0) to a color gradient.
Color _getRainIntensityColor(double intensity) {
  if (intensity > 0.7) return AppColors.alert;
  if (intensity > 0.4) return AppColors.warning;
  if (intensity > 0.1) return AppColors.primary;
  return AppColors.primary.withOpacity(0.5);
}

/// Formats the last-updated timestamp as a relative string (e.g., '5m ago').
String _formatLastUpdated(DateTime? time) {
  if (time == null) return 'Unknown';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return DateFormat('d MMM, HH:mm').format(time);
}

/// Maps an OpenWeather icon [code] (e.g., '01d') to a [MaterialSymbols] icon.
Icon _getWeatherIcon(String? code, double size, Color color) {
  switch (code) {
    case '01d':
      return Icon(Symbols.sunny_rounded, size: size, color: color);
    case '01n':
      return Icon(Symbols.dark_mode_rounded, size: size, color: color);
    case '02d':
      return Icon(Symbols.partly_cloudy_day_rounded, size: size, color: color);
    case '02n':
      return Icon(
        Symbols.partly_cloudy_night_rounded,
        size: size,
        color: color,
      );
    case '03d':
    case '03n':
      return Icon(Symbols.cloud_rounded, size: size, color: color);
    case '04d':
    case '04n':
      return Icon(Symbols.filter_drama_rounded, size: size, color: color);
    case '09d':
    case '09n':
      return Icon(Symbols.rainy_rounded, size: size, color: color);
    case '10d':
    case '10n':
      return Icon(Symbols.rainy_heavy_rounded, size: size, color: color);
    case '11d':
    case '11n':
      return Icon(Symbols.thunderstorm_rounded, size: size, color: color);
    case '13d':
    case '13n':
      return Icon(Symbols.weather_snowy_rounded, size: size, color: color);
    case '50d':
    case '50n':
      return Icon(Symbols.mist_rounded, size: size, color: color);
    default:
      return Icon(Symbols.cloud_rounded, size: size, color: color);
  }
}
