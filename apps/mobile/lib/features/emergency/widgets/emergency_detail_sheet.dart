import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/emergency/emergency.dart';

/// Modern emergency detail sheet with Uber-like UI
class EmergencyDetailSheet extends ConsumerStatefulWidget {
  const EmergencyDetailSheet({super.key, this.emergencyId});

  final String? emergencyId;

  @override
  ConsumerState<EmergencyDetailSheet> createState() =>
      _EmergencyDetailSheetState();
}

class _EmergencyDetailSheetState extends ConsumerState<EmergencyDetailSheet> {
  /// Guard against multiple Navigator.pop() calls racing each other.
  /// When cancel triggers, both _cancelEmergency and the stream-driven
  /// null-check can try to pop — this flag prevents the double-pop crash.
  bool _isPopping = false;

  void _safePop() {
    if (_isPopping) return;
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return;
    if (!Navigator.canPop(context)) return;
    _isPopping = true;
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    final emergencyAsync = ref.watch(
      emergencyStreamProvider(widget.emergencyId),
    );

    return emergencyAsync.when(
      loading: () => const _LoadingView(),
      error: (error, stack) => _ErrorView(error: error.toString()),
      data: (emergency) {
        if (emergency == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _safePop();
          });
          return const _LoadingView();
        }

        return _EmergencyContent(
          emergency: emergency,
          onCancel: () => _cancelEmergency(context),
        );
      },
    );
  }

  Future<void> _cancelEmergency(BuildContext context) async {
    try {
      await ref.read(emergencyProvider.notifier).cancelEmergency();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _safePop();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to cancel: $e')));
      }
    }
  }
}

class _EmergencyContent extends StatefulWidget {
  const _EmergencyContent({required this.emergency, required this.onCancel});

  final Emergency emergency;
  final VoidCallback onCancel;

  @override
  State<_EmergencyContent> createState() => _EmergencyContentState();
}

class _EmergencyContentState extends State<_EmergencyContent> {
  Timer? _timer;
  late Emergency _emergency;

  @override
  void initState() {
    super.initState();
    _emergency = widget.emergency;
    _startTimerIfNeeded();
  }

  @override
  void didUpdateWidget(covariant _EmergencyContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emergency.status != widget.emergency.status) {
      _emergency = widget.emergency;
      _startTimerIfNeeded();
    }
  }

  void _startTimerIfNeeded() {
    _timer?.cancel();
    if (_emergency.status == EmergencyStatus.pending && !_emergency.isExpired) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = _emergency.status;
    final isExpired = _emergency.isExpired;

    // Determine current step and view based on 7-status state machine
    if (status == EmergencyStatus.pending && !isExpired) {
      return _ConnectingView(emergency: _emergency, onCancel: widget.onCancel);
    } else if (isExpired) {
      return _ExpiredView(onClose: () => Navigator.pop(context));
    } else if (status == EmergencyStatus.accepted ||
        status == EmergencyStatus.assigned) {
      return _AcceptedView(emergency: _emergency, onCancel: widget.onCancel);
    } else if (status == EmergencyStatus.onScene) {
      return _OnSceneView(
        emergency: _emergency,
        onClose: () => Navigator.pop(context),
      );
    } else if (status == EmergencyStatus.resolved) {
      return _ResolvedView(onClose: () => Navigator.pop(context));
    } else if (status == EmergencyStatus.cancelled) {
      return _CancelledView(onClose: () => Navigator.pop(context));
    }

    // Fallback for unknown status
    return _GenericStatusView(
      emergency: _emergency,
      onClose: () => Navigator.pop(context),
    );
  }
}

int _timelineStep(Emergency emergency) {
  switch (emergency.status) {
    case EmergencyStatus.pending:
      return 0;
    case EmergencyStatus.accepted:
      return 1;
    case EmergencyStatus.assigned:
      return 2;
    case EmergencyStatus.onScene:
      return 3;
    case EmergencyStatus.resolved:
      return 4;
    case EmergencyStatus.expired:
    case EmergencyStatus.cancelled:
      return 4;
  }
}

// ============================================================================
// STEP 0: CONNECTING / SEARCHING FOR RESPONDERS
// ============================================================================
class _ConnectingView extends StatelessWidget {
  const _ConnectingView({required this.emergency, required this.onCancel});

  final Emergency emergency;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final remainingSeconds = emergency.remainingTime.inSeconds;
    final progress = emergency.progress;

    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 20),
          // Step indicator
          StatusStepIndicator(
            currentStep: _timelineStep(emergency),
            totalSteps: 5,
            labels: const [
              'Reported',
              'Accepted',
              'Assigned',
              'On Scene',
              'Resolved',
            ],
          ),
          const SizedBox(height: 40),
          // Pulsing indicator
          const StatusHeader(
            title: 'Finding Responders',
            subtitle: 'Notifying nearby emergency teams...',
            icon: Icons.search,
            iconColor: Colors.orange,
            isAnimated: true,
          ),
          const SizedBox(height: 32),
          // Countdown
          ModernCountdown(seconds: remainingSeconds, progress: progress),
          const SizedBox(height: 24),
          // Emergency info
          EmergencyInfoCard(
            type: emergency.emergencyType.toJson(),
            peopleCount: emergency.numberOfPeople,
            message: emergency.message,
          ),
          const SizedBox(height: 24),
          // Cancel button
          ModernActionButton(
            label: 'Cancel Request',
            onPressed: onCancel,
            icon: Icons.cancel_outlined,
            isDestructive: true,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// STEP 1: RESPONDER ACCEPTED
// ============================================================================
class _AcceptedView extends StatelessWidget {
  const _AcceptedView({required this.emergency, required this.onCancel});

  final Emergency emergency;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final authorityName = emergency.authorityName ?? 'Emergency Authority';
    final teamName = emergency.acceptedByTeamName ?? emergency.acceptedByTeam;
    final isAssigned = teamName != null;

    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 20),
          // Step indicator
          StatusStepIndicator(
            currentStep: _timelineStep(emergency),
            totalSteps: 5,
            labels: const [
              'Reported',
              'Accepted',
              'Assigned',
              'On Scene',
              'Resolved',
            ],
          ),
          const SizedBox(height: 32),
          // Success header
          StatusHeader(
            title: isAssigned ? 'Team Assigned!' : 'Authority Accepted!',
            subtitle: isAssigned
                ? '$teamName from $authorityName has been assigned to your emergency'
                : '$authorityName has accepted your request and is assigning a team',
            icon: Icons.check_circle,
            iconColor: context.scheme.primary,
          ),
          const SizedBox(height: 32),
          // Authority & Team info card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Authority info
                Row(
                  children: [
                    Icon(
                      Icons.business,
                      size: 20,
                      color: context.scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Managing Authority',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.scheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  authorityName,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: context.scheme.onSurface,
                  ),
                ),
                // Team info (if assigned)
                if (isAssigned) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.people,
                        size: 20,
                        color: context.scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Assigned Team',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: context.scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    teamName,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: context.scheme.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Info message
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.scheme.primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: context.scheme.primary.withValues(alpha: 0.1),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: context.scheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'The team is preparing their equipment. You\'ll be notified when they are dispatched.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Cancel button (still available)
          ModernActionButton(
            label: 'Cancel Request',
            onPressed: onCancel,
            icon: Icons.cancel_outlined,
            isDestructive: true,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// STEP 2: RESPONDERS ON SCENE
// ============================================================================
class _OnSceneView extends StatelessWidget {
  const _OnSceneView({required this.emergency, required this.onClose});

  final Emergency emergency;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final authorityName = emergency.authorityName ?? 'Emergency Authority';
    final teamName =
        emergency.acceptedByTeamName ??
        emergency.acceptedByTeam ??
        'Emergency Response Team';

    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 20),
          // Step indicator
          StatusStepIndicator(
            currentStep: _timelineStep(emergency),
            totalSteps: 5,
            labels: const [
              'Reported',
              'Accepted',
              'Assigned',
              'On Scene',
              'Resolved',
            ],
          ),
          const SizedBox(height: 32),
          // On scene header
          StatusHeader(
            title: 'Team On Scene',
            subtitle:
                '$teamName from $authorityName has arrived at your location',
            icon: Icons.location_on,
            iconColor: Colors.green,
          ),
          const SizedBox(height: 24),
          // Authority & Team info card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Authority info
                Row(
                  children: [
                    Icon(
                      Icons.business,
                      size: 20,
                      color: context.scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Managing Authority',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.scheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  authorityName,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: context.scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                // Team info
                Row(
                  children: [
                    Icon(Icons.people, size: 20, color: context.scheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Response Team',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.scheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  teamName,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: context.scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Emergency info
          EmergencyInfoCard(
            type: emergency.emergencyType.toJson(),
            peopleCount: emergency.numberOfPeople,
            message: emergency.message,
          ),
          const SizedBox(height: 24),
          // Safety notice
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green.withValues(alpha: 0.1)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.health_and_safety,
                  color: Colors.green,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Follow the instructions from the response team. They are here to help.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Close button
          ModernActionButton(
            label: 'Got it',
            onPressed: onClose,
            icon: Icons.check,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// RESOLVED / COMPLETED
// ============================================================================
class _ResolvedView extends StatelessWidget {
  const _ResolvedView({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 40),
          // Success animation placeholder
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: context.scheme.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.check_circle,
              size: 60,
              color: context.scheme.primary,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            'Emergency Resolved',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            'Your emergency has been successfully handled.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: 32),
          Text(
            'Stay safe!',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: context.scheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 40),
          ModernActionButton(
            label: 'Close',
            onPressed: onClose,
            icon: Icons.check,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// CANCELLED
// ============================================================================
class _CancelledView extends StatelessWidget {
  const _CancelledView({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 40),
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: context.scheme.error.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.cancel, size: 60, color: context.scheme.error),
          ),
          const SizedBox(height: 32),
          Text(
            'Request Cancelled',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            'Your emergency request has been cancelled.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: 40),
          ModernActionButton(
            label: 'Close',
            onPressed: onClose,
            icon: Icons.close,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// EXPIRED
// ============================================================================
class _ExpiredView extends StatelessWidget {
  const _ExpiredView({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 40),
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.timer_off, size: 60, color: Colors.orange[700]),
          ),
          const SizedBox(height: 32),
          Text(
            'Request Expired',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            'No responders were available within the time limit. Please try again or call emergency services directly.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.scheme.error.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.emergency, color: context.scheme.error),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'In a real emergency, call 911 immediately',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.scheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          ModernActionButton(
            label: 'Close',
            onPressed: onClose,
            icon: Icons.close,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// LOADING & ERROR STATES
// ============================================================================
class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return ModernBottomSheet(
      child: SizedBox(
        height: 300,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 24),
              Text(
                'Loading...',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: context.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 40),
          Icon(Icons.error_outline, size: 64, color: context.scheme.error),
          const SizedBox(height: 24),
          Text(
            'Something went wrong',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            error,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: 32),
          ModernActionButton(
            label: 'Close',
            onPressed: () => Navigator.pop(context),
            icon: Icons.close,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// GENERIC STATUS (Fallback)
// ============================================================================
class _GenericStatusView extends StatelessWidget {
  const _GenericStatusView({required this.emergency, required this.onClose});

  final Emergency emergency;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 40),
          Icon(Icons.info_outline, size: 64, color: context.scheme.primary),
          const SizedBox(height: 24),
          Text(
            emergency.status.displayLabel.toUpperCase(),
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          EmergencyInfoCard(
            type: emergency.emergencyType.toJson(),
            peopleCount: emergency.numberOfPeople,
            message: emergency.message,
          ),
          const SizedBox(height: 32),
          ModernActionButton(
            label: 'Close',
            onPressed: onClose,
            icon: Icons.close,
          ),
        ],
      ),
    );
  }
}
