/// Login screen supporting email/password and phone authentication methods.
///
/// Provides tab switching between email and phone login, social auth buttons
/// (Google, Facebook), forgot password flow, and navigation to registration.
/// Uses Firebase Auth via [authRepositoryProvider] for all authentication.
library;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/router.dart';
import '../../../features/auth/auth.dart';
import 'auth_components.dart';

/// Available login method types.
enum LoginMethod { email, phone }

/// Login screen with email/password, phone, and social authentication options.
class Login extends ConsumerStatefulWidget {
  const Login({super.key});

  @override
  ConsumerState<Login> createState() => _LoginState();
}

/// State for [Login] managing form state, loading indicators, and auth flows.
class _LoginState extends ConsumerState<Login> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _isPasswordVisible = false;

  /// Whether an email/phone login request is in progress.
  bool _isLoading = false;

  /// Name of the social provider currently authenticating (for per-button loading).
  String? _loadingProvider;

  /// Currently selected login method (email or phone).
  LoginMethod _loginMethod = LoginMethod.email;

  /// Country code prefix for phone login (defaults to '+66').
  String _countryCode = '+66';

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  /// Authenticates with email and password via [AuthRepository].
  Future<void> _signInWithEmail() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      final authRepo = ref.read(authRepositoryProvider);
      await authRepo.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (mounted) context.go(AppRoutes.home);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Login failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Initiates phone number verification and navigates to OTP screen on code sent.
  Future<void> _signInWithPhone() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      final authRepo = ref.read(authRepositoryProvider);
      final phoneNumber = '$_countryCode${_phoneController.text.trim()}';
      await authRepo.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (credential) async {
          await authRepo.signInWithPhoneCredential(credential);
          if (mounted) context.go(AppRoutes.home);
        },
        verificationFailed: (e) {
          if (mounted) {
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Verification failed: ${e.message}')),
            );
          }
        },
        codeSent: (verificationId, _) {
          if (mounted) {
            setState(() => _isLoading = false);
            context.go(
              AppRoutes.verification,
              extra: {
                'verificationId': verificationId,
                'phoneNumber': phoneNumber,
                'method': 'phone',
              },
            );
          }
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Login failed: $e')));
        setState(() => _isLoading = false);
      }
    }
  }

  /// Authenticates with a social [provider] (Google or Facebook).
  Future<void> _signInWithProvider(SocialProvider provider) async {
    setState(() {
      _isLoading = true;
      _loadingProvider = provider.name;
    });
    try {
      final authNotifier = ref.read(authProvider.notifier);
      final authRepo = ref.read(authRepositoryProvider);
      switch (provider) {
        case SocialProvider.google:
          await authNotifier.signInWithGoogle();
        case SocialProvider.facebook:
          await authNotifier.signInWithFacebook();
      }
      final currentUser = authRepo.currentUser;
      if (currentUser != null && mounted) {
        context.go(AppRoutes.home);
        return;
      }
      final authState = ref.read(authProvider);
      if (authState is AuthError && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(authState.message),
            backgroundColor: AppColors.alert,
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        String message = 'Authentication failed';
        switch (e.code) {
          case 'account-exists-with-different-credential':
            message =
                'An account already exists with this email using a different sign-in method.';
          case 'invalid-credential':
            message = 'The authentication credential is invalid or expired.';
          case 'operation-not-allowed':
            message = 'This sign-in provider is not enabled.';
          case 'user-disabled':
            message = 'This account has been disabled.';
          default:
            message = e.message ?? 'Authentication failed';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: AppColors.alert),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${provider.name} sign in failed: $e'),
            backgroundColor: AppColors.alert,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadingProvider = null;
        });
      }
    }
  }

  /// Shows a modal bottom sheet for selecting the phone country code.
  void _showCountryCodePicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.textTertiary.withOpacity(0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Select Country Code',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ...[
              ('+1', 'United States'),
              ('+44', 'United Kingdom'),
              ('+91', 'India'),
              ('+86', 'China'),
              ('+81', 'Japan'),
              ('+66', 'Thailand'),
              ('+60', 'Malaysia'),
            ].map(
              (code) => ListTile(
                title: Text(code.$2),
                trailing: Text(
                  code.$1,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                onTap: () {
                  setState(() => _countryCode = code.$1);
                  Navigator.pop(context);
                },
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authState = ref.watch(authProvider);
    final errorMessage = authState is AuthError ? authState.message : null;

    return Scaffold(
      backgroundColor: context.surfaceColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                const AuthLogo(),
                const SizedBox(height: 24),
                const AuthHeader(
                  title: 'Welcome back',
                  subtitle: 'Sign in to keep your command center live',
                ),
                const SizedBox(height: 32),

                // Form Card
                AuthFormCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Social buttons
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SocialLoginIconButton(
                            provider: SocialProvider.google,
                            onPressed: () =>
                                _signInWithProvider(SocialProvider.google),
                            isLoading: _loadingProvider == 'google',
                          ),
                          const SizedBox(width: 16),
                          SocialLoginIconButton(
                            provider: SocialProvider.facebook,
                            onPressed: () =>
                                _signInWithProvider(SocialProvider.facebook),
                            isLoading: _loadingProvider == 'facebook',
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const OrDivider(text: 'or continue with'),
                      const SizedBox(height: 20),

                      // Method tabs
                      AuthMethodTabs(
                        selectedIndex: _loginMethod == LoginMethod.email
                            ? 0
                            : 1,
                        onTabChanged: (i) => setState(() {
                          _loginMethod = i == 0
                              ? LoginMethod.email
                              : LoginMethod.phone;
                        }),
                        tabs: const ['Email', 'Phone'],
                      ),
                      const SizedBox(height: 20),

                      // Error
                      if (errorMessage != null) ...[
                        AuthErrorMessage(message: errorMessage),
                        const SizedBox(height: 16),
                      ],

                      // Form fields
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: _loginMethod == LoginMethod.email
                            ? _EmailForm(
                                emailController: _emailController,
                                passwordController: _passwordController,
                                isPasswordVisible: _isPasswordVisible,
                                onTogglePassword: () => setState(
                                  () =>
                                      _isPasswordVisible = !_isPasswordVisible,
                                ),
                                onSubmit: _signInWithEmail,
                                onForgotPassword: _forgotPassword,
                              )
                            : _PhoneForm(
                                phoneController: _phoneController,
                                countryCode: _countryCode,
                                onCountryCodeTap: _showCountryCodePicker,
                                onSubmit: _signInWithPhone,
                              ),
                      ),
                      const SizedBox(height: 24),

                      // Sign In button
                      AuthPrimaryButton(
                        label: 'Sign In',
                        onPressed: _loginMethod == LoginMethod.email
                            ? _signInWithEmail
                            : _signInWithPhone,
                        isLoading: _isLoading && _loadingProvider == null,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Sign up link
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      "Don't have an account?",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: context.textTertiary,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go(AppRoutes.register),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        'Sign Up',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Sends a password reset email for the currently entered email address.
  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your email first')),
      );
      return;
    }
    try {
      await ref
          .read(authRepositoryProvider)
          .sendPasswordResetEmail(email: email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password reset email sent!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }
}

// =============================================================================
// Email Form
// =============================================================================

/// Email and password input form with validation and forgot password link.
class _EmailForm extends StatelessWidget {
  const _EmailForm({
    required this.emailController,
    required this.passwordController,
    required this.isPasswordVisible,
    required this.onTogglePassword,
    required this.onSubmit,
    required this.onForgotPassword,
  });

  final TextEditingController emailController;
  final TextEditingController passwordController;
  final bool isPasswordVisible;
  final VoidCallback onTogglePassword;
  final VoidCallback onSubmit;
  final VoidCallback onForgotPassword;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('email_form'),
      children: [
        AuthTextField(
          controller: emailController,
          label: 'Email',
          hint: 'Enter your email',
          prefixIcon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          validator: (value) {
            if (value == null || value.isEmpty)
              return 'Please enter your email';
            final email = value.trim();
            if (!RegExp(
              r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$",
            ).hasMatch(email)) {
              return 'Please enter a valid email';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        AuthTextField(
          controller: passwordController,
          label: 'Password',
          hint: 'Enter your password',
          prefixIcon: Icons.lock_outlined,
          obscureText: !isPasswordVisible,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          onFieldSubmitted: (_) => onSubmit(),
          suffixIcon: IconButton(
            icon: Icon(
              isPasswordVisible
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 22,
            ),
            onPressed: onTogglePassword,
          ),
          validator: (value) {
            if (value == null || value.isEmpty)
              return 'Please enter your password';
            if (value.length < 6)
              return 'Password must be at least 6 characters';
            return null;
          },
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: onForgotPassword,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            child: Text(
              'Forgot Password?',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// Phone Form
// =============================================================================

/// Phone number input form with country code and SMS verification info card.
class _PhoneForm extends StatelessWidget {
  const _PhoneForm({
    required this.phoneController,
    required this.countryCode,
    required this.onCountryCodeTap,
    required this.onSubmit,
  });

  final TextEditingController phoneController;
  final String countryCode;
  final VoidCallback onCountryCodeTap;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('phone_form'),
      children: [
        PhoneInputField(
          controller: phoneController,
          countryCode: countryCode,
          onCountryCodeTap: onCountryCodeTap,
          onFieldSubmitted: (_) => onSubmit(),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter your phone number';
            }
            final digitsOnly = value.replaceAll(RegExp(r'[^\d]'), '');
            if (digitsOnly.length < 9) {
              return 'Please enter a valid phone number';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        const AuthInfoCard(
          icon: Icons.info_outline_rounded,
          text: "We'll send you a verification code via SMS",
        ),
      ],
    );
  }
}
