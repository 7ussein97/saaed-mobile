import 'package:flutter/material.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/payer_model.dart';
import '../../data/models/service_type.dart';

/// Horizontal "Select Service" picker shown to the customer (Stitch request_help).
/// Single-select, large 96px touch tiles, the selected one highlighted in the
/// Safety-Orange container colour.
class ServiceSelector extends StatelessWidget {
  final ServiceType? selected;
  final ValueChanged<ServiceType> onSelected;

  const ServiceSelector({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: ServiceType.values.length,
        separatorBuilder: (context, index) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final type = ServiceType.values[i];
          final isSelected = type == selected;
          return GestureDetector(
            onTap: () => onSelected(type),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 100,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.surfaceContainerHighest
                    : colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.outline,
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.surfaceContainerHighest,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      type.icon,
                      color: isSelected
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                      size: 24,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    type.labelFor(l10n),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? colorScheme.onSurface
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Vertical "Offered Services" checklist shown to the provider (Stitch
/// provider_settings). Multi-select rows with a checkbox + icon + label.
class OfferedServicesChecklist extends StatelessWidget {
  final Set<ServiceType> selected;
  final ValueChanged<Set<ServiceType>> onChanged;

  const OfferedServicesChecklist({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  void _toggle(ServiceType type) {
    final next = Set<ServiceType>.from(selected);
    if (!next.add(type)) next.remove(type);
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: ServiceType.values
          .map((type) => _ChecklistRow(
                checked: selected.contains(type),
                icon: type.icon,
                label: type.labelFor(l10n),
                onTap: () => _toggle(type),
              ))
          .toList(),
    );
  }
}

/// The same checklist over the canonical payer list: the insurers and auto
/// clubs that have approved this provider as a vendor.
///
/// An approval is granted, never assumed, so an empty selection is the exact
/// OPPOSITE of [OfferedServicesChecklist] — it means no insurance work at all.
/// A driver who silently receives no covered jobs would read that as a bug, so
/// the empty state says it out loud instead of staying quiet.
class ApprovedPayersChecklist extends StatelessWidget {
  final List<PayerModel> payers;
  final Set<int> selected;
  final ValueChanged<Set<int>> onChanged;

  const ApprovedPayersChecklist({
    super.key,
    required this.payers,
    required this.selected,
    required this.onChanged,
  });

  void _toggle(int payerId) {
    final next = Set<int>.from(selected);
    if (!next.add(payerId)) next.remove(payerId);
    onChanged(next);
  }

  static IconData _iconFor(String type) {
    switch (type.toLowerCase()) {
      case 'autoclub':
        return Icons.card_membership;
      case 'other':
        return Icons.account_balance;
      default:
        return Icons.shield_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...payers.map((payer) => _ChecklistRow(
              checked: selected.contains(payer.id),
              icon: _iconFor(payer.type),
              label: payer.name,
              onTap: () => _toggle(payer.id),
            )),
        if (selected.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline,
                    size: 18, color: AppColors.warning),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.noInsuranceWork,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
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

/// One multi-select row — the shared body of [OfferedServicesChecklist] and
/// [ApprovedPayersChecklist], so both lists look and behave identically.
class _ChecklistRow extends StatelessWidget {
  final bool checked;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ChecklistRow({
    required this.checked,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: checked ? colorScheme.primary : colorScheme.outline,
              width: checked ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              _CheckBox(checked: checked),
              const SizedBox(width: 16),
              Icon(icon, color: colorScheme.onSurface, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckBox extends StatelessWidget {
  final bool checked;
  const _CheckBox({required this.checked});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: checked ? colorScheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: checked ? colorScheme.primary : colorScheme.onSurfaceVariant,
          width: 2,
        ),
      ),
      child: checked
          ? Icon(Icons.check, color: colorScheme.onPrimary, size: 16)
          : null,
    );
  }
}
