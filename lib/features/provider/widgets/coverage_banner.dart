import 'package:flutter/material.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';

/// Everything the driver needs to invoice a covered job — who pays, under
/// which policy, and the plate the insurer is quoted — kept in one strip so it
/// is on screen from the incoming card until the job is finished. The
/// paperwork outlives the drive, so this never disappears mid-job.
///
/// An escalated request is flagged on the same strip with the distance that
/// brought it here: it reached this driver from OUTSIDE his declared zone, and
/// a driver who isn't told why would read it as a bug and feel tricked into
/// taking it.
class CoverageBanner extends StatelessWidget {
  final TowRequestModel request;

  /// Distance to the customer, shown next to the out-of-zone flag. Omitted
  /// once the driver is already on site, where it says nothing.
  final double? distanceKm;

  const CoverageBanner({
    super.key,
    required this.request,
    this.distanceKm,
  });

  @override
  Widget build(BuildContext context) {
    if (!request.isCovered && !request.isEscalated) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (request.isCovered) _buildCovered(context, l10n),
        if (request.isCovered && request.isEscalated)
          const SizedBox(height: 8),
        if (request.isEscalated) _buildOutsideZone(context, l10n),
      ],
    );
  }

  Widget _buildCovered(BuildContext context, AppLocalizations l10n) {
    final plate = request.vehicleDescription?.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.info.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.shield, size: 18, color: AppColors.info),
              const SizedBox(width: 8),
              Text(
                l10n.insuranceJob,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.info,
                ),
              ),
            ],
          ),
          if (request.payerName != null && request.payerName!.isNotEmpty)
            _line(context, l10n.coveredBy, request.payerName!),
          if (request.policyNumber != null && request.policyNumber!.isNotEmpty)
            _line(context, l10n.policyLabel, request.policyNumber!),
          if (plate != null && plate.isNotEmpty)
            _line(context, l10n.plateNumber, plate),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, String label, String value) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label: ',
            style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOutsideZone(BuildContext context, AppLocalizations l10n) {
    final label = distanceKm == null
        ? l10n.outsideYourZone
        : '${l10n.outsideYourZone} · ${distanceKm!.toStringAsFixed(1)} ${l10n.km}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_off, size: 18, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
