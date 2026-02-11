import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/router.dart';
import '../../../features/auth/auth.dart';
import 'auth_components.dart';

/// Login method type
enum LoginMethod { email, phone }

class Login extends ConsumerStatefulWidget {
  const Login({super.key});

  @override
  ConsumerState<Login> createState() => _LoginState();
}

class _LoginState extends ConsumerState<Login>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isLoading = false;
  String? _loadingProvider;
  LoginMethod _loginMethod = LoginMethod.email;
  String _countryCode = '+66';

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _signInWithEmail() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final authRepo = ref.read(authRepositoryProvider);

      // Sign in with Firebase
      await authRepo.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      // User is authenticated, navigate to home
      if (mounted) {
        context.go(AppRoutes.home);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Login failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signInWithPhone() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final authRepo = ref.read(authRepositoryProvider);
      final phoneNumber = '$_countryCode${_phoneController.text.trim()}';

      // Start phone verification with Firebase
      await authRepo.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        verificationCompleted: (credential) async {
          // Auto-verification on some devices
          await authRepo.signInWithPhoneCredential(credential);
          if (mounted) {
            context.go(AppRoutes.home);
          }
        },
        verificationFailed: (e) {
          if (mounted) {
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Verification failed: ${e.message}')),
            );
          }
        },
        codeSent: (verificationId, resendToken) {
          if (mounted) {
            setState(() => _isLoading = false);
            // Navigate to OTP input screen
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
        codeAutoRetrievalTimeout: (verificationId) {
          // Auto-retrieval timed out
        },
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
          break;
        case SocialProvider.facebook:
          await authNotifier.signInWithFacebook();
          break;
      }

      // Check if user is actually signed in by checking Firebase directly
      // The provider state updates asynchronously via stream, so we check the source
      final currentUser = authRepo.currentUser;
      if (currentUser != null && mounted) {
        // User is authenticated, navigate to home
        debugPrint('Login: Social sign-in successful, navigating to home');
        context.go(AppRoutes.home);
        return;
      }

      // If we get here, check the provider state for any errors
      final authState = ref.read(authProvider);
      if (authState is AuthError && mounted) {
        // Show error message
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(authState.message),
            backgroundColor: Theme.of(context).colorScheme.error,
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
            break;
          case 'invalid-credential':
            message = 'The authentication credential is invalid or expired.';
            break;
          case 'operation-not-allowed':
            message =
                'This sign-in provider is not enabled. Please contact support.';
            break;
          case 'user-disabled':
            message = 'This account has been disabled.';
            break;
          default:
            message = e.message ?? 'Authentication failed';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${provider.name} sign in failed: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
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

  void _showCountryCodePicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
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
    final colorScheme = theme.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;

    // Watch auth state for errors
    final authState = ref.watch(authProvider);
    final errorMessage = authState is AuthError ? authState.message : null;

    return Scaffold(
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0xFF0B0D10), Color(0xFF101A20)]
                    : const [Color(0xFFF5F8FF), Color(0xFFEFF7F3)],
              ),
            ),
          ),
          Positioned(
            top: -80,
            right: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: isDark
                      ? [const Color(0xFF1B3C4A), const Color(0x001B3C4A)]
                      : [const Color(0xFFB7F0E9), const Color(0x00B7F0E9)],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -120,
            left: -80,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: isDark
                      ? [const Color(0xFF1C2E5A), const Color(0x001C2E5A)]
                      : [const Color(0xFFBFD6FF), const Color(0x00BFD6FF)],
                ),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: isDark
                                  ? [
                                      const Color(0xFF1E2B38),
                                      const Color(0xFF1B4B59),
                                    ]
                                  : [
                                      const Color(0xFFB9F1E5),
                                      const Color(0xFF8DD7F7),
                                    ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.water_drop_outlined,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F4C5C),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const AuthHeader(
                      title: 'Welcome back',
                      subtitle: 'Sign in to keep your command center live',
                    ),
                    const SizedBox(height: 28),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : Colors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : Colors.white.withValues(alpha: 0.8),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 30,
                                offset: const Offset(0, 18),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SocialLoginIconButton(
                                    provider: SocialProvider.google,
                                    onPressed: () => _signInWithProvider(
                                      SocialProvider.google,
                                    ),
                                    isLoading: _loadingProvider == 'google',
                                  ),
                                  const SizedBox(width: 16),
                                  SocialLoginIconButton(
                                    provider: SocialProvider.facebook,
                                    onPressed: () => _signInWithProvider(
                                      SocialProvider.facebook,
                                    ),
                                    isLoading: _loadingProvider == 'facebook',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 28),
                              const OrDivider(text: 'or continue with'),
                              const SizedBox(height: 24),
                              AuthMethodTabs(
                                selectedIndex: _loginMethod == LoginMethod.email
                                    ? 0
                                    : 1,
                                onTabChanged: (index) {
                                  setState(() {
                                    _loginMethod = index == 0
                                        ? LoginMethod.email
                                        : LoginMethod.phone;
                                  });
                                },
                                tabs: const ['Email', 'Phone'],
                              ),
                              const SizedBox(height: 20),
                              if (errorMessage != null) ...[
                                AuthErrorMessage(message: errorMessage),
                                const SizedBox(height: 16),
                              ],
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 300),
                                child: _loginMethod == LoginMethod.email
                                    ? _buildEmailForm(
                                        theme,
                                        colorScheme,
                                        isDark,
                                      )
                                    : _buildPhoneForm(
                                        theme,
                                        colorScheme,
                                        isDark,
                                      ),
                              ),
                              const SizedBox(height: 28),
                              AuthPrimaryButton(
                                label: 'Sign In',
                                onPressed: _loginMethod == LoginMethod.email
                                    ? _signInWithEmail
                                    : _signInWithPhone,
                                isLoading:
                                    _isLoading && _loadingProvider == null,
                              ),
                              const SizedBox(height: 20),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    "Don't have an account?",
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        context.go(AppRoutes.register),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    child: Text(
                                      'Sign Up',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: colorScheme.primary,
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
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmailForm(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Column(
      key: const ValueKey('email_form'),
      children: [
        // Email field
        AuthTextField(
          controller: _emailController,
          label: 'Email',
          hint: 'Enter your email',
          prefixIcon: Icons.email_outlined,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter your email';
            }
            if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
              return 'Please enter a valid email';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),

        // Password field
        AuthTextField(
          controller: _passwordController,
          label: 'Password',
          hint: 'Enter your password',
          prefixIcon: Icons.lock_outlined,
          obscureText: !_isPasswordVisible,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          onFieldSubmitted: (_) => _signInWithEmail(),
          suffixIcon: IconButton(
            icon: Icon(
              _isPasswordVisible
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 22,
            ),
            onPressed: () {
              setState(() {
                _isPasswordVisible = !_isPasswordVisible;
              });
            },
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter your password';
            }
            if (value.length < 6) {
              return 'Password must be at least 6 characters';
            }
            return null;
          },
        ),
        const SizedBox(height: 8),

        // Forgot password link
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () async {
              final email = _emailController.text.trim();
              if (email.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter your email first'),
                  ),
                );
                return;
              }

              try {
                final authRepo = ref.read(authRepositoryProvider);
                await authRepo.sendPasswordResetEmail(email: email);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Password reset email sent!'),
                      backgroundColor: Colors.green,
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
            },
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
            child: Text(
              'Forgot Password?',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPhoneForm(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Column(
      key: const ValueKey('phone_form'),
      children: [
        // Phone field
        PhoneInputField(
          controller: _phoneController,
          countryCode: _countryCode,
          onCountryCodeTap: _showCountryCodePicker,
          onFieldSubmitted: (_) => _signInWithPhone(),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Please enter your phone number';
            }
            // Basic phone validation
            final digitsOnly = value.replaceAll(RegExp(r'[^\d]'), '');
            if (digitsOnly.length < 9) {
              return 'Please enter a valid phone number';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),

        // Info text
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : colorScheme.primaryContainer.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'We\'ll send you a verification code via SMS',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? colorScheme.onSurface.withValues(alpha: 0.7)
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
