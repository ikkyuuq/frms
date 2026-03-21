import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/location_service.dart';
import 'package:fms/features/auth/backend_user_provider.dart';
import 'package:fms/features/emergency/emergency_provider.dart';
import 'package:fms/features/emergency/nearby_emergency_provider.dart';
import 'package:fms/features/team/team_provider.dart';
import 'package:fms/features/authority/authority_repository.dart';
import 'package:fms/features/notifications/notification_provider.dart';
import 'package:fms/features/device/device_provider.dart';
import 'package:fms/features/mapview/map_focus_provider.dart';
import 'package:fms/features/mapview/mapview_provider.dart';
import 'auth_repository.dart';
import 'auth_state.dart';

/// Auth state notifier that manages authentication state reactively
///
/// This notifier:
/// - Listens to Firebase auth state changes
/// - Provides a clean sealed class state (Authenticated/Unauthenticated/Loading/Error)
/// - Exposes methods for auth operations
///
/// Usage:
/// ```dart
/// class MyWidget extends ConsumerWidget {
///   @override
///   Widget build(BuildContext context, WidgetRef ref) {
///     final authState = ref.watch(authProvider);
///
///     return switch (authState) {
///       Authenticated(:final user) => Text('Hello, ${user.displayName}'),
///       Unauthenticated() => LoginScreen(),
///       AuthLoading() => CircularProgressIndicator(),
///       AuthError(:final message) => Text('Error: $message'),
///     };
///   }
/// }
/// ```
class AuthNotifier extends Notifier<AuthState> {
  StreamSubscription<User?>? _authSubscription;
  // Guards one-time startup token initialization per signed-in session.
  bool _isInitialized = false;

  AuthRepository get _repository => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    // Clean up subscription when provider is disposed
    ref.onDispose(() {
      _authSubscription?.cancel();
    });

    // Start listening to auth changes
    _listenToAuthChanges();

    // Return initial state based on current user
    final currentUser = _repository.currentUser;
    if (currentUser != null) {
      // Start in initializing state while we refresh the token
      // This prevents API calls before token is ready
      _initializeAuth(currentUser);
      return AuthInitializing(currentUser);
    }
    return const Unauthenticated();
  }

  /// Initialize auth on app start (refresh token for existing session)
  Future<void> _initializeAuth(User user) async {
    if (_isInitialized) {
      if (kDebugMode) debugPrint('AuthProvider: Already initialized, skipping');
      return;
    }

    try {
      _isInitialized = true;
      await _repository.initialize();
      if (kDebugMode)
        debugPrint('AuthProvider: Auth initialized, token refreshed');

      // Now transition to fully authenticated state
      state = Authenticated(user);

      // Start location tracking for existing session
      _startLocationTracking();
    } catch (e) {
      _isInitialized = false; // Allow retry on failure
      if (kDebugMode) debugPrint('AuthProvider: Failed to initialize auth: $e');
      // Set AuthError so the user knows initialization failed and can retry
      state = AuthError('Failed to initialize authentication', e);
    }
  }

  /// Listen to Firebase auth state changes
  void _listenToAuthChanges() {
    _authSubscription?.cancel();
    // Replace any prior subscription to avoid duplicate state transitions.
    _authSubscription = _repository.authStateChanges.listen(
      (user) async {
        if (user != null) {
          // Set initializing state first
          state = AuthInitializing(user);
          // Refresh token and sync with backend when user authenticates
          await _initializeAuth(user);
        } else {
          state = const Unauthenticated();
          // Reset initialization flag on sign out
          _isInitialized = false;
          // Stop location tracking when user signs out
          _stopLocationTracking();
          _clearSessionState();
        }
      },
      onError: (error) {
        state = AuthError('Auth state error', error);
      },
    );
  }

  /// Start location tracking with significant movement detection
  void _startLocationTracking() {
    try {
      final locationTracking = ref.read(locationTrackingProvider.notifier);
      locationTracking.startTracking(
        minDistanceMeters: 100.0, // Only update on 100m movement
      );
      if (kDebugMode) debugPrint('AuthProvider: Location tracking started');
    } catch (e) {
      if (kDebugMode)
        debugPrint('AuthProvider: Failed to start location tracking: $e');
    }
  }

  /// Stop location tracking
  void _stopLocationTracking() {
    try {
      final locationTracking = ref.read(locationTrackingProvider.notifier);
      locationTracking.stopTracking();
      if (kDebugMode) debugPrint('AuthProvider: Location tracking stopped');
    } catch (e) {
      if (kDebugMode)
        debugPrint('AuthProvider: Failed to stop location tracking: $e');
    }
  }

  void _clearSessionState() {
    // Invalidate user-scoped providers so next account/session cannot see stale data.
    ref.invalidate(backendUserProvider);
    ref.invalidate(emergencyProvider);
    ref.invalidate(emergencyStreamProvider);
    ref.invalidate(nearbyEmergenciesStreamProvider);
    ref.invalidate(teamEmergencyInboxProvider);
    ref.invalidate(myTeamsProvider);
    ref.invalidate(myAuthorityProvider);
    ref.invalidate(notificationProvider);
    ref.invalidate(deviceInfoProvider);
    ref.invalidate(deviceReadingsProvider);
    ref.read(mapFocusLocationProvider.notifier).clear();
    ref.read(satelliteImageCacheProvider.notifier).clearCache();
  }

  /// Sign in with email and password
  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    state = const AuthLoading();
    try {
      await _repository.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      // State will be updated by the auth stream listener
    } on FirebaseAuthException catch (e) {
      state = AuthError(_getFirebaseErrorMessage(e.code), e);
    } catch (e) {
      state = AuthError('Sign in failed', e);
    }
  }

  /// Create account with email and password
  Future<void> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    state = const AuthLoading();
    try {
      await _repository.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      // State will be updated by the auth stream listener
    } on FirebaseAuthException catch (e) {
      state = AuthError(_getFirebaseErrorMessage(e.code), e);
    } catch (e) {
      state = AuthError('Account creation failed', e);
    }
  }

  /// Sign out
  Future<void> signOut() async {
    try {
      await _repository.signOut();
      // Final auth state is emitted by the auth stream listener.
      // State will be updated by the auth stream listener
    } catch (e) {
      state = AuthError('Sign out failed', e);
    }
  }

  /// Send password reset email
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _repository.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw AuthError(_getFirebaseErrorMessage(e.code), e);
    }
  }

  /// Reload current user data
  Future<void> reloadUser() async {
    await _repository.reloadUser();
    final user = _repository.currentUser;
    if (user != null) {
      state = Authenticated(user);
    }
  }

  /// Sign in with Google
  Future<void> signInWithGoogle() async {
    state = const AuthLoading();
    try {
      await _repository.signInWithGoogle();
      // State will be updated by the auth stream listener
    } on FirebaseAuthException catch (e) {
      state = AuthError(_getFirebaseErrorMessage(e.code), e);
    } catch (e) {
      state = AuthError('Google sign in failed: $e', e);
    }
  }

  /// Sign in with Facebook
  Future<void> signInWithFacebook() async {
    state = const AuthLoading();
    try {
      await _repository.signInWithFacebook();
      // State will be updated by the auth stream listener
    } on FirebaseAuthException catch (e) {
      state = AuthError(_getFirebaseErrorMessage(e.code), e);
    } catch (e) {
      state = AuthError('Facebook sign in failed: $e', e);
    }
  }

  /// Link social account to current user
  Future<void> linkSocialAccount(String provider) async {
    try {
      await _repository.linkSocialAccount(provider);
    } catch (e) {
      state = AuthError('Failed to link $provider account: $e', e);
    }
  }

  /// Unlink social provider from current user
  Future<void> unlinkSocialAccount(String providerId) async {
    try {
      await _repository.unlinkSocialAccount(providerId);
    } catch (e) {
      state = AuthError('Failed to unlink account: $e', e);
    }
  }

  /// Get list of linked providers for current user
  List<String> getLinkedProviders() {
    return _repository.getLinkedProviders();
  }

  /// Check if user has a specific provider linked
  bool hasProviderLinked(String providerId) {
    return _repository.hasProviderLinked(providerId);
  }

  /// Get user-friendly error message from Firebase error code
  String _getFirebaseErrorMessage(String code) {
    switch (code) {
      case 'user-not-found':
        return 'No user found with this email';
      case 'wrong-password':
        return 'Incorrect password';
      case 'email-already-in-use':
        return 'An account already exists with this email';
      case 'invalid-email':
        return 'Invalid email address';
      case 'weak-password':
        return 'Password is too weak';
      case 'user-disabled':
        return 'This account has been disabled';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later';
      case 'network-request-failed':
        return 'Network error. Please check your connection';
      default:
        return 'Authentication failed';
    }
  }
}

/// Main auth provider
///
/// Example usage:
/// ```dart
/// // Watch auth state
/// final authState = ref.watch(authProvider);
///
/// // Pattern match on state
/// switch (authState) {
///   Authenticated(:final user) => HomeScreen(user: user),
///   Unauthenticated() => LoginScreen(),
///   AuthLoading() => LoadingScreen(),
///   AuthError(:final message) => ErrorScreen(message: message),
/// }
///
/// // Perform auth actions
/// ref.read(authProvider.notifier).signInWithEmailAndPassword(
///   email: 'user@example.com',
///   password: 'password',
/// );
///
/// ref.read(authProvider.notifier).signOut();
/// ```
final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

/// Convenience provider to check if user is authenticated
/// Returns true only when fully authenticated (not initializing)
///
/// Usage:
/// ```dart
/// final isLoggedIn = ref.watch(isAuthenticatedProvider);
/// if (isLoggedIn) {
///   // Show home content
/// }
/// ```
final isAuthenticatedProvider = Provider<bool>((ref) {
  final authState = ref.watch(authProvider);
  return authState is Authenticated;
});

/// Convenience provider to check if auth is initializing
final isAuthInitializingProvider = Provider<bool>((ref) {
  final authState = ref.watch(authProvider);
  return authState is AuthInitializing;
});

/// Convenience provider to get current user (nullable)
/// Returns user during both Authenticated and AuthInitializing states
///
/// Usage:
/// ```dart
/// final user = ref.watch(currentUserProvider);
/// if (user != null) {
///   Text('Hello, ${user.displayName}');
/// }
/// ```
final currentUserProvider = Provider<User?>((ref) {
  final authState = ref.watch(authProvider);
  if (authState is Authenticated) {
    return authState.user;
  }
  if (authState is AuthInitializing) {
    return authState.user;
  }
  return null;
});

/// Convenience provider to get user display name
/// Returns display name during both Authenticated and AuthInitializing states
///
/// Usage:
/// ```dart
/// final name = ref.watch(userDisplayNameProvider);
/// Text('Welcome, $name');
/// ```
final userDisplayNameProvider = Provider<String?>((ref) {
  final authState = ref.watch(authProvider);
  if (authState is Authenticated) {
    return authState.displayName;
  }
  if (authState is AuthInitializing) {
    return authState.displayName;
  }
  return null;
});

/// Stream provider for auth state (alternative reactive approach)
///
/// Use this if you prefer StreamProvider pattern:
/// ```dart
/// final authAsync = ref.watch(authStreamProvider);
/// authAsync.when(
///   data: (user) => user != null ? HomeScreen() : LoginScreen(),
///   loading: () => LoadingScreen(),
///   error: (e, st) => ErrorScreen(),
/// );
/// ```
final authStreamProvider = StreamProvider<User?>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return repository.authStateChanges;
});
