import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/services/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/text_utils.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../../activity/activity_screen.dart';
import '../../home/home_screen.dart';
import '../widgets/coverage_banner.dart';
import 'active_job_screen.dart';
import 'provider_settings_screen.dart';

/// Route names for the pushed provider job screens, so the dashboard shell can
/// pop exactly those (and nothing else, like Settings/Activity) when a job ends.
const String kActiveJobRoute = 'provider/active-job';
const String kServiceRoute = 'provider/service';

/// Main screen for service providers (tow truck operators).
class ProviderHomeScreen extends StatefulWidget {
  /// Optional provider ID to load a specific provider (from registration)
  final int? providerId;
  
  const ProviderHomeScreen({super.key, this.providerId});

  @override
  State<ProviderHomeScreen> createState() => _ProviderHomeScreenState();
}

class _ProviderHomeScreenState extends State<ProviderHomeScreen> {
  late ProviderState _providerState;
  late ApiService _api;
  ProviderStatsModel? _stats;
  bool _isInitialized = false;
  bool _cancelHandled = false;
  bool _approvalHandled = false;
  bool _hadJob = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Listened to (not `read`), so switching language re-runs this and the
    // pinned job notification is rewritten in the new one.
    final languageCode =
        Provider.of<LocaleProvider>(context).locale.languageCode;
    if (!_isInitialized) {
      final appState = context.read<AppState>();
      _api = appState.apiService;
      _providerState = ProviderState(
        apiService: appState.apiService,
        locationService: appState.locationService,
        notifications: context.read<TripNotificationService>(),
        languageCode: languageCode,
      );
      _providerState
          .initialize(providerId: widget.providerId)
          .then((_) => _loadStats());
      _isInitialized = true;
      return;
    }
    _providerState.setLanguage(languageCode);
  }

  /// Fetch the earnings/jobs statistics shown on the dashboard.
  Future<void> _loadStats() async {
    final id = _providerState.currentProviderId;
    if (id == null) return;
    final stats = await _api.getProviderStats(id);
    if (mounted) setState(() => _stats = stats);
  }

  @override
  void dispose() {
    _providerState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _providerState,
      child: Consumer<ProviderState>(
        builder: (context, providerState, _) {
          // The dashboard is ALWAYS shown. An active job appears as a tappable
          // card (tap → full job screen). The single long-lived ProviderState
          // (owned here, never disposed mid-session) keeps its polling timer
          // alive, so the provider still reacts to the customer's confirm/decline
          // whether they're on the dashboard or the job screen.
          if (providerState.jobWasCancelled && !_cancelHandled) {
            _cancelHandled = true;
            WidgetsBinding.instance.addPostFrameCallback(
                (_) => _handleCancelled(context, providerState));
          }

          // Going online was refused because the account isn't approved yet.
          if (providerState.needsApproval && !_approvalHandled) {
            _approvalHandled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _approvalHandled = false;
              if (!mounted) return;
              providerState.clearNeedsApproval();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                      AppLocalizations.of(context).awaitingApprovalMessage),
                ),
              );
            });
          }

          final hasJob = providerState.activeJob != null;

          // When the job ends (completed / reset / cancelled / declined), the
          // shell drives the unwind: pop ONLY the pushed job routes (by name),
          // which reliably returns to the dashboard even if ServiceInProgress is
          // stacked on top of ActiveJobScreen. Settings/Activity are untouched.
          if (_hadJob && !hasJob) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                // Dismiss any dialog/popup sitting on top first — its unnamed
                // route would satisfy the named predicate below and leave a
                // dead dialog over the unwound screens.
                Navigator.of(context, rootNavigator: true)
                    .popUntil((r) => r is! PopupRoute);
                Navigator.of(context).popUntil((r) =>
                    r.settings.name != kActiveJobRoute &&
                    r.settings.name != kServiceRoute);
                // A finished job changes today's earnings — refresh the card.
                _loadStats();
              }
            });
          }
          _hadJob = hasJob;

          return PopScope(
            // Don't let an accidental system-back leave the provider area mid-job.
            canPop: !hasJob,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(AppLocalizations.of(context).finishJobFirst),
                  ),
                );
              }
            },
            child: _buildDashboard(context, providerState),
          );
        },
      ),
    );
  }

  /// The job went away — notify once and clear, regardless of whether the full
  /// job screen is currently open (it auto-pops when activeJob clears).
  ///
  /// A proposal that simply ran out (the customer never answered within 90s and
  /// the server re-advertised the request) is not a rejection and not an error:
  /// it reads as the request waiting for a provider again, so the driver knows
  /// it is back in the pool and can be picked up once more.
  void _handleCancelled(BuildContext context, ProviderState state) {
    final l10n = AppLocalizations.of(context);
    final returnedToPool =
        state.jobEndReason == ProviderJobEndReason.returnedToPool;
    final msg = state.cancellationMessage ??
        (returnedToPool ? l10n.waitingForProvider : l10n.customerCancelled);
    state.handleCancelledJob();
    _cancelHandled = false;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor:
              returnedToPool ? AppColors.info : AppColors.error,
        ),
      );
    }
  }

  void _openActiveJob(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: kActiveJobRoute),
        builder: (_) => ChangeNotifierProvider.value(
          value: _providerState,
          child: const ActiveJobScreen(),
        ),
      ),
    );
  }

  Widget _buildDashboard(BuildContext context, ProviderState providerState) {
    final hasJob = providerState.activeJob != null;
    // Approval gate only applies once a profile is loaded; an in-progress job
    // (e.g. unverified mid-job by the admin) still renders and stays completable.
    final awaitingApproval =
        providerState.currentProvider != null && !providerState.isVerified;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context, providerState),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await providerState.refreshProfile();
                  await _loadStats();
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasJob) ...[
                        // Active job as a tappable card on the dashboard.
                        _buildActiveJobCard(context, providerState),
                        const SizedBox(height: 24),
                        if (providerState.currentProvider != null)
                          _buildStats(context, providerState),
                      ] else if (awaitingApproval) ...[
                        _buildAwaitingApprovalCard(context, providerState),
                        const SizedBox(height: 32),
                        _buildStats(context, providerState),
                      ] else ...[
                        AvailabilityToggle(
                          isAvailable: providerState.isAvailable,
                          isLoading: providerState.isLoading,
                          onChanged: (_) => providerState.toggleAvailability(),
                        ),
                        const SizedBox(height: 32),
                        if (providerState.currentProvider != null)
                          _buildStats(context, providerState),
                        const SizedBox(height: 32),
                        if (providerState.isAvailable) ...[
                          _buildIncomingRequests(context, providerState),
                        ] else ...[
                          _buildOfflineMessage(context),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Shown instead of the availability toggle + requests area while the
  /// account is waiting for admin approval.
  Widget _buildAwaitingApprovalCard(BuildContext context, ProviderState state) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(
            Icons.hourglass_top,
            size: 48,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.awaitingApprovalTitle,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.awaitingApprovalMessage,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            icon: state.isLoading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            label: Text(l10n.checkApprovalStatus),
            onPressed: state.isLoading
                ? null
                : () {
                    state.refreshProfile();
                    _loadStats();
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildActiveJobCard(BuildContext context, ProviderState state) {
    final job = state.activeJob!;
    final l10n = AppLocalizations.of(context);
    final statusLabel = job.status == RequestStatus.awaitingCustomer
        ? l10n.waitingForCustomerConfirm
        : localizedStatusLabel(l10n, job.status, forProvider: true);
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openActiveJob(context),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(job.serviceType?.icon ?? Icons.local_shipping,
                    color: Colors.white),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.activeJob,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(statusLabel,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, ProviderState state) {
    final provider = state.currentProvider;
    final appState = context.read<AppState>();
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Back button
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: colorScheme.outline),
              borderRadius: BorderRadius.circular(12),
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () {
                // Don't abandon an active job by leaving the provider area.
                if (state.activeJob != null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content:
                            Text(AppLocalizations.of(context).finishJobFirst)),
                  );
                  return;
                }
                // When reached via auto-login this is the root route, so there
                // is nothing to pop — fall back to the role-selection home.
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const HomeScreen()),
                  );
                }
              },
            ),
          ),
          const SizedBox(width: 16),

          // Provider info
          if (provider != null) ...[
            Container(
              width: 48,
              height: 48,
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  initialsOf(provider.name),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          provider.name,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ),
                      if (provider.isVerified) ...[
                        const SizedBox(width: 4),
                        Tooltip(
                          message: AppLocalizations.of(context).verified,
                          child: const Icon(
                            Icons.verified,
                            size: 16,
                            color: AppColors.info,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        provider.vehicleType.icon,
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        provider.vehicleType.displayName,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '• ${provider.vehiclePlate}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  if (!provider.isVerified)
                    Text(
                      AppLocalizations.of(context).verificationPending,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
                          ),
                    ),
                ],
              ),
            ),
          ] else
            Expanded(
              child: Text(
                AppLocalizations.of(context).providerDashboard,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          
          // Activity / job history
          if (state.currentProvider != null)
            IconButton(
              icon: const Icon(Icons.history),
              tooltip: AppLocalizations.of(context).activity,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ActivityScreen(providerId: state.currentProviderId),
                ),
              ),
            ),

          // Settings button (lets the provider edit radius / vehicle / plate any time)
          if (state.currentProvider != null)
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: AppLocalizations.of(context).settings,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ChangeNotifierProvider.value(
                      value: _providerState,
                      child: const ProviderSettingsScreen(),
                    ),
                  ),
                );
              },
            ),

          // API status
          if (appState.apiError != null)
            const Icon(Icons.cloud_off, color: AppColors.error, size: 20),
        ],
      ),
    );
  }

  Widget _buildStats(BuildContext context, ProviderState state) {
    final provider = state.currentProvider!;
    final l10n = AppLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.star,
                iconColor: Colors.amber,
                value: provider.completedJobs > 0
                    ? provider.rating.toStringAsFixed(1)
                    : l10n.newProvider,
                label: l10n.rating,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatCard(
                icon: Icons.check_circle,
                iconColor: AppColors.success,
                value: provider.completedJobs.toString(),
                label: l10n.jobs,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatCard(
                icon: Icons.location_on,
                iconColor: AppColors.info,
                value: '${provider.serviceRadiusKm.toInt()}',
                label: l10n.kmRadius,
              ),
            ),
          ],
        ),
        if (_stats != null) ...[
          const SizedBox(height: 12),
          _buildEarningsCard(context, _stats!),
        ],
      ],
    );
  }

  Widget _buildEarningsCard(BuildContext context, ProviderStatsModel stats) {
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
          Row(
            children: [
              const Icon(Icons.payments, color: AppColors.accent, size: 20),
              const SizedBox(width: 8),
              Text(
                l10n.earnings,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _EarningsColumn(
                  amount: stats.earningsToday,
                  jobs: stats.jobsToday,
                  label: l10n.earningsToday,
                  jobsLabel: l10n.jobsToday,
                ),
              ),
              Container(width: 1, height: 44, color: colorScheme.outline),
              Expanded(
                child: _EarningsColumn(
                  amount: stats.earningsWeek,
                  jobs: stats.jobsWeek,
                  label: l10n.earningsWeek,
                  jobsLabel: l10n.jobsWeek,
                ),
              ),
              Container(width: 1, height: 44, color: colorScheme.outline),
              Expanded(
                child: _EarningsColumn(
                  amount: stats.earningsTotal,
                  jobs: stats.jobsTotal,
                  label: l10n.earningsTotal,
                  jobsLabel: l10n.jobsTotal,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIncomingRequests(BuildContext context, ProviderState state) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              l10n.incomingRequests,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (state.incomingRequests.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  state.incomingRequests.length.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const Spacer(),
            // Manual refresh button
            IconButton(
              icon: const Icon(Icons.refresh, color: AppColors.accent),
              onPressed: () {
                state.refreshRequests();
                _loadStats();
              },
              tooltip: l10n.retry,
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (state.incomingRequests.isEmpty)
          _buildEmptyState(
            context,
            icon: Icons.hourglass_empty,
            title: l10n.noRequestsYet,
            subtitle: l10n.waitingForCustomers,
          )
        else
          ...state.incomingRequests.map(
            (request) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _IncomingRequestCard(
                request: request,
                currentProvider: state.currentProvider!,
                onAccept: () async {
                  // The price travels with the proposal, so it is agreed
                  // first: backing out of the dialog abandons the accept
                  // without a single server call. On a covered job the amount
                  // goes to the insurer, not the customer, so the dialog says
                  // so instead of asking for a price they would never see.
                  final fare =
                      await askAcceptFare(context, covered: request.isCovered);
                  if (fare == null || !context.mounted) return;
                  final success =
                      await state.acceptRequest(request, fare: fare);
                  if (!context.mounted) return;
                  final error = state.lastActionError;
                  final priceMissing = error == 'fare_required';
                  // The insurer behind this job has not approved this truck —
                  // a generic failure would read as a bug in the app.
                  final notApproved = error == 'payer_not_approved';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(success
                          ? (priceMissing
                              ? l10n.priceNotSet
                              : l10n.requestAccepted)
                          : notApproved
                              ? l10n.payerNotApproved
                              : priceMissing
                                  ? l10n.priceRequiredToAccept
                                  : l10n.error),
                      backgroundColor: success
                          ? (priceMissing
                              ? AppColors.warning
                              : AppColors.success)
                          : AppColors.error,
                    ),
                  );
                  // Jump straight into the job we just accepted.
                  if (success) _openActiveJob(context);
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildOfflineMessage(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _buildEmptyState(
      context,
      icon: Icons.cloud_off,
      title: l10n.youreOffline,
      subtitle: l10n.toggleToReceiveRequests,
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: 48,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _EarningsColumn extends StatelessWidget {
  final double amount;
  final int jobs;
  final String label;
  final String jobsLabel;

  const _EarningsColumn({
    required this.amount,
    required this.jobs,
    required this.label,
    required this.jobsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${amount.toStringAsFixed(3)} ${AppLocalizations.of(context).omr}',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '$jobs · $jobsLabel',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline),
      ),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _IncomingRequestCard extends StatelessWidget {
  final TowRequestModel request;
  final ServiceProviderModel currentProvider;
  final VoidCallback onAccept;

  const _IncomingRequestCard({
    required this.request,
    required this.currentProvider,
    required this.onAccept,
  });

  Widget _infoChip(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String label,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final date =
        '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  @override
  Widget build(BuildContext context) {
    final distance = currentProvider.distanceToUser(request.pickupLocation);
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.accent, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.1),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with urgency indicator
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning, size: 16, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      'REQUEST #${request.id}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (request.photoUrl != null) ...[
                Icon(Icons.photo_camera,
                    size: 20, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
              ],
              Text(
                '${distance.toStringAsFixed(1)} km',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Who pays, under which policy, on which plate — and, when the
          // request was escalated, why it reached a truck outside its zone.
          if (request.isCovered || request.isEscalated) ...[
            CoverageBanner(request: request, distanceKm: distance),
            const SizedBox(height: 12),
          ],

          // Service type / fare / schedule chips
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (request.serviceType != null)
                  _infoChip(
                    context,
                    icon: request.serviceType!.icon,
                    iconColor: AppColors.primary,
                    label: request.serviceType!.label,
                  ),
                if (request.estimatedFare != null)
                  _infoChip(
                    context,
                    icon: Icons.payments,
                    iconColor: AppColors.success,
                    label:
                        '${request.estimatedFare!.toStringAsFixed(3)} ${AppLocalizations.of(context).omr}',
                  ),
                if (request.scheduledAt != null)
                  _infoChip(
                    context,
                    icon: Icons.schedule,
                    iconColor: AppColors.info,
                    label:
                        '${AppLocalizations.of(context).scheduledFor} ${_formatDateTime(request.scheduledAt!)}',
                  ),
              ],
            ),
          ),

          // Location
          Row(
            children: [
              const Icon(
                Icons.location_on,
                color: AppColors.userMarker,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${request.pickupLocation.latitude.toStringAsFixed(4)}, ${request.pickupLocation.longitude.toStringAsFixed(4)}',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),

          // On a covered job the banner above already carries the plate.
          if (request.vehicleDescription != null && !request.isCovered) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.directions_car,
                  color: colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  request.vehicleDescription!,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ],

          if (request.problemDescription != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  color: colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    request.problemDescription!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 20),

          // Accept button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onAccept,
              icon: const Icon(Icons.check),
              label: Text(AppLocalizations.of(context).acceptJob),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
