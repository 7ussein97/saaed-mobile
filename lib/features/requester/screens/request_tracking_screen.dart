import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
// `intl` also exports a `TextDirection`, which would shadow the framework's
// own — only the formatter is needed here.
import 'package:intl/intl.dart' show DateFormat;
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

/// The screen a stranded customer sits on from the moment the request leaves
/// their phone until the job is closed.
///
/// It answers three questions, in this order and with this much weight:
/// 1. is help coming? — one calm headline, a living status orb and an honest
///    four-step rail, never a raw status name;
/// 2. is there anything small I can do while I wait? — the optional details,
///    offered one at a time and every one of them skippable;
/// 3. everything else — the driver, the money, the ways to reach them.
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

  /// The phone's own GPS, followed for as long as this screen is up.
  ///
  /// [AppState.currentLocation] is otherwise only refreshed from the home
  /// screen, so by the time the customer is waiting here it is the fix taken
  /// when the request was raised — the car, not him. He is told to leave the
  /// vehicle and stand clear of traffic, which is exactly when the two part
  /// company and the screen has to show both.
  StreamSubscription<LocationModel>? _deviceLocationSub;

  /// A handful of metres is GPS noise rather than a walk: below this the phone
  /// and the vehicle are the same place, and saying otherwise would read as
  /// the app having lost one of them.
  static const double _awayFromVehicleThresholdKm = 0.05;

  @override
  void initState() {
    super.initState();
    // Ensure polling is started when screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<RequesterState>().ensurePolling();
      _followDevicePosition();
    });
  }

  @override
  void dispose() {
    _deviceLocationSub?.cancel();
    super.dispose();
  }

  /// Every fix goes back into [AppState] instead of being held here, so the
  /// customer's position stays a single value the whole app reads.
  void _followDevicePosition() {
    final appState = context.read<AppState>();
    _deviceLocationSub = appState.locationService.watchLocation().listen(
      appState.updateLocation,
      // No permission, or the fix dropped: the dot stops being drawn and
      // nothing else on the screen depends on it.
      onError: (Object e) => debugPrint('device position unavailable: $e'),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Where the phone is right now — deliberately not the pickup. The pickup
    // is where the car gave up; this is where its owner is standing.
    final myLocation = context.watch<AppState>().currentLocation;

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
                bottom:
                    _mapExpanded ? 0 : MediaQuery.of(context).size.height * 0.55,
                child: AppMap(
                  // RequesterState.userLocation *is* the pickup point, so it
                  // belongs under the car pin rather than under the "you are
                  // here" dot — a slate dot on a grey map said nothing about
                  // where the broken-down vehicle was.
                  pickupLocation:
                      request?.pickupLocation ?? requesterState.userLocation,
                  // The customer himself, under the "you are here" dot, kept
                  // apart from the car pin above: on a highway he is meant to
                  // be standing well clear of the vehicle. Null until there is
                  // a fix, and AppMap then draws nothing rather than putting
                  // him at 0,0.
                  userLocation: myLocation,
                  providerLocation: provider?.currentLocation,
                  dropoffLocation: request?.dropoffLocation,
                  showUserMarker: true,
                  showPickupMarker: true,
                  showProviderMarker: provider != null,
                  routeStart: routeStart,
                  routeEnd: routeEnd,
                  showRoute: routeStart != null && routeEnd != null,
                  showRouteInfo: false,
                  followProvider: provider != null,
                  minimizable: true,
                  initiallyExpanded: _mapExpanded,
                  onExpandedChanged: (e) => setState(() => _mapExpanded = e),
                  attributionOnTop: true,
                ),
              ),

              // Top bar
              Positioned(
                top: MediaQuery.of(context).padding.top + 12,
                left: 16,
                right: 16,
                child: _buildTopBar(context, requesterState),
              ),

              // Bottom panel. It scrolls and stops short of the top bar: with
              // an open detail step it can grow past the screen. The Scaffold
              // has already shrunk the stack for the keyboard, so the cap has
              // to come down by that same inset — otherwise a focused field
              // pushes the sheet off the top of the Stack and clips it.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: (MediaQuery.of(context).size.height -
                            MediaQuery.of(context).padding.top -
                            MediaQuery.of(context).viewInsets.bottom -
                            76)
                        .clamp(0, double.infinity),
                  ),
                  child: SingleChildScrollView(
                    child: _buildSheet(context, requesterState,
                        myLocation: myLocation),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ==================== TOP BAR ====================

  /// Two controls and nothing else: leave, and pull the latest state. The trip
  /// status used to be repeated up here — it now lives once, in the panel,
  /// where it has the room to be read at a glance.
  Widget _buildTopBar(BuildContext context, RequesterState state) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        _RoundIconButton(
          icon: Icons.close,
          tooltip: l10n.goBack,
          onPressed: () => _showCancelConfirmation(context, state),
        ),
        const Spacer(),
        const LanguageSwitcher(),
        const SizedBox(width: 8),
        _RoundIconButton(
          icon: Icons.refresh,
          tooltip: l10n.refreshStatus,
          color: AppColors.accent,
          onPressed: () => state.manualRefresh(),
        ),
      ],
    );
  }

  // ==================== PANEL ====================

  Widget _buildSheet(
    BuildContext context,
    RequesterState state, {
    required LocationModel? myLocation,
  }) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final request = state.currentRequest;
    final provider = request?.assignedProvider;
    final status = request?.status;

    final chatAvailable = request != null &&
        provider != null &&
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
    final deciding = status == RequestStatus.awaitingCustomer;
    final note = request == null ? null : _statusNote(l10n, request);
    final awayNote = _awayFromVehicleNote(l10n, request, myLocation);
    final footer =
        request == null ? null : _buildFooterActions(context, state, request);

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).padding.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          if (request != null) ...[
            const SizedBox(height: 18),
            _StatusHero(request: request),
          ],

          // Resumed from a cached id, or the trip has not been read back yet:
          // say we are fetching it instead of showing an empty sheet.
          if (request == null && state.errorMessage == null) ...[
            const SizedBox(height: 30),
            const Center(
              child: CircularProgressIndicator(color: AppColors.accent),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.pleaseWait,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
          ],

          // Who is being invoiced — this replaces the money entirely on a
          // covered trip. While a driver waits on an answer the offer card
          // below carries the same line, so it is not said twice.
          if (request != null && request.isCovered && !deciding) ...[
            const SizedBox(height: 18),
            _buildCoveredCard(context, l10n, request),
          ],

          // No approved truck answered. The two ways out of that live here,
          // in the panel, for as long as the search has given up — never in a
          // dialog a back gesture can take away for good.
          if (request != null && request.isCovered && state.searchTimedOut) ...[
            const SizedBox(height: 14),
            _buildCoverageLadder(context, l10n, state, request),
          ],

          // A provider proposed itself: who, how good, how soon, how much —
          // and the two answers.
          if (request != null && deciding) ...[
            const SizedBox(height: 18),
            _buildOfferCard(context, l10n, state, request),
          ],

          // The assigned driver, with every way of reaching them in one row.
          if (request != null && provider != null && !deciding) ...[
            const SizedBox(height: 18),
            _buildDriverCard(context, l10n, state, request, provider,
                chatAvailable: chatAvailable),
          ],

          // Price once it is set, and the photo the driver was given.
          if (request != null &&
              !deciding &&
              (_displayFare(request) != null || request.photoUrl != null)) ...[
            const SizedBox(height: 12),
            _buildFareCard(context, l10n, request),
          ],

          // Booked for later — say when, since nothing is moving yet.
          if (request != null && status == RequestStatus.scheduled) ...[
            const SizedBox(height: 12),
            _buildScheduledCard(context, l10n, request),
          ],

          // "Help your driver find you" — the optional details, collected
          // while the customer waits instead of before dispatch.
          if (request != null && detailsEditable) ...[
            const SizedBox(height: 18),
            _WhileYouWaitCard(
              key: ValueKey('details-${request.id}'),
              request: request,
              openFirstStep: findingDriver,
            ),
          ],

          // A quiet line about what is happening on the driver's side.
          if (note != null) ...[
            const SizedBox(height: 14),
            _buildStatusNote(context, note),
          ],

          // Two marks sit on the map once the customer has walked clear of the
          // car. Naming the gap is what keeps him from reading them as one, or
          // as the app having put his vehicle in the wrong place.
          if (awayNote != null) ...[
            const SizedBox(height: 14),
            _buildStatusNote(context, awayNote, icon: Icons.directions_walk),
          ],

          if (state.errorMessage != null) ...[
            const SizedBox(height: 14),
            _buildErrorCard(context, state),
          ],

          if (footer != null) ...[
            const SizedBox(height: 20),
            footer,
          ],
        ],
      ),
    );
  }

  // ==================== CARDS ====================

  /// "Covered by X — you pay nothing", plus the policy the driver will quote
  /// to the insurer and, once the ladder was climbed, why the truck is taking
  /// longer than usual.
  Widget _buildCoveredCard(
      BuildContext context, AppLocalizations l10n, TowRequestModel request) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final tone = _toneFor(context, AppColors.success, AppColors.darkSuccess);
    final payer = request.payerName?.trim();
    final policy = request.policyNumber?.trim();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tone.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user, color: tone),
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
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.youPayNothing,
                      style: textTheme.bodySmall?.copyWith(
                        color: tone,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (request.isEscalated) const EscalatedBadge(compact: true),
            ],
          ),
          if (policy != null && policy.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.badge_outlined,
                    size: 16, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Text(
                  '${l10n.policyLabel}: ',
                  style: textTheme.bodySmall,
                ),
                Expanded(
                  child: Text(
                    policy,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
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
                Icon(Icons.schedule,
                    size: 16,
                    color: _toneFor(
                        context, AppColors.warning, AppColors.accentLight)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.longerWaitWarning,
                    style: textTheme.bodySmall?.copyWith(
                      color: _toneFor(
                          context, AppColors.warning, AppColors.accentLight),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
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
    final colorScheme = Theme.of(context).colorScheme;
    final tone = _toneFor(context, AppColors.warning, AppColors.accentLight);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tone.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.report_problem, color: tone),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.noApprovedProviderTitle,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(l10n.noApprovedProviderMessage, style: textTheme.bodySmall),
          const SizedBox(height: 18),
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
            const SizedBox(height: 10),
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
              style: textTheme.bodySmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
          if (_coverageChoiceFailed) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.error_outline, size: 16, color: colorScheme.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.error,
                    style:
                        textTheme.bodySmall?.copyWith(color: colorScheme.error),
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

  /// Mutual accept: a provider proposed itself. Who, how good, how soon and
  /// how much arrive together — the backend guarantees a price here, so there
  /// is never a blind accept — followed by the two answers.
  Widget _buildOfferCard(
    BuildContext context,
    AppLocalizations l10n,
    RequesterState state,
    TowRequestModel request,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final proposed = request.assignedProvider;
    final eta = request.estimatedArrivalMinutes;
    // On a covered job there is no price to weigh — the decision is the
    // driver: who, how good, how soon, which truck.
    final fare = request.isCovered ? null : request.estimatedFare;
    final priceText =
        fare != null ? '${fare.toStringAsFixed(3)} ${l10n.omr}' : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (proposed != null)
                _buildDriverIdentity(context, l10n, proposed),
              if (proposed != null) const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _OfferFact(
                      icon: Icons.schedule,
                      label: l10n.estArrival,
                      value: eta != null
                          ? '~${eta.ceil()} ${l10n.minutesShort}'
                          : '—',
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: request.isCovered
                        ? _OfferFact(
                            icon: Icons.verified_user,
                            label: (request.payerName?.trim().isNotEmpty ??
                                    false)
                                ? '${l10n.coveredBy} ${request.payerName!.trim()}'
                                : l10n.coveredBadge,
                            value: l10n.youPayNothing,
                            color: _toneFor(
                                context, AppColors.success, AppColors.darkSuccess),
                          )
                        : _OfferFact(
                            icon: Icons.payments,
                            label: l10n.proposedPrice,
                            value: priceText ?? l10n.priceNotSet,
                            color: _toneFor(
                                context, AppColors.primary, AppColors.accent),
                          ),
                  ),
                ],
              ),
              if (proposed != null) ...[
                const SizedBox(height: 14),
                _buildContactRow(context, l10n, state, request, proposed),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        EmergencyButton(
          label: priceText != null
              ? l10n.acceptWithPrice(priceText)
              : l10n.acceptStart,
          icon: Icons.check_circle,
          isLoading: _respondingToProvider,
          onPressed: _respondingToProvider
              ? null
              : () => _respondToProvider(state, confirm: true),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _respondingToProvider
              ? null
              : () => _respondToProvider(state, confirm: false),
          icon: const Icon(Icons.close, size: 20),
          label: Text(
            l10n.declineFindAnother,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: colorScheme.error,
            side: BorderSide(
                color: colorScheme.error.withValues(alpha: 0.5), width: 1.5),
          ),
        ),
      ],
    );
  }

  /// The assigned driver plus every way of reaching them, in one block.
  Widget _buildDriverCard(
    BuildContext context,
    AppLocalizations l10n,
    RequesterState state,
    TowRequestModel request,
    ServiceProviderModel provider, {
    required bool chatAvailable,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final eta = request.estimatedArrivalMinutes;
    final distance = state.userLocation != null
        ? provider.distanceToUser(state.userLocation!)
        : null;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDriverIdentity(context, l10n, provider),
          if (eta != null || distance != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (eta != null)
                  _MetaPill(
                    icon: Icons.schedule,
                    label: '~${eta.ceil()} ${l10n.minutesShort}',
                    color: AppColors.accent,
                  ),
                if (eta != null && distance != null) const SizedBox(width: 8),
                if (distance != null)
                  _MetaPill(
                    icon: Icons.straighten,
                    label: '${distance.toStringAsFixed(1)} ${l10n.km}',
                    color: _toneFor(context, AppColors.navy, AppColors.darkNavy),
                  ),
              ],
            ),
          ],
          if (chatAvailable) ...[
            const SizedBox(height: 14),
            _buildContactRow(context, l10n, state, request, provider),
          ] else ...[
            const SizedBox(height: 14),
            Row(
              children: [
                _ContactAction(
                  icon: Icons.phone,
                  label: l10n.call,
                  color: _toneFor(
                      context, AppColors.success, AppColors.darkSuccess),
                  onPressed: () => _handleCall(context, provider),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Avatar, name, truck and rating — shared by the offer and the live trip so
  /// the driver never changes shape between the two.
  Widget _buildDriverIdentity(BuildContext context, AppLocalizations l10n,
      ServiceProviderModel provider) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        CircleAvatar(
          radius: 24,
          backgroundColor: AppColors.accent.withValues(alpha: 0.18),
          child: Text(
            initialsOf(provider.name),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: _toneFor(context, AppColors.primary, AppColors.accent),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                provider.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${provider.vehicleType.labelFor(l10n)} · ${provider.vehiclePlate}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.star, size: 15, color: Colors.amber),
              const SizedBox(width: 4),
              Text(
                provider.rating.toStringAsFixed(1),
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Call, chat (with the unread badge) and "let someone know where I am" —
  /// three equal targets, reachable with a thumb.
  Widget _buildContactRow(
    BuildContext context,
    AppLocalizations l10n,
    RequesterState state,
    TowRequestModel request,
    ServiceProviderModel provider,
  ) {
    return Row(
      children: [
        _ContactAction(
          icon: Icons.phone,
          label: l10n.call,
          color: _toneFor(context, AppColors.success, AppColors.darkSuccess),
          onPressed: () => _handleCall(context, provider),
        ),
        const SizedBox(width: 10),
        _ContactAction(
          icon: Icons.chat_bubble_outline,
          label: l10n.chat,
          color: _toneFor(context, AppColors.primary, AppColors.accent),
          badge: state.unreadMessages,
          onPressed: () => _openChat(context, state, request),
        ),
        const SizedBox(width: 10),
        Builder(
          builder: (shareContext) => _ContactAction(
            icon: Icons.ios_share,
            label: l10n.shareTrip,
            color: _toneFor(context, AppColors.navy, AppColors.darkNavy),
            onPressed: () => _shareTrip(shareContext, request),
          ),
        ),
      ],
    );
  }

  /// The price shown on the trip: the provider's proposal while the job runs,
  /// the final fare once it is closed. Null until a price is set, and during
  /// AwaitingCustomer where the offer card carries it instead.
  double? _displayFare(TowRequestModel request) {
    // A covered job is billed to the payer by the operator. The customer is
    // not in that path and must never be shown a figure.
    if (request.isCovered) return null;
    if (request.status == RequestStatus.awaitingCustomer) return null;
    return request.status == RequestStatus.completed
        ? (request.finalFare ?? request.estimatedFare)
        : request.estimatedFare;
  }

  Widget _buildFareCard(
      BuildContext context, AppLocalizations l10n, TowRequestModel request) {
    final colorScheme = Theme.of(context).colorScheme;
    final isCompleted = request.status == RequestStatus.completed;
    final fare = _displayFare(request);
    final fareLabel = isCompleted && request.finalFare != null
        ? l10n.finalFare
        : l10n.proposedPrice;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          if (request.photoUrl != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                '${ApiConstants.serverRoot}${request.photoUrl}',
                width: 44,
                height: 44,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(Icons.broken_image,
                      color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ] else ...[
            Icon(Icons.payments,
                color: _toneFor(context, AppColors.primary, AppColors.accent)),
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
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildScheduledCard(
      BuildContext context, AppLocalizations l10n, TowRequestModel request) {
    final colorScheme = Theme.of(context).colorScheme;
    final tone = _toneFor(context, AppColors.navy, AppColors.darkNavy);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tone.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(Icons.calendar_month, color: tone),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              request.scheduledAt != null
                  ? '${l10n.scheduledFor} ${DateFormat('MMM d, yyyy • h:mm a').format(request.scheduledAt!.toLocal())}'
                  : l10n.requestScheduled,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  /// One quiet footnote, only where the customer would otherwise wonder what
  /// just happened. The headline above already carries the state, so this
  /// never repeats it.
  String? _statusNote(AppLocalizations l10n, TowRequestModel request) {
    // The server flips Accepted -> Arrived off the driver's GPS, so nobody
    // tapped anything — say so.
    return request.status == RequestStatus.arrived
        ? l10n.arrivedAutomatically
        : null;
  }

  /// How far the customer is standing from his own vehicle, in words — and
  /// only while he is still waiting beside it. Once the truck is towing the
  /// car away the gap is the job doing its work, not a safety step worth
  /// naming, and once the trip is over there is nothing to stand clear of.
  String? _awayFromVehicleNote(
    AppLocalizations l10n,
    TowRequestModel? request,
    LocationModel? myLocation,
  ) {
    if (request == null || myLocation == null) return null;
    switch (request.status) {
      case RequestStatus.scheduled:
      case RequestStatus.searching:
      case RequestStatus.pending:
      case RequestStatus.awaitingCustomer:
      case RequestStatus.accepted:
      case RequestStatus.arrived:
        break;
      case RequestStatus.inProgress:
      case RequestStatus.completed:
      case RequestStatus.cancelled:
        return null;
    }

    final km = request.pickupLocation.distanceTo(myLocation);
    if (km < _awayFromVehicleThresholdKm) return null;
    // Metres while he is within walking reach of the car — "0.1 km" is a
    // worse answer to "how far did I get?" than "120 m".
    return l10n.awayFromVehicle(
      km < 1
          ? '${(km * 1000).round()} ${l10n.metersShort}'
          : '${km.toStringAsFixed(1)} ${l10n.km}',
    );
  }

  Widget _buildStatusNote(BuildContext context, String note,
      {IconData icon = Icons.info_outline}) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            note,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorCard(BuildContext context, RequesterState state) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colorScheme.error),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              requesterErrorText(l10n, state.errorMessage),
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: colorScheme.error),
            ),
          ),
          TextButton(
            onPressed: () => state.manualRefresh(),
            style: TextButton.styleFrom(foregroundColor: colorScheme.error),
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }

  // ==================== FOOTER ====================

  /// The single action the trip is waiting on, or nothing at all: once a
  /// driver has accepted there is no button for the customer to press, and an
  /// empty footer is better than a button that does not belong.
  Widget? _buildFooterActions(
    BuildContext context,
    RequesterState state,
    TowRequestModel request,
  ) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;

    switch (request.status) {
      // Booked for later or still searching: calling it off stays one tap
      // away. At AwaitingCustomer the answer is accept or decline on the offer
      // card — a third button there would only muddy the decision, and the
      // close control on the map still cancels exactly as it always did.
      case RequestStatus.scheduled:
      case RequestStatus.searching:
      case RequestStatus.pending:
        return OutlinedButton.icon(
          onPressed: () => _showCancelConfirmation(context, state),
          icon: const Icon(Icons.close, size: 20),
          label: Text(l10n.cancelRequest),
          style: OutlinedButton.styleFrom(
            foregroundColor: colorScheme.error,
            side: BorderSide(
                color: colorScheme.error.withValues(alpha: 0.4), width: 1.5),
          ),
        );

      // Once a provider has accepted, cancellation is locked: the way to
      // change anything is the driver card's own call button.
      case RequestStatus.awaitingCustomer:
      case RequestStatus.accepted:
      case RequestStatus.arrived:
      case RequestStatus.inProgress:
        return null;

      case RequestStatus.completed:
        return Column(
          children: [
            Text(
              _ratingSubmitted ? l10n.thanksForRating : l10n.howWasService,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (!_ratingSubmitted) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final star = i + 1;
                  return IconButton(
                    icon: Icon(
                      star <= _rating ? Icons.star : Icons.star_border,
                      color: Colors.amber,
                      size: 34,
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
            ],
            const SizedBox(height: 12),
            EmergencyButton(
              label: l10n.done,
              icon: Icons.home,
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
          onPressed: () {
            state.reset();
            Navigator.of(context).pop();
          },
        );
    }
  }

  // ==================== ACTIONS ====================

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
                style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error),
                child: Text(l10n.cancelRequest),
              ),
            ],
          ),
        );
      },
    );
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
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error),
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

/// Status colours are brand constants, but the light palette's greens, blues
/// and ambers go muddy on the dark theme's deep navy — pick the readable one
/// for the active brightness instead of hardcoding either.
Color _toneFor(BuildContext context, Color light, Color dark) =>
    Theme.of(context).brightness == Brightness.dark ? dark : light;

/// Chevron that points the way the language reads. The material chevrons carry
/// `matchTextDirection`, so the framework already mirrors this one under RTL —
/// swapping it for `chevron_left` as well would mirror it twice and point it
/// back the way the customer came from.
const IconData _forwardChevron = Icons.chevron_right;

// ==================== STATUS HERO ====================

/// What the customer reads first: a living orb, one calm headline, one honest
/// subtitle, and a four-step rail that never claims more progress than the
/// trip actually has.
class _StatusHero extends StatefulWidget {
  final TowRequestModel request;

  const _StatusHero({required this.request});

  @override
  State<_StatusHero> createState() => _StatusHeroState();
}

class _StatusHeroState extends State<_StatusHero> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant _StatusHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.request.status != oldWidget.request.status) _syncTicker();
  }

  /// The elapsed counter only runs while there is a wait to be honest about.
  void _syncTicker() {
    if (_showsElapsed) {
      _ticker ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  bool get _showsElapsed =>
      widget.request.status == RequestStatus.searching ||
      widget.request.status == RequestStatus.pending;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _elapsedText() {
    final elapsed = widget.request.elapsedTime;
    final seconds = elapsed.isNegative ? 0 : elapsed.inSeconds;
    final minutes = seconds ~/ 60;
    return '$minutes:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final request = widget.request;
    final visual = _tripVisual(context, request);
    final step = _tripStep(request.status);
    final showRail = request.status != RequestStatus.cancelled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _PulseOrb(
              icon: visual.icon,
              color: visual.color,
              active: visual.live,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _headline(l10n, request),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleLarge?.copyWith(
                      color: colorScheme.onSurface,
                      height: 1.2,
                    ),
                  ),
                  if (_subtitle(l10n, request) != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _subtitle(l10n, request)!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (showRail) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _TripRail(
                  step: step,
                  color: visual.color,
                  animating: visual.live,
                ),
              ),
              if (_showsElapsed) ...[
                const SizedBox(width: 12),
                Icon(Icons.timer_outlined,
                    size: 14, color: colorScheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Text(
                  _elapsedText(),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  /// One calm sentence. Never a status enum, never the backend's vocabulary.
  String _headline(AppLocalizations l10n, TowRequestModel request) {
    if (request.status == RequestStatus.awaitingCustomer) {
      return l10n.providerFoundConfirm;
    }
    return customerStatusHeadline(l10n, request.status);
  }

  /// The honest half: what is actually happening, or when, or how soon.
  String? _subtitle(AppLocalizations l10n, TowRequestModel request) {
    switch (request.status) {
      case RequestStatus.scheduled:
        return request.scheduledAt != null
            ? '${l10n.scheduledFor} ${DateFormat('MMM d • h:mm a').format(request.scheduledAt!.toLocal())}'
            : l10n.requestScheduled;
      case RequestStatus.searching:
      case RequestStatus.pending:
        // The stored copy is written for a notification body, with a hard
        // break in it — on one line here it reads as a sentence.
        return l10n.requestSentToProviders.replaceAll('\n', ' ');
      case RequestStatus.awaitingCustomer:
        return l10n.providerWantsToHelp;
      case RequestStatus.accepted:
        final eta = request.estimatedArrivalMinutes;
        return eta != null
            ? '${l10n.arrivingInMinutes} ~${eta.ceil()} ${l10n.minutesShort}'
            : l10n.helpIsOnTheWay;
      case RequestStatus.arrived:
        return l10n.providerArrivedMeet;
      case RequestStatus.inProgress:
        return request.serviceType == ServiceType.towing
            ? l10n.vehicleBeingTowed
            : null;
      case RequestStatus.completed:
        return l10n.thankYou;
      case RequestStatus.cancelled:
        return null;
    }
  }
}

/// Colour, icon and whether the trip is still moving, for one status.
class _TripVisual {
  final Color color;
  final IconData icon;
  final bool live;

  const _TripVisual(this.color, this.icon, {required this.live});
}

_TripVisual _tripVisual(BuildContext context, TowRequestModel request) {
  final service = request.serviceType ?? ServiceType.towing;
  switch (request.status) {
    case RequestStatus.scheduled:
      return _TripVisual(
        _toneFor(context, AppColors.navy, AppColors.darkNavy),
        Icons.event,
        live: false,
      );
    case RequestStatus.searching:
    case RequestStatus.pending:
      return _TripVisual(
        _toneFor(context, AppColors.info, AppColors.darkInfo),
        service.icon,
        live: true,
      );
    case RequestStatus.awaitingCustomer:
      return const _TripVisual(AppColors.accent, Icons.handshake, live: true);
    case RequestStatus.accepted:
      return const _TripVisual(AppColors.accent, Icons.navigation, live: true);
    case RequestStatus.arrived:
      return _TripVisual(
        _toneFor(context, AppColors.success, AppColors.darkSuccess),
        Icons.where_to_vote,
        live: false,
      );
    case RequestStatus.inProgress:
      return _TripVisual(
        _toneFor(context, AppColors.warning, AppColors.accentLight),
        service.icon,
        live: true,
      );
    case RequestStatus.completed:
      return _TripVisual(
        _toneFor(context, AppColors.success, AppColors.darkSuccess),
        Icons.check_circle,
        live: false,
      );
    case RequestStatus.cancelled:
      return _TripVisual(
        Theme.of(context).colorScheme.error,
        Icons.cancel,
        live: false,
      );
  }
}

/// Which of the four trip steps the request is on. A proposal is still the
/// first step: nobody is driving yet.
int _tripStep(RequestStatus status) {
  switch (status) {
    case RequestStatus.scheduled:
    case RequestStatus.searching:
    case RequestStatus.pending:
    case RequestStatus.awaitingCustomer:
    case RequestStatus.cancelled:
      return 0;
    case RequestStatus.accepted:
      return 1;
    case RequestStatus.arrived:
      return 2;
    case RequestStatus.inProgress:
      return 3;
    case RequestStatus.completed:
      return 4;
  }
}

/// A breathing ring around the status icon — the screen's only idle motion,
/// and the thing that says "we are still working" without a word.
class _PulseOrb extends StatefulWidget {
  final IconData icon;
  final Color color;
  final bool active;

  const _PulseOrb({
    required this.icon,
    required this.color,
    required this.active,
  });

  @override
  State<_PulseOrb> createState() => _PulseOrbState();
}

class _PulseOrbState extends State<_PulseOrb>
    with SingleTickerProviderStateMixin {
  static const double _core = 48;
  static const double _halo = 68;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _PulseOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final core = Container(
      width: _core,
      height: _core,
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: 0.16),
        shape: BoxShape.circle,
      ),
      child: Icon(widget.icon, color: widget.color, size: 24),
    );

    return SizedBox(
      width: _halo,
      height: _halo,
      child: widget.active
          ? AnimatedBuilder(
              animation: _controller,
              builder: (context, child) => Stack(
                alignment: Alignment.center,
                children: [
                  _ring(0),
                  _ring(0.5),
                  child!,
                ],
              ),
              child: core,
            )
          : Center(child: core),
    );
  }

  Widget _ring(double offset) {
    final t = (_controller.value + offset) % 1.0;
    final size = _core + (_halo - _core) * t;
    return Opacity(
      opacity: (1 - t) * 0.5,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: widget.color.withValues(alpha: 0.6)),
        ),
      ),
    );
  }
}

/// Four segments: finding, on the way, arrived, in service. Filled up to the
/// step the request really reached; the one in play carries a slow sweep so
/// the wait never looks frozen.
class _TripRail extends StatefulWidget {
  final int step;
  final Color color;
  final bool animating;

  const _TripRail({
    required this.step,
    required this.color,
    required this.animating,
  });

  @override
  State<_TripRail> createState() => _TripRailState();
}

class _TripRailState extends State<_TripRail>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animating) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _TripRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animating && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animating && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final idle = Theme.of(context).colorScheme.outline.withValues(alpha: 0.45);
    return Row(
      children: List.generate(4, (index) {
        final done = index < widget.step;
        final active = index == widget.step;
        return Expanded(
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: index == 3 ? 0 : 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: Stack(
                  children: [
                    Container(
                      color: done
                          ? widget.color
                          : active
                              ? widget.color.withValues(alpha: 0.28)
                              : idle,
                    ),
                    if (active && widget.animating)
                      AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) => Align(
                          alignment: AlignmentDirectional(
                              -1.4 + 2.8 * _controller.value, 0),
                          child: FractionallySizedBox(
                            widthFactor: 0.5,
                            child: Container(color: widget.color),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

// ==================== SMALL PARTS ====================

/// Circular control floating over the map.
class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color? color;
  final VoidCallback onPressed;

  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: IconButton(
        icon: Icon(icon, color: color),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}

/// One fact on the offer card: ETA, price, or who is paying.
class _OfferFact extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _OfferFact({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact fact pill (ETA, distance) under the driver's name.
class _MetaPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MetaPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Call / chat / share, as equal thumb-sized targets.
class _ContactAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final int badge;
  final VoidCallback onPressed;

  const _ContactAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onPressed,
              child: Container(
                height: 62,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 20, color: color),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (badge > 0)
            PositionedDirectional(
              top: -6,
              end: -6,
              child: _UnreadBadge(count: badge),
            ),
        ],
      ),
    );
  }
}

/// Small counter shown on the chat action while messages are unread.
class _UnreadBadge extends StatelessWidget {
  final int count;

  const _UnreadBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: colorScheme.error,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: colorScheme.surface, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: TextStyle(
          color: colorScheme.onError,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// One rung of the escalation ladder. The labels are sentences, so the text
/// wraps instead of overflowing, and the rung waiting on its call carries the
/// spinner while both stay disabled.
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

// ==================== WHILE YOU WAIT ====================

/// The optional extras, in the order a driver would ask for them.
enum _DetailStep { vehicle, problem, photo, dropoff }

/// "Help your driver find you" — the details the one-tap dispatch skipped.
///
/// Deliberately not a form: the steps are a short list of one-line rows, only
/// one of them opens at a time, each says "Optional" until it is answered and
/// carries a tick once it is. Nothing here blocks the trip, a refused save
/// keeps every character that was typed, and the whole block disappears once
/// the driver is on site.
class _WhileYouWaitCard extends StatefulWidget {
  final TowRequestModel request;

  /// While the search is still running, the first unanswered step opens by
  /// itself — one small thing to do, instead of a closed list to discover.
  final bool openFirstStep;

  const _WhileYouWaitCard({
    super.key,
    required this.request,
    this.openFirstStep = false,
  });

  @override
  State<_WhileYouWaitCard> createState() => _WhileYouWaitCardState();
}

class _WhileYouWaitCardState extends State<_WhileYouWaitCard> {
  final _vehicleController = TextEditingController();
  final _problemController = TextEditingController();
  final _picker = ImagePicker();

  _DetailStep? _open;
  _DetailStep? _saving;
  _DetailStep? _failed;
  bool _seeded = false;
  bool _savedAnything = false;
  String? _selectedVehicleType;
  LocationModel? _dropoff;
  Uint8List? _photoBytes;
  String? _photoName;

  @override
  void initState() {
    super.initState();
    _vehicleController.text = widget.request.vehicleDescription ?? '';
    _problemController.text = widget.request.problemDescription ?? '';
    _dropoff = widget.request.dropoffLocation;
    if (widget.openFirstStep && _vehicleController.text.trim().isEmpty) {
      _open = _DetailStep.vehicle;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    // Re-select the chip the description came from, so reopening the step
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

  List<_DetailStep> get _steps => [
        _DetailStep.vehicle,
        _DetailStep.problem,
        _DetailStep.photo,
        // Where to leave the car is a towing question only — it is meaningless
        // for fuel, a flat tyre or a jump start.
        if (_isTowing) _DetailStep.dropoff,
      ];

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

  /// Answered AND on the request — the tick only ever means "the driver has
  /// this", never "you typed something".
  bool _isSaved(_DetailStep step) {
    switch (step) {
      case _DetailStep.vehicle:
        return (widget.request.vehicleDescription ?? '').trim().isNotEmpty;
      case _DetailStep.problem:
        return (widget.request.problemDescription ?? '').trim().isNotEmpty;
      case _DetailStep.photo:
        return widget.request.photoUrl != null;
      case _DetailStep.dropoff:
        // The point on screen is the one the picker handed back, which is not
        // the one the driver has until it survives a round trip — a request
        // that already carries a different drop-off is not this one saved.
        final sent = widget.request.dropoffLocation;
        final picked = _dropoff;
        return sent != null && picked != null && _sameSpot(picked, sent);
    }
  }

  /// Typed or picked, not sent yet.
  bool _isPending(_DetailStep step) {
    switch (step) {
      case _DetailStep.vehicle:
        final typed = _vehicleController.text.trim();
        return typed.isNotEmpty &&
            typed != (widget.request.vehicleDescription ?? '').trim();
      case _DetailStep.problem:
        final typed = _problemController.text.trim();
        return typed.isNotEmpty &&
            typed != (widget.request.problemDescription ?? '').trim();
      case _DetailStep.photo:
        return _photoBytes != null;
      case _DetailStep.dropoff:
        final picked = _dropoff;
        if (picked == null) return false;
        final sent = widget.request.dropoffLocation;
        return sent == null || !_sameSpot(picked, sent);
    }
  }

  /// Two points are the same drop-off when they sit on the same spot, roughly
  /// a metre apart. Compared by coordinate rather than identity: the saved copy
  /// is re-parsed off the server and is never the object the picker returned.
  bool _sameSpot(LocationModel a, LocationModel b) =>
      (a.latitude - b.latitude).abs() < 0.00001 &&
      (a.longitude - b.longitude).abs() < 0.00001;

  String _title(AppLocalizations l10n, _DetailStep step) {
    switch (step) {
      case _DetailStep.vehicle:
        return l10n.whatTypeOfVehicle;
      case _DetailStep.problem:
        return l10n.whatsTheProblem;
      case _DetailStep.photo:
        return l10n.photoOfVehicle;
      case _DetailStep.dropoff:
        return l10n.dropoffLocation;
    }
  }

  String _value(AppLocalizations l10n, _DetailStep step) {
    switch (step) {
      case _DetailStep.vehicle:
        final typed = _vehicleController.text.trim();
        return typed.isEmpty ? l10n.optionalLabel : typed;
      case _DetailStep.problem:
        final typed = _problemController.text.trim();
        return typed.isEmpty ? l10n.optionalLabel : typed;
      case _DetailStep.photo:
        return _photoBytes != null || widget.request.photoUrl != null
            ? l10n.changePhoto
            : l10n.optionalLabel;
      case _DetailStep.dropoff:
        final dropoff = _dropoff;
        if (dropoff == null) return l10n.optionalLabel;
        return dropoff.address ??
            '${dropoff.latitude.toStringAsFixed(4)}, ${dropoff.longitude.toStringAsFixed(4)}';
    }
  }

  IconData _icon(_DetailStep step) {
    switch (step) {
      case _DetailStep.vehicle:
        return Icons.directions_car;
      case _DetailStep.problem:
        return Icons.build_circle_outlined;
      case _DetailStep.photo:
        return Icons.photo_camera;
      case _DetailStep.dropoff:
        return Icons.flag;
    }
  }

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

  Future<void> _pickPhoto(ImageSource source) async {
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
        _failed = null;
      });
    } catch (e) {
      debugPrint('pickImage error: $e');
    }
  }

  /// Sends whatever has been filled in so far. Only the step that asked for it
  /// shows the spinner, nothing on screen is disabled while it runs, and a
  /// refusal changes nothing except an inline line offering another try — the
  /// typed text is never cleared, saved or not.
  Future<void> _persist(_DetailStep step) async {
    if (_saving != null) return;
    final state = context.read<RequesterState>();
    final api = context.read<AppState>().apiService;
    final requestId = int.tryParse(widget.request.id);

    setState(() {
      _saving = step;
      _failed = null;
    });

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
      // neither may come back as "saved" over a picture the driver never got.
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
      _saving = null;
      _failed = ok ? null : step;
      if (ok) {
        _savedAnything = true;
        _open = null;
        if (bytes != null) {
          // The photo now lives on the request itself; the row falls back to
          // the stored one.
          _photoBytes = null;
          _photoName = null;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final steps = _steps;
    final answered = steps.where(_isSaved).length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.edit_location_alt,
                    size: 19, color: AppColors.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.helpDriverFindYou,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _savedAnything
                          ? l10n.detailsSaved
                          : l10n.helpDriverFindYouSubtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (answered > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _toneFor(
                            context, AppColors.success, AppColors.darkSuccess)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    '$answered/${steps.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _toneFor(
                          context, AppColors.success, AppColors.darkSuccess),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          for (final step in steps) ...[
            _buildStep(context, l10n, step),
            if (step != steps.last) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildStep(
      BuildContext context, AppLocalizations l10n, _DetailStep step) {
    final colorScheme = Theme.of(context).colorScheme;
    final isOpen = _open == step;
    final saved = _isSaved(step);
    final pending = _isPending(step);
    final success = _toneFor(context, AppColors.success, AppColors.darkSuccess);

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isOpen
                ? AppColors.accent.withValues(alpha: 0.6)
                : colorScheme.outline.withValues(alpha: 0.7),
            width: isOpen ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () =>
                    setState(() => _open = isOpen ? null : step),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(
                    children: [
                      _stepLeading(context, step),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _title(l10n, step),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _value(l10n, step),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_saving == step)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppColors.accent),
                        )
                      else if (saved && !pending)
                        Icon(Icons.check_circle, size: 20, color: success)
                      else if (pending)
                        const Icon(Icons.radio_button_unchecked,
                            size: 20, color: AppColors.accent)
                      else
                        Icon(
                          isOpen ? Icons.expand_less : _forwardChevron,
                          size: 20,
                          color: colorScheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (isOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: _buildEditor(context, l10n, step),
              ),
          ],
        ),
      ),
    );
  }

  Widget _stepLeading(BuildContext context, _DetailStep step) {
    if (step == _DetailStep.photo) {
      final thumbnail = _photoThumbnail(36);
      if (thumbnail != null) return thumbnail;
    }
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        _icon(step),
        size: 18,
        color: _toneFor(context, AppColors.primary, AppColors.accent),
      ),
    );
  }

  Widget? _photoThumbnail(double size) {
    final bytes = _photoBytes;
    if (bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(bytes, width: size, height: size, fit: BoxFit.cover),
      );
    }
    final url = widget.request.photoUrl;
    if (url == null) return null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        '${ApiConstants.serverRoot}$url',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => SizedBox(
          width: size,
          height: size,
          child: const Icon(Icons.photo_camera,
              size: 18, color: AppColors.accent),
        ),
      ),
    );
  }

  Widget _buildEditor(
      BuildContext context, AppLocalizations l10n, _DetailStep step) {
    switch (step) {
      case _DetailStep.vehicle:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                    if (!isSelected && _vehicleController.text.trim().isEmpty) {
                      _vehicleController.text = label;
                    }
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            _field(
              context,
              controller: _vehicleController,
              label: l10n.vehicleDescription,
              hint: l10n.vehicleHint,
            ),
            _buildEditorFooter(context, l10n, step,
                canSave: _vehicleController.text.trim().isNotEmpty ||
                    _selectedVehicleType != null),
          ],
        );

      case _DetailStep.problem:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _commonProblems(l10n).map((problem) {
                final isSelected = _problemController.text.trim() == problem;
                return _Chip(
                  label: problem,
                  isSelected: isSelected,
                  color: _toneFor(
                      context, AppColors.warning, AppColors.accentLight),
                  onTap: () => setState(
                      () => _problemController.text = isSelected ? '' : problem),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            _field(
              context,
              controller: _problemController,
              label: l10n.additionalDetails,
              hint: l10n.problemHint,
              maxLines: 3,
            ),
            _buildEditorFooter(context, l10n, step,
                canSave: _problemController.text.trim().isNotEmpty),
          ],
        );

      case _DetailStep.photo:
        final preview = _photoThumbnail(72);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (preview != null) ...[
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      preview,
                      // Only a picture that has not been sent yet can be taken
                      // back here — once the driver has it, it is theirs.
                      if (_photoBytes != null)
                        PositionedDirectional(
                          top: -6,
                          end: -6,
                          child: Material(
                            color: Theme.of(context).colorScheme.surface,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => setState(() {
                                _photoBytes = null;
                                _photoName = null;
                              }),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(
                                  Icons.close,
                                  size: 14,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: _SoftButton(
                          icon: Icons.photo_camera,
                          label: l10n.camera,
                          onPressed: () => _pickPhoto(ImageSource.camera),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _SoftButton(
                          icon: Icons.photo_library,
                          label: l10n.gallery,
                          onPressed: () => _pickPhoto(ImageSource.gallery),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            _buildEditorFooter(context, l10n, step,
                canSave: _photoBytes != null),
          ],
        );

      case _DetailStep.dropoff:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: _SoftButton(
                icon: Icons.map_outlined,
                label: l10n.pickDropoff,
                onPressed: _pickDropoff,
              ),
            ),
            if (_dropoff != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.flag,
                      size: 16,
                      color: _toneFor(
                          context, AppColors.primary, AppColors.accent)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _value(l10n, step),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                    onPressed: () => setState(() => _dropoff = null),
                  ),
                ],
              ),
            ],
            _buildEditorFooter(context, l10n, step, canSave: _dropoff != null),
          ],
        );
    }
  }

  /// Every step ends the same way: leave it out, or send it. Both are one tap
  /// and neither is louder than the trip itself.
  Widget _buildEditorFooter(
    BuildContext context,
    AppLocalizations l10n,
    _DetailStep step, {
    required bool canSave,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final busy = _saving == step;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_failed == step) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.error_outline, size: 16, color: colorScheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.error,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: colorScheme.error),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 6),
        Row(
          children: [
            TextButton(
              onPressed: busy ? null : () => setState(() => _open = null),
              style: TextButton.styleFrom(
                  foregroundColor: colorScheme.onSurfaceVariant),
              child: Text(l10n.skip),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: !canSave || _saving != null
                  ? null
                  : () => _persist(step),
              icon: busy
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: colorScheme.onPrimary),
                    )
                  : const Icon(Icons.check, size: 18),
              label: Text(_failed == step ? l10n.retry : l10n.save),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _field(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String hint,
    int maxLines = 1,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      maxLines: maxLines,
      textInputAction:
          maxLines == 1 ? TextInputAction.done : TextInputAction.newline,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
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
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.14)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: isSelected ? color : colorScheme.outline,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
            color: isSelected ? color : colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

/// Quiet bordered button used inside a detail step — never competes with the
/// trip's own primary action.
class _SoftButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const _SoftButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: colorScheme.onSurface,
        side: BorderSide(color: colorScheme.outline),
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
