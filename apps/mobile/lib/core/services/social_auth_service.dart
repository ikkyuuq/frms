/// Service for social authentication (Google, Facebook, Apple) via Firebase.
///
/// Wraps `google_sign_in`, `flutter_facebook_auth`, and Firebase Auth to
/// provide a unified API for sign-in, account linking, and sign-out.
///
/// All sign-in methods return a [UserCredential] on success and throw an
/// [Exception] with a user-friendly message on failure.
library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Handles social provider authentication and Firebase account linking.
///
/// ```dart
/// final service = ref.watch(socialAuthServiceProvider);
/// final credential = await service.signInWithGoogle();
/// ```
class SocialAuthService {
  final FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;
  final FacebookAuth _facebookAuth;

  SocialAuthService({
    FirebaseAuth? auth,
    GoogleSignIn? googleSignIn,
    FacebookAuth? facebookAuth,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _googleSignIn = googleSignIn ?? GoogleSignIn(),
       _facebookAuth = facebookAuth ?? FacebookAuth.instance;

  /// Sign in with Google
  ///
  /// Returns UserCredential on success, throws exception on failure
  Future<UserCredential> signInWithGoogle() async {
    try {
      debugPrint('SocialAuthService: Starting Google Sign-In');

      // Trigger the authentication flow
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        debugPrint('SocialAuthService: Google Sign-In cancelled by user');
        throw Exception('Google Sign-In cancelled');
      }

      debugPrint('SocialAuthService: Got Google user: ${googleUser.email}');

      // Obtain the auth details from the request
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      // Create a new credential
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      debugPrint('SocialAuthService: Got Google credentials');

      // Sign in to Firebase with the Google credential
      final userCredential = await _auth.signInWithCredential(credential);

      debugPrint(
        'SocialAuthService: Firebase Google Sign-In successful: ${userCredential.user?.uid}',
      );

      return userCredential;
    } on FirebaseAuthException catch (e) {
      debugPrint('SocialAuthService: FirebaseAuthException - ${e.code}');
      throw _handleFirebaseError(e);
    } catch (e) {
      debugPrint('SocialAuthService: Google Sign-In error - $e');
      throw Exception('Google Sign-In failed: $e');
    }
  }

  /// Sign in with Facebook
  ///
  /// Returns UserCredential on success, throws exception on failure
  Future<UserCredential> signInWithFacebook() async {
    try {
      debugPrint('SocialAuthService: Starting Facebook Sign-In');

      // Trigger the sign-in flow
      final LoginResult result = await _facebookAuth.login(
        permissions: ['email', 'public_profile'],
      );

      if (result.status == LoginStatus.cancelled) {
        debugPrint('SocialAuthService: Facebook Sign-In cancelled by user');
        throw Exception('Facebook Sign-In cancelled');
      }

      if (result.status == LoginStatus.failed) {
        debugPrint(
          'SocialAuthService: Facebook Sign-In failed - ${result.message}',
        );
        throw Exception('Facebook Sign-In failed: ${result.message}');
      }

      if (result.accessToken == null) {
        debugPrint('SocialAuthService: Facebook access token is null');
        throw Exception('Facebook access token is null');
      }

      debugPrint('SocialAuthService: Got Facebook access token');

      // Create a credential from the access token
      final OAuthCredential credential = FacebookAuthProvider.credential(
        result.accessToken!.tokenString,
      );

      // Sign in to Firebase with the Facebook credential
      final userCredential = await _auth.signInWithCredential(credential);

      debugPrint(
        'SocialAuthService: Firebase Facebook Sign-In successful: ${userCredential.user?.uid}',
      );

      return userCredential;
    } on FirebaseAuthException catch (e) {
      debugPrint('SocialAuthService: FirebaseAuthException - ${e.code}');
      throw _handleFirebaseError(e);
    } catch (e) {
      debugPrint('SocialAuthService: Facebook Sign-In error - $e');
      throw Exception('Facebook Sign-In failed: $e');
    }
  }

  /// Link social account to existing user
  ///
  /// [provider] - The social provider to link (google, facebook)
  /// [currentUser] - The currently signed in user
  Future<void> linkSocialAccount(String provider, User currentUser) async {
    try {
      AuthCredential? credential;

      switch (provider.toLowerCase()) {
        case 'google':
          final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
          if (googleUser == null) throw Exception('Google Sign-In cancelled');
          final GoogleSignInAuthentication googleAuth =
              await googleUser.authentication;
          credential = GoogleAuthProvider.credential(
            accessToken: googleAuth.accessToken,
            idToken: googleAuth.idToken,
          );
          break;

        case 'facebook':
          final LoginResult result = await _facebookAuth.login();
          if (result.accessToken == null) {
            throw Exception('Facebook access token is null');
          }
          credential = FacebookAuthProvider.credential(
            result.accessToken!.tokenString,
          );
          break;

        default:
          throw Exception('Unknown provider: $provider');
      }

      await currentUser.linkWithCredential(credential);
      debugPrint('SocialAuthService: Successfully linked $provider account');
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use') {
        throw Exception(
          'This $provider account is already linked to another user',
        );
      }
      throw _handleFirebaseError(e);
    } catch (e) {
      throw Exception('Failed to link $provider account: $e');
    }
  }

  /// Unlink social provider from user
  ///
  /// [providerId] - The provider ID to unlink (e.g., 'google.com', 'facebook.com')
  /// [currentUser] - The currently signed in user
  Future<void> unlinkSocialAccount(String providerId, User currentUser) async {
    try {
      await currentUser.unlink(providerId);
      debugPrint(
        'SocialAuthService: Successfully unlinked $providerId account',
      );
    } on FirebaseAuthException catch (e) {
      throw _handleFirebaseError(e);
    } catch (e) {
      throw Exception('Failed to unlink $providerId account: $e');
    }
  }

  /// Get list of linked providers for a user
  List<String> getLinkedProviders(User user) {
    return user.providerData.map((info) => info.providerId).toList();
  }

  /// Check if user has a specific provider linked
  bool hasProviderLinked(User user, String providerId) {
    return user.providerData.any((info) => info.providerId == providerId);
  }

  /// Handle Firebase Auth errors and return user-friendly messages
  Exception _handleFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'account-exists-with-different-credential':
        return Exception(
          'An account already exists with the same email address but different sign-in credentials. '
          'Sign in using a provider associated with this email address.',
        );
      case 'invalid-credential':
        return Exception(
          'The credential is malformed or has expired. Please try again.',
        );
      case 'operation-not-allowed':
        return Exception(
          'This sign-in provider is not enabled. Please contact support.',
        );
      case 'user-disabled':
        return Exception(
          'This account has been disabled. Please contact support.',
        );
      case 'user-not-found':
        return Exception('No user found for this credential.');
      case 'wrong-password':
        return Exception('Wrong password provided.');
      case 'invalid-verification-code':
        return Exception('Invalid verification code.');
      case 'invalid-verification-id':
        return Exception('Invalid verification ID.');
      case 'credential-already-in-use':
        return Exception(
          'This credential is already associated with a different user account.',
        );
      case 'email-already-in-use':
        return Exception(
          'The email address is already in use by another account.',
        );
      default:
        return Exception(e.message ?? 'Authentication failed');
    }
  }

  /// Sign out from all social providers
  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
      await _facebookAuth.logOut();
      debugPrint('SocialAuthService: Signed out from all social providers');
    } catch (e) {
      debugPrint('SocialAuthService: Error signing out - $e');
    }
  }
}

/// Provider for SocialAuthService
final socialAuthServiceProvider = Provider<SocialAuthService>((ref) {
  return SocialAuthService();
});

/// Enum for supported social providers
enum SocialAuthProvider { google, facebook, apple }

/// Extension to get provider ID strings
extension SocialAuthProviderExtension on SocialAuthProvider {
  String get providerId {
    switch (this) {
      case SocialAuthProvider.google:
        return 'google.com';
      case SocialAuthProvider.facebook:
        return 'facebook.com';
      case SocialAuthProvider.apple:
        return 'apple.com';
    }
  }

  String get displayName {
    switch (this) {
      case SocialAuthProvider.google:
        return 'Google';
      case SocialAuthProvider.facebook:
        return 'Facebook';
      case SocialAuthProvider.apple:
        return 'Apple';
    }
  }
}
