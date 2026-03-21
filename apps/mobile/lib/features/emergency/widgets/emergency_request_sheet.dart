import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/constants/constants.dart';
import 'package:fms/core/theme/app_theme.dart';
import 'package:fms/features/emergency/emergency.dart';
import 'package:fms/utils/map.dart' as map_utils;

/// Emergency type UI configuration with icons and colors.
/// Named EmergencyTypeOption to avoid conflict with model EmergencyType enum.
class EmergencyTypeOption {
  final String value;
  final String label;
  final IconData icon;
  final Color color;

  const EmergencyTypeOption._(this.value, this.label, this.icon, this.color);

  static const List<EmergencyTypeOption> values = [
    EmergencyTypeOption._(
      'active_flood',
      'Active Flood',
      Icons.water_drop,
      Colors.blue,
    ),
    EmergencyTypeOption._(
      'normal_trapped',
      'Trapped/Stranded',
      Icons.warning,
      Colors.orange,
    ),
    EmergencyTypeOption._(
      'medical_support',
      'Medical Emergency',
      Icons.medical_services,
      Colors.red,
    ),
    EmergencyTypeOption._(
      'evacuation',
      'Evacuation',
      Icons.directions_run,
      Colors.deepOrange,
    ),
    EmergencyTypeOption._(
      'others',
      'Other Emergency',
      Icons.emergency,
      Colors.purple,
    ),
  ];

  static EmergencyTypeOption? fromValue(String? value) {
    if (value == null) return null;
    return values.firstWhere(
      (t) => t.value == value,
      orElse: () => values.last,
    );
  }
}

/// Modern emergency request sheet - Uber-style UI
class EmergencyRequestSheet extends ConsumerStatefulWidget {
  const EmergencyRequestSheet({super.key});

  @override
  ConsumerState<EmergencyRequestSheet> createState() =>
      _EmergencyRequestSheetState();
}

class _EmergencyRequestSheetState extends ConsumerState<EmergencyRequestSheet> {
  final _formKey = GlobalKey<FormState>();
  final _peopleController = TextEditingController(text: '1');
  final _messageController = TextEditingController();

  EmergencyTypeOption? _selectedType;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _peopleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedType == null) {
      _showError('Please select an emergency type');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final position = await map_utils.getCurrentPosition();
      final payload = EmergencyPayload(
        type: _selectedType!.value,
        numberOfPeople: int.parse(_peopleController.text),
        message: _messageController.text.trim(),
        location: Location(
          latitude: position.latitude,
          longitude: position.longitude,
        ),
      );

      await ref.read(emergencyRepositoryProvider).trigger(payload);
      // Force fresh emergency state so map/status sheets reflect the new request immediately.
      ref.invalidate(emergencyProvider);

      if (mounted && Navigator.canPop(context)) {
        await Navigator.maybePop(context);
      }
    } catch (e) {
      // Reconcile possible client timeout/network drop where server may have
      // already persisted the emergency.
      final existingEmergency = await ref
          .read(emergencyRepositoryProvider)
          .getMyEmergency();
      if (existingEmergency != null) {
        ref.invalidate(emergencyProvider);
        if (mounted && Navigator.canPop(context)) {
          await Navigator.maybePop(context);
        }
        return;
      }

      if (mounted) {
        setState(() => _isSubmitting = false);
        _showError('Failed to send emergency: $e');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ModernBottomSheet(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            // Header
            Center(
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: scheme.error.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.emergency, size: 36, color: scheme.error),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Emergency SOS',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 26,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Request immediate assistance',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            // Emergency Type Selection
            Text(
              'What type of emergency?',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            _buildTypeGrid(),
            const SizedBox(height: 24),
            // Number of people
            Text(
              'How many people?',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            _buildPeopleSelector(),
            const SizedBox(height: 24),
            // Message (optional)
            Text(
              'Additional details',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _messageController,
              maxLines: 3,
              enabled: !_isSubmitting,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText:
                    'Describe your situation, injuries, or special needs...',
                filled: true,
                fillColor: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(16),
              ),
            ),
            const SizedBox(height: 32),
            // Submit button
            ModernActionButton(
              label: 'Send Emergency Alert',
              icon: Icons.call,
              isDestructive: true,
              isLoading: _isSubmitting,
              onPressed: _submit,
            ),
            const SizedBox(height: 16),
            // Safety note
            Center(
              child: Text(
                'In life-threatening emergencies, call 911 immediately',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: context.textTertiary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeGrid() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: EmergencyTypeOption.values.map((type) {
        final isSelected = _selectedType?.value == type.value;
        return Material(
          color: isSelected
              ? type.color.withValues(alpha: 0.15)
              : context.cardBg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: _isSubmitting
                ? null
                : () => setState(() => _selectedType = type),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              // Two-card grid that adapts to current sheet width without hardcoding breakpoints.
              width: (MediaQuery.of(context).size.width - 60) / 2,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected ? type.color : context.cardBorder,
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    type.icon,
                    size: 28,
                    color: isSelected ? type.color : context.textSecondary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    type.label,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: isSelected ? type.color : context.textPrimary,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPeopleSelector() {
    return Row(
      children: [
        _PeopleButton(
          icon: Icons.remove,
          onPressed: _isSubmitting
              ? null
              : () {
                  final current = int.tryParse(_peopleController.text) ?? 1;
                  // Keep lower bound at 1 to avoid invalid zero-person alerts.
                  if (current > 1) {
                    setState(() {
                      _peopleController.text = (current - 1).toString();
                    });
                  }
                },
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.people, size: 20, color: context.textSecondary),
                const SizedBox(width: 8),
                Text(
                  _peopleController.text,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
        _PeopleButton(
          icon: Icons.add,
          onPressed: _isSubmitting
              ? null
              : () {
                  final current = int.tryParse(_peopleController.text) ?? 1;
                  // Soft-cap to prevent accidental extreme values from rapid taps.
                  if (current < 50) {
                    setState(() {
                      _peopleController.text = (current + 1).toString();
                    });
                  }
                },
        ),
      ],
    );
  }
}

class _PeopleButton extends StatelessWidget {
  const _PeopleButton({required this.icon, this.onPressed});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.cardBg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.cardBorder),
          ),
          child: Icon(icon, color: context.textPrimary),
        ),
      ),
    );
  }
}
