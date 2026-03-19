/// Home screen displaying a greeting header, current weather hero card,
/// quick stats, quick action shortcuts, hourly forecast glimpse, and
/// an interactive map preview card.
///
/// Serves as the primary landing screen after authentication, providing
/// at-a-glance weather information and navigation to key app sections.
library;

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/router/router.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/dashboard/dashboard.dart';
import 'package:fms/features/weather/weather.dart';
import 'package:fms/presentation/widgets/app_card.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Main home screen widget composing weather data, quick actions, and a map preview.
///
/// Watches [weatherProvider] for reactive weather updates and supports
/// pull-to-refresh via [WeatherNotifier.refresh].
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weatherAsync = ref.watch(weatherProvider);
    final weatherState = weatherAsync.value;

    return RefreshIndicator(
      onRefresh: () => ref.read(weatherProvider.notifier).refresh(),
      color: AppColors.primary,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
        children: [
          // Greeting
          _GreetingHeader(
            locationName: weatherState?.locationName,
            isLoading: weatherAsync.isLoading,
          ),

          const SizedBox(height: 20),

          // Weather Hero
          weatherAsync.when(
            loading: () => const _WeatherHero(weather: null),
            error: (_, __) => const _WeatherHero(weather: null),
            data: (state) => _WeatherHero(weather: state.current),
          ),

          const SizedBox(height: 16),

          // Quick Stats Row
          weatherAsync.when(
            loading: () => const _QuickStats(weather: null),
            error: (_, __) => const _QuickStats(weather: null),
            data: (state) => _QuickStats(weather: state.current),
          ),

          const SizedBox(height: 24),

          // Quick Actions
          const _QuickActions(),

          const SizedBox(height: 24),

          // Today's Forecast Glimpse
          weatherAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (state) {
              if (state.hourly == null || state.hourly!.isEmpty) {
                return const SizedBox.shrink();
              }
              return _HourlyGlimpse(hourly: state.hourly!);
            },
          ),

          const SizedBox(height: 16),

          // Map Card
          if (weatherState?.latitude != null && weatherState?.longitude != null)
            _MapCard(
              latitude: weatherState!.latitude!,
              longitude: weatherState.longitude!,
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// Greeting Header
// =============================================================================

/// Personalized greeting with the user's first name, current date, and location.
class _GreetingHeader extends ConsumerWidget {
  const _GreetingHeader({this.locationName, required this.isLoading});

  final String? locationName;
  final bool isLoading;

  /// Returns a time-appropriate greeting ('Good Morning', etc.).
  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final authState = ref.watch(authProvider);
    final displayName = authState is Authenticated ? authState.displayName : '';
    final firstName = displayName.isNotEmpty
        ? displayName.split(' ').first
        : '';
    final date = DateFormat('EEEE, d MMM').format(DateTime.now());

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$_greeting${firstName.isNotEmpty ? ', $firstName' : ''}',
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
                        Icons.calendar_today_rounded,
                        size: 13,
                        color: context.textTertiary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        date,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: context.textTertiary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (locationName != null && !isLoading) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '\u2022',
                            style: TextStyle(
                              color: context.textTertiary,
                              fontSize: 8,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.location_on_rounded,
                          size: 13,
                          color: context.textTertiary,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            locationName!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: context.textTertiary,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _NotificationButton(),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Weather Hero Card
// =============================================================================

/// Large weather display card showing current temperature, description,
/// feels-like temperature, and wind information.
class _WeatherHero extends StatelessWidget {
  const _WeatherHero({required this.weather});

  final Current? weather;

  /// Converts wind [degrees] (0-360) to a compass direction string.
  String _windDirection(int degrees) {
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return dirs[((degrees + 22.5) / 45).floor() % 8];
  }

  /// Maps a weather condition [main] string to an appropriate icon.
  IconData _weatherIcon(String? main) {
    switch (main?.toLowerCase()) {
      case 'clear':
        return Icons.wb_sunny_rounded;
      case 'clouds':
        return Icons.cloud_rounded;
      case 'rain':
      case 'drizzle':
        return Icons.water_drop_rounded;
      case 'thunderstorm':
        return Icons.flash_on_rounded;
      case 'snow':
        return Icons.ac_unit_rounded;
      case 'mist':
      case 'haze':
      case 'fog':
        return Icons.cloud_queue_rounded;
      default:
        return Icons.thermostat_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final temp = weather?.temperature.round().toString() ?? '--';
    final feelsLike = weather?.feelsLike.round().toString() ?? '--';
    final windSpeed = weather?.windSpeed.round().toString() ?? '--';
    final windDir = weather != null
        ? _windDirection(weather!.windDirection)
        : '--';
    final description = weather?.weatherDescription ?? 'Loading...';
    final weatherMain = weather?.weatherTitle;

    return Container(
      padding: const EdgeInsets.all(24),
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
      child: Column(
        children: [
          // Top: condition icon + description
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(isDark ? 0.15 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _weatherIcon(weatherMain),
                  size: 22,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      description[0].toUpperCase() + description.substring(1),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: context.textPrimary,
                      ),
                    ),
                    Text(
                      'Feels like $feelsLike°C',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              // Wind pill
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceHigh
                      : AppColors.neutral100,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.air_rounded,
                      size: 14,
                      color: context.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$windDir $windSpeed km/h',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: context.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Temperature - large centered
          Text(
            '$temp°',
            style: theme.textTheme.displayLarge?.copyWith(
              fontSize: 80,
              fontWeight: FontWeight.w200,
              height: 1,
              color: context.textPrimary,
              letterSpacing: -4,
            ),
          ),

          const SizedBox(height: 4),

          // Hi/Lo range
          if (weather != null)
            Text(
              'H:${weather!.temperatureMax.round()}°  L:${weather!.temperatureMin.round()}°',
              style: theme.textTheme.bodySmall?.copyWith(
                color: context.textTertiary,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.5,
              ),
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// Quick Stats Row (Humidity, Pressure, UV, Visibility)
// =============================================================================

/// Row of four stat chips displaying humidity, pressure, UV index, and visibility.
class _QuickStats extends StatelessWidget {
  const _QuickStats({required this.weather});

  final Current? weather;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatChip(
          icon: Icons.water_drop_rounded,
          value: weather != null ? '${weather!.humidity.round()}%' : '--',
          label: 'Humidity',
          color: AppColors.info,
        ),
        const SizedBox(width: 10),
        _StatChip(
          icon: Icons.compress_rounded,
          value: weather != null ? '${weather!.pressure.round()}' : '--',
          label: 'hPa',
          color: AppColors.warning,
        ),
        const SizedBox(width: 10),
        _StatChip(
          icon: Icons.wb_sunny_outlined,
          value: weather != null ? '${weather!.uvIndex}' : '--',
          label: 'UV Index',
          color: AppColors.alert,
        ),
        const SizedBox(width: 10),
        _StatChip(
          icon: Icons.visibility_rounded,
          value: weather != null
              ? '${(weather!.visibility / 1000).toStringAsFixed(1)}km'
              : '--',
          label: 'Visibility',
          color: AppColors.success,
        ),
      ],
    );
  }
}

/// Individual stat chip displaying an icon, value, and label.
class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 6),
            Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: context.textPrimary,
                fontSize: 13,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: context.textTertiary,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Quick Actions
// =============================================================================

/// Grid of quick action tiles linking to Live Map, Dashboard, Alerts, and Profile.
class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 12),
          child: Text(
            'Quick Actions',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: context.textSecondary,
              letterSpacing: 0.3,
            ),
          ),
        ),
        Row(
          children: [
            _ActionTile(
              icon: Icons.map_rounded,
              label: 'Live Map',
              color: AppColors.info,
              onTap: () => context.go('/mapview'),
            ),
            const SizedBox(width: 10),
            _ActionTile(
              icon: Icons.analytics_rounded,
              label: 'Dashboard',
              color: AppColors.primary,
              onTap: () => context.go('/dashboard'),
            ),
            const SizedBox(width: 10),
            _ActionTile(
              icon: Icons.notifications_rounded,
              label: 'Alerts',
              color: AppColors.warning,
              onTap: () => context.go(AppRoutes.notifications),
            ),
            const SizedBox(width: 10),
            _ActionTile(
              icon: Icons.person_rounded,
              label: 'Profile',
              color: AppColors.success,
              onTap: () => context.go('/profile'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Tappable action tile with an icon, label, and accent color.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? AppColors.darkBorder.withOpacity(0.3)
                  : AppColors.neutral200,
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.15 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Hourly Forecast Glimpse
// =============================================================================

/// Compact horizontal strip showing the next 6 hours of weather with
/// temperature, rain icon, and rain amount.
class _HourlyGlimpse extends StatelessWidget {
  const _HourlyGlimpse({required this.hourly});

  /// Hourly forecast data; only the first 6 entries are displayed.
  final List<Hourly> hourly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final next6 = hourly.take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Next Hours',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: context.textSecondary,
                  letterSpacing: 0.3,
                ),
              ),
              GestureDetector(
                onTap: () => context.go('/dashboard'),
                child: Text(
                  'See Full Forecast',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? AppColors.darkBorder.withOpacity(0.3)
                  : AppColors.neutral200,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: next6.map((h) {
              final time = DateFormat('HH:mm').format(h.timestamp);
              final hasRain = h.rain > 0;
              return Column(
                children: [
                  Text(
                    time,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: context.textTertiary,
                      fontWeight: FontWeight.w500,
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Icon(
                    hasRain ? Icons.water_drop_rounded : Icons.wb_sunny_rounded,
                    size: 18,
                    color: hasRain ? AppColors.info : AppColors.warning,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${h.temperature.round()}°',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                  if (hasRain) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${h.rain.toStringAsFixed(1)}mm',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.info,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// Map Card
// =============================================================================

/// Static Mapbox map preview card that navigates to the full map view on tap.
class _MapCard extends StatelessWidget {
  const _MapCard({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  /// Constructs the Mapbox Static Images API URL for the preview thumbnail.
  String get _mapUrl {
    final token = dotenv.env['MAPBOX_ACCESS_TOKEN'];
    if (token == null || token.isEmpty) return '';
    return 'https://api.mapbox.com/styles/v1/mapbox/dark-v11/static/'
        '$longitude,$latitude,13,0/600x300@2x?access_token=$token';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return GestureDetector(
      onTap: () => context.go('/mapview'),
      child: Container(
        height: 180,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Map image
            if (_mapUrl.isNotEmpty)
              Image.network(
                _mapUrl,
                fit: BoxFit.cover,
                loadingBuilder: (_, child, progress) {
                  if (progress == null) return child;
                  return Container(
                    color: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.neutral100,
                    child: const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                },
                errorBuilder: (_, __, ___) => _MapPlaceholder(),
              )
            else
              _MapPlaceholder(),

            // Bottom gradient
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 80,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black.withOpacity(0.7)],
                  ),
                ),
              ),
            ),

            // Label
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Row(
                children: [
                  Icon(Icons.explore_rounded, size: 18, color: Colors.white),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Explore Live Map',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fallback placeholder displayed when the map image cannot be loaded.
class _MapPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: context.isDark
          ? AppColors.darkSurfaceElevated
          : AppColors.neutral100,
      child: Center(
        child: Icon(
          Icons.map_outlined,
          size: 40,
          color: context.textTertiary.withOpacity(0.5),
        ),
      ),
    );
  }
}

// =============================================================================
// Notification Button
// =============================================================================

/// Header button that navigates to the notifications screen.
class _NotificationButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;

    return GestureDetector(
      onTap: () => context.go(AppRoutes.notifications),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? AppColors.darkBorder.withOpacity(0.3)
                : AppColors.neutral200,
          ),
        ),
        child: Icon(
          Icons.notifications_outlined,
          size: 20,
          color: context.textSecondary,
        ),
      ),
    );
  }
}
