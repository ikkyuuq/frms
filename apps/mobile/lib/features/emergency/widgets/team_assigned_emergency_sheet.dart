import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/emergency/emergency.dart';
import 'package:fms/features/emergency/emergecy_model.dart';
import 'package:fms/features/emergency/emergency_provider.dart';
import 'package:fms/features/emergency/widgets/modern_sheet_components.dart';
import 'package:fms/features/team/team_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Team Assigned Emergency Sheet
///
/// Shows when a team member (lead or member) taps on an emergency annotation
/// that has been assigned to their team by admin_authority.
///
/// Features:
/// - Timeline header (same as requester sheet)
/// - Emergency details + requester note
/// - Authority status + responder notes
/// - Lead actions for on-scene and resolve
class TeamAssignedEmergencySheet extends ConsumerWidget {
  final Emergency emergency;

  const TeamAssignedEmergencySheet({super.key, required this.emergency});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final emergencyAsync = ref.watch(emergencyStreamProvider(emergency.id));
    final liveEmergency = emergencyAsync.value ?? emergency;
    final detailAsync = ref.watch(emergencyDetailProvider(emergency.id));
    final detail = detailAsync.value ?? liveEmergency;

    // Get user's role in the assigned team
    final teamId = liveEmergency.acceptedByTeam;
    final isLead = teamId != null
        ? ref.watch(isLeadInTeamProvider(teamId))
        : false;
    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          StatusStepIndicator(
            currentStep: _timelineStep(liveEmergency),
            totalSteps: 5,
            labels: const [
              'Reported',
              'Accepted',
              'Assigned',
              'On Scene',
              'Resolved',
            ],
          ),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.center,
            child: StatusHeader(
              title: _statusTitle(liveEmergency),
              subtitle: _statusSubtitle(liveEmergency),
              icon: Icons.shield,
              iconColor: colorScheme.primary,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: EmergencyInfoCard(
              type: liveEmergency.emergencyType.toJson(),
              peopleCount: liveEmergency.numberOfPeople,
              message: liveEmergency.message,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: _buildAuthorityStatusCard(
              context,
              colorScheme,
              liveEmergency,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: _buildNotesSection(context, colorScheme, detail),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: _buildContactCard(context, colorScheme, detail),
          ),
          const SizedBox(height: 16),
          _buildActionButtons(context, ref, isLead, colorScheme, liveEmergency),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildAuthorityStatusCard(
    BuildContext context,
    ColorScheme colorScheme,
    Emergency emergency,
  ) {
    final authorityName = emergency.authorityName ?? 'Authority assigned';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colorScheme.primary.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.verified, color: colorScheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Authority Status',
                  style: TextStyle(fontSize: 11, color: context.textTertiary),
                ),
                const SizedBox(height: 4),
                Text(
                  authorityName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: colorScheme.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              emergency.status.displayLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _statusTitle(Emergency emergency) {
    switch (emergency.status) {
      case EmergencyStatus.accepted:
        return 'Authority Accepted';
      case EmergencyStatus.assigned:
        return 'Team Assigned';
      case EmergencyStatus.onScene:
        return 'Team On Scene';
      case EmergencyStatus.resolved:
        return 'Emergency Resolved';
      default:
        return 'Emergency Update';
    }
  }

  String _statusSubtitle(Emergency emergency) {
    switch (emergency.status) {
      case EmergencyStatus.accepted:
        return 'Awaiting team coordination and response';
      case EmergencyStatus.assigned:
        return 'Proceed to location and stay alert';
      case EmergencyStatus.onScene:
        return 'Coordinate on site and update status';
      case EmergencyStatus.resolved:
        return 'Incident resolved. Thank you.';
      default:
        return 'Follow authority guidance and stay safe';
    }
  }

  Widget _buildNotesSection(
    BuildContext context,
    ColorScheme colorScheme,
    Emergency emergency,
  ) {
    final notes = _noteEvents(emergency);
    if (notes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.cardBorder),
        ),
        child: Row(
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 18,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              'No updates yet',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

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
              Icon(
                Icons.chat_bubble_outline,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Updates',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...notes.map((event) => _buildNoteItem(colorScheme, event)),
        ],
      ),
    );
  }

  Widget _buildNoteItem(ColorScheme colorScheme, EmergencyEvent event) {
    final note = event.metadata?['note']?.toString().trim();
    if (note == null || note.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Authority note',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    note,
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _formatEventTime(event.createdAt),
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactCard(
    BuildContext context,
    ColorScheme colorScheme,
    Emergency emergency,
  ) {
    final phone = _buildPhoneNumber(
      emergency.requesterCountryCode,
      emergency.requesterPhone,
    );
    if (phone == null) return const SizedBox.shrink();

    final name = emergency.requesterName ?? 'Requester';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.phone, color: colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Contact $name',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  phone,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: () => _callPhone(context, phone),
            icon: const Icon(Icons.call, size: 16),
            label: const Text('Call'),
          ),
        ],
      ),
    );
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

  List<EmergencyEvent> _noteEvents(Emergency emergency) {
    return emergency.events
        .where((event) => event.eventType == 'note_added')
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  String _formatEventTime(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String? _buildPhoneNumber(String? countryCode, String? phone) {
    if (phone == null || phone.trim().isEmpty) return null;
    final trimmed = phone.trim();
    if (trimmed.startsWith('+')) return trimmed;
    if (countryCode != null && countryCode.trim().isNotEmpty) {
      final code = countryCode.trim();
      if (code.startsWith('+')) return '$code$trimmed';
      return '+$code$trimmed';
    }
    return trimmed;
  }

  Future<void> _callPhone(BuildContext context, String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (!await canLaunchUrl(uri)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open phone dialer')),
        );
      }
      return;
    }
    await launchUrl(uri);
  }

  void _tryPop(BuildContext context) {
    if (!context.mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent) return;
    if (Navigator.canPop(context)) {
      Navigator.maybePop(context);
    }
  }

  Widget _buildActionButtons(
    BuildContext context,
    WidgetRef ref,
    bool isLead,
    ColorScheme colorScheme,
    Emergency emergency,
  ) {
    // If emergency is already resolved or terminal, no actions needed
    if (emergency.isTerminal || emergency.status == EmergencyStatus.resolved) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.green.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.green.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'This emergency has been ${emergency.status.displayLabel.toLowerCase()}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.green,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Lead view - can update status: assigned -> on_scene -> resolve
    if (isLead) {
      // Determine which action button to show based on current status
      if (emergency.status == EmergencyStatus.assigned) {
        // First: Mark as on scene
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _showOnSceneConfirmation(context, ref),
                icon: const Icon(Icons.local_police),
                label: const Text('Mark as On Scene'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'As team lead, mark the team as on scene when you arrive at the location.',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        );
      } else if (emergency.status == EmergencyStatus.onScene) {
        // Then: Resolve
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _showResolveConfirmation(context, ref),
                icon: const Icon(Icons.check_circle),
                label: const Text('Resolve Emergency'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'As team lead, resolve the emergency once the situation has been handled.',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        );
      } else {
        // Any other status - show resolved message
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: null,
                icon: const Icon(Icons.check_circle),
                label: Text('Emergency ${emergency.status.displayLabel}'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.grey,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
          ],
        );
      }
    }

    // Member view - view only
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.visibility, size: 32, color: colorScheme.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            'View Only',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Team lead updates status.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  void _showResolveConfirmation(BuildContext context, WidgetRef ref) {
    final sheetContext = context;
    showDialog(
      context: sheetContext,
      builder: (context) => AlertDialog(
        title: const Text('Resolve Emergency?'),
        content: const Text(
          'This will mark the emergency as resolved. Make sure the situation has been properly handled and all victims are safe.',
        ),
        actions: [
          TextButton(
            onPressed: () => _tryPop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              _tryPop(context);
              await _resolveEmergency(sheetContext, ref);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Resolve'),
          ),
        ],
      ),
    );
  }

  Future<void> _resolveEmergency(BuildContext context, WidgetRef ref) async {
    try {
      HapticFeedback.mediumImpact();

      final resolveFn = ref.read(resolveEmergencyProvider);
      await resolveFn(
        emergency.id,
        notes: 'Resolved by team lead via mobile map',
      );

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Emergency resolved successfully'),
            backgroundColor: Colors.green,
          ),
        );
        _tryPop(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to resolve: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showOnSceneConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark as On Scene?'),
        content: const Text(
          'This will mark the team as on scene at the emergency location. Please confirm your team has arrived.',
        ),
        actions: [
          TextButton(
            onPressed: () => _tryPop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              _tryPop(context);
              await _markOnScene(context, ref);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.blue),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  Future<void> _markOnScene(BuildContext context, WidgetRef ref) async {
    try {
      HapticFeedback.mediumImpact();

      final updateFn = ref.read(updateEmergencyStatusProvider);
      await updateFn(emergency.id, 'on_scene');

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Status updated to On Scene'),
            backgroundColor: Colors.green,
          ),
        );
        _tryPop(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update status: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
