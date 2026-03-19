import 'package:flutter/material.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/emergency/emergency_model.dart';

/// Shared UI components for emergency bottom sheets.
///
/// Provides reusable widgets: [ModernBottomSheet], [StatusHeader],
/// [EmergencyTimelineIndicator], [ModernActionButton], [EmergencyInfoCard],
/// and [ResponderCard].

/// Drag handle indicator for bottom sheets.
class ModernDragHandle extends StatelessWidget {
  const ModernDragHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 12, bottom: 8),
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: context.textTertiary.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Rounded bottom sheet container with drag handle and scroll support.
class ModernBottomSheet extends StatelessWidget {
  const ModernBottomSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.scrollController,
  });

  final Widget child;
  final EdgeInsets padding;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: BoxDecoration(
        color: context.surfaceElevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ModernDragHandle(),
          Flexible(
            child: SingleChildScrollView(
              controller: scrollController,
              padding: padding,
              child: child,
            ),
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 12),
        ],
      ),
    );
  }
}

/// Step progress indicator with dots and connector lines.
class StatusStepIndicator extends StatelessWidget {
  const StatusStepIndicator({
    super.key,
    required this.currentStep,
    required this.totalSteps,
    this.labels,
  });

  final int currentStep;
  final int totalSteps;
  final List<String>? labels;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: List.generate(totalSteps * 2 - 1, (index) {
            if (index.isOdd) {
              // Connector line
              final stepIndex = index ~/ 2;
              final isActive = stepIndex < currentStep;
              return Expanded(
                child: Container(
                  height: 2,
                  color: isActive
                      ? context.scheme.primary
                      : context.scheme.outline.withValues(alpha: 0.3),
                ),
              );
            }
            // Step dot
            final stepIndex = index ~/ 2;
            final isActive = stepIndex <= currentStep;
            final isCurrent = stepIndex == currentStep;

            return Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isActive
                    ? context.scheme.primary
                    : context.scheme.surface,
                border: Border.all(
                  color: isActive
                      ? context.scheme.primary
                      : context.scheme.outline.withValues(alpha: 0.3),
                  width: 2,
                ),
                boxShadow: isCurrent
                    ? [
                        BoxShadow(
                          color: context.scheme.primary.withValues(alpha: 0.4),
                          blurRadius: 8,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
            );
          }),
        ),
        if (labels != null) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: labels!.asMap().entries.map((entry) {
              final isActive = entry.key <= currentStep;
              return Text(
                entry.value,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: isActive
                      ? context.scheme.primary
                      : context.textTertiary,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

/// Unified emergency timeline indicator with icons.
///
/// Replaces all duplicated `_timelineStep` + `StatusStepIndicator` combos
/// across emergency sheets with a single, icon-based widget.
///
/// Workflow: Reported → Accepted → Assigned → Dispatched → Resolved
class EmergencyTimelineIndicator extends StatelessWidget {
  const EmergencyTimelineIndicator({super.key, required this.status});

  final EmergencyStatus status;

  static const _stepIcons = <IconData>[
    Icons.campaign, // Reported / Pending
    Icons.check_circle_outline, // Accepted
    Icons.group_add, // Assigned
    Icons.directions_car, // Dispatched
    Icons.task_alt, // Resolved
  ];

  int get _currentStep {
    switch (status) {
      case EmergencyStatus.pending:
        return 0;
      case EmergencyStatus.accepted:
        return 1;
      case EmergencyStatus.assigned:
        return 2;
      case EmergencyStatus.dispatched:
        return 3;
      case EmergencyStatus.resolved:
        return 4;
      case EmergencyStatus.expired:
      case EmergencyStatus.cancelled:
        return 4;
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _currentStep;
    final isCancelled = status == EmergencyStatus.cancelled;
    final isExpired = status == EmergencyStatus.expired;
    final isTerminal = isCancelled || isExpired;

    return Row(
      children: List.generate(_stepIcons.length * 2 - 1, (index) {
        if (index.isOdd) {
          final segmentIndex = index ~/ 2;
          final isActive = segmentIndex < step;
          return Expanded(
            child: Container(
              height: 2,
              color: isActive
                  ? (isTerminal
                        ? context.scheme.outline
                        : context.scheme.primary)
                  : context.scheme.outline.withValues(alpha: 0.2),
            ),
          );
        }

        final stepIndex = index ~/ 2;
        final isActive = stepIndex <= step;
        final isCurrent = stepIndex == step;
        final icon = _stepIcons[stepIndex];
        final size = isCurrent ? 32.0 : 26.0;
        final iconSize = isCurrent ? 17.0 : 14.0;

        Color bgColor;
        Color iconColor;

        if (isTerminal && stepIndex == step) {
          bgColor = isCancelled
              ? context.scheme.error.withValues(alpha: 0.15)
              : Colors.orange.withValues(alpha: 0.15);
          iconColor = isCancelled ? context.scheme.error : Colors.orange;
        } else if (isActive) {
          bgColor = context.scheme.primary.withValues(
            alpha: isCurrent ? 0.2 : 0.1,
          );
          iconColor = context.scheme.primary;
        } else {
          bgColor = context.scheme.outline.withValues(alpha: 0.08);
          iconColor = context.scheme.outline.withValues(alpha: 0.4);
        }

        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bgColor,
            boxShadow: isCurrent
                ? [
                    BoxShadow(
                      color:
                          (isTerminal
                                  ? (isCancelled
                                        ? context.scheme.error
                                        : Colors.orange)
                                  : context.scheme.primary)
                              .withValues(alpha: 0.3),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
          child: Icon(icon, size: iconSize, color: iconColor),
        );
      }),
    );
  }
}

/// Pulsing animated indicator for "searching for responders" state.
class PulsingIndicator extends StatefulWidget {
  const PulsingIndicator({super.key, this.size = 80, this.color});

  final double size;
  final Color? color;

  @override
  State<PulsingIndicator> createState() => _PulsingIndicatorState();
}

class _PulsingIndicatorState extends State<PulsingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _animation = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.scheme.error;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          return Stack(
            alignment: Alignment.center,
            children: [
              // Outer pulse
              Container(
                width: widget.size * (0.5 + _animation.value * 0.5),
                height: widget.size * (0.5 + _animation.value * 0.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: (1 - _animation.value) * 0.3),
                ),
              ),
              // Middle pulse
              Container(
                width: widget.size * (0.35 + _animation.value * 0.3),
                height: widget.size * (0.35 + _animation.value * 0.3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: (1 - _animation.value) * 0.5),
                ),
              ),
              // Center icon
              Container(
                width: widget.size * 0.4,
                height: widget.size * 0.4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.4),
                      blurRadius: 12,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.emergency,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Responder/team info card modeled after the Uber driver card pattern.
class ResponderCard extends StatelessWidget {
  const ResponderCard({
    super.key,
    required this.name,
    required this.role,
    this.imageUrl,
    this.rating,
    this.statusInfo,
    this.eta,
    this.onCall,
    this.onMessage,
  });

  final String name;
  final String role;
  final String? imageUrl;
  final double? rating;
  final String? statusInfo;
  final String? eta;
  final VoidCallback? onCall;
  final VoidCallback? onMessage;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Avatar
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.scheme.primary.withValues(alpha: 0.1),
                  border: Border.all(
                    color: context.scheme.primary.withValues(alpha: 0.2),
                    width: 2,
                  ),
                ),
                child: imageUrl != null
                    ? ClipOval(
                        child: Image.network(
                          imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.person,
                            color: context.scheme.primary,
                            size: 28,
                          ),
                        ),
                      )
                    : Icon(
                        Icons.local_fire_department,
                        color: context.scheme.primary,
                        size: 28,
                      ),
              ),
              const SizedBox(width: 16),
              // Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      role,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.textSecondary,
                      ),
                    ),
                    if (rating != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.star, size: 16, color: Colors.amber[600]),
                          const SizedBox(width: 4),
                          Text(
                            rating!.toStringAsFixed(1),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              // ETA
              if (eta != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: context.scheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    eta!,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: context.scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (statusInfo != null) ...[
            const SizedBox(height: 12),
            Divider(color: context.cardBorder),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 20,
                  color: context.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  statusInfo!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: context.textSecondary,
                  ),
                ),
              ],
            ),
          ],
          if (onCall != null || onMessage != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (onCall != null)
                  Expanded(
                    child: _ActionButton(
                      icon: Icons.phone,
                      label: 'Call',
                      onTap: onCall!,
                    ),
                  ),
                if (onCall != null && onMessage != null)
                  const SizedBox(width: 12),
                if (onMessage != null)
                  Expanded(
                    child: _ActionButton(
                      icon: Icons.message,
                      label: 'Message',
                      onTap: onMessage!,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.scheme.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: context.scheme.primary),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: context.scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Large-text status header with optional icon or pulsing animation.
class StatusHeader extends StatelessWidget {
  const StatusHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.isAnimated = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final bool isAnimated;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (icon != null) ...[
          isAnimated
              ? PulsingIndicator(color: iconColor)
              : Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: (iconColor ?? context.scheme.primary).withValues(
                      alpha: 0.1,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 36,
                    color: iconColor ?? context.scheme.primary,
                  ),
                ),
          const SizedBox(height: 20),
        ],
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            fontSize: 24,
          ),
          textAlign: TextAlign.center,
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

/// Countdown display with optional linear progress indicator.
class ModernCountdown extends StatelessWidget {
  const ModernCountdown({super.key, required this.seconds, this.progress});

  final int seconds;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (progress != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: context.scheme.error.withValues(alpha: 0.15),
              color: context.scheme.error,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 20),
        ],
      ],
    );
  }
}

/// Full-width action button with loading state and destructive variant.
class ModernActionButton extends StatelessWidget {
  const ModernActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isDestructive = false,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isDestructive;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final bgColor = isDestructive
        ? context.scheme.error
        : context.scheme.primary;
    final fgColor = isDestructive
        ? context.scheme.onError
        : context.scheme.onPrimary;

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        onPressed: isLoading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: fgColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
        ),
        child: isLoading
            ? SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: fgColor,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Compact card showing emergency type, people count, and optional message.
class EmergencyInfoCard extends StatelessWidget {
  const EmergencyInfoCard({
    super.key,
    required this.type,
    required this.peopleCount,
    this.message,
  });

  final String type;
  final int peopleCount;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _InfoChip(
                icon: _getTypeIcon(type),
                label: _formatType(type),
                color: context.scheme.error,
              ),
              const SizedBox(width: 8),
              _InfoChip(
                icon: Icons.people_outline,
                label: '$peopleCount people',
                color: context.scheme.primary,
              ),
            ],
          ),
          if (message != null && message!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(color: context.cardBorder, height: 1),
            const SizedBox(height: 12),
            Text(
              message!,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: context.textSecondary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  IconData _getTypeIcon(String type) {
    return switch (type.toLowerCase()) {
      'active_flood' || 'flood' => Icons.water_drop,
      'trapped' || 'normal_trapped' => Icons.warning,
      'medical' || 'medical_support' => Icons.medical_services,
      'fire' => Icons.local_fire_department,
      _ => Icons.emergency,
    };
  }

  String _formatType(String type) {
    return type
        .split('_')
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
