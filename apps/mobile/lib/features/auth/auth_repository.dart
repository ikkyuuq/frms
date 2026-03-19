import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/services/services.dart';

/// Repository for authentication operations.
///
/// Uses [FirebaseAuth] as the single source of truth for identity.
/// The backend only stores user metadata and validates Firebase ID tokens.
///
/// Supports the following authentication methods:
/// - Email/password
/// - Phone number (OTP)
/// - Google Sign-In
/// - Facebook Login
///
/// On every successful Firebase auth, the repository:
/// 1. Gets the Firebase ID token
/// 2. Sets it on the [ApiClient] for subsequent requests
/// 3. Calls the backend to sync user data (creates if new)
/// 4. Registers the FCM device token for push notifications
///
/// The repository also manages FCM token lifecycle (register, refresh, delete).
class AuthRepository {
  final ApiClient _apiClient;
  final FirebaseAuth _auth;
  final AuthApiService _authApiService;
  final TokenStorage _tokenStorage;
  final SocialAuthService _socialAuthService;
  StreamSubscription<String>? _tokenRefreshSubscription;

  AuthRepository({
    required ApiClient apiClient,
    required AuthApiService authApiService,
    required TokenStorage tokenStorage,
    required SocialAuthService socialAuthService,
    FirebaseAuth? auth,
  }) : _apiClient = apiClient,
       _authApiService = authApiService,
       _tokenStorage = tokenStorage,
       _socialAuthService = socialAuthService,
       _auth = auth ?? FirebaseAuth.instance;

  /// Stream of auth state changes
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Stream of user changes (includes token refresh)
  Stream<User?> get userChanges => _auth.userChanges();

  /// Current user (can be null)
  User? get currentUser => _auth.currentUser;

  /// Check if user is signed in
  bool get isSignedIn => currentUser != null;

  /// Check if user email is verified (Firebase)
  bool get isEmailVerified => currentUser?.emailVerified ?? false;

  /// Get stored user ID from backend
  String? get storedUserId => _tokenStorage.getUserId();

  /// Sign in with email and password
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    if (kDebugMode)
      debugPrint('signInWithEmailAndPassword: Starting login for $email');

    // Authenticate with Firebase
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    if (kDebugMode)
      debugPrint('signInWithEmailAndPassword: Firebase auth success');

    // Sync user data with backend
    await _syncUserWithBackend();

    return credential;
  }

  /// Create account with email and password
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (kDebugMode)
      debugPrint('createUserWithEmailAndPassword: Creating account for $email');

    // Create Firebase account
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    // Update display name if provided
    if (displayName != null && displayName.isNotEmpty) {
      await credential.user?.updateDisplayName(displayName);
    }

    // Send email verification
    await credential.user?.sendEmailVerification();
    if (kDebugMode)
      debugPrint('createUserWithEmailAndPassword: Verification email sent');

    // Sync user data with backend
    await _syncUserWithBackend();

    return credential;
  }

  /// Sign in with phone number (starts verification)
  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required void Function(PhoneAuthCredential) verificationCompleted,
    required void Function(FirebaseAuthException) verificationFailed,
    required void Function(String, int?) codeSent,
    required void Function(String) codeAutoRetrievalTimeout,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    await _auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      verificationCompleted: verificationCompleted,
      verificationFailed: verificationFailed,
      codeSent: codeSent,
      codeAutoRetrievalTimeout: codeAutoRetrievalTimeout,
      timeout: timeout,
    );
  }

  /// Sign in with phone credential (after OTP verification)
  Future<UserCredential> signInWithPhoneCredential(
    PhoneAuthCredential credential,
  ) async {
    final userCredential = await _auth.signInWithCredential(credential);
    await _syncUserWithBackend();
    return userCredential;
  }

  /// Sign in with Google
  Future<UserCredential> signInWithGoogle() async {
    if (kDebugMode) debugPrint('AuthRepository: Starting Google Sign-In');
    final userCredential = await _socialAuthService.signInWithGoogle();
    await _syncUserWithBackend();
    if (kDebugMode) debugPrint('AuthRepository: Google Sign-In complete');
    return userCredential;
  }

  /// Sign in with Facebook
  Future<UserCredential> signInWithFacebook() async {
    if (kDebugMode) debugPrint('AuthRepository: Starting Facebook Sign-In');
    final userCredential = await _socialAuthService.signInWithFacebook();
    await _syncUserWithBackend();
    if (kDebugMode) debugPrint('AuthRepository: Facebook Sign-In complete');
    return userCredential;
  }

  /// Get list of linked providers for current user
  List<String> getLinkedProviders() {
    final user = _auth.currentUser;
    if (user == null) return [];
    return _socialAuthService.getLinkedProviders(user);
  }

  /// Check if user has a specific provider linked
  bool hasProviderLinked(String providerId) {
    final user = _auth.currentUser;
    if (user == null) return false;
    return _socialAuthService.hasProviderLinked(user, providerId);
  }

  /// Link social account to current user
  Future<void> linkSocialAccount(String provider) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('No user is currently signed in');
    }
    await _socialAuthService.linkSocialAccount(provider, user);
  }

  /// Unlink social provider from current user
  Future<void> unlinkSocialAccount(String providerId) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('No user is currently signed in');
    }
    await _socialAuthService.unlinkSocialAccount(providerId, user);
  }

  /// Sync user data with backend after Firebase auth
  Future<void> _syncUserWithBackend() async {
    final user = _auth.currentUser;
    if (user == null) {
      if (kDebugMode) debugPrint('_syncUserWithBackend: No current user');
      return;
    }

    try {
      // Get Firebase ID token
      final idToken = await user.getIdToken();
      if (idToken == null) {
        if (kDebugMode)
          debugPrint('_syncUserWithBackend: Failed to get ID token');
        return;
      }

      // Set the ID token on API client for future requests
      _apiClient.setAuthToken(idToken);
      if (kDebugMode)
        debugPrint('_syncUserWithBackend: ID token set on API client');

      // Sync with backend (creates user if not exists)
      final response = await _authApiService.firebaseAuth(idToken: idToken);
      if (kDebugMode)
        debugPrint(
          '_syncUserWithBackend: Backend sync success=${response.success}',
        );

      if (response.success && response.userId != null) {
        // Save user data locally
        await _tokenStorage.saveUserData(
          userId: response.userId!,
          token: idToken,
          email: user.email,
          displayName: response.displayName ?? user.displayName,
          verified: user.emailVerified,
        );
        if (kDebugMode)
          debugPrint('_syncUserWithBackend: User data saved locally');

        _ensureTokenRefreshListener();

        // Register FCM device token
        await _registerDeviceToken();
      }
    } catch (e) {
      if (kDebugMode)
        debugPrint('_syncUserWithBackend: Error syncing with backend: $e');
      // Don't fail auth if backend sync fails
    }
  }

  /// Register FCM device token with backend
  Future<void> _registerDeviceToken() async {
    try {
      if (kDebugMode) debugPrint('_registerDeviceToken: Starting');
      final messaging = FirebaseMessaging.instance;
      final deviceToken = await messaging.getToken();
      final installationId = await _tokenStorage.getOrCreateInstallationId();
      final platform = _notificationPlatform();

      if (deviceToken != null) {
        if (kDebugMode)
          debugPrint(
            '_registerDeviceToken: Got FCM token ${deviceToken.substring(0, 20)}...',
          );

        // Save locally
        await _tokenStorage.saveDeviceToken(deviceToken);

        // Register with backend
        final response = await _authApiService.registerDeviceToken(
          token: deviceToken,
          installationId: installationId,
          platform: platform,
        );

        if (kDebugMode)
          debugPrint(
            '_registerDeviceToken: Backend response success=${response.success}',
          );
      } else {
        if (kDebugMode) debugPrint('_registerDeviceToken: FCM token is null');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('_registerDeviceToken: Failed with error: $e');
    }
  }

  /// Delete FCM device token from backend and Firebase
  Future<void> _deleteDeviceToken() async {
    final installationId = await _tokenStorage.getOrCreateInstallationId();
    final platform = _notificationPlatform();

    try {
      if (kDebugMode) debugPrint('_deleteDeviceToken: Starting');
      final response = await _authApiService.deleteDeviceToken(
        installationId: installationId,
        platform: platform,
      );
      if (kDebugMode)
        debugPrint(
          '_deleteDeviceToken: Backend response success=${response.success}',
        );
    } catch (e) {
      if (kDebugMode)
        debugPrint('_deleteDeviceToken: Failed to delete from backend: $e');
    }

    try {
      await FirebaseMessaging.instance.deleteToken();
      if (kDebugMode) debugPrint('_deleteDeviceToken: Deleted Firebase token');
    } catch (e) {
      if (kDebugMode)
        debugPrint('_deleteDeviceToken: Failed to delete Firebase token: $e');
    }
  }

  void _ensureTokenRefreshListener() {
    if (_tokenRefreshSubscription != null) {
      return;
    }

    _tokenRefreshSubscription = FirebaseMessaging.instance.onTokenRefresh.listen((
      newToken,
    ) async {
      if (kDebugMode)
        debugPrint(
          'AuthRepository: FCM token refreshed ${newToken.substring(0, 20)}...',
        );
      await _tokenStorage.saveDeviceToken(newToken);

      if (!isSignedIn) {
        return;
      }

      try {
        await _registerDeviceToken();
      } catch (e) {
        if (kDebugMode)
          debugPrint('AuthRepository: Failed to sync refreshed token: $e');
      }
    });
  }

  String _notificationPlatform() {
    if (kIsWeb) {
      return 'web';
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      default:
        return 'web';
    }
  }

  /// Refresh the Firebase ID token and update API client
  Future<void> refreshToken() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final idToken = await user.getIdToken(true);
    if (idToken != null) {
      _apiClient.setAuthToken(idToken);
      await _tokenStorage.saveToken(idToken);
    }
  }

  /// Sign out from Firebase, social providers, and clear local storage
  Future<void> signOut() async {
    await _deleteDeviceToken();
    await _socialAuthService.signOut();
    await _auth.signOut();
    _apiClient.clearAuthToken();
    await _tokenStorage.clearAll();
  }

  /// Send password reset email
  Future<void> sendPasswordResetEmail({required String email}) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  /// Send email verification
  Future<void> sendEmailVerification() async {
    await currentUser?.sendEmailVerification();
  }

  /// Update display name
  Future<void> updateDisplayName(String displayName) async {
    await currentUser?.updateDisplayName(displayName);
    await _tokenStorage.saveUserDisplayName(displayName);
  }

  /// Update email address
  /// Note: This requires recent authentication. If it fails with
  /// requires-recent-login error, the user needs to re-authenticate first.
  Future<void> updateEmail(String email) async {
    // Firebase requires verifyBeforeUpdateEmail for security
    await currentUser?.verifyBeforeUpdateEmail(email);
  }

  /// Reload user data (useful after email verification)
  Future<void> reloadUser() async {
    await currentUser?.reload();
    // Re-sync with backend after reload
    await _syncUserWithBackend();
  }

  /// Delete account
  Future<void> deleteAccount() async {
    await currentUser?.delete();
    await _tokenStorage.clearAll();
  }

  void dispose() {
    _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = null;
  }

  /// Initialize auth - call on app start
  Future<void> initialize() async {
    _ensureTokenRefreshListener();

    final user = _auth.currentUser;
    if (user != null) {
      // Refresh token and sync with backend
      await refreshToken();
    }
  }
}

/// Provider for AuthRepository
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  final authApiService = ref.watch(authApiServiceProvider);
  final tokenStorage = ref.watch(tokenStorageProvider);
  final socialAuthService = ref.watch(socialAuthServiceProvider);

  final repo = AuthRepository(
    apiClient: apiClient,
    authApiService: authApiService,
    tokenStorage: tokenStorage,
    socialAuthService: socialAuthService,
  );

  ref.onDispose(repo.dispose);

  return repo;
});
