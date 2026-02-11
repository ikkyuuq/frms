import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth.dart';
import '../../features/user_settings/user_settings.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _displayNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _displayNameFocusNode = FocusNode();
  final _emailFocusNode = FocusNode();
  Timer? _displayNameDebounce;
  Timer? _emailDebounce;
  bool _isEditingDisplayName = false;
  bool _isEditingEmail = false;

  @override
  void initState() {
    super.initState();
    _displayNameFocusNode.addListener(_onDisplayNameFocusChange);
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _displayNameFocusNode.removeListener(_onDisplayNameFocusChange);
    _displayNameFocusNode.dispose();
    _displayNameDebounce?.cancel();
    super.dispose();
  }

  void _onDisplayNameFocusChange() {
    if (!_displayNameFocusNode.hasFocus && _isEditingDisplayName) {
      _saveDisplayName();
      setState(() => _isEditingDisplayName = false);
    }
  }

  void _saveDisplayName() {
    final newName = _displayNameController.text.trim();
    if (newName.isNotEmpty) {
      ref.read(userSettingsProvider.notifier).updateDisplayName(newName);
    }
  }

  void _saveEmail() {
    final newEmail = _emailController.text.trim();
    if (newEmail.isNotEmpty) {
      // Email is managed via Firebase Auth, not user settings API
      ref.read(authRepositoryProvider).updateEmail(newEmail);
    }
  }

  void _onDisplayNameChanged(String value) {
    _displayNameDebounce?.cancel();
    _displayNameDebounce = Timer(const Duration(milliseconds: 800), () {
      _saveDisplayName();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = colorScheme.brightness == Brightness.dark;

    final authState = ref.watch(authProvider);
    final user = authState is Authenticated ? authState.user : null;
    final settingsAsync = ref.watch(userSettingsProvider);

    // Initialize display name controller when settings load
    ref.listen(userSettingsProvider, (previous, next) {
      if (next.hasValue && !_isEditingDisplayName) {
        final displayName = next.value!.displayName.isNotEmpty
            ? next.value!.displayName
            : user?.displayName ?? '';
        if (_displayNameController.text != displayName) {
          _displayNameController.text = displayName;
        }
      }
    });

    return Scaffold(
      body: SafeArea(
        child: settingsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, size: 48, color: colorScheme.error),
                const SizedBox(height: 16),
                Text(
                  'Failed to load settings',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () =>
                      ref.read(userSettingsProvider.notifier).refresh(),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (settings) => CustomScrollView(
            slivers: [
              // App Bar
              SliverAppBar(
                expandedHeight: 200,
                pinned: true,
                flexibleSpace: FlexibleSpaceBar(
                  background: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          colorScheme.primary,
                          colorScheme.primary.withValues(alpha: 0.7),
                        ],
                      ),
                    ),
                    child: SafeArea(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 20),
                          // Avatar
                          _buildAvatar(user, colorScheme, isDark),
                          const SizedBox(height: 12),
                          // Verification badge
                          if (user != null)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  user.emailVerified
                                      ? Icons.verified_rounded
                                      : Icons.warning_rounded,
                                  size: 16,
                                  color: user.emailVerified
                                      ? Colors.greenAccent
                                      : Colors.orangeAccent,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  user.emailVerified
                                      ? 'Verified'
                                      : 'Unverified',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: user.emailVerified
                                        ? Colors.greenAccent
                                        : Colors.orangeAccent,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Settings Content
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Profile Section
                    _buildSectionHeader(theme, 'Profile'),
                    const SizedBox(height: 8),
                    _buildSettingsCard(
                      context,
                      isDark,
                      colorScheme,
                      children: [
                        // Display Name
                        _buildDisplayNameField(
                          theme,
                          colorScheme,
                          isDark,
                          settings,
                          user,
                        ),
                        _buildDivider(colorScheme),
                        // Email
                        _buildEmailField(
                          theme,
                          colorScheme,
                          isDark,
                          settings,
                          user,
                        ),
                        _buildDivider(colorScheme),
                        // Phone
                        _buildInfoTile(
                          theme,
                          colorScheme,
                          icon: Icons.phone_outlined,
                          label: 'Phone',
                          value: user?.phoneNumber ?? 'Not set',
                          onTap: () {
                            // TODO: Add phone number
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Add phone number coming soon'),
                              ),
                            );
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Notifications Section
                    _buildSectionHeader(theme, 'Notifications'),
                    const SizedBox(height: 8),
                    _buildSettingsCard(
                      context,
                      isDark,
                      colorScheme,
                      children: [
                        _buildNotificationToggle(
                          theme,
                          colorScheme,
                          icon: Icons.notifications_outlined,
                          label: 'Push Notifications',
                          subtitle: 'Receive alerts on your device',
                          value: settings.notifications.pushEnabled,
                          onChanged: (value) {
                            ref
                                .read(userSettingsProvider.notifier)
                                .togglePushNotification(value);
                          },
                        ),
                        _buildDivider(colorScheme),
                        _buildNotificationToggle(
                          theme,
                          colorScheme,
                          icon: Icons.email_outlined,
                          label: 'Email Notifications',
                          subtitle: 'Receive updates via email',
                          value: settings.notifications.emailEnabled,
                          onChanged: (value) {
                            ref
                                .read(userSettingsProvider.notifier)
                                .toggleEmailNotification(value);
                          },
                        ),
                        _buildDivider(colorScheme),
                        _buildNotificationToggle(
                          theme,
                          colorScheme,
                          icon: Icons.sms_outlined,
                          label: 'SMS Notifications',
                          subtitle: 'Receive alerts via text message',
                          value: settings.notifications.smsEnabled,
                          onChanged: (value) {
                            ref
                                .read(userSettingsProvider.notifier)
                                .toggleSmsNotification(value);
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Location Section
                    _buildSectionHeader(theme, 'Location Alerts'),
                    const SizedBox(height: 8),
                    _buildSettingsCard(
                      context,
                      isDark,
                      colorScheme,
                      children: [
                        _buildRadiusSlider(
                          theme,
                          colorScheme,
                          isDark,
                          settings,
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Account Section
                    _buildSectionHeader(theme, 'Account'),
                    const SizedBox(height: 8),
                    _buildSettingsCard(
                      context,
                      isDark,
                      colorScheme,
                      children: [
                        _buildActionTile(
                          theme,
                          colorScheme,
                          icon: Icons.lock_outline,
                          label: 'Change Password',
                          onTap: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Change password coming soon'),
                              ),
                            );
                          },
                        ),
                        _buildDivider(colorScheme),
                        _buildActionTile(
                          theme,
                          colorScheme,
                          icon: Icons.logout_rounded,
                          label: 'Sign Out',
                          isDestructive: false,
                          onTap: () => _showSignOutDialog(context),
                        ),
                        _buildDivider(colorScheme),
                        _buildActionTile(
                          theme,
                          colorScheme,
                          icon: Icons.delete_outline,
                          label: 'Delete Account',
                          isDestructive: true,
                          onTap: () => _showDeleteAccountDialog(context),
                        ),
                      ],
                    ),

                    // Bottom padding for navigation bar
                    const SizedBox(height: 100),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(User? user, ColorScheme colorScheme, bool isDark) {
    final photoUrl = user?.photoURL;
    final displayName = user?.displayName ?? user?.email ?? 'U';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';

    return Container(
      width: 80,
      height: 80,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colorScheme.onPrimary.withValues(alpha: 0.2),
        border: Border.all(
          color: colorScheme.onPrimary.withValues(alpha: 0.3),
          width: 3,
        ),
      ),
      child: ClipOval(
        child: photoUrl != null
            ? Image.network(
                photoUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onPrimary,
                    ),
                  ),
                ),
              )
            : Center(
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onPrimary,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildSectionHeader(ThemeData theme, String title) {
    return Text(
      title,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildSettingsCard(
    BuildContext context,
    bool isDark,
    ColorScheme colorScheme, {
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildDivider(ColorScheme colorScheme) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 56,
      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
    );
  }

  Widget _buildDisplayNameField(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
    UserSettingsState settings,
    User? user,
  ) {
    // Initialize controller if empty
    if (_displayNameController.text.isEmpty && !_isEditingDisplayName) {
      _displayNameController.text = settings.displayName.isNotEmpty
          ? settings.displayName
          : (user?.displayName ?? '');
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.person_outline,
              color: colorScheme.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Display Name',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                TextField(
                  controller: _displayNameController,
                  focusNode: _displayNameFocusNode,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Enter your name',
                  ),
                  onTap: () => setState(() => _isEditingDisplayName = true),
                  onChanged: _onDisplayNameChanged,
                  onSubmitted: (_) => _saveDisplayName(),
                ),
              ],
            ),
          ),
          Icon(
            Icons.edit_outlined,
            size: 20,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
          ),
        ],
      ),
    );
  }

  Widget _buildEmailField(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
    UserSettingsState settings,
    User? user,
  ) {
    // Initialize controller if empty
    if (_emailController.text.isEmpty && !_isEditingEmail) {
      _emailController.text = settings.email.isNotEmpty
          ? settings.email
          : (user?.email ?? '');
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.person_outline,
              color: colorScheme.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Email',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                TextField(
                  controller: _emailController,
                  focusNode: _emailFocusNode,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Enter your email',
                  ),
                  onTap: () => setState(() => _isEditingEmail = true),
                  onChanged: _onDisplayNameChanged,
                  onSubmitted: (_) => _saveEmail(),
                ),
              ],
            ),
          ),
          Icon(
            Icons.edit_outlined,
            size: 20,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoTile(
    ThemeData theme,
    ColorScheme colorScheme, {
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: colorScheme.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationToggle(
    ThemeData theme,
    ColorScheme colorScheme, {
    required IconData icon,
    required String label,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: colorScheme.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            activeThumbColor: colorScheme.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildRadiusSlider(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
    UserSettingsState settings,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.radar_rounded,
                  color: colorScheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notification Radius',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      'Get alerts within this distance',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${settings.notifyRadius.round()} km',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                '${UserSettingsState.minNotifyRadius.round()}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              Expanded(
                child: Slider(
                  value: settings.notifyRadius,
                  min: UserSettingsState.minNotifyRadius,
                  max: UserSettingsState.maxNotifyRadius,
                  divisions: 99,
                  onChanged: (value) {
                    ref
                        .read(userSettingsProvider.notifier)
                        .updateNotifyRadius(value);
                  },
                ),
              ),
              Text(
                '${UserSettingsState.maxNotifyRadius.round()}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile(
    ThemeData theme,
    ColorScheme colorScheme, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final color = isDestructive ? colorScheme.error : colorScheme.onSurface;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (isDestructive ? colorScheme.error : colorScheme.primary)
                    .withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                color: isDestructive ? colorScheme.error : colorScheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: color.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }

  void _showSignOutDialog(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ref.read(authProvider.notifier).signOut();
              ref.read(userSettingsProvider.notifier).clearSettings();
            },
            style: FilledButton.styleFrom(backgroundColor: colorScheme.primary),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountDialog(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Account'),
        content: const Text(
          'Are you sure you want to delete your account? This action cannot be undone and all your data will be permanently removed.',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              // TODO: Implement account deletion
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Account deletion coming soon')),
              );
            },
            style: FilledButton.styleFrom(backgroundColor: colorScheme.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
