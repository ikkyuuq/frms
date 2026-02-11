import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/navigation/navigation.dart';
import 'package:fms/presentation/screen/notifications.dart';
import 'package:fms/presentation/screen/profile.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/auth.dart';
import '../../presentation/screen/auth/email_verification.dart';
import '../../presentation/screen/auth/login.dart';
import '../../presentation/screen/auth/register.dart';
import '../../presentation/screen/auth/verification.dart';
import '../../presentation/screen/dashboard.dart';
import '../../presentation/screen/home.dart';
import '../../presentation/screen/mapview.dart';
import '../../presentation/widgets/navigation.dart';

/// Provider for the auth change notifier
final authChangeNotifierProvider = Provider<AuthChangeNotifier>((ref) {
  return AuthChangeNotifier(ref);
});

/// Main router provider
///
/// This router:
/// 1. Handles auth-based redirects automatically
/// 2. Shows nav bar only on protected routes
/// 3. Refreshes when auth state changes
/// 4. Uses Firebase Auth as the single source of truth
final routerProvider = Provider<GoRouter>((ref) {
  final authChangeNotifier = ref.watch(authChangeNotifierProvider);

  return GoRouter(
    initialLocation: AppRoutes.home,
    refreshListenable: authChangeNotifier,

    /// Redirect logic based on Firebase auth state
    redirect: (context, state) {
      final authState = ref.read(authProvider);

      // Check various auth states
      final isAuthenticated = authState is Authenticated;
      final isInitializing = authState is AuthInitializing;
      final isEmailVerified =
          authState is Authenticated &&
          (authState.user.emailVerified || authState.user.phoneNumber != null);
      final isAuthRoute = AppRoutes.isAuthRoute(state.matchedLocation);
      final isVerificationRoute =
          state.matchedLocation == AppRoutes.verification ||
          state.matchedLocation == AppRoutes.emailVerification;

      // If initializing, allow current route (don't redirect yet)
      // The router will refresh when state changes to Authenticated
      if (isInitializing) {
        return null;
      }

      // If not authenticated and trying to access protected route -> go to login
      if (!isAuthenticated && !isAuthRoute) {
        return AppRoutes.login;
      }

      // Allow verification routes for users going through verification flow
      if (isVerificationRoute) {
        return null; // Allow access to verification screens
      }

      // If authenticated but email not verified, allow auth routes
      // (User may need to go to email verification screen)
      if (isAuthenticated && !isEmailVerified && isAuthRoute) {
        return null; // Allow staying on auth routes
      }

      // If fully authenticated (with verified email) and trying to access auth route -> go to home
      if (isAuthenticated && isEmailVerified && isAuthRoute) {
        return AppRoutes.home;
      }

      // No redirect needed
      return null;
    },

    routes: [
      // =====================================================================
      // AUTH ROUTES (No navigation bar)
      // =====================================================================
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) => const NoTransitionPage(child: Login()),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) =>
            const NoTransitionPage(child: Register()),
      ),
      GoRoute(
        path: AppRoutes.verification,
        pageBuilder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return NoTransitionPage(
            child: VerificationScreen(
              verificationId: (extra?['verificationId'] as String?) ?? '',
              phoneNumber: (extra?['phoneNumber'] as String?) ?? '',
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.emailVerification,
        pageBuilder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return NoTransitionPage(
            child: EmailVerificationScreen(
              email: (extra?['email'] as String?) ?? '',
            ),
          );
        },
      ),

      // =====================================================================
      // PROTECTED ROUTES (With navigation bar via ShellRoute)
      // =====================================================================
      ShellRoute(
        builder: (context, state, child) => ScaffoldWithNavBar(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            pageBuilder: (context, state) =>
                NoTransitionPage(key: state.pageKey, child: const HomeScreen()),
          ),
          GoRoute(
            path: AppRoutes.mapview,
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const MapViewScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const DashboardScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.profile,
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const ProfileScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.notifications,
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const NotificationsScreen(),
            ),
          ),
        ],
      ),
    ],

    /// Error page
    errorPageBuilder: (context, state) => MaterialPage(
      child: Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                'Page not found',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                state.matchedLocation,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => context.go(AppRoutes.home),
                child: const Text('Go Home'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
});

/// Route paths constants
abstract class AppRoutes {
  // Auth routes (no nav bar)
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String verification = '/verification';
  static const String emailVerification = '/email-verification';

  // Protected routes (with nav bar)
  static const String home = '/';
  static const String mapview = '/mapview';
  static const String dashboard = '/dashboard';
  static const String profile = '/profile';
  static const String notifications = '/notifications';

  /// Check if a route is an auth route (should not show nav bar)
  static bool isAuthRoute(String path) {
    return path == login ||
        path == register ||
        path == forgotPassword ||
        path.startsWith(verification) ||
        path == emailVerification;
  }

  /// Check if a route is a protected route (requires auth)
  static bool isProtectedRoute(String path) {
    return !isAuthRoute(path);
  }
}

/// Listenable that notifies GoRouter when auth state changes
class AuthChangeNotifier extends ChangeNotifier {
  AuthChangeNotifier(this._ref) {
    // Listen to auth state changes and notify router
    _ref.listen<AuthState>(authProvider, (previous, next) {
      debugPrint(
        'AuthChangeNotifier: Auth state changed from ${previous.runtimeType} to ${next.runtimeType}',
      );
      notifyListeners();
    });
  }

  final Ref _ref;
}

/// Shell widget with persistent navigation bar
class ScaffoldWithNavBar extends ConsumerWidget {
  const ScaffoldWithNavBar({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isNavigationVisible = ref.watch(navigationVisibilityProvider);

    return Scaffold(
      body: Stack(
        children: [
          child,
          AnimatedPositioned(
            duration: const Duration(milliseconds: 200),
            left: 0,
            right: 0,
            bottom: isNavigationVisible ? 0 : -100,
            child: const MinimalNavigation(),
          ),
        ],
      ),
    );
  }
}
