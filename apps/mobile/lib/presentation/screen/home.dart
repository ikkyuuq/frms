import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/router/router.dart';
import 'package:fms/features/dashboard/dashboard.dart';
import 'package:fms/features/weather/weather.dart';
import 'package:fms/presentation/widgets/app_card.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weatherAsync = ref.watch(weatherProvider);
    final weatherState = weatherAsync.value;

    return RefreshIndicator(
      onRefresh: () => ref.read(weatherProvider.notifier).refresh(),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          // Header
          _Header(
            locationName: weatherState?.locationName ?? 'Loading...',
            country: weatherState?.country ?? '',
            isLoading: weatherAsync.isLoading,
          ),

          // Weather Card
          weatherAsync.when(
            loading: () => _WeatherCard(weather: null, ref: ref),
            error: (e, s) => _WeatherCard(weather: null, ref: ref),
            data: (state) => _WeatherCard(weather: state.current, ref: ref),
          ),

          const SizedBox(height: 12),

          // Map Preview
          if (weatherState?.latitude != null && weatherState?.longitude != null)
            _MapPreview(
              latitude: weatherState!.latitude!,
              longitude: weatherState.longitude!,
            ),

          const SizedBox(height: 12),

          // Subscribed Places
          const AppSectionHeader('Subscribed Places'),

          _PlaceCard(
            title: 'Kuala Lumpur',
            subtitle: 'Malaysia',
            latitude: 3.1390,
            longitude: 101.6869,
            ref: ref,
          ),

          const SizedBox(height: 100), // Bottom padding for nav
        ],
      ),
    );
  }
}

// --- Header Section ---
class _Header extends StatelessWidget {
  const _Header({
    required this.locationName,
    required this.country,
    required this.isLoading,
  });

  final String locationName;
  final String country;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    final date = DateFormat('EEEE d MMMM yyyy').format(DateTime.now());

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isLoading
                        ? 'Loading...'
                        : '$locationName${country.isNotEmpty ? ', $country' : ''}',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? scheme.onSurface : Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Today, $date',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isDark
                          ? scheme.onSurface.withValues(alpha: 0.7)
                          : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            _IconButton(
              icon: Icons.notifications_outlined,
              onPressed: () {
                context.go(AppRoutes.notifications);
              },
            ),
          ],
        ),
      ),
    );
  }
}

// --- Weather Card ---
class _WeatherCard extends StatelessWidget {
  const _WeatherCard({required this.weather, required this.ref});

  final Current? weather;
  final WidgetRef ref;

  String _windDirection(int degrees) {
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return dirs[((degrees + 22.5) / 45).floor() % 8];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    final temp = weather?.temperature.round().toString() ?? '--';
    final feelsLike = weather?.feelsLike.round().toString() ?? '--';
    final windSpeed = weather?.windSpeed.round().toString() ?? '--';
    final windDir = weather != null
        ? _windDirection(weather!.windDirection)
        : '--';
    final humidity = weather?.humidity.toString() ?? '--';

    return AppCard(
      onTap: () {
        final state = ref.read(weatherProvider).value;
        if (state?.latitude != null && state?.longitude != null) {
          ref
              .read(selectedLocationProvider.notifier)
              .setLocation(
                LocationPoint(
                  latitude: state!.latitude!,
                  longitude: state.longitude!,
                  name: state.locationName ?? 'Unknown',
                  country: state.country,
                ),
              );
        }
        context.go('/dashboard');
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Location badge + humidity
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _LocationBadge(),
              AppBadge(icon: Icons.water_drop_rounded, label: '$humidity%'),
            ],
          ),
          const SizedBox(height: 20),

          // Temperature
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                temp,
                style: theme.textTheme.displayLarge?.copyWith(
                  fontSize: 72,
                  fontWeight: FontWeight.w200,
                  height: 1,
                  color: isDark ? scheme.onSurface : Colors.black87,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '°C',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w300,
                    color: isDark
                        ? scheme.onSurface.withValues(alpha: 0.7)
                        : Colors.black54,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Feels like
          Text(
            'Feels like $feelsLike°C',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w500,
              color: isDark
                  ? scheme.onSurface.withValues(alpha: 0.8)
                  : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),

          // Wind
          Row(
            children: [
              Icon(
                Icons.air_rounded,
                size: 18,
                color: isDark
                    ? scheme.onSurface.withValues(alpha: 0.6)
                    : Colors.black54,
              ),
              const SizedBox(width: 6),
              Text(
                '$windDir Wind, $windSpeed km/h',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark
                      ? scheme.onSurface.withValues(alpha: 0.6)
                      : Colors.black54,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LocationBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? scheme.surface.withValues(alpha: 0.3)
            : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? scheme.outline.withValues(alpha: 0.3)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.location_on_rounded,
            size: 16,
            color: isDark ? scheme.primary : Colors.black87,
          ),
          const SizedBox(width: 6),
          Text(
            'Current Location',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: isDark ? scheme.onSurface : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}

// --- Map Preview ---
class _MapPreview extends StatelessWidget {
  const _MapPreview({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  String get _mapUrl {
    final token = dotenv.env['MAPBOX_ACCESS_TOKEN'];
    if (token == null || token.isEmpty) return '';
    return 'https://api.mapbox.com/styles/v1/mapbox/streets-v12/static/'
        '$longitude,$latitude,14,0/600x400@2x?access_token=$token';
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => context.go('/mapview'),
      child: SizedBox(
        height: 200,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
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
                    return const Center(child: CircularProgressIndicator());
                  },
                  errorBuilder: (_, e, s) => _MapPlaceholder(),
                )
              else
                _MapPlaceholder(),

              // Gradient overlay
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.6),
                    ],
                  ),
                ),
              ),

              // Label
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.map_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Map View',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tap to explore',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.map_outlined,
          size: 48,
          color: scheme.onSurface.withValues(alpha: 0.3),
        ),
      ),
    );
  }
}

// --- Place Card ---
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({
    required this.title,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
    required this.ref,
  });

  final String title;
  final String subtitle;
  final double latitude;
  final double longitude;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        onTap: () {
          ref
              .read(selectedLocationProvider.notifier)
              .setLocation(
                LocationPoint(
                  latitude: latitude,
                  longitude: longitude,
                  name: title,
                  country: subtitle.isNotEmpty ? subtitle : null,
                ),
              );
          context.go('/dashboard');
        },
        child: Row(
          children: [
            // Icon
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? scheme.surface.withValues(alpha: 0.3)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.star_rounded,
                color: isDark ? scheme.primary : Colors.black87,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),

            // Title + subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? scheme.onSurface : Colors.black87,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? scheme.onSurface.withValues(alpha: 0.6)
                            : Colors.black54,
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

// --- Icon Button ---
class _IconButton extends StatelessWidget {
  const _IconButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? scheme.surfaceContainerHighest : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: isDark
            ? null
            : Border.all(color: Colors.black.withValues(alpha: 0.08)),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                ),
              ],
      ),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(
          icon,
          size: 22,
          color: isDark ? scheme.onSurface : Colors.black87,
        ),
      ),
    );
  }
}
