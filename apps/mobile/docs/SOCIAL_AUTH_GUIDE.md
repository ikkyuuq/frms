# Firebase Social Authentication Implementation Guide

## Overview

This document describes the Firebase Social Authentication implementation for the FMS Mobile app, supporting **Google**, **Facebook**, and **X (Twitter)** sign-in methods.

## Architecture

### Components

```
lib/
├── core/
│   └── services/
│       └── social_auth_service.dart    # Social auth logic
├── features/
│   └── auth/
│       ├── auth_repository.dart        # Repository with social methods
│       └── auth_provider.dart          # Notifier with social actions
└── presentation/
    └── screen/
        └── auth/
            ├── login.dart              # Social login UI
            └── register.dart           # Social registration UI
```

### Data Flow

```
User taps social button
    ↓
AuthNotifier.signInWith{Provider}()
    ↓
AuthRepository.signInWith{Provider}()
    ↓
SocialAuthService.signInWith{Provider}()
    ↓
Firebase Authentication
    ↓
AuthRepository._syncUserWithBackend()
    ↓
Backend API (creates/updates user)
    ↓
Auth state updated → UI navigates to home
```

## Supported Providers

### 1. Google Sign-In

**Implementation**: `SocialAuthService.signInWithGoogle()`

**Flow**:
1. Trigger Google Sign-In dialog
2. Get Google account credentials
3. Create Firebase credential
4. Sign in to Firebase
5. Sync with backend

**Configuration Required**:
- Enable Google Sign-In in Firebase Console
- Add SHA-1 fingerprint for Android
- Configure OAuth consent screen

**Usage**:
```dart
// In UI
ref.read(authProvider.notifier).signInWithGoogle();

// Or directly
await ref.read(authRepositoryProvider).signInWithGoogle();
```

### 2. Facebook Sign-In

**Implementation**: `SocialAuthService.signInWithFacebook()`

**Flow**:
1. Trigger Facebook login dialog
2. Get Facebook access token
3. Create Firebase credential
4. Sign in to Firebase
5. Sync with backend

**Configuration Required**:
- Create Facebook app at developers.facebook.com
- Enable Facebook Login product
- Add Firebase OAuth redirect URI to Facebook
- Configure in Firebase Console

**Usage**:
```dart
ref.read(authProvider.notifier).signInWithFacebook();
```

### 3. X (Twitter) Sign-In

**Implementation**: `SocialAuthService.signInWithTwitter()`

**Flow**:
1. Trigger Twitter login
2. Get Twitter auth tokens
3. Create Firebase credential
4. Sign in to Firebase
5. Sync with backend

**Configuration Required**:
- Create Twitter app at developer.twitter.com
- Enable Twitter Login in Firebase Console
- Add API Key and Secret to code (see Security section)

**Usage**:
```dart
ref.read(authProvider.notifier).signInWithTwitter();
```

### 4. Apple Sign-In (Bonus)

**Implementation**: `SocialAuthService.signInWithApple()`

**Note**: Required for iOS apps using other social logins (Apple requirement)

**Usage**:
```dart
ref.read(authProvider.notifier).signInWithApple();
```

## Backend Integration

### User Sync Process

When a user signs in with any provider:

1. **Firebase Authentication** validates credentials
2. **Firebase ID Token** is generated
3. **Backend API** receives ID token via `/api/v1/auth/firebase`
4. **Backend** verifies token and creates/updates user record
5. **FCM Device Token** is registered for push notifications
6. **Local Storage** saves user data and tokens

### API Endpoints

```
POST /api/v1/auth/firebase
Body: { "id_token": "<firebase_id_token>" }
Response: { "success": true, "user_id": "...", "display_name": "..." }

PUT /api/v1/auth/device-token
Body: {
  "token": "<fcm_token>",
  "installation_id": "<device_installation_id>",
  "platform": "android",
  "app_version": "1.0.0"
}
Response: { "success": true }
```

## Configuration

### Firebase Console Setup

#### Google Sign-In
1. Go to Firebase Console → Authentication → Sign-in method
2. Enable **Google** provider
3. Add support email
4. For Android: Add SHA-1 fingerprint in Project Settings

#### Facebook Sign-In
1. Create app at https://developers.facebook.com
2. Add Facebook Login product
3. Get App ID and App Secret
4. In Firebase Console, enable Facebook provider
5. Enter App ID and Secret
6. Copy OAuth redirect URI from Firebase
7. Add redirect URI to Facebook Valid OAuth Redirect URIs

#### X (Twitter) Sign-In
1. Create app at https://developer.twitter.com
2. Enable Sign in with Twitter
3. Get API Key and API Secret Key
4. In Firebase Console, enable Twitter provider
5. Enter API Key and Secret
6. Update `SocialAuthService` with your keys:

```dart
final twitterLogin = TwitterLogin(
  apiKey: 'YOUR_TWITTER_API_KEY',
  apiSecretKey: 'YOUR_TWITTER_API_SECRET',
  redirectURI: 'twittersdk://',
);
```

### Android Configuration

#### Google Sign-In
Add to `android/app/build.gradle`:

```gradle
defaultConfig {
    // ...
    minSdkVersion 21
}
```

Add SHA-1 to Firebase:
```bash
cd android
./gradlew signingReport
# Copy SHA-1 from debug or release key
```

#### Facebook Sign-In
Add to `android/app/src/main/res/values/strings.xml`:

```xml
<string name="facebook_app_id">YOUR_APP_ID</string>
<string name="fb_login_protocol_scheme">fbYOUR_APP_ID</string>
```

Add to `android/app/src/main/AndroidManifest.xml`:

```xml
<activity android:name="com.facebook.FacebookActivity"
    android:configChanges="keyboard|keyboardHidden|screenLayout|screenSize|orientation"
    android:label="@string/app_name" />

<activity
    android:name="com.facebook.CustomTabActivity"
    android:exported="true">
    <intent-filter>
        <action android:name="android.intent.action.VIEW" />
        <category android:name="android.intent.category.DEFAULT" />
        <category android:name="android.intent.category.BROWSABLE" />
        <data android:scheme="@string/fb_login_protocol_scheme" />
    </intent-filter>
</activity>
```

#### X (Twitter) Sign-In
Add to `android/app/src/main/AndroidManifest.xml`:

```xml
<activity android:name="com.maru.twitter_login.TwitterLoginActivity" />
```

### iOS Configuration

#### Google Sign-In
Add to `ios/Runner/Info.plist`:

```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleTypeRole</key>
        <string>Editor</string>
        <key>CFBundleURLSchemes</key>
        <array>
            <string>com.googleusercontent.apps.YOUR_CLIENT_ID</string>
        </array>
    </dict>
</array>
```

#### Facebook Sign-In
Add to `ios/Runner/Info.plist`:

```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleURLSchemes</key>
        <array>
            <string>fbYOUR_APP_ID</string>
        </array>
    </dict>
</array>
<key>FacebookAppID</key>
<string>YOUR_APP_ID</string>
<key>FacebookDisplayName</key>
<string>YOUR_APP_NAME</string>
```

## Security Considerations

### Storing API Keys

**Never commit API keys to version control!**

Options:
1. **Environment Variables** (Recommended):
   ```dart
   final apiKey = const String.fromEnvironment('TWITTER_API_KEY');
   ```

2. **Dart Define**:
   ```bash
   flutter run --dart-define=TWITTER_API_KEY=your_key
   ```

3. **Backend Configuration**:
   Store keys on backend and fetch via authenticated endpoint

### Account Linking

When a user signs in with a different provider but same email:

```dart
// Check if account exists with different credential
try {
  await authNotifier.signInWithGoogle();
} on FirebaseAuthException catch (e) {
  if (e.code == 'account-exists-with-different-credential') {
    // Prompt user to sign in with existing method
    // Then link the new credential
    await authNotifier.linkSocialAccount('google');
  }
}
```

## Usage Examples

### Login Screen

```dart
class Login extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    
    return Scaffold(
      body: Column(
        children: [
          // Social login buttons
          SocialLoginIconButton(
            provider: SocialProvider.google,
            onPressed: () => _signInWithGoogle(ref, context),
            isLoading: authState is AuthLoading,
          ),
          SocialLoginIconButton(
            provider: SocialProvider.facebook,
            onPressed: () => _signInWithFacebook(ref, context),
            isLoading: authState is AuthLoading,
          ),
          SocialLoginIconButton(
            provider: SocialProvider.x,
            onPressed: () => _signInWithTwitter(ref, context),
            isLoading: authState is AuthLoading,
          ),
        ],
      ),
    );
  }
  
  Future<void> _signInWithGoogle(WidgetRef ref, BuildContext context) async {
    await ref.read(authProvider.notifier).signInWithGoogle();
    
    final state = ref.read(authProvider);
    if (state is Authenticated) {
      context.go(AppRoutes.home);
    } else if (state is AuthError) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.message)),
      );
    }
  }
}
```

### Checking Linked Providers

```dart
final authNotifier = ref.read(authProvider.notifier);

// Get list of linked providers
final providers = authNotifier.getLinkedProviders();
print('Linked providers: $providers');
// Output: ['google.com', 'facebook.com']

// Check if specific provider is linked
final hasGoogle = authNotifier.hasProviderLinked('google.com');
```

### Linking Additional Providers

```dart
// User is already signed in with Google
// Now they want to link Facebook

final authNotifier = ref.read(authProvider.notifier);

try {
  await authNotifier.linkSocialAccount('facebook');
  print('Facebook account linked successfully');
} catch (e) {
  print('Failed to link account: $e');
}
```

### Unlinking Providers

```dart
final authNotifier = ref.read(authProvider.notifier);

// Unlink Facebook
await authNotifier.unlinkSocialAccount('facebook.com');
```

## Error Handling

### Common Errors

| Error Code | Description | Solution |
|------------|-------------|----------|
| `account-exists-with-different-credential` | Email exists with different provider | Sign in with existing provider, then link new one |
| `invalid-credential` | Token expired or invalid | Retry sign in |
| `operation-not-allowed` | Provider not enabled in Firebase | Enable in Firebase Console |
| `user-disabled` | Account disabled | Contact support |
| `network-request-failed` | No internet connection | Check connection and retry |

### Error Handling Pattern

```dart
try {
  await ref.read(authProvider.notifier).signInWithGoogle();
} on FirebaseAuthException catch (e) {
  switch (e.code) {
    case 'account-exists-with-different-credential':
      // Show dialog to sign in with existing method
      break;
    case 'network-request-failed':
      // Show network error
      break;
    default:
      // Show generic error
  }
} catch (e) {
  // Handle other errors
}
```

## Testing

### Unit Tests

```dart
group('SocialAuthService', () {
  test('signInWithGoogle returns UserCredential on success', () async {
    // Mock GoogleSignIn and FirebaseAuth
    // Test successful flow
  });
  
  test('signInWithGoogle throws on cancellation', () async {
    // Mock user cancellation
    // Verify exception is thrown
  });
});
```

### Integration Tests

```dart
testWidgets('Google sign in flow', (tester) async {
  await tester.pumpWidget(ProviderScope(child: App()));
  
  // Tap Google button
  await tester.tap(find.byType(SocialLoginIconButton).first);
  await tester.pumpAndSettle();
  
  // Verify navigation to home
  expect(find.text('Home'), findsOneWidget);
});
```

## Troubleshooting

### Build Issues

**Issue**: `Namespace not specified` (AGP 8.x)
**Solution**: Add namespace to `android/build.gradle`:
```gradle
android {
    namespace 'com.example.app'
}
```

**Issue**: `TwitterLoginStatus` not found
**Solution**: Use correct enum values:
```dart
// Wrong
TwitterLoginStatus.cancelled

// Correct  
TwitterLoginStatus.cancelledByUser
```

### Runtime Issues

**Issue**: Sign in fails silently
**Check**:
1. Verify provider is enabled in Firebase Console
2. Check SHA-1 fingerprint is added (Android)
3. Verify API keys are correct
4. Check package name matches Firebase config

**Issue**: Backend sync fails
**Check**:
1. Backend API is running
2. Firebase ID token is valid
3. Network connectivity
4. Backend logs for errors

## Dependencies

```yaml
dependencies:
  # Firebase
  firebase_auth: ^6.1.4
  firebase_core: ^4.3.0
  
  # Social Auth
  google_sign_in: ^6.3.0
  flutter_facebook_auth: ^7.1.1
  twitter_login: ^4.4.2
  sign_in_with_apple: ^6.1.4
  
  # Crypto (for Apple nonce)
  crypto: ^3.0.6
```

## Next Steps

1. **Configure Providers**: Set up each provider in Firebase Console
2. **Add API Keys**: Update `SocialAuthService` with your Twitter keys
3. **Platform Config**: Add required configurations for Android/iOS
4. **Test Flows**: Test each provider on both platforms
5. **Backend Setup**: Ensure backend can handle social auth users
6. **Error Handling**: Add user-friendly error messages
7. **Analytics**: Track sign-in success/failure rates

## References

- [Firebase Auth Documentation](https://firebase.google.com/docs/auth)
- [Google Sign-In Setup](https://firebase.google.com/docs/auth/android/google-signin)
- [Facebook Login Setup](https://firebase.google.com/docs/auth/android/facebook-login)
- [Twitter Login Setup](https://firebase.google.com/docs/auth/android/twitter-login)
- [Apple Sign-In Setup](https://firebase.google.com/docs/auth/android/apple)

---

**Last Updated**: January 2026  
**Version**: 1.0.0
