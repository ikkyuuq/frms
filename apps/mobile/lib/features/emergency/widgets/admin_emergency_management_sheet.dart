import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/auth/auth.dart';
import 'package:fms/features/authority/authority_model.dart';
import 'package:fms/features/authority/authority_repository.dart';
import 'package:fms/features/emergency/emergency.dart';
import 'package:fms/features/emergency/emergecy_model.dart';
import 'package:fms/features/emergency/emergency_provider.dart';
import 'package:fms/features/emergency/widgets/modern_sheet_components.dart';
import 'package:fms/features/team/team_model.dart';
import 'package:fms/features/team/team_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Admin Emergency Management Sheet
///
/// Provides full emergency management capabilities for admin_authority users:
/// - Accept emergency on behalf of authority
/// - Cancel acceptance (return to pending)
/// - Assign team to emergency
/// - Update status (on_scene)
/// - Resolve emergency
class AdminEmergencyManagementSheet extends ConsumerStatefulWidget {
  final Emergency emergency;

  const AdminEmergencyManagementSheet({super.key, required this.emergency});

  @override
  ConsumerState<AdminEmergencyManagementSheet> createState() =>
      _AdminEmergencyManagementSheetState();
}

class _AdminEmergencyManagementSheetState
    extends ConsumerState<AdminEmergencyManagementSheet> {
  String? _selectedTeamId;
  bool _isLoading = false;
  final TextEditingController _noteController = TextEditingController();
  bool _isSavingNote = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final emergency = widget.emergency;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final teamsAsync = ref.watch(myTeamsProvider);
    final myAuthorityAsync = ref.watch(myAuthorityProvider);
    final detailAsync = ref.watch(emergencyDetailProvider(emergency.id));
    final detail = detailAsync.value ?? emergency;

    return ModernBottomSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Admin badge
          _buildAdminBadge(colorScheme),

          const SizedBox(height: 16),

          // Emergency status header
          _buildStatusHeader(context, colorScheme),

          const SizedBox(height: 20),

          // Authority info
          myAuthorityAsync.when(
            data: (authority) => authority != null
                ? _buildAuthorityInfo(context, authority, colorScheme)
                : const SizedBox.shrink(),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),

          const SizedBox(height: 16),

          // Status timeline
          _buildTimeline(context, colorScheme, emergency),

          const SizedBox(height: 16),

          // Team assignment section (if applicable)
          if (emergency.acceptedByTeam != null)
            _buildTeamAssignmentInfo(context, colorScheme)
          else if (emergency.status == EmergencyStatus.accepted)
            teamsAsync.when(
              data: (teams) => _buildTeamSelector(context, teams, colorScheme),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => const SizedBox.shrink(),
            ),

          const SizedBox(height: 16),

          // Message/notes
          if (emergency.message.isNotEmpty)
            _buildMessageCard(context, emergency.message, colorScheme),

          if (emergency.message.isNotEmpty) const SizedBox(height: 16),

          _buildNotesSection(context, colorScheme, detail),

          const SizedBox(height: 16),

          _buildContactCard(context, colorScheme, detail),

          const SizedBox(height: 16),

          // Action buttons based on status
          _buildActionButtons(context, ref, colorScheme),

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildAdminBadge(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.admin_panel_settings, size: 16, color: Colors.orange),
          const SizedBox(width: 6),
          Text(
            'AUTHORITY ADMIN',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.orange,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusHeader(BuildContext context, ColorScheme colorScheme) {
    final emergency = widget.emergency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: _getStatusColor(
              emergency.status,
              colorScheme,
            ).withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            emergency.status.displayLabel.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _getStatusColor(emergency.status, colorScheme),
              letterSpacing: 0.5,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          emergency.emergencyType.displayLabel,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              Icons.priority_high,
              size: 16,
              color: _getPriorityColor(emergency.priority),
            ),
            const SizedBox(width: 4),
            Text(
              emergency.priority.name.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _getPriorityColor(emergency.priority),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAuthorityInfo(
    BuildContext context,
    Authority authority,
    ColorScheme colorScheme,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.business, size: 20, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Your Authority',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            authority.name,
            style: TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildTeamAssignmentInfo(
    BuildContext context,
    ColorScheme colorScheme,
  ) {
    final emergency = widget.emergency;
    final assignedTeam =
        emergency.acceptedByTeamName ?? emergency.acceptedByTeam;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.people, size: 20, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Assigned Team',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            assignedTeam ?? 'Unknown Team',
            style: TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant),
          ),
          if (emergency.acceptedAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'Accepted: ${_formatDateTime(emergency.acceptedAt!)}',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant.withOpacity(0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTeamSelector(
    BuildContext context,
    List<Team> teams,
    ColorScheme colorScheme,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.people_outline, size: 20, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Assign Team',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (teams.isEmpty)
            Text(
              'No teams available in your authority',
              style: TextStyle(
                fontSize: 14,
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else
            DropdownButtonFormField<String>(
              value: _selectedTeamId,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              hint: const Text('Select a team to assign'),
              items: teams.map<DropdownMenuItem<String>>((team) {
                return DropdownMenuItem<String>(
                  value: team.id,
                  child: Text('${team.name} (${team.memberCount} members)'),
                );
              }).toList(),
              onChanged: (value) {
                setState(() {
                  _selectedTeamId = value;
                });
              },
            ),
        ],
      ),
    );
  }

  Widget _buildMessageCard(
    BuildContext context,
    String message,
    ColorScheme colorScheme,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.message, size: 18, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Message',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(
              fontSize: 14,
              color: colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeline(
    BuildContext context,
    ColorScheme colorScheme,
    Emergency emergency,
  ) {
    final currentStep = _timelineStep(emergency);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Response Timeline',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          StatusStepIndicator(
            currentStep: currentStep,
            totalSteps: 5,
            labels: const [
              'Reported',
              'Accepted',
              'Assigned',
              'On Scene',
              'Resolved',
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNotesSection(
    BuildContext context,
    ColorScheme colorScheme,
    Emergency emergency,
  ) {
    final notes = _noteEvents(emergency);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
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
          if (notes.isEmpty)
            Text(
              'No updates yet. Add a note to brief the response team.',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...notes.map((event) => _buildNoteItem(colorScheme, event)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _noteController,
                  textInputAction: TextInputAction.send,
                  minLines: 1,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Add an update for the team...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 44,
                child: FilledButton(
                  onPressed: _isSavingNote ? null : () => _submitNote(context),
                  child: _isSavingNote
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send, size: 18),
                ),
              ),
            ],
          ),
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
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              note,
              style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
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

  Future<void> _submitNote(BuildContext context) async {
    final note = _noteController.text.trim();
    if (note.isEmpty) return;

    setState(() => _isSavingNote = true);
    try {
      final addNote = ref.read(addEmergencyNoteProvider);
      await addNote(widget.emergency.id, note);
      _noteController.clear();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to add note: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSavingNote = false);
    }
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
    ColorScheme colorScheme,
  ) {
    final emergency = widget.emergency;
    final isTerminal =
        emergency.isTerminal || emergency.status == EmergencyStatus.resolved;

    // Terminal state - no actions
    if (isTerminal) {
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

    // Pending - can accept
    if (emergency.status == EmergencyStatus.pending) {
      return Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isLoading
                  ? null
                  : () => _acceptAsAuthority(context, ref),
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle),
              label: Text(_isLoading ? 'Accepting...' : 'Accept for Authority'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Accept this emergency to manage it under your authority',
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      );
    }

    // Accepted - can assign team or cancel
    if (emergency.status == EmergencyStatus.accepted) {
      return Column(
        children: [
          if (_selectedTeamId != null)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isLoading ? null : () => _assignTeam(context, ref),
                icon: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.assignment_ind),
                label: Text(
                  _isLoading ? 'Assigning...' : 'Assign Selected Team',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.purple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
          if (_selectedTeamId != null) const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isLoading
                  ? null
                  : () => _cancelAcceptance(context, ref),
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cancel),
              label: Text(_isLoading ? 'Cancelling...' : 'Cancel Acceptance'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.orange,
                side: const BorderSide(color: Colors.orange),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      );
    }

    // Assigned - can mark on_scene
    if (emergency.status == EmergencyStatus.assigned ||
        (emergency.status == EmergencyStatus.accepted &&
            emergency.acceptedByTeam != null)) {
      return Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isLoading ? null : () => _markOnScene(context, ref),
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.local_police),
              label: Text(_isLoading ? 'Updating...' : 'Mark On Scene'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      );
    }

    // On scene - can resolve
    if (emergency.status == EmergencyStatus.onScene) {
      return Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isLoading
                  ? null
                  : () => _showResolveConfirmation(context, ref),
              icon: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle),
              label: Text(_isLoading ? 'Resolving...' : 'Resolve Emergency'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Future<void> _acceptAsAuthority(BuildContext context, WidgetRef ref) async {
    setState(() => _isLoading = true);
    HapticFeedback.mediumImpact();

    try {
      final myAuthority = await ref
          .read(authorityRepositoryProvider)
          .getMyAuthority();
      if (myAuthority == null) {
        throw Exception('No authority assigned to you');
      }

      final acceptFn = ref.read(acceptEmergencyAsAuthorityProvider);
      await acceptFn(widget.emergency.id, myAuthority.id);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Emergency accepted for your authority'),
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
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _cancelAcceptance(BuildContext context, WidgetRef ref) async {
    setState(() => _isLoading = true);
    HapticFeedback.mediumImpact();

    try {
      final cancelFn = ref.read(cancelAuthorityAcceptanceProvider);
      await cancelFn(widget.emergency.id);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Acceptance cancelled - emergency is now pending'),
            backgroundColor: Colors.orange,
          ),
        );
        _tryPop(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to cancel: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _assignTeam(BuildContext context, WidgetRef ref) async {
    if (_selectedTeamId == null) return;

    setState(() => _isLoading = true);
    HapticFeedback.mediumImpact();

    try {
      final assignFn = ref.read(assignTeamProvider);
      await assignFn(widget.emergency.id, _selectedTeamId!);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Team assigned successfully'),
            backgroundColor: Colors.green,
          ),
        );
        _tryPop(context);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to assign team: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markOnScene(BuildContext context, WidgetRef ref) async {
    setState(() => _isLoading = true);
    HapticFeedback.mediumImpact();

    try {
      final updateFn = ref.read(updateEmergencyStatusProvider);
      await updateFn(widget.emergency.id, 'on_scene');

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
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showResolveConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Resolve Emergency?'),
        content: const Text(
          'This will mark the emergency as resolved. Make sure the situation has been properly handled.',
        ),
        actions: [
          TextButton(
            onPressed: () => _tryPop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              _tryPop(context);
              await _resolveEmergency(context, ref);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Resolve'),
          ),
        ],
      ),
    );
  }

  Future<void> _resolveEmergency(BuildContext context, WidgetRef ref) async {
    setState(() => _isLoading = true);
    HapticFeedback.mediumImpact();

    try {
      final resolveFn = ref.read(resolveEmergencyProvider);
      await resolveFn(
        widget.emergency.id,
        notes: 'Resolved by authority admin via mobile app',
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
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _getStatusColor(EmergencyStatus status, ColorScheme colorScheme) {
    switch (status) {
      case EmergencyStatus.pending:
        return Colors.orange;
      case EmergencyStatus.accepted:
        return Colors.blue;
      case EmergencyStatus.assigned:
        return Colors.purple;
      case EmergencyStatus.onScene:
        return Colors.green;
      case EmergencyStatus.resolved:
        return Colors.green.shade700;
      case EmergencyStatus.expired:
      case EmergencyStatus.cancelled:
        return Colors.grey;
    }
  }

  Color _getPriorityColor(EmergencyPriority priority) {
    switch (priority) {
      case EmergencyPriority.critical:
        return Colors.red;
      case EmergencyPriority.high:
        return Colors.orange;
      case EmergencyPriority.medium:
        return Colors.yellow.shade700;
      case EmergencyPriority.low:
        return Colors.green;
    }
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
