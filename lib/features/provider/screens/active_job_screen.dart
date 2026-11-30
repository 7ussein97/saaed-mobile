import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/services/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../../chat/chat_screen.dart';
import '../widgets/coverage_banner.dart';
import 'provider_home_screen.dart' show kServiceRoute;
import 'service_in_progress_screen.dart';

/// Screen for managing an active towing job.
/// 
/// Shows:
/// - Map with user location and route
/// - Job details
/// - Status progression buttons
/// - Cancellation detection
class ActiveJobScreen extends StatefulWidget {
  const ActiveJobScreen({super.key});

  @override
  State<ActiveJobScreen> createState() => _ActiveJobScreenState();
}

class _ActiveJobScreenState extends State<ActiveJobScreen> {
  bool _mapExpanded = false;
  bool _openedServiceScreen = false;
  bool _markingArrived = false;
  bool _completing = false;

  @override
  Widget build(BuildContext context) {
    return Consumer<ProviderState>(
      builder: (context, providerState, _) {
        final job = providerState.activeJob;

        // The job ended (completed / reset / cancelled / declined). The dashboard
        // shell pops this route (and any stacked ServiceInProgress) by name, so
        // we just show a brief spinner until that happens.
        if (job == null || providerState.jobWasCancelled) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // Once arrived, the actual service begins — open the dedicated
        // service screen (on-site help vs tow-to-destination).
        if ((job.status == RequestStatus.arrived ||
                job.status == RequestStatus.inProgress) &&
            !_openedServiceScreen) {
          _openedServiceScreen = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final ps = context.read<ProviderState>();
            Navigator.of(context).push(
              MaterialPageRoute(
                settings: const RouteSettings(name: kServiceRoute),
                builder: (_) => ChangeNotifierProvider.value(
                  value: ps,
                  child: const ServiceInProgressScreen(),
                ),
              ),
            );
          });
        }

        return Scaffold(
          body: Stack(
            children: [
              // Map showing the REAL route to the customer (or, while towing,
              // to the drop-off). The driver's marker follows their live GPS;
              // the route is genuine OSRM road geometry.
              AppMap(
                // The customer's vehicle, not the driver's own position: it
                // gets the car pin, and the driver is the truck marker.
                pickupLocation: job.pickupLocation,
                providerLocation: providerState.currentProvider?.currentLocation,
                dropoffLocation: job.dropoffLocation,
                routeStart: providerState.currentProvider?.currentLocation,
                routeEnd: job.status == RequestStatus.inProgress &&
                        job.dropoffLocation != null
                    ? job.dropoffLocation
                    : job.pickupLocation,
                showUserMarker: false,
                showPickupMarker: true,
                showProviderMarker: true,
                showRoute: job.status == RequestStatus.accepted ||
                    job.status == RequestStatus.arrived ||
                    job.status == RequestStatus.inProgress,
                showRouteInfo: job.status == RequestStatus.accepted ||
                    job.status == RequestStatus.arrived ||
                    job.status == RequestStatus.inProgress,
                preserveCameraPosition: true,
                followProvider: true,
                minimizable: true,
                initiallyExpanded: false,
                onExpandedChanged: (e) => setState(() => _mapExpanded = e),
                attributionOnTop: true,
              ),

              // Top bar
              Positioned(
                top: MediaQuery.of(context).padding.top + 16,
                left: 16,
                right: 16,
                child: _buildTopBar(context, providerState, job),
              ),

              // Bottom panel — hidden when the map is expanded to "entire map".
              if (!_mapExpanded)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildBottomPanel(context, providerState, job),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final chatOpen = job.status == RequestStatus.awaitingCustomer ||
        job.status == RequestStatus.accepted ||
        job.status == RequestStatus.arrived ||
        job.status == RequestStatus.inProgress;
    return Row(
      children: [
        // Status badge. It yields to the buttons beside it rather than pushing
        // them off a narrow screen — the status is also spelled out in the
        // panel below, the buttons exist nowhere else.
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: statusTone(context, job.status),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      job.status.labelFor(l10n),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const LanguageSwitcher(),
        const SizedBox(width: 12),
        // Chat with the customer
        if (chatOpen) ...[
          Container(
            decoration: BoxDecoration(
              color: colorScheme.surface,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: IconButton(
              icon: buildChatIcon(
                unread: state.unreadMessages,
                color: colorScheme.primary,
              ),
              onPressed: () => openCustomerChat(context, state, job),
              tooltip: l10n.chatWithCustomer,
            ),
          ),
          const SizedBox(width: 12),
        ],
        // Navigate button
        Container(
          decoration: BoxDecoration(
            color: colorScheme.primary,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: colorScheme.primary.withValues(alpha: 0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IconButton(
            icon: Icon(Icons.navigation, color: colorScheme.onPrimary),
            onPressed: () => _openNavigation(context, job),
            tooltip: l10n.navigate,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomPanel(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Job details
          _buildJobDetails(context, state, job),

          const SizedBox(height: 24),

          // Status-based action button
          _buildActionButton(context, state, job),
        ],
      ),
    );
  }

  Widget _buildJobDetails(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final distance = state.currentProvider?.distanceToUser(job.pickupLocation);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          // The billing details stay on screen for the whole job — the driver
          // needs the payer, the policy and the plate for his paperwork long
          // after he has stopped looking at the map.
          if (job.isCovered || job.isEscalated) ...[
            CoverageBanner(request: job, distanceKm: distance),
            const SizedBox(height: 16),
          ],

          // Location
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.userMarker.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.location_on,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.pickupLocation,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      job.pickupLocation.address ?? l10n.customerLocation,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (distance != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${distance.toStringAsFixed(1)} ${l10n.km}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),

          if (job.dropoffLocation != null) ...[
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.destinationMarker.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.flag,
                    color: AppColors.destinationMarker,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.dropoffLocation,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        job.dropoffLocation!.address ??
                            '${job.dropoffLocation!.latitude.toStringAsFixed(4)}, ${job.dropoffLocation!.longitude.toStringAsFixed(4)}',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(
                Icons.payments,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                job.isCovered ? l10n.amountToInvoice : l10n.proposedPrice,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const Spacer(),
              Text(
                job.estimatedFare != null
                    ? '${job.estimatedFare!.toStringAsFixed(3)} ${l10n.omr}'
                    : l10n.priceNotSet,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: job.estimatedFare != null
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),

          if (canSetFare(job.status)) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.edit, size: 18),
                label: Text(
                  job.estimatedFare == null
                      ? l10n.setEstimatedPrice
                      : l10n.updateEstimatedPrice,
                ),
                onPressed: () =>
                    showSetFareDialog(context, state: state, job: job),
              ),
            ),
          ],

          // Already shown as the plate on the coverage banner above.
          if (job.vehicleDescription != null && !job.isCovered) ...[
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  Icons.directions_car,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Text(
                  job.vehicleDescription!,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
          ],

          if (job.photoUrl != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.photo_camera,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.photoOfVehicle,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                GestureDetector(
                  onTap: () => _openPhotoViewer(context, job.photoUrl!),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      '${ApiConstants.serverRoot}${job.photoUrl!}',
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.broken_image,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (job.problemDescription != null) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    job.problemDescription!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButton(
    BuildContext context,
    ProviderState state,
    TowRequestModel job,
  ) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final fareSet = job.estimatedFare != null;

    switch (job.status) {
      // Mutual accept: we proposed, now waiting for the customer to confirm.
      case RequestStatus.awaitingCustomer:
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border:
                Border.all(color: colorScheme.primary.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: colorScheme.primary),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  l10n.waitingForCustomerConfirm,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        );

      case RequestStatus.accepted:
        return Column(
          children: [
            EmergencyButton(
              label: l10n.iveArrived,
              icon: Icons.location_on,
              backgroundColor: AppColors.success,
              isLoading: _markingArrived,
              onPressed: _markingArrived
                  ? null
                  : () => _handleMarkArrived(context, state),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tapWhenArrived,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );

      // Once arrived, the only remaining step is to finish the service after
      // assisting the customer. No confusing "On Duty"/"Start Towing" steps.
      case RequestStatus.arrived:
      case RequestStatus.inProgress:
        // The server flips Accepted → Arrived from the streamed GPS, so the
        // step is usually already done by the time the driver looks: confirm
        // it instead of asking for a tap that would change nothing.
        final autoArrived = state.arrivalWasAutomatic &&
            job.status == RequestStatus.arrived;
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    autoArrived ? Icons.my_location : Icons.check_circle,
                    color: AppColors.success,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      autoArrived
                          ? '${l10n.arrivedAutomatically}\n${l10n.arrivedAtCustomer}'
                          : l10n.arrivedAtCustomer,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            EmergencyButton(
              label: l10n.finishService,
              icon: Icons.flag,
              backgroundColor: AppColors.success,
              isLoading: _completing,
              onPressed: fareSet && !_completing
                  ? () => _showFinishConfirmation(context, state)
                  : null,
            ),
            if (!fareSet) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.payments,
                    size: 16,
                    color: warningTone(context),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      l10n.priceNotSet,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: warningTone(context),
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                icon: const Icon(Icons.edit, size: 18),
                label: Text(l10n.setEstimatedPrice),
                onPressed: () =>
                    showSetFareDialog(context, state: state, job: job),
              ),
            ],
          ],
        );

      case RequestStatus.completed:
        return Column(
          children: [
            const Icon(
              Icons.check_circle,
              color: AppColors.success,
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.jobCompleted,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.greatWorkNextJob,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            EmergencyButton(
              label: l10n.backToDashboard,
              icon: Icons.home,
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              onPressed: () => _handleBackToDashboard(context, state),
            ),
          ],
        );

      default:
        return const SizedBox.shrink();
    }
  }

  /// The backend can refuse the arrival (closed job, dropped connection), and a
  /// driver on flaky data must never be left with a button that looks dead.
  /// Only one arrival may be in flight: the backend accepts Accepted->Arrived
  /// once and 400s the repeat, which would report a failure over the service
  /// screen the first tap opened.
  Future<void> _handleMarkArrived(
    BuildContext context,
    ProviderState state,
  ) async {
    if (_markingArrived) return;
    setState(() => _markingArrived = true);
    final ok = await state.markArrived();
    if (!mounted) return;
    setState(() => _markingArrived = false);
    if (ok) return;
    if (!context.mounted) return;
    await showJobActionError(context, state: state);
  }

  /// A completion is dispatched at most once per job: the dialog closes as the
  /// PATCH goes out, so without the latch the finish button stays live and a
  /// second completion would race the first.
  Future<void> _showFinishConfirmation(
    BuildContext context,
    ProviderState state,
  ) async {
    if (_completing) return;
    if (!await ensureFareProposed(context, state: state)) return;
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.finishJob),
        content: Text(
          l10n.confirmComplete,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.notYet),
          ),
          ElevatedButton(
            onPressed: () async {
              if (_completing) return;
              setState(() => _completing = true);
              Navigator.of(dialogContext).pop();
              final requestId = int.tryParse(state.activeJob?.id ?? '');
              final api = context.read<AppState>().apiService;
              final ok = await state.completeJob();
              if (!mounted) return;
              setState(() => _completing = false);
              if (!context.mounted) return;
              if (!ok) {
                await showJobActionError(context, state: state);
                return;
              }
              if (requestId != null) {
                await showRateCustomerDialog(
                  context,
                  api: api,
                  requestId: requestId,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
            ),
            child: Text(l10n.yesComplete),
          ),
        ],
      ),
    );
  }

  void _openPhotoViewer(BuildContext context, String photoUrl) {
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: kServiceRoute),
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
          ),
          body: Center(
            child: InteractiveViewer(
              child: Image.network(
                '${ApiConstants.serverRoot}$photoUrl',
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.broken_image,
                  color: Colors.white54,
                  size: 64,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openNavigation(BuildContext context, TowRequestModel job) async {
    final l10n = AppLocalizations.of(context);
    // While towing, navigate to the customer-chosen drop-off; otherwise to the
    // customer's pickup point.
    final target = job.status == RequestStatus.inProgress &&
            job.dropoffLocation != null
        ? job.dropoffLocation!
        : job.pickupLocation;
    final lat = target.latitude;
    final lng = target.longitude;

    // Universal Google Maps directions link — opens the Google/Apple Maps app
    // (or browser) with turn-by-turn navigation.
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
    );

    final messenger = ScaffoldMessenger.of(context);
    try {
      final launched =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        messenger.showSnackBar(
          SnackBar(content: Text('${l10n.navigateTo}: $lat, $lng')),
        );
      }
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text('${l10n.navigateTo}: $lat, $lng')),
      );
    }
  }

  Future<void> _handleBackToDashboard(BuildContext context, ProviderState state) async {
    final l10n = AppLocalizations.of(context);
    // Show dialog to update location
    final shouldUpdateLocation = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.updateLocationQuestion),
        content: Text(
          l10n.updateLocationDesc,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.keepOldLocation),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.primary,
              foregroundColor: Theme.of(dialogContext).colorScheme.onPrimary,
            ),
            child: Text(l10n.updateLocation),
          ),
        ],
      ),
    );

    if (!context.mounted) return;

    if (shouldUpdateLocation == true) {
      // Get current location from AppState
      final appState = context.read<AppState>();
      await appState.refreshLocation();
      
      final location = appState.currentLocation;
      if (location != null) {
        await state.resetJob(
          newLatitude: location.latitude,
          newLongitude: location.longitude,
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.locationUpdated),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } else {
        await state.resetJob();
      }
    } else {
      await state.resetJob();
    }
    // resetJob() clears the active job + resumes listening on the SAME state,
    // so the shell (ProviderHomeScreen) swaps back to the dashboard. No nav.
  }
}

/// Chat icon carrying the unread-message count. Shared by the provider job
/// screens so both badges look and behave the same.
Widget buildChatIcon({required int unread, required Color color}) {
  return Stack(
    clipBehavior: Clip.none,
    children: [
      Icon(Icons.chat_bubble_outline, color: color),
      if (unread > 0)
        Positioned(
          top: -4,
          right: -4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            constraints: const BoxConstraints(minWidth: 16),
            decoration: BoxDecoration(
              color: AppColors.error,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$unread',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
        ),
    ],
  );
}

/// Open the chat with the customer, muting the badge while it is on screen and
/// reconciling the count once it closes.
Future<void> openCustomerChat(
  BuildContext context,
  ProviderState state,
  TowRequestModel job,
) async {
  final requestId = int.tryParse(job.id);
  if (requestId == null) return;
  final api = context.read<AppState>().apiService;
  state.setChatOpen(true);
  await Navigator.of(context).push(
    MaterialPageRoute(
      // Named so the dashboard-shell unwind pops the chat too if the job
      // ends while it is open.
      settings: const RouteSettings(name: kServiceRoute),
      builder: (_) => ChatScreen(
        requestId: requestId,
        isProvider: true,
        api: api,
        realtime: state.realtime,
        peerName: job.userId,
      ),
    ),
  );
  state.setChatOpen(false);
  state.refreshUnread();
}

/// The price is agreed with the customer in chat, so it can be proposed (and
/// revised) from the moment we propose ourselves until the job is finished.
bool canSetFare(RequestStatus status) =>
    status == RequestStatus.awaitingCustomer ||
    status == RequestStatus.accepted ||
    status == RequestStatus.arrived ||
    status == RequestStatus.inProgress;

/// Ask the driver for an amount in OMR, enforcing the agreed 0.5..500 range.
/// Returns null when the dialog was dismissed — callers must then do nothing at
/// all (no server call, no state change). [confirmLabel] is rebuilt as the
/// driver types, so a button can carry the price it is about to commit to.
Future<double?> askForFare(
  BuildContext context, {
  double? initial,
  required String title,
  required String Function(double? amount) confirmLabel,
  required String invalidMessage,
}) async {
  final controller = TextEditingController(
    text: initial?.toStringAsFixed(3) ?? '',
  );
  String? errorText;

  double? parsed() {
    final value = double.tryParse(controller.text.trim().replaceAll(',', '.'));
    if (value == null || value < 0.5 || value > 500) return null;
    return value;
  }

  final amount = await showDialog<double>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) {
        final l10n = AppLocalizations.of(dialogContext);
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setDialogState(() => errorText = null),
            decoration: InputDecoration(
              labelText: l10n.priceOmr,
              errorText: errorText,
              suffixText: l10n.omr,
              filled: true,
              fillColor:
                  Theme.of(dialogContext).colorScheme.surfaceContainerHighest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                MaterialLocalizations.of(dialogContext).cancelButtonLabel,
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.primary,
                foregroundColor: Theme.of(dialogContext).colorScheme.onPrimary,
              ),
              onPressed: () {
                final value = parsed();
                if (value == null) {
                  setDialogState(() => errorText = invalidMessage);
                  return;
                }
                Navigator.of(dialogContext).pop(value);
              },
              child: Text(confirmLabel(parsed())),
            ),
          ],
        );
      },
    ),
  );

  controller.dispose();
  return amount;
}

/// Ask for the price BEFORE proposing ourselves to the customer: the backend
/// stores it together with the `AwaitingCustomer` flip, so the card the
/// customer decides on always shows what the job costs. Null means the driver
/// backed out of the accept — nothing is sent.
///
/// On a [covered] job the customer pays nothing: the same amount is what the
/// driver will invoice the insurer, so the dialog is titled that way.
Future<double?> askAcceptFare(BuildContext context, {bool covered = false}) {
  final l10n = AppLocalizations.of(context);
  return askForFare(
    context,
    title: covered ? l10n.amountToInvoice : l10n.setPriceToAccept,
    confirmLabel: (amount) => amount == null
        ? l10n.acceptJob
        : l10n.acceptWithPrice('${amount.toStringAsFixed(3)} ${l10n.omr}'),
    invalidMessage: l10n.priceRequiredToAccept,
  );
}

/// Ask for the estimated price in OMR and push it to the backend. Returns true
/// once the backend accepted a price. This is the later-revision path (PATCH
/// {id}/fare); the first price is agreed at accept time. Shared by
/// [ActiveJobScreen] and [ServiceInProgressScreen].
Future<bool> showSetFareDialog(
  BuildContext context, {
  required ProviderState state,
  required TowRequestModel job,
}) async {
  final l10n = AppLocalizations.of(context);
  final amount = await askForFare(
    context,
    initial: job.estimatedFare,
    title: job.estimatedFare == null
        ? l10n.setEstimatedPrice
        : l10n.updateEstimatedPrice,
    confirmLabel: (_) => l10n.save,
    invalidMessage: l10n.invalidAmount,
  );
  if (amount == null) return false;

  final ok = await state.setFare(amount);
  if (!context.mounted) return ok;
  if (!ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.error), backgroundColor: AppColors.error),
    );
  }
  return ok;
}

/// Report a job action the backend refused, using the code it returned. A
/// missing price is the one recoverable case, so it also re-opens the price
/// dialog instead of leaving the driver to find it. Shared by [ActiveJobScreen]
/// and [ServiceInProgressScreen] so both failure paths read the same.
Future<void> showJobActionError(
  BuildContext context, {
  required ProviderState state,
}) async {
  final l10n = AppLocalizations.of(context);
  final fareRequired = state.lastActionError == 'fare_required';
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(fareRequired ? l10n.priceNotSet : l10n.error),
      backgroundColor: fareRequired ? AppColors.warning : AppColors.error,
    ),
  );
  if (!fareRequired) return;
  final job = state.activeJob;
  if (job == null || !context.mounted) return;
  await showSetFareDialog(context, state: state, job: job);
}

/// The backend refuses to complete a job with no proposed price, so make sure
/// one exists before starting a completion flow. Returns false when the driver
/// dismissed the price dialog or the price could not be saved — the caller then
/// abandons the completion without touching the API.
Future<bool> ensureFareProposed(
  BuildContext context, {
  required ProviderState state,
}) async {
  final job = state.activeJob;
  if (job == null) return false;
  if (job.estimatedFare != null) return true;
  final saved = await showSetFareDialog(context, state: state, job: job);
  return saved && state.activeJob?.estimatedFare != null;
}

/// After a job is completed, let the provider rate the customer (1-5 stars +
/// optional comment). Skippable — resolves once the dialog is dismissed either
/// way. Shared by [ActiveJobScreen] and [ServiceInProgressScreen].
Future<void> showRateCustomerDialog(
  BuildContext context, {
  required ApiService api,
  required int requestId,
}) async {
  final l10n = AppLocalizations.of(context);
  var rating = 5;
  final commentController = TextEditingController();

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialogState) => AlertDialog(
        title: Text(l10n.rateCustomer),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.rateCustomerPrompt,
              style: Theme.of(dialogContext).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (i) {
                final star = i + 1;
                return IconButton(
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    star <= rating ? Icons.star : Icons.star_border,
                    color: Colors.amber,
                    size: 32,
                  ),
                  onPressed: () => setDialogState(() => rating = star),
                );
              }),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: commentController,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: l10n.additionalDetails,
                filled: true,
                fillColor: Theme.of(dialogContext)
                    .colorScheme
                    .surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.skip),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.primary,
              foregroundColor: Theme.of(dialogContext).colorScheme.onPrimary,
            ),
            onPressed: () async {
              final comment = commentController.text.trim();
              await api.rateCustomer(
                requestId,
                rating,
                comment: comment.isEmpty ? null : comment,
              );
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
            },
            child: Text(l10n.submitRating),
          ),
        ],
      ),
    ),
  );
  commentController.dispose();
}
