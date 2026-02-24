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
/// - Timeline header with dispatched step (migration 002 workflow)
/// - Emergency details + requester note
/// - Authority status + responder notes
/// - Accept/Reject buttons when awaiting team acceptance (assigned + no team_accepted_by)
/// - Lead actions for on-scene and resolve after acceptance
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
    // Migration 002: use assignedToTeam (renamed from accepted_by_team)
    final teamId = liveEmergency.assignedToTeam;
    final isLead = teamId != null
        ? ref.watch(isLeadInTeamProvider(teamId))
        : false;
    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          EmergencyTimelineIndicator(status: liveEmergency.status),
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
          // Show team rejection info if applicable
          if (liveEmergency.isTeamRejected) ...[
            const SizedBox(height: 16),
            _buildRejectionCard(context, colorScheme, liveEmergency),
          ],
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.business, size: 18, color: colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Managing Authority',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            authorityName,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: colorScheme.primary,
            ),
          ),
          // Show assigned team name
          if (emergency.assignedToTeam != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.people, size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Assigned Team',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              emergency.assignedToTeamName ?? emergency.assignedToTeam ?? '',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: colorScheme.primary,
              ),
            ),
          ],
          // Show acceptance status
          if (emergency.isTeamAccepted) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'Team accepted assignment',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.green.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (emergency.isAwaitingTeamAcceptance) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.hourglass_top,
                    color: Colors.orange,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Awaiting team acceptance',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.orange.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRejectionCard(
    BuildContext context,
    ColorScheme colorScheme,
    Emergency emergency,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.cancel, color: Colors.red, size: 18),
              const SizedBox(width: 8),
              Text(
                'Previous Rejection',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.red.shade700,
                ),
              ),
            ],
          ),
          if (emergency.teamRejectionReason != null &&
              emergency.teamRejectionReason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              emergency.teamRejectionReason!,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (emergency.teamRejectedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Rejected at: ${_formatEventTime(emergency.teamRejectedAt!)}',
              style: TextStyle(
                fontSize: 11,
                color: colorScheme.onSurfaceVariant.withOpacity(0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _statusTitle(Emergency emergency) {
    switch (emergency.status) {
      case EmergencyStatus.accepted:
        return 'Authority Accepted';
      case EmergencyStatus.assigned:
        if (emergency.isAwaitingTeamAcceptance) {
          return 'Action Required';
        }
        return 'Team Assigned';
      case EmergencyStatus.dispatched:
        return 'Team Dispatched';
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
        if (emergency.isAwaitingTeamAcceptance) {
          return 'Your team has been assigned. Accept or reject the assignment.';
        }
        return 'Proceed to location and stay alert';
      case EmergencyStatus.dispatched:
        return 'Team accepted and dispatched. Proceed to location.';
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
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'No notes from authority yet',
                style: TextStyle(
                  fontSize: 14,
                  color: colorScheme.onSurfaceVariant,
                ),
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
              Icon(Icons.notes, size: 18, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Authority Notes',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...notes.map((note) => _buildNoteItem(context, colorScheme, note)),
        ],
      ),
    );
  }

  Widget _buildNoteItem(
    BuildContext context,
    ColorScheme colorScheme,
    EmergencyEvent note,
  ) {
    final noteText = note.metadata?['note'] as String? ?? 'Note';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
                  noteText,
                  style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
                ),
                const SizedBox(height: 2),
                Text(
                  _formatEventTime(note.createdAt),
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurfaceVariant.withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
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
              Icon(Icons.person, size: 18, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Requester',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (emergency.requesterName != null)
            Text(
              emergency.requesterName!,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: colorScheme.onSurface,
              ),
            ),
          if (phone != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _callPhone(context, phone),
              icon: const Icon(Icons.phone, size: 16),
              label: const Text('Call'),
            ),
          ],
        ],
      ),
    );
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
            const Icon(Icons.check_circle, color: Colors.green),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'This emergency has been ${emergency.status.displayLabel.toLowerCase()}',
                style: const TextStyle(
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

    // Lead view — accept/reject if awaiting team acceptance
    if (isLead && emergency.isAwaitingTeamAcceptance) {
      return Column(
        children: [
          // Accept button
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _showAcceptConfirmation(context, ref),
              icon: const Icon(Icons.check_circle),
              label: const Text('Accept Assignment'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Reject button
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _showRejectReasonDialog(context, ref),
              icon: const Icon(Icons.cancel),
              label: const Text('Reject Assignment'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'As team lead, accept to dispatch your team or reject with a reason.',
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    // Lead view — dispatched state: mark as on scene
    if (isLead && emergency.status == EmergencyStatus.dispatched) {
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
            'Your team has been dispatched. Mark as on scene when you arrive.',
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    // Lead view — assigned but already accepted (shouldn't normally happen, fallback)
    if (isLead && emergency.status == EmergencyStatus.assigned) {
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
    }

    // Lead view — on scene: resolve
    if (isLead && emergency.status == EmergencyStatus.onScene) {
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
    }

    // Lead view — any other status
    if (isLead) {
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

    // Member view — view only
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

  // --- Accept / Reject dialogs ---

  void _showAcceptConfirmation(BuildContext context, WidgetRef ref) {
    final sheetContext = context;
    showDialog(
      context: sheetContext,
      builder: (context) => AlertDialog(
        title: const Text('Accept Assignment?'),
        content: const Text(
          'Your team will be dispatched to this emergency. Make sure your team is ready to respond.',
        ),
        actions: [
          TextButton(
            onPressed: () => _tryPop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              _tryPop(context);
              await _acceptAssignment(sheetContext, ref);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Accept'),
          ),
        ],
      ),
    );
  }

  Future<void> _acceptAssignment(BuildContext context, WidgetRef ref) async {
    try {
      HapticFeedback.mediumImpact();

      final repo = ref.read(emergencyRepositoryProvider);
      await repo.acceptTeamAssignment(emergency.id);

      // Refresh providers
      ref
        ..invalidate(teamEmergencyInboxProvider)
        ..invalidate(nearbyEmergenciesStreamProvider);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Assignment accepted — team dispatched'),
            backgroundColor: Colors.green,
          ),
        );
        _tryPop(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to accept: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showRejectReasonDialog(BuildContext context, WidgetRef ref) {
    final reasonController = TextEditingController();
    final sheetContext = context;
    showDialog(
      context: sheetContext,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Reject Assignment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Please provide a reason for rejecting this assignment:',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason for rejection',
                border: OutlineInputBorder(),
                hintText: 'e.g. Team unavailable, equipment issue...',
              ),
              maxLines: 3,
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _tryPop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (reasonController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please provide a reason')),
                );
                return;
              }
              _tryPop(context);
              _rejectAssignment(
                sheetContext,
                ref,
                reasonController.text.trim(),
              );
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Submit Rejection'),
          ),
        ],
      ),
    );
  }

  Future<void> _rejectAssignment(
    BuildContext context,
    WidgetRef ref,
    String reason,
  ) async {
    try {
      HapticFeedback.mediumImpact();

      final repo = ref.read(emergencyRepositoryProvider);
      await repo.rejectTeamAssignment(emergency.id, reason);

      // Refresh providers
      ref
        ..invalidate(teamEmergencyInboxProvider)
        ..invalidate(nearbyEmergenciesStreamProvider);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Assignment rejected'),
            backgroundColor: Colors.orange,
          ),
        );
        _tryPop(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to reject: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // --- On Scene / Resolve dialogs ---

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
