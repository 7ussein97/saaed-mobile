import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/text_utils.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../../chat/chat_screen.dart';
import 'location_picker_screen.dart';

/// Screen for tracking the assigned provider in real-time.
///
/// Shows:
/// - Live map with provider movement
/// - Provider details
/// - ETA updates
/// - Status updates
/// - Cancel/Complete actions
class RequestTrackingScreen extends StatefulWidget {
  const RequestTrackingScreen({super.key});

  @override
  State<RequestTrackingScreen> createState() => _RequestTrackingScreenState();
}

class _RequestTrackingScreenState extends State<RequestTrackingScreen> {
  bool _mapExpanded = true;
  int _rating = 0;
  bool _ratingSubmitted = false;
  bool _timeoutDialogVisible = false;

  /// The "still searching?" dialog's own context, kept so the dialog can be
  /// dismissed from here when the request moves on underneath it.
  BuildContext? _timeoutDialogContext;

  /// Guards the mutual-accept buttons while their call is in flight: a second
  /// tap would hit a request the backend has already moved on from and surface
  /// an error on a confirmation that actually succeeded.
  bool _respondingToProvider = false;

  /// Latch over the two escalation-ladder buttons. Both change what the
  /// request is, so a double tap must not fire the call twice.
  bool _resolvingCoverage = false;

  /// Which ladder button is waiting on its call, so only that one spins.
  bool _escalatingChoice = false;

  /// A ladder choice came back refused — said on the ladder card, which stays
  /// put with both choices open so the customer can pick again.
  bool _coverageChoiceFailed = false;

  @override
  void initState() {
    super.initState();
    // Ensure polling is started when screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<RequesterState>().ensurePolling();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<RequesterState>(
      builder: (context, requesterState, _) {
        final request = requesterState.currentRequest;
        final provider = request?.assignedProvider;
        final status = request?.status;

        // No provider accepted within the search window — offer keep waiting
        // vs cancel. A covered request is not a "keep waiting?" question: no
        // approved truck answered, and its two coverage choices are rendered
        // into the panel below instead, where a back gesture cannot throw the
        // decision away and leave the customer with neither of them.
        // Until the request itself is in hand neither is offered: a request we
        // cannot read is not an uncovered one, and resolving that unknown to
        // the plain dialog would swallow the coverage choices.
        final plainTimeout = requesterState.searchTimedOut &&
            request != null &&
            !request.isCovered;
        if (plainTimeout && !_timeoutDialogVisible) {
          _timeoutDialogVisible = true;
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => _showTimeoutDialog(context, requesterState));
        }

        // The request moved on underneath the dialog — a provider proposed, or
        // the server expired an unanswered proposal back to searching. Either
        // way the dialog is stale and must not sit over the panel. A request
        // that momentarily cannot be read has not moved on, so it leaves the
        // dialog standing rather than closing the question on a null.
        if (_timeoutDialogVisible && request != null && !plainTimeout) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _dismissTimeoutDialog());
        }

        // Route: provider -> pickup while heading over; provider -> dropoff
        // while towing (when a drop-off was set).
        LocationModel? routeStart;
        LocationModel? routeEnd;
        if (provider != null &&
            (status == RequestStatus.awaitingCustomer ||
                status == RequestStatus.accepted ||
                status == RequestStatus.arrived)) {
          routeStart = provider.currentLocation;
          routeEnd = request?.pickupLocation;
        } else if (provider != null &&
            status == RequestStatus.inProgress &&
            request?.dropoffLocation != null) {
          routeStart = provider.currentLocation;
          routeEnd = request?.dropoffLocation;
        }

        return Scaffold(
          body: Stack(
            children: [
              // Map with live tracking — fullscreen when expanded, otherwise
              // pinned to the top so the request details panel is fully visible.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                bottom: _mapExpanded ? 0 : MediaQuery.of(context).size.height * 0.55,
                child: AppMap(
                  userLocation: requesterState.userLocation,
                  providerLocation: provider?.currentLocation,
                  dropoffLocation: request?.dropoffLocation,
                  showUserMarker: true,
                  showProviderMarker: provider != null,
                  routeStart: routeStart,
                  routeEnd: routeEnd,
                  showRoute: routeStart != null && routeEnd != null,
                  showRouteInfo: false,
                  followProvider: provider != null,
                  minimizable: true,
                  initiallyExpanded: _mapExpanded,
                  onExpandedChanged: (e) => setState(() => _mapExpanded = e),
                ),
              ),

              // Top bar
              Positioned(
                top: MediaQuery.of(context).padding.top + 16,
                left: 16,
                right: 16,
                child: _buildTopBar(context, requesterState),
              ),

              // Bottom panel. It scrolls and stops short of the top bar: with
              // the details card open it can grow past the screen, and the
              // Scaffold has already shrunk the stack for the keyboard.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height -
                        MediaQuery.of(context).padding.top -
                        80,
                  ),
                  child: SingleChildScrollView(
                    child: _buildBottomPanel(context, requesterState),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showTimeoutDialog(BuildContext context, RequesterState state) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        _timeoutDialogContext = dialogContext;
        // The back gesture would pop the route straight out from under
        // `_timeoutDialogVisible`, which is latched true — the question would
        // then never be asked again and the customer would sit on a search
        // that already gave up. Only the two buttons close this.
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text(l10n.searchTimeoutTitle),
            content: Text(l10n.searchTimeoutMessage),
            actions: [
              TextButton(
                onPressed: () {
                  state.resetSearchTimeout();
                  _timeoutDialogContext = null;
                  Navigator.of(dialogContext).pop();
                  if (mounted) setState(() => _timeoutDialogVisible = false);
                },
                child: Text(l10n.keepWaiting),
              ),
              TextButton(
                onPressed: () {
                  state.cancelRequest();
                  _timeoutDialogContext = null;
                  Navigator.of(dialogContext).pop();
                  if (mounted) {
                    setState(() => _timeoutDialogVisible = false);
                    Navigator.of(context).pop();
                  }
                },
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                child: Text(l10n.cancelRequest),
              ),
            ],
          ),
        );
      },
    );
  }

  /// No truck approved by the customer's payer answered. Exactly two ways
  /// forward, and both are a deliberate tap: pay for the job themselves, or
  /// keep the cover and reach the nearest approved truck outside its zone.
  /// Nothing here escalates on its own.
  ///
  /// This is a card in the panel and not a dialog on purpose. A dialog is
  /// dismissed by the Android back gesture, and these two choices are the only
  /// way a covered customer gets a truck at all — losing them to a stray swipe
  /// strands them with no escalation and no way to drop the cover. The card is
  /// re-derived from the request on every build, so it cannot be lost and it
  /// leaves of its own accord the moment the search moves on.
  Widget _buildCoverageLadder(
    BuildContext context,
    AppLocalizations l10n,
    RequesterState state,
    TowRequestModel request,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.report_problem, color: AppColors.warning),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.noApprovedProviderTitle,
                  style: textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(l10n.noApprovedProviderMessage, style: textTheme.bodySmall),
          const SizedBox(height: 16),
          _LadderButton(
            label: l10n.requestPaidInstead,
            icon: Icons.payments,
            color: AppColors.primary,
            filled: true,
            isLoading: _resolvingCoverage && !_escalatingChoice,
            onPressed: _resolvingCoverage
                ? null
                : () => _resolveCoverageChoice(state, escalate: false),
          ),
          // Spent once taken: the request already reaches past the approved
          // zones, so only the paid route is left.
          if (!request.isEscalated) ...[
            const SizedBox(height: 12),
            _LadderButton(
              label: l10n.nearestApprovedAnyway,
              icon: Icons.near_me,
              color: AppColors.accent,
              isLoading: _resolvingCoverage && _escalatingChoice,
              onPressed: _resolvingCoverage
                  ? null
                  : () => _resolveCoverageChoice(state, escalate: true),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.longerWaitWarning,
              style: textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (_coverageChoiceFailed) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.error_outline,
                    size: 16, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.error,
                    style: textTheme.bodySmall?.copyWith(color: AppColors.error),
                  ),
                ),
              ],
            ),
          ],
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: _resolvingCoverage ? null : state.resetSearchTimeout,
              child: Text(l10n.keepWaiting),
            ),
          ),
        ],
      ),
    );
  }

  /// Carries out the ladder choice. One call at a time, and on success the
  /// state re-arms the search window against the request as it now stands, so
  /// the card leaves instead of coming straight back on a decision already
  /// made. A refusal leaves the card exactly where it is with both choices
  /// still open — a call that failed must never be the end of the options.
  Future<void> _resolveCoverageChoice(
    RequesterState state, {
    required bool escalate,
  }) async {
    if (_resolvingCoverage) return;
    setState(() {
      _resolvingCoverage = true;
      _escalatingChoice = escalate;
      _coverageChoiceFailed = false;
    });

    final ok = escalate ? await state.escalate() : await state.dropCoverage();

    if (!mounted) return;
    setState(() {
      _resolvingCoverage = false;
      _coverageChoiceFailed = !ok;
    });
  }

  void _dismissTimeoutDialog() {
    final dialogContext = _timeoutDialogContext;
    _timeoutDialogContext = null;
    if (dialogContext != null && dialogContext.mounted) {
      Navigator.of(dialogContext).pop();
    }
    if (mounted && _timeoutDialogVisible) {
      setState(() => _timeoutDialogVisible = false);
    }
  }

  Future<void> _openChat(BuildContext context, RequesterState state,
      TowRequestModel request) async {
    final api = context.read<AppState>().apiService;
    state.setChatOpen(true);
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          requestId: int.tryParse(request.id) ?? 0,
          isProvider: false,
          api: api,
          realtime: state.realtime,
          peerName: request.assignedProvider?.name,
        ),
      ),
    );
    state.setChatOpen(false);
    state.refreshUnread();
  }

  /// Confirm or decline the provider that proposed itself, one call at a time.
  Future<void> _respondToProvider(RequesterState state,
      {required bool confirm}) async {
    if (_respondingToProvider) return;
    setState(() => _respondingToProvider = true);
    final ok = confirm
        ? await state.confirmProvider()
        : await state.declineProvider();
    // The server expires an unanswered proposal after 90s, so a confirm can
    // legitimately land on a request that is already back to searching. Pull
    // the real status before deciding whether this was an error at all.
    if (!ok) await state.manualRefresh();
    if (!mounted) return;
    setState(() => _respondingToProvider = false);
    // A refresh that could not tell us where the request stands is not proof
    // the answer landed: staying quiet there would leave the customer
    // believing they accepted a driver nobody was ever told about.
    final status = state.currentRequest?.status;
    if (!ok && (status == null || status == RequestStatus.awaitingCustomer)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).error)),
      );
    }
  }

  /// "Let someone know where I am" — shares the driver, plate, ETA and a maps
  /// link to the pickup through the system share sheet.
  Future<void> _shareTrip(
      BuildContext context, TowRequestModel request) async {
    final l10n = AppLocalizations.of(context);
    final provider = request.assignedProvider;
    final pickup = request.pickupLocation;
    final eta = request.estimatedArrivalMinutes;

    final buffer = StringBuffer(l10n.shareTripMessage(
      status: customerStatusHeadline(l10n, request.status),
      driverName: provider?.name,
      plate: provider?.vehiclePlate,
    ));
    if (eta != null && eta > 0) {
      buffer.write('\n${l10n.estArrival}: ~${eta.ceil()} ${l10n.minutesShort}');
    }
    buffer.write('\nhttps://www.google.com/maps/search/?api=1&query='
        '${pickup.latitude},${pickup.longitude}');

    // Anchors the iPad share popover on the button that opened it.
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(ShareParams(
        text: buffer.toString(),
        subject: l10n.shareTrip,
        sharePositionOrigin: box != null && box.hasSize
            ? box.localToGlobal(Offset.zero) & box.size
            : null,
      ));
    } catch (e) {
      debugPrint('shareTrip failed: $e');
    }
  }

  Widget _buildTopBar(BuildContext context, RequesterState state) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        // Close button
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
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
            icon: const Icon(Icons.close),
            onPressed: () {
              _showCancelConfirmation(context, state);
            },
          ),
        ),
        const SizedBox(width: 8),
        // The trip states are wordier than the old status names, so the
        // trailing group takes the leftover width and ellipsizes inside it
        // rather than overflowing the bar.
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              // Refresh button
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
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
                  icon: const Icon(Icons.refresh, color: AppColors.accent),
                  onPressed: () => state.manualRefresh(),
                  tooltip: l10n.refreshStatus,
                ),
              ),
              const SizedBox(width: 8),
              // Status badge — one of the four customer-facing trip states, or
              // the decision wording while a driver waits on an answer.
              if (state.currentRequest != null)
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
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
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _getStatusColor(state.currentRequest!.status),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            customerStatusHeadline(
                                l10n, state.currentRequest!.status),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Color _getStatusColor(RequestStatus status) {
    switch (status) {
      case RequestStatus.scheduled:
        return AppColors.navy;
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info;
      case RequestStatus.awaitingCustomer:
      case RequestStatus.accepted:
        return AppColors.accent;
      case RequestStatus.arrived:
        return AppColors.success;
      case RequestStatus.inProgress:
        return AppColors.warning;
      case RequestStatus.completed:
        return AppColors.success;
      case RequestStatus.cancelled:
        return AppColors.error;
    }
  }

  Widget _buildBottomPanel(BuildContext context, RequesterState state) {
    final l10n = AppLocalizations.of(context);
    final request = state.currentRequest;
    final provider = request?.assignedProvider;
    final status = request?.status;
    final chatAvailable = request != null &&
        (status == RequestStatus.awaitingCustomer ||
            status == RequestStatus.accepted ||
            status == RequestStatus.arrived ||
            status == RequestStatus.inProgress);

    // The details that used to block dispatch are collected here instead, and
    // stay editable until the driver is on site.
    final detailsEditable = request != null &&
        (status == RequestStatus.scheduled ||
            status == RequestStatus.searching ||
            status == RequestStatus.pending ||
            status == RequestStatus.awaitingCustomer ||
            status == RequestStatus.accepted ||
            status == RequestStatus.arrived);
    final findingDriver = status == RequestStatus.scheduled ||
        status == RequestStatus.searching ||
        status == RequestStatus.pending;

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
          const SizedBox(height: 20),

          // Status indicator
          if (request != null)
            StatusIndicator(
              status: request.status,
              etaMinutes: request.estimatedArrivalMinutes,
            ),

          // Who is being invoiced — this replaces the money entirely on a
          // covered trip.
          if (request != null && request.isCovered) ...[
            const SizedBox(height: 12),
            _buildCoveredCard(context, l10n, request),
          ],

          // No approved truck answered. The two ways out of that live here,
          // in the panel, for as long as the search has given up — never in a
          // dialog a back gesture can take away for good.
          if (request != null && request.isCovered && state.searchTimedOut) ...[
            const SizedBox(height: 12),
            _buildCoverageLadder(context, l10n, state, request),
          ],

          // Price (once the provider proposes one) + photo details
          if (request != null &&
              (_displayFare(request) != null || request.photoUrl != null)) ...[
            const SizedBox(height: 12),
            _buildDetailsCard(context, l10n, request),
          ],

          // "Help your driver find you" — the optional details, collected
          // while the customer waits instead of before dispatch.
          if (request != null && detailsEditable) ...[
            const SizedBox(height: 12),
            _HelpDriverFindYouCard(
              key: ValueKey('details-${request.id}'),
              request: request,
              initiallyExpanded: findingDriver,
            ),
          ],

          const SizedBox(height: 20),

          // Provider card (when assigned). At AwaitingCustomer the decision
          // card below carries the driver, so this would only duplicate it.
          if (provider != null && status != RequestStatus.awaitingCustomer)
            ProviderCard(
              provider: provider,
              distanceKm: state.userLocation != null
                  ? provider.distanceToUser(state.userLocation!)
                  : null,
              etaMinutes: request?.estimatedArrivalMinutes,
              showActions: true,
              onCall: () => _handleCall(context, provider),
            ),

          // Chat with the provider (proposal through towing)
          if (chatAvailable && provider != null) ...[
            const SizedBox(height: 12),
            Stack(
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: SecondaryButton(
                    label: l10n.chatWithProvider,
                    icon: Icons.chat_bubble_outline,
                    borderColor: AppColors.primary,
                    onPressed: () => _openChat(context, state, request),
                  ),
                ),
                if (state.unreadMessages > 0)
                  PositionedDirectional(
                    top: -4,
                    end: -4,
                    child: _UnreadBadge(count: state.unreadMessages),
                  ),
              ],
            ),
          ],

          // Let someone know where you are — matters most at night.
          if (chatAvailable && provider != null) ...[
            const SizedBox(height: 12),
            Builder(
              builder: (buttonContext) => SizedBox(
                width: double.infinity,
                child: SecondaryButton(
                  label: l10n.shareTrip,
                  icon: Icons.ios_share,
                  onPressed: () => _shareTrip(buttonContext, request),
                ),
              ),
            ),
          ],

          // Waiting for provider state (no provider assigned yet)
          if (provider == null && request != null &&
              (request.status == RequestStatus.searching || request.status == RequestStatus.pending))
            _buildWaitingForProviderState(context),

          // Searching state
          if (state.isSearching) _buildSearchingState(context),

          // Error state
          if (state.errorMessage != null) _buildErrorState(context, state),

          const SizedBox(height: 20),

          // Action buttons based on status
          if (request != null) _buildActionButtons(context, state, request),
        ],
      ),
    );
  }

  /// The price shown in the details card: the provider's proposal while the job
  /// runs, the final fare once it is closed. Null until a price is set, and
  /// during AwaitingCustomer where the accept card carries it instead.
  double? _displayFare(TowRequestModel request) {
    // A covered job is billed to the payer by the operator. The customer is
    // not in that path and must never be shown a figure.
    if (request.isCovered) return null;
    if (request.status == RequestStatus.awaitingCustomer) return null;
    return request.status == RequestStatus.completed
        ? (request.finalFare ?? request.estimatedFare)
        : request.estimatedFare;
  }

  /// "Covered by X — you pay nothing", plus the policy the driver will quote
  /// to the insurer and, once the ladder was climbed, why the truck is taking
  /// longer than usual.
  Widget _buildCoveredCard(
      BuildContext context, AppLocalizations l10n, TowRequestModel request) {
    final payer = request.payerName?.trim();
    final policy = request.policyNumber?.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_user, color: AppColors.success),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      payer == null || payer.isEmpty
                          ? l10n.coveredBadge
                          : '${l10n.coveredBy} $payer',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.youPayNothing,
                      style:
                          Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.success,
                                fontWeight: FontWeight.w600,
                              ),
                    ),
                  ],
                ),
              ),
              if (request.isEscalated) const EscalatedBadge(compact: true),
            ],
          ),
          if (policy != null && policy.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.badge_outlined,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Text(
                  '${l10n.policyLabel}: ',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Expanded(
                  child: Text(
                    policy,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
          if (request.isEscalated) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.schedule, size: 16, color: AppColors.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.longerWaitWarning,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.warning),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailsCard(
      BuildContext context, AppLocalizations l10n, TowRequestModel request) {
    final isCompleted = request.status == RequestStatus.completed;
    final fare = _displayFare(request);
    final fareLabel = isCompleted && request.finalFare != null
        ? l10n.finalFare
        : l10n.proposedPrice;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          if (request.photoUrl != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                '${ApiConstants.serverRoot}${request.photoUrl}',
                width: 52,
                height: 52,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => SizedBox(
                  width: 52,
                  height: 52,
                  child: Icon(Icons.broken_image,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ] else ...[
            const Icon(Icons.payments, color: AppColors.primary),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(
              fare != null ? fareLabel : l10n.photoOfVehicle,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          if (fare != null)
            Text(
              '${fare.toStringAsFixed(3)} ${l10n.omr}',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWaitingForProviderState(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          const SizedBox(
            width: 48,
            height: 48,
            child: CircularProgressIndicator(
              color: AppColors.info,
              strokeWidth: 3,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.waitingForProvider,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.info,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.requestSentToProviders,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSearchingState(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        const SizedBox(height: 20),
        const CircularProgressIndicator(color: AppColors.accent),
        const SizedBox(height: 16),
        Text(
          l10n.findingProvider,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.pleaseWait,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildErrorState(BuildContext context, RequesterState state) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        const SizedBox(height: 20),
        Icon(
          Icons.error_outline,
          size: 48,
          color: AppColors.error,
        ),
        const SizedBox(height: 16),
        Text(
          requesterErrorText(l10n, state.errorMessage),
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: AppColors.error,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        SecondaryButton(
          label: l10n.goBack,
          onPressed: () {
            state.reset();
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    RequesterState state,
    TowRequestModel request,
  ) {
    final l10n = AppLocalizations.of(context);
    switch (request.status) {
      // Booked for later — waiting for its slot; cancellation stays open.
      case RequestStatus.scheduled:
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: AppColors.navy.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.calendar_month,
                      color: Theme.of(context).colorScheme.onSurface),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      request.scheduledAt != null
                          ? '${l10n.scheduledFor} ${DateFormat('MMM d, yyyy • h:mm a').format(request.scheduledAt!.toLocal())}'
                          : l10n.requestScheduled,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SecondaryButton(
              label: l10n.cancelRequest,
              icon: Icons.close,
              borderColor: AppColors.error,
              onPressed: () => _showCancelConfirmation(context, state),
            ),
          ],
        );

      case RequestStatus.searching:
      case RequestStatus.pending:
        return SecondaryButton(
          label: l10n.cancelRequest,
          icon: Icons.close,
          borderColor: AppColors.error,
          onPressed: () => _showCancelConfirmation(context, state),
        );

      // Mutual accept: a provider proposed — the customer confirms or declines
      // before the provider starts driving over.
      case RequestStatus.awaitingCustomer:
        // Who, how good, how soon and how much — the backend now guarantees a
        // price at AwaitingCustomer, so the four always arrive together and
        // there is no blind accept.
        final proposed = request.assignedProvider;
        final proposedEta = request.estimatedArrivalMinutes;
        // On a covered job there is no price to weigh — the decision is the
        // driver: who, how good, how soon, which truck.
        final proposedFare = request.isCovered ? null : request.estimatedFare;
        final priceText = proposedFare != null
            ? '${proposedFare.toStringAsFixed(3)} ${l10n.omr}'
            : null;
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.handshake, color: AppColors.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.providerWantsToHelp,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  if (proposed != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor:
                              AppColors.primary.withValues(alpha: 0.15),
                          child: Text(
                            initialsOf(proposed.name),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                proposed.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${proposed.vehicleType.displayName} · ${proposed.vehiclePlate}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.star, size: 16, color: Colors.amber),
                        const SizedBox(width: 2),
                        Text(
                          proposed.rating.toStringAsFixed(1),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        IconButton(
                          icon: const Icon(Icons.phone,
                              color: AppColors.success),
                          onPressed: () => _handleCall(context, proposed),
                        ),
                      ],
                    ),
                  ],
                  if (proposedEta != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.schedule, color: AppColors.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n.estArrival,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          '~${proposedEta.ceil()} ${l10n.minutesShort}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.accent,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  if (request.isCovered)
                    Row(
                      children: [
                        const Icon(Icons.verified_user,
                            color: AppColors.success),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            (request.payerName?.trim().isNotEmpty ?? false)
                                ? '${l10n.coveredBy} ${request.payerName!.trim()}'
                                : l10n.coveredBadge,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.youPayNothing,
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        const Icon(Icons.payments, color: AppColors.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n.proposedPrice,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        Text(
                          priceText ?? l10n.priceNotSet,
                          style: TextStyle(
                            fontSize: priceText != null ? 20 : 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            EmergencyButton(
              label: priceText != null
                  ? l10n.acceptWithPrice(priceText)
                  : l10n.acceptStart,
              icon: Icons.check_circle,
              backgroundColor: AppColors.primary,
              isLoading: _respondingToProvider,
              onPressed: _respondingToProvider
                  ? null
                  : () => _respondToProvider(state, confirm: true),
            ),
            const SizedBox(height: 12),
            SecondaryButton(
              label: l10n.declineFindAnother,
              icon: Icons.close,
              borderColor: AppColors.error,
              onPressed: _respondingToProvider
                  ? null
                  : () => _respondToProvider(state, confirm: false),
            ),
          ],
        );

      case RequestStatus.accepted:
        // Once a provider has accepted, cancellation is locked. Offer call instead.
        final provider = request.assignedProvider;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline, color: AppColors.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.cancelRequestWarning,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (provider != null)
                IconButton(
                  icon: const Icon(Icons.phone, color: AppColors.success),
                  onPressed: () => _handleCall(context, provider),
                ),
            ],
          ),
        );

      case RequestStatus.arrived:
        // Passive: the provider has arrived. No action needed from the customer
        // — the provider closes the job with "Finish Service".
        final arrivedProvider = request.assignedProvider;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.success.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.where_to_vote, color: AppColors.success),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.providerArrivedMeet,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 4),
                    // The server flips Accepted -> Arrived off the driver's
                    // GPS, so nobody tapped anything — say so.
                    Text(
                      l10n.arrivedAutomatically,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              if (arrivedProvider != null)
                IconButton(
                  icon: const Icon(Icons.phone, color: AppColors.success),
                  onPressed: () => _handleCall(context, arrivedProvider),
                ),
            ],
          ),
        );

      case RequestStatus.inProgress:
        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_shipping,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.vehicleBeingTowed,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.warning,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
              l10n.serviceCompleted,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _ratingSubmitted ? l10n.thanksForRating : l10n.howWasService,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),

            // Optional star rating
            if (!_ratingSubmitted)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final star = i + 1;
                  return IconButton(
                    icon: Icon(
                      star <= _rating ? Icons.star : Icons.star_border,
                      color: Colors.amber,
                      size: 36,
                    ),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      setState(() => _rating = star);
                      final ok = await state.rate(star);
                      if (!mounted) return;
                      if (ok) {
                        setState(() => _ratingSubmitted = true);
                        return;
                      }
                      // Stars left lit would say the rating went in.
                      setState(() => _rating = 0);
                      messenger.showSnackBar(
                        SnackBar(content: Text(l10n.error)),
                      );
                    },
                  );
                }),
              ),

            const SizedBox(height: 16),
            EmergencyButton(
              label: l10n.done,
              icon: Icons.home,
              backgroundColor: AppColors.primary,
              onPressed: () {
                state.reset();
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
            ),
          ],
        );

      case RequestStatus.cancelled:
        return EmergencyButton(
          label: l10n.goBack,
          icon: Icons.arrow_back,
          backgroundColor: AppColors.primary,
          onPressed: () {
            state.reset();
            Navigator.of(context).pop();
          },
        );
    }
  }

  void _showCancelConfirmation(BuildContext context, RequesterState state) {
    if (state.currentRequest?.canBeCancelled != true) {
      Navigator.of(context).pop();
      return;
    }

    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.cancelRequestQuestion),
        content: Text(l10n.cancelRequestWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.noKeep),
          ),
          TextButton(
            onPressed: () {
              state.cancelRequest();
              Navigator.of(context).pop();
              Navigator.of(context).pop();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: Text(l10n.yesCancel),
          ),
        ],
      ),
    );
  }

  Future<void> _handleCall(
      BuildContext context, ServiceProviderModel provider) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final tel = Uri(scheme: 'tel', path: provider.phoneNumber);
    try {
      final launched = await launchUrl(tel);
      if (!launched) throw Exception('dialer unavailable');
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('${l10n.calling} ${provider.phoneNumber}'),
          action: SnackBarAction(
            label: l10n.copy,
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: provider.phoneNumber)),
          ),
        ),
      );
    }
  }
}

/// [RequesterState] reports a failure as a stable code, so the customer reads a
/// localized message in both locales instead of a backend body. Shared with the
/// requester home screen, which surfaces the same codes in a snack bar.
String requesterErrorText(AppLocalizations l10n, String? code) {
  switch (code) {
    case 'network':
      return l10n.noConnection;
    case 'create_failed':
    case 'search_failed':
      return l10n.error;
    default:
      return l10n.error;
  }
}

/// "Help your driver find you" — the optional details that used to stand
/// between a stranded customer and a dispatched truck, now collected while the
/// truck is already being found.
///
/// Nothing here blocks anything: every field is optional, a failed save keeps
/// whatever was typed, and the card stays editable until the driver is on site.
/// The drop-off destination only appears for towing — it is meaningless for
/// fuel, a flat tyre or a jump start.
class _HelpDriverFindYouCard extends StatefulWidget {
  final TowRequestModel request;

  /// Open while the trip is still looking for a driver; a tap away afterwards.
  final bool initiallyExpanded;

  const _HelpDriverFindYouCard({
    super.key,
    required this.request,
    this.initiallyExpanded = false,
  });

  @override
  State<_HelpDriverFindYouCard> createState() => _HelpDriverFindYouCardState();
}

class _HelpDriverFindYouCardState extends State<_HelpDriverFindYouCard> {
  final _vehicleController = TextEditingController();
  final _problemController = TextEditingController();
  final _picker = ImagePicker();

  late bool _expanded;
  bool _seeded = false;
  String? _selectedVehicleType;
  LocationModel? _dropoff;
  Uint8List? _photoBytes;
  String? _photoName;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _vehicleController.text = widget.request.vehicleDescription ?? '';
    _problemController.text = widget.request.problemDescription ?? '';
    _dropoff = widget.request.dropoffLocation;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    // Re-select the chip the description came from, so reopening the card
    // shows what was already sent instead of an empty row.
    final description = widget.request.vehicleDescription?.trim();
    if (description == null || description.isEmpty) return;
    final known = _vehicleTypes(AppLocalizations.of(context))
        .any((type) => type['label'] == description);
    if (known) _selectedVehicleType = description;
  }

  @override
  void dispose() {
    _vehicleController.dispose();
    _problemController.dispose();
    super.dispose();
  }

  bool get _isTowing => widget.request.serviceType == ServiceType.towing;

  List<Map<String, String>> _vehicleTypes(AppLocalizations l10n) => [
        {'icon': '🚗', 'label': l10n.sedan},
        {'icon': '🚙', 'label': l10n.suv},
        {'icon': '🚐', 'label': l10n.van},
        {'icon': '🏎️', 'label': l10n.sportsCar},
        {'icon': '🛻', 'label': l10n.pickupTruck},
        {'icon': '🏍️', 'label': l10n.motorcycle},
      ];

  List<String> _commonProblems(AppLocalizations l10n) => [
        l10n.flatTire,
        l10n.engineWontStart,
        l10n.accident,
        l10n.outOfFuel,
        l10n.batteryDead,
        l10n.lockedOut,
        l10n.overheated,
        l10n.other,
      ];

  Future<void> _pickDropoff() async {
    final l10n = AppLocalizations.of(context);
    final picked = await Navigator.of(context).push<LocationModel>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLocation: _dropoff,
          title: l10n.pickDropoff,
          isDropoff: true,
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _dropoff = picked);
  }

  Future<void> _pickPhoto() async {
    final l10n = AppLocalizations.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading:
                  const Icon(Icons.photo_library, color: AppColors.primary),
              title: Text(l10n.gallery),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera, color: AppColors.primary),
              title: Text(l10n.camera),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoName = file.name;
      });
    } catch (e) {
      debugPrint('pickImage error: $e');
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final state = context.read<RequesterState>();
    final api = context.read<AppState>().apiService;
    final requestId = int.tryParse(widget.request.id);

    setState(() => _saving = true);

    final vehicle = _vehicleController.text.trim();
    final problem = _problemController.text.trim();
    var ok = await state.updateDetails(
      vehicleDescription: vehicle.isEmpty ? null : vehicle,
      problemDescription: problem.isEmpty ? null : problem,
      requestedVehicleType: _selectedVehicleType,
      dropoff: _isTowing ? _dropoff : null,
    );

    final bytes = _photoBytes;
    if (ok && bytes != null) {
      // An unparseable id drops the photo just as a failed upload does, and
      // neither may come back as "details saved" over a picture the driver
      // never got.
      final url = requestId == null
          ? null
          : await api.uploadRequestPhoto(requestId, bytes,
              filename: _photoName);
      if (url == null) {
        ok = false;
      } else {
        await state.manualRefresh();
      }
    }

    if (!mounted) return;
    setState(() {
      _saving = false;
      _saved = ok;
      if (ok) {
        _expanded = false;
        // The photo now lives on the request itself; the tile falls back to
        // the stored one. Typed text is never cleared, saved or not.
        _photoBytes = null;
        _photoName = null;
      }
    });
    messenger.showSnackBar(
      SnackBar(content: Text(ok ? l10n.detailsSaved : l10n.error)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Row(
              children: [
                const Icon(Icons.edit_location_alt, color: AppColors.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.helpDriverFindYou,
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _saved && !_expanded
                            ? l10n.detailsSaved
                            : l10n.helpDriverFindYouSubtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (_expanded)
                  Icon(Icons.expand_less,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)
                else
                  Text(
                    l10n.addDetails,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
              ],
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 16),
            _sectionTitle(context, l10n.whatTypeOfVehicle, l10n.optionalLabel),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _vehicleTypes(l10n).map((type) {
                final label = type['label']!;
                final isSelected = _selectedVehicleType == label;
                return _Chip(
                  label: '${type['icon']} $label',
                  isSelected: isSelected,
                  color: AppColors.accent,
                  onTap: () => setState(() {
                    _selectedVehicleType = isSelected ? null : label;
                    if (!isSelected && _vehicleController.text.isEmpty) {
                      _vehicleController.text = label;
                    }
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            _field(
              context,
              controller: _vehicleController,
              label: l10n.vehicleDescription,
              hint: l10n.vehicleHint,
              icon: Icons.directions_car,
            ),
            const SizedBox(height: 20),
            _sectionTitle(context, l10n.whatsTheProblem, l10n.optionalLabel),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _commonProblems(l10n).map((problem) {
                final isSelected = _problemController.text.trim() == problem;
                return _Chip(
                  label: problem,
                  isSelected: isSelected,
                  color: AppColors.warning,
                  onTap: () => setState(
                      () => _problemController.text = isSelected ? '' : problem),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            _field(
              context,
              controller: _problemController,
              label: l10n.additionalDetails,
              hint: l10n.problemHint,
              icon: Icons.description,
              maxLines: 3,
            ),
            const SizedBox(height: 14),
            _OptionRow(
              icon: Icons.photo_camera,
              label: _photoBytes == null ? l10n.addPhoto : l10n.changePhoto,
              value: _photoBytes != null || widget.request.photoUrl != null
                  ? l10n.photoOfVehicle
                  : l10n.optionalLabel,
              thumbnail: _photoThumbnail(),
              onTap: _pickPhoto,
              onClear: _photoBytes != null
                  ? () => setState(() {
                        _photoBytes = null;
                        _photoName = null;
                      })
                  : null,
            ),
            // Drop-off is a towing question only.
            if (_isTowing) ...[
              const SizedBox(height: 10),
              _OptionRow(
                icon: Icons.flag,
                label: l10n.dropoffOptional,
                value: _dropoff != null
                    ? (_dropoff!.address ??
                        '${_dropoff!.latitude.toStringAsFixed(4)}, ${_dropoff!.longitude.toStringAsFixed(4)}')
                    : l10n.optionalLabel,
                onTap: _pickDropoff,
                onClear:
                    _dropoff != null ? () => setState(() => _dropoff = null) : null,
              ),
            ],
            const SizedBox(height: 16),
            EmergencyButton(
              label: l10n.saveDetails,
              icon: Icons.check,
              backgroundColor: AppColors.primary,
              isLoading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ],
        ],
      ),
    );
  }

  Widget? _photoThumbnail() {
    final bytes = _photoBytes;
    if (bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(bytes, width: 40, height: 40, fit: BoxFit.cover),
      );
    }
    final url = widget.request.photoUrl;
    if (url == null) return null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        '${ApiConstants.serverRoot}$url',
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) =>
            const Icon(Icons.photo_camera, color: AppColors.primary),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title, String hint) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Text(
          hint,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }

  Widget _field(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        isDense: true,
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.accent, width: 2),
        ),
      ),
    );
  }
}

/// Selectable pill used for the vehicle and problem shortcuts.
class _Chip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  const _Chip({
    required this.label,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.12)
              : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? color
                : Theme.of(context).colorScheme.outline,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            color:
                isSelected ? color : Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// Row tile for the optional extras (photo, drop-off).
class _OptionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final Widget? thumbnail;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _OptionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.value,
    this.thumbnail,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Theme.of(context).colorScheme.outline),
          ),
          child: Row(
            children: [
              thumbnail ?? Icon(icon, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (value != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        value!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              if (onClear != null)
                IconButton(
                  icon: Icon(Icons.close,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                  onPressed: onClear,
                )
              else
                Icon(Icons.chevron_right,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// One rung of the escalation ladder. A dialog is narrow and these labels are
/// sentences, so the text wraps instead of overflowing, and the rung waiting on
/// its call carries the spinner while both stay disabled.
class _LadderButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool filled;
  final bool isLoading;
  final VoidCallback? onPressed;

  const _LadderButton({
    required this.label,
    required this.icon,
    required this.color,
    this.filled = false,
    this.isLoading = false,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLoading)
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: filled ? Colors.white : color,
            ),
          )
        else
          Icon(icon, size: 20),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 14);
    return SizedBox(
      width: double.infinity,
      child: filled
          ? ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                padding: padding,
              ),
              child: content,
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                side: BorderSide(color: color, width: 1.5),
                padding: padding,
              ),
              child: content,
            ),
    );
  }
}

/// Small red counter shown on the chat button while messages are unread.
class _UnreadBadge extends StatelessWidget {
  final int count;

  const _UnreadBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: AppColors.error,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: Theme.of(context).colorScheme.surface, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
