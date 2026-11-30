import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/language_switcher.dart';
import '../../requester/screens/location_picker_screen.dart';
import '../widgets/coverage_banner.dart';
import 'active_job_screen.dart'
    show
        buildChatIcon,
        canSetFare,
        ensureFareProposed,
        openCustomerChat,
        showJobActionError,
        showRateCustomerDialog,
        showSetFareDialog;
import 'provider_home_screen.dart' show kServiceRoute;

/// Opens once the provider taps "I've Arrived". This is where the actual
/// service happens: either on-site assistance (tire, battery, fuel) or towing
/// the vehicle to a destination. The provider finishes here, which closes the
/// job and returns them to "available".
class ServiceInProgressScreen extends StatefulWidget {
  const ServiceInProgressScreen({super.key});

  @override
  State<ServiceInProgressScreen> createState() =>
      _ServiceInProgressScreenState();
}

class _ServiceInProgressScreenState extends State<ServiceInProgressScreen> {
  bool _towMode = false;
  LocationModel? _destination;
  Timer? _ticker;
  Duration _elapsed = Duration.zero;
  bool _starting = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    // A customer-chosen drop-off pre-selects tow mode with that destination
    // (the provider can still override it via the picker).
    final dropoff = context.read<ProviderState>().activeJob?.dropoffLocation;
    if (dropoff != null) {
      _towMode = true;
      _destination = dropoff;
    }
    // Count up the service duration for the provider's reference.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String get _elapsedLabel {
    final m = _elapsed.inMinutes.toString().padLeft(2, '0');
    final s = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _pickDestination() async {
    final dest = await Navigator.of(context).push<LocationModel>(
      // Named so the dashboard-shell unwind pops it too if the job ends while
      // the destination picker is open (it sits above the job routes).
      MaterialPageRoute(
        settings: const RouteSettings(name: kServiceRoute),
        builder: (_) => const LocationPickerScreen(),
      ),
    );
    if (dest != null && mounted) setState(() => _destination = dest);
  }

  Future<void> _navigate(TowRequestModel job) async {
    // Navigate to the destination if towing, else to the customer.
    final target = _towMode && _destination != null
        ? _destination!
        : job.pickupLocation;
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${target.latitude},${target.longitude}&travelmode=driving',
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {/* ignore — provider can use the in-app map */}
  }

  /// A refused start (closed job, dropped connection) has to say so — the
  /// button otherwise just sits there while the status never changes. Only one
  /// start may be in flight: Arrived->InProgress is accepted once, so a repeat
  /// 400s and would report a failure on a service that did start.
  Future<void> _handleStartService(ProviderState state) async {
    if (_starting) return;
    setState(() => _starting = true);
    final ok = await state.startJob();
    if (!mounted) return;
    setState(() => _starting = false);
    if (ok) return;
    await showJobActionError(context, state: state);
  }

  Future<void> _finish(ProviderState state) async {
    if (_finishing) return;
    final l10n = AppLocalizations.of(context);
    if (!await ensureFareProposed(context, state: state)) return;
    if (!mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.finishJob),
        content: Text(l10n.confirmComplete),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.notYet),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.yesComplete),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _finishing = true);
    final requestId = int.tryParse(state.activeJob?.id ?? '');
    final api = context.read<AppState>().apiService;
    // Completing the job marks the provider available again on the backend and
    // increments their completed-jobs count.
    final ok = await state.completeJob();
    if (!mounted) return;
    if (!ok) {
      // Don't unwind as if finished — the backend job is still in progress.
      setState(() => _finishing = false);
      await showJobActionError(context, state: state);
      return;
    }
    if (requestId != null) {
      await showRateCustomerDialog(context, api: api, requestId: requestId);
    }
    if (!mounted) return;
    // Clear the active job + resume listening on the SAME long-lived state.
    // Nulling activeJob triggers the dashboard shell to pop the job routes
    // (this screen + ActiveJobScreen) back to the dashboard — no manual pop.
    await state.resetJob();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Consumer<ProviderState>(
      builder: (context, state, _) {
        final job = state.activeJob;
        if (job == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: Theme.of(context).colorScheme.surface,
            elevation: 0,
            automaticallyImplyLeading: false,
            title: Text(l10n.serviceInProgress),
            actions: [
              IconButton(
                icon: buildChatIcon(
                  unread: state.unreadMessages,
                  color: AppColors.primary,
                ),
                onPressed: () => openCustomerChat(context, state, job),
                tooltip: l10n.chatWithCustomer,
              ),
              const LanguageSwitcherAction(),
            ],
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Timer
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Text(l10n.serviceDuration,
                          style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 4),
                      Text(
                        _elapsedLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Customer / problem
                _infoCard(context, state, job),
                const SizedBox(height: 20),

                // The 100m geofence opened this screen on its own — say so, so
                // the driver knows the arrival was recorded and isn't left
                // looking for an "I've arrived" step that already happened.
                if (state.arrivalWasAutomatic &&
                    job.status == RequestStatus.arrived) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.success.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.my_location,
                            color: AppColors.success, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n.arrivedAutomatically,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                Text(l10n.chooseServiceType,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _typeChip(
                        label: l10n.onSiteAssistance,
                        icon: Icons.build,
                        selected: !_towMode,
                        onTap: () => setState(() => _towMode = false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _typeChip(
                        label: l10n.towToDestination,
                        icon: Icons.local_shipping,
                        selected: _towMode,
                        onTap: () => setState(() => _towMode = true),
                      ),
                    ),
                  ],
                ),

                if (_towMode) ...[
                  const SizedBox(height: 16),
                  if (job.dropoffLocation != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.destinationMarker
                            .withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.destinationMarker
                              .withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.flag,
                              color: AppColors.destinationMarker),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.dropoffLocation,
                                  style:
                                      Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  job.dropoffLocation!.address ??
                                      '${job.dropoffLocation!.latitude.toStringAsFixed(4)}, ${job.dropoffLocation!.longitude.toStringAsFixed(4)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  OutlinedButton.icon(
                    icon: const Icon(Icons.place),
                    label: Text(
                      _destination == null
                          ? l10n.setDestination
                          : _destination!.address ??
                              '${_destination!.latitude.toStringAsFixed(4)}, ${_destination!.longitude.toStringAsFixed(4)}',
                    ),
                    onPressed: _pickDestination,
                  ),
                ],

                const SizedBox(height: 16),
                OutlinedButton.icon(
                  icon: const Icon(Icons.navigation),
                  label: Text(l10n.openNavigation),
                  onPressed: () => _navigate(job),
                ),

                const SizedBox(height: 32),
                if (job.status == RequestStatus.arrived) ...[
                  SizedBox(
                    height: 56,
                    child: ElevatedButton.icon(
                      icon: _starting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2))
                          : const Icon(Icons.play_arrow),
                      label: Text(l10n.startService),
                      style: ElevatedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed:
                          _starting ? null : () => _handleStartService(state),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (job.estimatedFare == null) ...[
                  _fareRequiredNotice(context, state, job),
                  const SizedBox(height: 12),
                ],
                SizedBox(
                  height: 56,
                  child: ElevatedButton.icon(
                    icon: _finishing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.flag),
                    label: Text(l10n.finishService),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _finishing || job.estimatedFare == null
                        ? null
                        : () => _finish(state),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _infoCard(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Payer, policy and plate stay in reach while the job is worked —
          // this is the screen the driver is on when he writes the invoice.
          if (job.isCovered || job.isEscalated) ...[
            CoverageBanner(request: job),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              const Icon(Icons.location_on, color: AppColors.userMarker),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  job.pickupLocation.address ?? l10n.customerLocation,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (job.problemDescription != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline,
                    color: colorScheme.onSurfaceVariant, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(job.problemDescription!)),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.payments,
                  color: colorScheme.onSurfaceVariant, size: 20),
              const SizedBox(width: 8),
              Text(job.isCovered ? l10n.amountToInvoice : l10n.proposedPrice),
              const Spacer(),
              Text(
                job.estimatedFare != null
                    ? '${job.estimatedFare!.toStringAsFixed(3)} ${l10n.omr}'
                    : l10n.priceNotSet,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: job.estimatedFare != null
                      ? AppColors.primary
                      : colorScheme.onSurfaceVariant,
                ),
              ),
              if (canSetFare(job.status) && job.estimatedFare != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit, size: 18),
                  onPressed: () =>
                      showSetFareDialog(context, state: state, job: job),
                  tooltip: l10n.updateEstimatedPrice,
                ),
              ],
            ],
          ),
          if (canSetFare(job.status) && job.estimatedFare == null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.edit, size: 18),
                label: Text(l10n.setEstimatedPrice),
                onPressed: () =>
                    showSetFareDialog(context, state: state, job: job),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Shown next to the finish button while no price has been proposed: the
  /// backend rejects completion until then, so the driver gets the reason and
  /// the entry point in one place.
  Widget _fareRequiredNotice(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.payments, color: AppColors.warning, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.priceNotSet,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.payments, size: 18),
              label: Text(l10n.setEstimatedPrice),
              onPressed: () =>
                  showSetFareDialog(context, state: state, job: job),
            ),
          ),
        ],
      ),
    );
  }

  Widget _typeChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accent.withValues(alpha: 0.1)
              : colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.accent : colorScheme.outline,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
                icon,
                color: selected
                    ? AppColors.accent
                    : colorScheme.onSurfaceVariant),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? AppColors.accent : colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
