/// Central routing configuration for the FRMS mobile app.
///
/// Uses [GoRouter] for declarative navigation with:
/// - **Auth guards**: automatic redirect to login when unauthenticated;
///   redirect to home when authenticated and email is verified.
/// - **Shell route**: wraps protected screens in a [ScaffoldWithNavBar] that
///   persists the bottom navigation bar across tab switches.
/// - **Notification deep-links**: listens to FCM / awesome_notifications
///   streams and navigates to the map view focused on the relevant emergency.
library;

import 'dart:async';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/services/notification_service.dart';
import 'package:fms/features/emergency/emergency_repository.dart';
import 'package:fms/features/emergency/nearby_emergency_provider.dart';
import 'package:fms/features/emergency/emergency_model.dart';
import 'package:fms/features/mapview/map_focus_provider.dart';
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

/// Provides an [AuthChangeNotifier] that bridges Riverpod auth state changes
/// into a [ChangeNotifier] so [GoRouter] can call [refreshListenable].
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

/// Static route path constants used throughout the app.
///
/// Auth routes (`/login`, `/register`, `/verification`, `/email-verification`)
/// do not show the bottom navigation bar and are accessible only to
/// unauthenticated (or partially authenticated) users.
///
/// Protected routes (`/`, `/mapview`, `/dashboard`, `/profile`,
/// `/notifications`) require authentication and display the nav bar via
/// [ShellRoute].
abstract class AppRoutes {
  // Auth routes (no nav bar)
  static const String login = '/login';
  static const String register = '/register';
  static const String verification = '/verification';
  static const String emailVerification = '/email-verification';

  // Protected routes (with nav bar)
  static const String home = '/';
  static const String mapview = '/mapview';
  static const String dashboard = '/dashboard';
  static const String profile = '/profile';
  static const String notifications = '/notifications';

  /// Returns `true` if [path] is an authentication route that should not
  /// display the bottom navigation bar.
  static bool isAuthRoute(String path) {
    return path == login ||
        path == register ||
        path.startsWith(verification) ||
        path == emailVerification;
  }

  /// Returns `true` if [path] requires the user to be authenticated.
  static bool isProtectedRoute(String path) {
    return !isAuthRoute(path);
  }
}

/// Bridges [authProvider] Riverpod state changes into a [ChangeNotifier]
/// so that [GoRouter.refreshListenable] can trigger re-evaluation of
/// redirect logic whenever the user signs in or out.
class AuthChangeNotifier extends ChangeNotifier {
  AuthChangeNotifier(this._ref) {
    _ref.listen<AuthState>(authProvider, (previous, next) {
      debugPrint(
        'AuthChangeNotifier: Auth state changed from ${previous.runtimeType} to ${next.runtimeType}',
      );
      notifyListeners();
    });
  }

  final Ref _ref;
}

/// Shell widget that persists the bottom navigation bar across protected
/// routes and handles deep-link navigation from push notifications.
///
/// Responsibilities:
/// - Renders the current route [child] inside a [Scaffold].
/// - Animates the [MinimalNavigation] bar in/out based on
///   [navigationVisibilityProvider].
/// - Listens to [emergencyNotificationStream] and
///   [NotificationService.actionStream] for FCM-triggered deep links.
/// - Listens to [pendingTeamAssignmentsProvider] for real-time Firebase RTDB
///   team assignment events.
class ScaffoldWithNavBar extends ConsumerStatefulWidget {
  const ScaffoldWithNavBar({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ScaffoldWithNavBar> createState() => _ScaffoldWithNavBarState();
}

class _ScaffoldWithNavBarState extends ConsumerState<ScaffoldWithNavBar> {
  StreamSubscription<Map<String, dynamic>>? _emergencySub;
  StreamSubscription<ReceivedAction>? _actionSub;

  /// Track which emergency IDs we've already navigated for,
  /// so we don't jump repeatedly on every provider rebuild.
  final Set<String> _handledIds = {};

  @override
  void initState() {
    super.initState();
    _setupListeners();
  }

  void _setupListeners() {
    final notificationService = ref.read(notificationServiceProvider);

    // Listen to foreground FCM messages containing emergency data.
    // Navigate to map and focus on the emergency location.
    _emergencySub = notificationService.emergencyNotificationStream.listen((
      data,
    ) {
      _navigateToEmergencyOnMap(data);
    });

    // Listen to notification action button taps (accept/reject from push notification)
    _actionSub = NotificationService.actionStream.listen((action) {
      final payload = action.payload ?? {};
      final eId = payload['emergency_id'];
      if (eId == null) return;

      if (action.buttonKeyPressed == 'ACCEPT_ASSIGNMENT') {
        // Silent accept — call endpoint without any dialog
        final teamId = payload['team_id'];
        if (teamId == null) return;
        _acceptAssignment(eId, teamId);
      } else if (action.buttonKeyPressed == 'REJECT_ASSIGNMENT') {
        // Bring user into app and show rejection reason dialog
        final teamId = payload['team_id'];
        if (teamId == null) return;
        context.go(AppRoutes.mapview);
        _showRejectDialog(eId, teamId);
      } else {
        // Tapped notification body (no button) — navigate to map + focus
        _navigateToEmergencyOnMap(payload);
      }
    });
  }

  @override
  void dispose() {
    _emergencySub?.cancel();
    _actionSub?.cancel();
    super.dispose();
  }

  /// Navigate to map view and focus on the emergency location.
  /// Works for any notification payload that contains emergency_id + lat/lng.
  void _navigateToEmergencyOnMap(Map<String, dynamic> data) {
    final emergencyId = data['emergency_id'] as String?;
    if (emergencyId == null) return;

    // Avoid re-handling the same emergency within one session
    if (_handledIds.contains(emergencyId)) return;
    _handledIds.add(emergencyId);

    // Parse location from FCM data payload (server sends as string)
    final lat = double.tryParse(data['latitude']?.toString() ?? '');
    final lng = double.tryParse(data['longitude']?.toString() ?? '');

    if (lat != null && lng != null) {
      ref
          .read(mapFocusLocationProvider.notifier)
          .setLocation(
            MapFocusLocation(
              latitude: lat,
              longitude: lng,
              label: data['team_name'] as String? ?? 'Emergency',
            ),
          );
    }

    if (mounted) {
      context.go(AppRoutes.mapview);
    }
  }

  /// Navigate to map and focus on a specific emergency object's location.
  void _focusEmergencyOnMap(Emergency emergency) {
    if (_handledIds.contains(emergency.id)) return;
    _handledIds.add(emergency.id);

    if (emergency.location != null) {
      ref
          .read(mapFocusLocationProvider.notifier)
          .setLocation(
            MapFocusLocation(
              latitude: emergency.location!.latitude,
              longitude: emergency.location!.longitude,
              label: emergency.emergencyType.displayLabel,
            ),
          );
    }

    if (mounted) {
      context.go(AppRoutes.mapview);
    }
  }

  /// Show rejection reason dialog (from push notification Reject button).
  void _showRejectDialog(String emergencyId, String teamId) {
    final reasonController = TextEditingController();
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Reject Assignment'),
        content: TextField(
          controller: reasonController,
          decoration: const InputDecoration(
            labelText: 'Reason for rejection',
            border: OutlineInputBorder(),
            hintText: 'e.g. Team unavailable, equipment issue...',
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please provide a reason')),
                );
                return;
              }
              Navigator.of(dialogCtx).pop();
              _rejectAssignment(
                emergencyId,
                teamId,
                reasonController.text.trim(),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Submit Rejection'),
          ),
        ],
      ),
    );
  }

  /// Silently accept a team assignment via the API.
  Future<void> _acceptAssignment(String emergencyId, String teamId) async {
    try {
      await ref
          .read(emergencyRepositoryProvider)
          .acceptTeamAssignment(emergencyId, teamId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Assignment accepted — team dispatched'),
            backgroundColor: Colors.green,
          ),
        );
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
        context.go(AppRoutes.mapview);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to accept: $e')));
      }
    }
  }

  /// Silently reject a team assignment via the API.
  Future<void> _rejectAssignment(
    String emergencyId,
    String teamId,
    String reason,
  ) async {
    try {
      await ref
          .read(emergencyRepositoryProvider)
          .rejectTeamAssignment(emergencyId, teamId, reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Assignment rejected'),
            backgroundColor: Colors.orange,
          ),
        );
        ref
          ..invalidate(teamEmergencyInboxProvider)
          ..invalidate(nearbyEmergenciesStreamProvider);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to reject: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNavigationVisible = ref.watch(navigationVisibilityProvider);

    // Watch pending team assignments from Firebase RTDB stream.
    // When a new emergency is assigned to the user's team and they're a lead,
    // navigate to map and focus on the emergency so they can open the sheet
    // to accept or reject.
    ref.listen<List<Emergency>>(pendingTeamAssignmentsProvider, (
      previous,
      next,
    ) {
      if (next.isEmpty) return;

      final previousIds = (previous ?? []).map((e) => e.id).toSet();
      for (final emergency in next) {
        if (!previousIds.contains(emergency.id)) {
          debugPrint(
            '[ASSIGNMENT] New pending assignment detected: ${emergency.id} — navigating to map',
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _focusEmergencyOnMap(emergency);
            }
          });
        }
      }
    });

    return Scaffold(
      body: Stack(
        children: [
          widget.child,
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
