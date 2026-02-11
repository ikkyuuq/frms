# Riverpod State Management Architecture

This document explains the Riverpod architecture used in this Flutter project. Follow this guide to understand how state management works and how to add new features.

## 📁 Project Structure

```
lib/
├── core/                    # Core utilities shared across features
│   ├── network/            # API client, exceptions
│   │   ├── api_client.dart
│   │   ├── api_exception.dart
│   │   └── network.dart    # Barrel export
│   └── theme/              # App theming
│
├── features/               # Feature-first architecture
│   ├── weather/           # Weather feature
│   │   ├── weather.dart           # Barrel export
│   │   ├── weather_state.dart     # State class
│   │   ├── weather_repository.dart # Data fetching
│   │   └── weather_provider.dart  # Riverpod provider
│   │
│   └── home/              # Home feature
│       ├── home.dart              # Barrel export
│       ├── home_provider.dart     # State & provider
│       └── home_screen.dart       # UI widget
│
└── main.dart              # App entry point
```

## 🎯 Core Concepts

### 1. **Provider Types**

```dart
// Simple provider - for static values or services
final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient();
});

// AsyncNotifierProvider - for async state with methods
final weatherProvider = AsyncNotifierProvider<WeatherNotifier, WeatherState>(
  WeatherNotifier.new,
);

// FutureProvider - for simple one-time async data
final userProvider = FutureProvider<User>((ref) async {
  return await fetchUser();
});

// StateProvider - for simple mutable state
final counterProvider = StateProvider<int>((ref) => 0);
```

### 2. **AsyncNotifier Pattern** (Recommended for complex state)

```dart
class WeatherNotifier extends AsyncNotifier<WeatherState> {
  @override
  Future<WeatherState> build() async {
    // Called automatically - fetch initial data
    return await _fetchData();
  }

  // Methods to modify state
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _fetchData());
  }
}
```

### 3. **Consuming Providers in Widgets**

```dart
// Use ConsumerWidget for stateless widgets
class MyWidget extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ref.watch() - rebuilds widget when state changes
    final weatherAsync = ref.watch(weatherProvider);

    // Handle all states with .when()
    return weatherAsync.when(
      loading: () => CircularProgressIndicator(),
      error: (error, stack) => Text('Error: $error'),
      data: (state) => Text('${state.currentWeather?.temperature}°'),
    );
  }
}

// Use ConsumerStatefulWidget when you need lifecycle methods
class MyStatefulWidget extends ConsumerStatefulWidget {
  @override
  ConsumerState<MyStatefulWidget> createState() => _MyStatefulWidgetState();
}

class _MyStatefulWidgetState extends ConsumerState<MyStatefulWidget> {
  @override
  void initState() {
    super.initState();
    // Use ref in lifecycle methods
    ref.read(weatherProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final weather = ref.watch(weatherProvider);
    // ...
  }
}
```

### 4. **ref.watch() vs ref.read()**

```dart
// ✅ ref.watch() - in build() method, rebuilds on change
final state = ref.watch(weatherProvider);

// ✅ ref.read() - one-time read, typically in callbacks
onPressed: () {
  ref.read(weatherProvider.notifier).refresh();
}

// ❌ NEVER use ref.watch() in callbacks
onPressed: () {
  ref.watch(weatherProvider); // BAD!
}
```

## 🏗️ Adding a New Feature

### Step 1: Create the Model

```dart
// lib/features/dashboard/dashboard_model.dart

class DashboardData {
  final int totalVehicles;
  final int activeTrips;
  final List<Alert> alerts;

  const DashboardData({
    required this.totalVehicles,
    required this.activeTrips,
    required this.alerts,
  });

  factory DashboardData.fromJson(Map<String, dynamic> json) {
    return DashboardData(
      totalVehicles: json['total_vehicles'] ?? 0,
      activeTrips: json['active_trips'] ?? 0,
      alerts: (json['alerts'] as List?)
          ?.map((e) => Alert.fromJson(e))
          .toList() ?? [],
    );
  }

  DashboardData copyWith({
    int? totalVehicles,
    int? activeTrips,
    List<Alert>? alerts,
  }) {
    return DashboardData(
      totalVehicles: totalVehicles ?? this.totalVehicles,
      activeTrips: activeTrips ?? this.activeTrips,
      alerts: alerts ?? this.alerts,
    );
  }
}
```

### Step 2: Create the Repository

```dart
// lib/features/dashboard/dashboard_repository.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/network.dart';
import 'dashboard_model.dart';

class DashboardRepository {
  DashboardRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<DashboardData> getDashboardData() async {
    try {
      final data = await _apiClient.get<Map<String, dynamic>>(
        '/api/dashboard',
      );
      return DashboardData.fromJson(data);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(message: 'Failed to fetch dashboard: $e');
    }
  }
}

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return DashboardRepository(apiClient);
});
```

### Step 3: Create the Provider

```dart
// lib/features/dashboard/dashboard_provider.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dashboard_model.dart';
import 'dashboard_repository.dart';

class DashboardNotifier extends AsyncNotifier<DashboardData> {
  @override
  Future<DashboardData> build() async {
    return _fetchDashboard();
  }

  DashboardRepository get _repository => ref.read(dashboardRepositoryProvider);

  Future<DashboardData> _fetchDashboard() async {
    return await _repository.getDashboardData();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_fetchDashboard);
  }

  // Add more methods as needed
  void markAlertAsRead(String alertId) {
    final current = state.valueOrNull;
    if (current != null) {
      final updatedAlerts = current.alerts
          .map((a) => a.id == alertId ? a.copyWith(isRead: true) : a)
          .toList();
      state = AsyncValue.data(current.copyWith(alerts: updatedAlerts));
    }
  }
}

final dashboardProvider = AsyncNotifierProvider<DashboardNotifier, DashboardData>(
  DashboardNotifier.new,
);

// Convenience providers
final totalVehiclesProvider = Provider<int>((ref) {
  return ref.watch(dashboardProvider).valueOrNull?.totalVehicles ?? 0;
});

final activeTripsProvider = Provider<int>((ref) {
  return ref.watch(dashboardProvider).valueOrNull?.activeTrips ?? 0;
});
```

### Step 4: Create the Screen

```dart
// lib/features/dashboard/dashboard_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dashboard_provider.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(dashboardProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      body: RefreshIndicator(
        onRefresh: () => ref.read(dashboardProvider.notifier).refresh(),
        child: dashboardAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => _ErrorView(
            error: error.toString(),
            onRetry: () => ref.read(dashboardProvider.notifier).refresh(),
          ),
          data: (data) => _DashboardContent(data: data),
        ),
      ),
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _StatCard(
          title: 'Total Vehicles',
          value: '${data.totalVehicles}',
          icon: Icons.directions_car,
        ),
        const SizedBox(height: 16),
        _StatCard(
          title: 'Active Trips',
          value: '${data.activeTrips}',
          icon: Icons.route,
        ),
        // ... more widgets
      ],
    );
  }
}
```

### Step 5: Create Barrel Export

```dart
// lib/features/dashboard/dashboard.dart

export 'dashboard_model.dart';
export 'dashboard_provider.dart';
export 'dashboard_repository.dart';
export 'dashboard_screen.dart';
```

## 🔄 Common Patterns

### Combining Multiple Providers

```dart
class HomeNotifier extends AsyncNotifier<HomeState> {
  @override
  Future<HomeState> build() async {
    // Watch other providers - creates dependency
    final weatherAsync = ref.watch(weatherProvider);
    final dashboardAsync = ref.watch(dashboardProvider);

    // Wait for both
    final weather = await weatherAsync.future;
    final dashboard = await dashboardAsync.future;

    return HomeState(
      weather: weather,
      dashboard: dashboard,
    );
  }
}
```

### Handling Loading States in UI

```dart
// Pattern 1: Using .when()
weatherAsync.when(
  loading: () => Shimmer(),
  error: (e, st) => ErrorWidget(e),
  data: (state) => ContentWidget(state),
);

// Pattern 2: Using pattern matching (Dart 3)
switch (weatherAsync) {
  AsyncLoading() => Shimmer(),
  AsyncError(:final error) => ErrorWidget(error),
  AsyncData(:final value) => ContentWidget(value),
}

// Pattern 3: Using .valueOrNull for optional data
final weather = ref.watch(currentWeatherProvider);
if (weather == null) {
  return Placeholder();
}
return WeatherWidget(weather);
```

### Error Handling in Providers

```dart
Future<void> fetchData() async {
  state = const AsyncValue.loading();
  
  // AsyncValue.guard automatically catches errors
  state = await AsyncValue.guard(() async {
    try {
      return await _repository.fetchData();
    } on ApiException catch (e) {
      // You can transform errors here
      throw Exception(e.message);
    }
  });
}
```

### Invalidating/Refreshing Providers

```dart
// Refresh a specific provider
ref.invalidate(weatherProvider);

// Or call refresh method
ref.read(weatherProvider.notifier).refresh();

// Refresh in build (careful - can cause infinite loops)
ref.listen(authProvider, (prev, next) {
  if (next.isLoggedOut) {
    ref.invalidate(weatherProvider);
    ref.invalidate(dashboardProvider);
  }
});
```

## ✅ Best Practices

1. **Keep providers small and focused** - One provider per concern
2. **Use barrel exports** - Makes imports cleaner
3. **Always handle loading and error states** - Users hate blank screens
4. **Prefer AsyncNotifier for complex state** - Better than FutureProvider
5. **Use copyWith for immutable updates** - Prevents bugs
6. **Don't use ref.watch in callbacks** - Use ref.read instead
7. **Create convenience providers** - Simplify widget code
8. **Keep UI and logic separate** - Provider handles logic, widget handles UI

## 🐛 Common Mistakes

```dart
// ❌ BAD: Calling async method in build
@override
Widget build(BuildContext context, WidgetRef ref) {
  ref.read(provider.notifier).fetchData(); // Causes rebuild loop!
  return Container();
}

// ✅ GOOD: Use the provider's built-in initialization
final dataAsync = ref.watch(provider); // AsyncNotifier.build() handles init

// ❌ BAD: Not handling all states
final data = ref.watch(provider).value; // Can be null during loading!

// ✅ GOOD: Handle all states
ref.watch(provider).when(
  loading: () => Loading(),
  error: (e, st) => Error(e),
  data: (d) => Content(d),
);
```

## 📚 Resources

- [Riverpod Documentation](https://riverpod.dev)
- [Riverpod GitHub](https://github.com/rrousselGit/riverpod)
- [Flutter Riverpod Best Practices](https://codewithandrea.com/articles/flutter-state-management-riverpod/)
