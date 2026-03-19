/// User profile and application settings screen.
///
/// Provides editable fields for display name and email, notification
/// preferences (push and email), location alert radius slider, and
/// account actions (sign out, delete account). Syncs with
/// [userSettingsProvider] and [authProvider] for reactive updates.
library;

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/user_settings/user_settings.dart';

/// Profile and settings screen with editable user fields, notification toggles,
/// alert radius configuration, and account management actions.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

/// State for [ProfileScreen] managing text controllers, debounced saves,
/// and confirmation dialogs for destructive actions.
class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  /// Controller for the display name editable field.
  final _displayNameController = TextEditingController();

  /// Controller for the email editable field.
  final _emailController = TextEditingController();

  final _displayNameFocusNode = FocusNode();
  final _emailFocusNode = FocusNode();

  /// Debounce timer for auto-saving the display name after typing stops.
  Timer? _displayNameDebounce;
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
    _emailController.dispose();
    _displayNameFocusNode.removeListener(_onDisplayNameFocusChange);
    _displayNameFocusNode.dispose();
    _emailFocusNode.dispose();
    _displayNameDebounce?.cancel();
    super.dispose();
  }

  /// Called when display name focus is lost; triggers save and exits edit mode.
  void _onDisplayNameFocusChange() {
    if (!_displayNameFocusNode.hasFocus && _isEditingDisplayName) {
      _saveDisplayName();
      setState(() => _isEditingDisplayName = false);
    }
  }

  /// Persists the current display name via [UserSettingsNotifier].
  void _saveDisplayName() {
    final newName = _displayNameController.text.trim();
    if (newName.isNotEmpty) {
      ref.read(userSettingsProvider.notifier).updateDisplayName(newName);
    }
  }

  /// Persists the current email via [AuthRepository].
  void _saveEmail() {
    final newEmail = _emailController.text.trim();
    if (newEmail.isNotEmpty) {
      ref.read(authRepositoryProvider).updateEmail(newEmail);
    }
  }

  /// Debounced handler for display name text changes (800ms delay).
  void _onDisplayNameChanged(String value) {
    _displayNameDebounce?.cancel();
    _displayNameDebounce = Timer(const Duration(milliseconds: 800), () {
      _saveDisplayName();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState is Authenticated ? authState.user : null;
    final settingsAsync = ref.watch(userSettingsProvider);
    final settingsData = settingsAsync.value;

    ref.listen(userSettingsProvider, (previous, next) {
      if (next.hasValue && !_isEditingDisplayName) {
        final displayName = next.value!.displayName.isNotEmpty
            ? next.value!.displayName
            : user?.displayName ?? '';
        if (_displayNameController.text != displayName) {
          _displayNameController.text = displayName;
        }
      }

      if (next.hasValue && !_isEditingEmail) {
        final email = next.value!.email.isNotEmpty
            ? next.value!.email
            : user?.email ?? '';
        if (_emailController.text != email) {
          _emailController.text = email;
        }
      }
    });

    final canUseEmailNotifications =
        settingsData?.email.isNotEmpty == true &&
        settingsData?.emailVerified == true;
    final emailNotificationSubtitle = settingsData?.email.isEmpty != false
        ? 'Add an email address to enable email alerts'
        : !(settingsData?.emailVerified ?? false)
        ? 'Verify your email address to enable email alerts'
        : 'Receive updates via email';

    return Scaffold(
      backgroundColor: context.surfaceColor,
      body: SafeArea(
        child: settingsAsync.when(
          loading: () =>
              const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          error: (error, _) => _ErrorState(
            onRetry: () => ref.read(userSettingsProvider.notifier).refresh(),
          ),
          data: (settings) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
            children: [
              // Header
              const _ProfileHeader(),
              const SizedBox(height: 24),

              // Avatar Card
              _AvatarCard(user: user),
              const SizedBox(height: 24),

              // Profile Section
              _SectionLabel(title: 'Profile'),
              const SizedBox(height: 10),
              _SettingsCard(
                children: [
                  _EditableField(
                    icon: Icons.person_outline,
                    label: 'Display Name',
                    controller: _displayNameController,
                    focusNode: _displayNameFocusNode,
                    hintText: 'Enter your name',
                    onTap: () => setState(() => _isEditingDisplayName = true),
                    onChanged: _onDisplayNameChanged,
                    onSubmitted: (_) => _saveDisplayName(),
                  ),
                  const _TileDivider(),
                  _EditableField(
                    icon: Icons.email_outlined,
                    label: 'Email',
                    controller: _emailController,
                    focusNode: _emailFocusNode,
                    hintText: 'Enter your email',
                    onTap: () => setState(() => _isEditingEmail = true),
                    onChanged: (_) {},
                    onSubmitted: (_) => _saveEmail(),
                  ),
                  const _TileDivider(),
                  _InfoTile(
                    icon: Icons.phone_outlined,
                    label: 'Phone',
                    value: user?.phoneNumber ?? 'Not set',
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Add phone number coming soon'),
                        ),
                      );
                    },
                  ),
                  const _TileDivider(),
                  _InfoTile(
                    icon: Icons.badge_outlined,
                    label: 'User ID',
                    value: settings.userId.isNotEmpty
                        ? settings.userId
                        : 'Unavailable',
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Notifications Section
              _SectionLabel(title: 'Notifications'),
              const SizedBox(height: 10),
              _SettingsCard(
                children: [
                  _ToggleTile(
                    icon: Icons.notifications_outlined,
                    label: 'Push Notifications',
                    subtitle: 'Receive alerts on your device',
                    value: settings.notifications.pushEnabled,
                    onChanged: (v) => ref
                        .read(userSettingsProvider.notifier)
                        .togglePushNotification(v),
                  ),
                  const _TileDivider(),
                  _ToggleTile(
                    icon: Icons.email_outlined,
                    label: 'Email Notifications',
                    subtitle: emailNotificationSubtitle,
                    value:
                        canUseEmailNotifications &&
                        settings.notifications.emailEnabled,
                    onChanged: canUseEmailNotifications
                        ? (v) => ref
                              .read(userSettingsProvider.notifier)
                              .toggleEmailNotification(v)
                        : null,
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Location Alerts Section
              _SectionLabel(title: 'Location Alerts'),
              const SizedBox(height: 10),
              _SettingsCard(
                children: [_RadiusSlider(settings: settings, ref: ref)],
              ),

              const SizedBox(height: 24),

              // Account Section
              _SectionLabel(title: 'Account'),
              const SizedBox(height: 10),
              _SettingsCard(
                children: [
                  _ActionTile(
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
                  const _TileDivider(),
                  _ActionTile(
                    icon: Icons.logout_rounded,
                    label: 'Sign Out',
                    onTap: () => _showSignOutDialog(context),
                  ),
                  const _TileDivider(),
                  _ActionTile(
                    icon: Icons.delete_outline,
                    label: 'Delete Account',
                    isDestructive: true,
                    onTap: () => _showDeleteAccountDialog(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Dialogs ---

  /// Shows a confirmation dialog before signing out.
  void _showSignOutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(authProvider.notifier).signOut();
              ref.read(userSettingsProvider.notifier).clearSettings();
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  /// Shows a confirmation dialog before account deletion (currently a placeholder).
  void _showDeleteAccountDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Account'),
        content: const Text(
          'Are you sure? This action cannot be undone and all your data will be permanently removed.',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Account deletion coming soon')),
              );
            },
            style: FilledButton.styleFrom(backgroundColor: AppColors.alert),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Profile Header
// =============================================================================

/// Simple 'Settings' title header.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    return Text(
      'Settings',
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: context.textPrimary,
        letterSpacing: -0.3,
      ),
    );
  }
}

// =============================================================================
// Avatar Card
// =============================================================================

/// Card displaying the user's avatar (photo or initial), name, email,
/// and email verification status badge.
class _AvatarCard extends StatelessWidget {
  const _AvatarCard({this.user});

  final User? user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final photoUrl = user?.photoURL;
    final displayName = user?.displayName ?? user?.email ?? 'User';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';
    final email = user?.email ?? '';
    final isVerified = user?.emailVerified ?? false;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? AppColors.darkBorder.withOpacity(0.3)
              : AppColors.neutral200,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.06),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Row(
        children: [
          // Avatar
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(isDark ? 0.15 : 0.08),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.primary.withOpacity(0.2),
                width: 2,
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
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        initial,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 16),

          // Name + Email + Badge
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    email,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.textTertiary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (isVerified ? AppColors.success : AppColors.warning)
                        .withOpacity(isDark ? 0.15 : 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isVerified
                            ? Icons.verified_rounded
                            : Icons.warning_rounded,
                        size: 14,
                        color: isVerified
                            ? AppColors.success
                            : AppColors.warning,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isVerified ? 'Verified' : 'Unverified',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isVerified
                              ? AppColors.success
                              : AppColors.warning,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Section Label
// =============================================================================

/// Section title label used to group settings tiles.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: context.textSecondary,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

// =============================================================================
// Settings Card Container
// =============================================================================

/// Rounded card container grouping related settings tiles.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceElevated : AppColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? AppColors.darkBorder.withOpacity(0.3)
              : AppColors.neutral200,
        ),
      ),
      child: Column(children: children),
    );
  }
}

// =============================================================================
// Tile Divider
// =============================================================================

/// Thin horizontal divider used between settings tiles within a card.
class _TileDivider extends StatelessWidget {
  const _TileDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 56,
      color: context.isDark
          ? AppColors.darkBorder.withOpacity(0.15)
          : AppColors.neutral200.withOpacity(0.7),
    );
  }
}

// =============================================================================
// Icon Box (tinted icon container used across tiles)
// =============================================================================

/// Small tinted icon container used as a leading element in settings tiles.
class _IconBox extends StatelessWidget {
  const _IconBox({required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.primary;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: c.withOpacity(context.isDark ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: c, size: 20),
    );
  }
}

// =============================================================================
// Editable Field Tile
// =============================================================================

/// Settings tile containing an inline [TextField] for editing a profile property.
class _EditableField extends StatelessWidget {
  const _EditableField({
    required this.icon,
    required this.label,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.onTap,
    required this.onChanged,
    required this.onSubmitted,
  });

  final IconData icon;
  final String label;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final VoidCallback onTap;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          _IconBox(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.textTertiary,
                  ),
                ),
                TextField(
                  controller: controller,
                  focusNode: focusNode,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: context.textPrimary,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintText: hintText,
                    hintStyle: theme.textTheme.bodyLarge?.copyWith(
                      color: context.textTertiary.withOpacity(0.5),
                    ),
                  ),
                  onTap: onTap,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                ),
              ],
            ),
          ),
          Icon(
            Icons.edit_outlined,
            size: 18,
            color: context.textTertiary.withOpacity(0.5),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Info Tile (read-only with chevron)
// =============================================================================

/// Read-only settings tile displaying a label and value, with optional tap action.
class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            _IconBox(icon: icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: context.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: context.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: context.textTertiary.withOpacity(0.5),
              ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Toggle Tile
// =============================================================================

/// Settings tile with a [Switch] toggle for boolean preferences.
class _ToggleTile extends StatelessWidget {
  const _ToggleTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _IconBox(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: context.textPrimary,
                  ),
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

// =============================================================================
// Radius Slider
// =============================================================================

/// Slider control for configuring the notification alert radius in kilometers.
class _RadiusSlider extends StatelessWidget {
  const _RadiusSlider({required this.settings, required this.ref});

  final UserSettingsState settings;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              const _IconBox(icon: Icons.radar_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notification Radius',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: context.textPrimary,
                      ),
                    ),
                    Text(
                      'Get alerts within this distance',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.textTertiary,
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
                  color: AppColors.primary.withOpacity(isDark ? 0.15 : 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${settings.notifyRadius.round()} km',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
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
                  color: context.textTertiary,
                ),
              ),
              Expanded(
                child: Slider(
                  value: settings.notifyRadius,
                  min: UserSettingsState.minNotifyRadius,
                  max: UserSettingsState.maxNotifyRadius,
                  divisions: 99,
                  onChanged: (v) => ref
                      .read(userSettingsProvider.notifier)
                      .updateNotifyRadius(v),
                ),
              ),
              Text(
                '${UserSettingsState.maxNotifyRadius.round()}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.textTertiary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Action Tile
// =============================================================================

/// Tappable settings tile for account actions (sign out, delete, change password).
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isDestructive ? AppColors.alert : null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            _IconBox(icon: icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: isDestructive ? AppColors.alert : context.textPrimary,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: context.textTertiary.withOpacity(0.5),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Error State
// =============================================================================

/// Displayed when user settings fail to load, with a retry action.
class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.alert.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.error_outline_rounded,
              size: 40,
              color: AppColors.alert,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Failed to load settings',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: context.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
