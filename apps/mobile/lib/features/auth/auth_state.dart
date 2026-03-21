import 'package:firebase_auth/firebase_auth.dart';

/// Represents the authentication state of the application
sealed class AuthState {
  const AuthState();
}

/// User is authenticated
class Authenticated extends AuthState {
  final User user;

  const Authenticated(this.user);

  /// User's display name or email as fallback
  String get displayName => user.displayName ?? user.email ?? 'User';

  /// User's email
  String? get email => user.email;

  /// User's photo URL
  String? get photoUrl => user.photoURL;

  /// User's unique ID
  String get uid => user.uid;

  /// Whether email is verified
  bool get isEmailVerified => user.emailVerified;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    // UID equality keeps auth-state comparisons stable across token/profile
    // refreshes for the same signed-in account.
    return other is Authenticated && other.user.uid == user.uid;
  }

  @override
  int get hashCode => user.uid.hashCode;
}

/// User is not authenticated
class Unauthenticated extends AuthState {
  const Unauthenticated();
}

/// Authentication state is being determined
class AuthLoading extends AuthState {
  const AuthLoading();
}

/// Authenticated but still initializing (refreshing token, etc.)
class AuthInitializing extends AuthState {
  final User user;

  const AuthInitializing(this.user);

  /// User's display name or email as fallback
  String get displayName => user.displayName ?? user.email ?? 'User';
}

/// Authentication error occurred
class AuthError extends AuthState {
  final String message;
  final Object? error;

  const AuthError(this.message, [this.error]);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthError && other.message == message;
  }

  @override
  int get hashCode => message.hashCode;
}
