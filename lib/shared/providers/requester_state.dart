import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_localizations.dart';
import '../../data/models/models.dart';
import '../../core/services/services.dart';

/// State manager for service requester (user needing towing).
///
/// Now connects to the real ASP.NET backend API.
class RequesterState extends ChangeNotifier {
  final ApiService _apiService;
  final RealLocationService locationService;
  final RealtimeService _realtime = RealtimeService();

  /// Pinned trip notification, driven by the app itself (no FCM). Mirrors the
  /// request's status into the shade for as long as the trip is live.
  final TripNotificationService _notifications;

  /// Strings for the notification text. The states build it outside the widget
  /// tree, so the screens push the current locale in; English until they do.
  ///
  /// A new language has to rewrite whatever is already pinned: otherwise the
  /// customer switches to Arabic mid-trip and the row keeps talking to them in
  /// English until the next status change moves it.
  AppLocalizations _strings = AppLocalizations.forLanguage('en');
  set strings(AppLocalizations value) {
    final changed = _strings.locale.languageCode != value.locale.languageCode;
    _strings = value;
    if (!changed || _currentRequest == null) return;
    _notifiedKey = null;
    _syncNotification();
  }

  /// The last title+body posted. Repeats are skipped so a 30s fallback poll
  /// never rewrites an unchanged notification.
  String? _notifiedKey;

  /// Set in [dispose]. Guards against async continuations (polling / realtime)
  /// that resolve AFTER the state is disposed.
  bool _disposed = false;

  RequesterState({
    required ApiService apiService,
    required this.locationService,
    TripNotificationService? notifications,
  })  : _apiService = apiService,
        _notifications = notifications ?? TripNotificationService.instance;

  /// Never notify after disposal — avoids "used after being disposed" crashes.
  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  /// Exposed so the chat screen can subscribe to live `ChatMessage` events on
  /// the same hub connection.
  RealtimeService? get realtime => _realtime;

  // Current request
  TowRequestModel? _currentRequest;
  TowRequestModel? get currentRequest => _currentRequest;

  /// True when the current job is billed to an insurer / auto club instead of
  /// the customer — Saaed is not in the money path, it only routes the job to a
  /// truck that payer already approves.
  bool get isCovered => _currentRequest?.isCovered ?? false;

  /// The payer on the current request, for "Covered by X". Null on an ordinary
  /// paid request.
  String? get payerName => _currentRequest?.payerName;

  /// The customer chose to reach the nearest approved truck even though they
  /// are outside its declared zone — a longer wait they asked for.
  bool get isEscalated => _currentRequest?.isEscalated ?? false;

  // Available providers
  List<ServiceProviderModel> _nearbyProviders = [];
  List<ServiceProviderModel> get nearbyProviders => _nearbyProviders;

  // Loading/searching state
  bool _isSearching = false;
  bool get isSearching => _isSearching;

  /// Why the last requester action failed, as a STABLE machine-readable code —
  /// never interpolated English or a response body, so the screens can localize
  /// it. One of 'create_failed', 'search_failed', 'coverage_not_applicable',
  /// 'network'; null when there is no error. The real exception goes to
  /// [debugPrint] for developers.
  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  /// A failure that never reached the backend (no HTTP answer at all) is
  /// reported as 'network' so the UI can point at the connection instead of
  /// blaming the action.
  String _failureCode(Object error, String code) =>
      error is ApiException ? code : 'network';

  // User location (pickup point, captured when the request is created)
  LocationModel? _userLocation;
  LocationModel? get userLocation => _userLocation;

  // Request ID (int for API)
  int? _currentRequestId;

  // Unread chat messages from the assigned provider (badge on the chat button)
  int _unreadMessages = 0;
  int get unreadMessages => _unreadMessages;

  // True while the chat screen for this request is on screen.
  bool _chatOpen = false;

  /// Bumped by every local change to the badge (a pushed message, the chat
  /// screen opening). A count GET already in flight cannot see those, so its
  /// answer must not overwrite the newer local value.
  int _unreadMutationSeq = 0;

  /// Bumped by every local change to the request itself (confirm, decline,
  /// details, escalate, drop-coverage, photo, cancel, reset). The 30s fallback
  /// poll runs in parallel with those, and a GET that left before one of them
  /// landed carries the OLD request — applying it would put the coverage back
  /// on a customer who just chose to pay themselves.
  int _requestMutationSeq = 0;

  /// Statuses in which chatting with the assigned provider is allowed.
  static const _chatStatuses = {
    RequestStatus.awaitingCustomer,
    RequestStatus.accepted,
    RequestStatus.arrived,
    RequestStatus.inProgress,
  };

  /// Called around the chat screen's lifetime. While the chat is open messages
  /// are read on arrival, so they never raise the badge.
  void setChatOpen(bool open) {
    _chatOpen = open;
    if (open) _unreadMessages = 0;
    _unreadMutationSeq++;
    notifyListeners();
  }

  /// Refresh the unread badge from the backend. Zero unless there is an active
  /// request with an assigned provider in a chat-capable status.
  Future<void> refreshUnread() async {
    final requestId = _currentRequestId;
    final chatable = _currentRequest?.assignedProvider != null &&
        _chatStatuses.contains(_currentRequest?.status);
    if (requestId == null || !chatable || _chatOpen) {
      if (_unreadMessages != 0) {
        _unreadMessages = 0;
        notifyListeners();
      }
      return;
    }
    final seq = _unreadMutationSeq;
    final count = await _apiService.getUnreadCount(requestId);
    // null means the fetch itself failed — keep whatever the badge already
    // shows instead of wiping a real count.
    if (count == null) return;
    // A reset()/new request while this was in flight must not adopt the old
    // request's count, and neither must a count that predates a message pushed
    // while it was in flight — adopting it would drop the badge that message
    // just raised.
    if (_disposed ||
        _chatOpen ||
        _currentRequestId != requestId ||
        _unreadMutationSeq != seq) {
      return;
    }
    if (count != _unreadMessages) {
      _unreadMessages = count;
      notifyListeners();
    }
  }

  /// Arm the badge handler. Registration is per-handler on the shared
  /// connection (and idempotent), so the chat screen's own 'ChatMessage'
  /// subscription neither replaces nor removes this one.
  void _subscribeChat() {
    _realtime.on('ChatMessage', _handleChatMessage);
  }

  /// Count messages sent by the provider while the chat screen is closed.
  void _handleChatMessage(List<Object?>? args) {
    if (_disposed || _chatOpen) return;
    try {
      final payload = (args != null && args.isNotEmpty) ? args.first : null;
      if (payload is! Map) return;
      final map = Map<String, dynamic>.from(payload);
      if ((map['requestId'] as num?)?.toInt() != _currentRequestId) return;
      if (map['senderIsProvider'] != true) return;
      _unreadMessages++;
      _unreadMutationSeq++;
      notifyListeners();
    } catch (e) {
      debugPrint('Error parsing chat notification: $e');
    }
  }

  // Polling timer for request updates (fallback — SignalR is primary)
  Timer? _pollingTimer;

  // Search timeout: no provider proposed within AppConstants.searchTimeout.
  Timer? _searchTimeoutTimer;
  bool _searchTimedOut = false;
  bool get searchTimedOut => _searchTimedOut;

  /// Keep waiting after a timeout — clears the flag and re-arms the timer.
  void resetSearchTimeout() {
    _searchTimedOut = false;
    _startSearchTimeout();
    notifyListeners();
  }

  void _startSearchTimeout() {
    // Reached from continuations after awaits (escalate / dropCoverage call
    // resetSearchTimeout once the backend answers) — a timer armed after
    // dispose is never cancelled.
    if (_disposed) return;
    _searchTimeoutTimer?.cancel();
    _searchTimeoutTimer = Timer(AppConstants.searchTimeout, () {
      if (_disposed) return;
      final status = _currentRequest?.status;
      final stillSearching = status == RequestStatus.searching ||
          status == RequestStatus.pending;
      if (stillSearching && _currentRequest?.assignedProvider == null) {
        _searchTimedOut = true;
        notifyListeners();
      }
    });
  }

  void _cancelSearchTimeout() {
    _searchTimeoutTimer?.cancel();
    _searchTimeoutTimer = null;
    _searchTimedOut = false;
  }

  /// Resume an in-flight request after the app was reopened ("save progress").
  void resume(TowRequestModel request) {
    _currentRequest = request;
    _currentRequestId = int.tryParse(request.id);
    _userLocation = request.pickupLocation;
    _isSearching = false;
    if (request.status == RequestStatus.searching ||
        request.status == RequestStatus.pending) {
      _startSearchTimeout();
    }
    _syncNotification();
    notifyListeners();
    _startPolling();
  }

  /// Resume by id only — used when reopening from a locally-cached marker while
  /// offline. Polling backfills the full request once connectivity returns.
  void resumeById(int requestId) {
    _currentRequestId = requestId;
    _isSearching = false;
    notifyListeners();
    _startPolling();
  }

  /// Start a new towing request. Only [userLocation] is required — the
  /// one-tap dispatch creates the request from the GPS fix alone and the
  /// customer fills the rest in through [updateDetails] while they wait. A
  /// photo given as [photoBytes] is uploaded right after the request exists.
  ///
  /// [coverageProfileId] turns this into a covered job: the backend snapshots
  /// the payer onto the request, and from then on only trucks that payer
  /// approves can ever see it.
  Future<void> requestTowing({
    required LocationModel userLocation,
    String? vehicleDescription,
    String? problemDescription,
    ServiceType? serviceType,
    LocationModel? dropoff,
    DateTime? scheduledAt,
    Uint8List? photoBytes,
    String? photoName,
    int? vehicleId,
    int? coverageProfileId,
  }) async {
    _isSearching = true;
    _errorMessage = null;
    _userLocation = userLocation;
    notifyListeners();

    try {
      // Create request via API
      _currentRequest = await _apiService.createRequest(
        userLatitude: userLocation.latitude,
        userLongitude: userLocation.longitude,
        userAddress: userLocation.address,
        vehicleDescription: vehicleDescription,
        problemDescription: problemDescription,
        serviceType: serviceType?.apiValue,
        dropoff: dropoff,
        scheduledAt: scheduledAt,
        vehicleId: vehicleId,
        coverageProfileId: coverageProfileId,
      );

      if (_disposed) return;
      _currentRequestId = int.tryParse(_currentRequest!.id);
      _syncNotification();
      notifyListeners();

      if (photoBytes != null && _currentRequestId != null) {
        final photoUrl = await _apiService.uploadRequestPhoto(
            _currentRequestId!, photoBytes,
            filename: photoName);
        if (_disposed) return;
        if (photoUrl != null) {
          _requestMutationSeq++;
          _currentRequest = _currentRequest?.copyWith(photoUrl: photoUrl);
          notifyListeners();
        }
      }

      // If the backend returned an EXISTING active request (already past
      // Searching — e.g. created on another device), don't re-run the search or
      // clobber its real status to "pending"; just resume tracking it.
      if (_currentRequest!.status == RequestStatus.searching) {
        await _searchForProviders(userLocation);
      } else {
        _isSearching = false;
        notifyListeners();
        _startPolling();
      }
    } catch (e) {
      debugPrint('Error creating request: $e');
      // A policy that does not pay for the service the customer picked is a
      // refusal they can act on, not a generic failure — keep the code so the
      // screen can say exactly that instead of swallowing it.
      _errorMessage =
          e is ApiException && e.errorCode == 'coverage_not_applicable'
              ? 'coverage_not_applicable'
              : _failureCode(e, 'create_failed');
      _isSearching = false;
      notifyListeners();
    }
  }

  /// Search for nearby available providers
  Future<void> _searchForProviders(LocationModel userLocation) async {
    try {
      _nearbyProviders = await _apiService.findNearbyProviders(
        latitude: userLocation.latitude,
        longitude: userLocation.longitude,
        radiusKm: 50.0,
      );
      // Disposed while the search was in flight — a poll armed now would never
      // be cancelled, and a notification posted now would never be cleared.
      if (_disposed) return;

      // Even if no providers available right now, the request is created
      // and providers will see it when they come online
      if (_nearbyProviders.isEmpty) {
        debugPrint('No providers available right now, but request is created');
      }

      // Request is now pending - waiting for a provider to accept
      _currentRequest = _currentRequest?.copyWith(status: RequestStatus.pending);
      _isSearching = false;
      _startSearchTimeout();
      _syncNotification();
      notifyListeners();

      // Start polling for updates - when provider accepts, status will change
      _startPolling();

    } catch (e) {
      debugPrint('Error searching for providers: $e');
      _errorMessage = _failureCode(e, 'search_failed');
      _isSearching = false;
      notifyListeners();
    }
  }

  void _startPolling() async {
    // ensurePolling() runs from the continuation of every local action
    // (confirm / decline / escalate / dropCoverage), so this is reachable
    // after dispose: the poll it arms would never be cancelled and would keep
    // driving the notification sync.
    if (_disposed) return;
    _pollingTimer?.cancel();

    // Fallback first: a slow safety-net poll armed before any hub work, so a
    // transient SignalR failure can never freeze the tracking screen.
    _pollingTimer = Timer.periodic(
      AppConstants.fallbackPollInterval,
      (_) {
        _refreshRequest();
        refreshUnread();
      },
    );
    _refreshRequest();
    refreshUnread();

    // Primary: SignalR push from the backend — event payloads carry the full
    // request, applied directly with no refetch.
    if (_currentRequestId != null) {
      try {
        await _realtime.connect(token: _apiService.authToken);
        if (_disposed) return;
        await _realtime.joinRequest(_currentRequestId!);
        if (_disposed) return;
        // on() ignores a repeat registration of the same handler, so re-entry
        // (resume/confirm/decline) can't stack duplicates over a long session.
        for (final evt in const [
          'RequestAccepted',
          'RequestStatusChanged',
          'ProviderLocationUpdated',
          'RequestCancelled',
        ]) {
          _realtime.on(evt, _handleRequestEvent);
        }
        _subscribeChat();
      } catch (e) {
        debugPrint('Realtime setup failed — fallback poll stays active: $e');
      }
    }
  }

  /// Apply a SignalR event payload directly (no refetch). If parsing fails for
  /// any reason, fall back to one guarded refetch.
  void _handleRequestEvent(List<Object?>? args) {
    if (_disposed) return;
    try {
      final payload = (args != null && args.isNotEmpty) ? args.first : null;
      if (payload is Map) {
        final updated =
            ApiService.requestFromJson(Map<String, dynamic>.from(payload));
        _applyRequest(updated);
        return;
      }
    } catch (e) {
      debugPrint('Error parsing realtime payload: $e');
    }
    _refreshRequest();
  }

  /// Whether [updated] was built before this client had coverage dropped.
  ///
  /// Giving up the insurance only ever goes one way, so a payload that still
  /// names a payer is older than the answer already on screen — adopting it
  /// would put the insurer (and the hard payer filter behind it) back on a
  /// customer who chose to pay themselves. Unlike the fields [_withLocalChoices]
  /// repairs, a payer cannot be merged away, so the whole payload is dropped
  /// and the next poll converges. A finished trip is never withheld.
  bool _predatesDroppedCoverage(TowRequestModel updated) {
    final current = _currentRequest;
    if (current == null || current.payerId != null) return false;
    if (updated.payerId == null) return false;
    return updated.status != RequestStatus.completed &&
        updated.status != RequestStatus.cancelled;
  }

  /// Re-apply the one-way choices this client already had confirmed.
  ///
  /// [_requestMutationSeq] retires a GET that LEFT before a mutation landed,
  /// but a pushed payload has no "before" to capture — the server can build it
  /// ahead of the mutation and deliver it after. An uploaded photo is never
  /// taken back, so a payload missing it predates the choice and must not
  /// undo it.
  ///
  /// Escalation is only one-way WHILE the coverage lasts: it exists to reach
  /// a truck the payer approves, and dropping the coverage clears it on the
  /// server. Re-applying it past that point would hold the overlay on for the
  /// rest of the trip, and the customer who chose to pay themselves would
  /// keep reading an escalated state the server no longer has — so the
  /// overlay stops at the payer and the two converge.
  TowRequestModel _withLocalChoices(TowRequestModel updated) {
    final current = _currentRequest;
    if (current == null) return updated;
    final escalated =
        updated.isCovered && current.isEscalated && !updated.isEscalated;
    final photoUrl = updated.photoUrl == null ? current.photoUrl : null;
    if (!escalated && photoUrl == null) return updated;
    return updated.copyWith(
      isEscalated: escalated ? true : null,
      photoUrl: photoUrl,
    );
  }

  void _applyRequest(TowRequestModel updated) {
    if (_disposed) return;
    // Ignore stray payloads for another request — and for none at all: a pushed
    // event can still reach a handler once after reset() removed it (the hub
    // removal is applied after the current dispatch), which must not resurrect
    // the request that was just cleared.
    if (_currentRequestId == null || updated.id != '$_currentRequestId') return;
    if (_predatesDroppedCoverage(updated)) return;

    _currentRequest = _withLocalChoices(updated);
    // Backfill the pickup location when we resumed by id only (offline path).
    _userLocation ??= updated.pickupLocation;

    final isSearchingStatus = updated.status == RequestStatus.searching ||
        updated.status == RequestStatus.pending;
    if (isSearchingStatus && updated.assignedProvider == null) {
      // Back to searching (e.g. after a decline) — re-arm the timeout.
      if (_searchTimeoutTimer == null || !_searchTimeoutTimer!.isActive) {
        _startSearchTimeout();
      }
    } else {
      _cancelSearchTimeout();
    }

    // Stop polling if request is completed or cancelled
    if (updated.status == RequestStatus.completed ||
        updated.status == RequestStatus.cancelled) {
      _pollingTimer?.cancel();
      _unreadMessages = 0;
    }

    _syncNotification();
    notifyListeners();
  }

  /// Mirror the current request into the pinned trip notification — the
  /// Uber/Talabat row that sits at the top of the shade for the whole trip and
  /// is rewritten in place on every step. Cleared once the trip ends.
  ///
  /// A Scheduled booking is deliberately NOT mirrored: nothing is happening
  /// yet, and pinning an un-dismissible row (plus the foreground service that
  /// backs it) for the days between booking and pickup is not a live trip, it
  /// is a battery drain the customer cannot swipe away.
  void _syncNotification() {
    if (_disposed) return;
    final request = _currentRequest;
    if (request == null) return;
    if (request.status == RequestStatus.completed ||
        request.status == RequestStatus.cancelled ||
        request.status == RequestStatus.scheduled) {
      _clearNotification();
      return;
    }

    final l10n = _strings;
    final driver = request.assignedProvider?.name;
    var title = l10n.notifFindingDriver;
    var body = l10n.notifTapToView;
    switch (request.status) {
      case RequestStatus.awaitingCustomer:
        title = l10n.notifDriverAssigned;
      case RequestStatus.accepted:
        title = l10n.tripDriverOnWay;
        body = l10n.notifDriverOnWayFor(
          driverName: driver,
          etaMinutes: request.estimatedArrivalMinutes?.round(),
        );
      case RequestStatus.arrived:
        title = l10n.tripDriverArrived;
        body = l10n.notifDriverArrivedFor(driverName: driver);
      case RequestStatus.inProgress:
        title = l10n.notifInService;
      default:
        break;
    }
    if (body == title) body = l10n.notifTapToView;

    final key = '$title|$body';
    if (key == _notifiedKey) return;
    _notifiedKey = key;
    _notifications.showTrip(
      title: title,
      body: body,
      owner: TripNotificationOwner.customer,
    );
  }

  void _clearNotification() {
    if (_notifiedKey == null) return;
    _notifiedKey = null;
    _notifications.clear(owner: TripNotificationOwner.customer);
  }

  /// Ensure polling is running (called from tracking screen)
  void ensurePolling() {
    if (_pollingTimer == null || !_pollingTimer!.isActive) {
      if (_currentRequestId != null) {
        debugPrint('Starting polling for request $_currentRequestId');
        _startPolling();
      }
    }
  }

  /// Manual refresh triggered by user
  Future<void> manualRefresh() async {
    debugPrint('Manual refresh triggered for request $_currentRequestId');
    await _refreshRequest();
  }

  Future<void> _refreshRequest() async {
    final requestId = _currentRequestId;
    if (requestId == null) return;

    final seq = _requestMutationSeq;
    try {
      final updated = await _apiService.getRequestById(requestId);
      if (updated == null) return;
      // A reset()/new request, or any local action that already produced an
      // authoritative newer request while this GET was in flight, wins — this
      // answer predates it and would roll the customer back.
      if (_disposed ||
          _currentRequestId != requestId ||
          _requestMutationSeq != seq) {
        return;
      }
      _applyRequest(updated);
    } catch (e) {
      debugPrint('Error refreshing request: $e');
    }
  }

  /// Apply the authoritative answer of a local action. The bump retires every
  /// GET in flight — including one issued while the action itself was in
  /// flight — so a poll can never put back what the customer just changed.
  void _applyMutation(TowRequestModel updated) {
    _requestMutationSeq++;
    _applyRequest(updated);
  }

  /// Customer confirms the proposed provider (mutual accept). The provider
  /// then starts navigating toward the pickup location.
  Future<bool> confirmProvider() async {
    if (_currentRequestId == null) return false;
    _requestMutationSeq++;
    try {
      final updated = await _apiService.confirmProvider(_currentRequestId!);
      _applyMutation(updated);
      ensurePolling();
      return true;
    } catch (e) {
      debugPrint('Error confirming provider: $e');
      return false;
    }
  }

  /// Customer declines the proposed provider. The request re-opens (Searching)
  /// so another nearby provider can pick it up.
  Future<bool> declineProvider() async {
    if (_currentRequestId == null) return false;
    _requestMutationSeq++;
    try {
      final updated = await _apiService.declineProvider(_currentRequestId!);
      _applyMutation(updated);
      ensurePolling();
      return true;
    } catch (e) {
      debugPrint('Error declining provider: $e');
      return false;
    }
  }

  /// Fill in the details the one-tap dispatch skipped — the customer does this
  /// from the tracking screen WHILE the truck is already being found. Only the
  /// fields passed are changed; returns false if the backend refused.
  Future<bool> updateDetails({
    String? vehicleDescription,
    String? problemDescription,
    String? requestedVehicleType,
    LocationModel? dropoff,
  }) async {
    final requestId = _currentRequestId;
    if (requestId == null) return false;
    _requestMutationSeq++;
    try {
      final updated = await _apiService.updateRequestDetails(
        requestId,
        vehicleDescription: vehicleDescription,
        problemDescription: problemDescription,
        requestedVehicleType: requestedVehicleType,
        dropoff: dropoff,
      );
      if (updated == null) return false;
      _applyMutation(updated);
      return true;
    } catch (e) {
      debugPrint('Error updating request details: $e');
      return false;
    }
  }

  /// Reach the NEAREST approved trucks even though the customer sits outside
  /// their declared zone. Never automatic: the obligation to come outweighs
  /// distance, but only once the customer has chosen to wait longer for it.
  Future<bool> escalate() async {
    final requestId = _currentRequestId;
    if (requestId == null) return false;
    _requestMutationSeq++;
    try {
      final updated = await _apiService.escalateRequest(requestId);
      if (updated == null) return false;
      _applyMutation(updated);
      resetSearchTimeout();
      ensurePolling();
      return true;
    } catch (e) {
      debugPrint('Error escalating request: $e');
      return false;
    }
  }

  /// Give up on the insurance and pay for it instead — the request becomes an
  /// ordinary paid one and re-opens to every provider.
  Future<bool> dropCoverage() async {
    final requestId = _currentRequestId;
    if (requestId == null) return false;
    _requestMutationSeq++;
    try {
      final updated = await _apiService.dropCoverage(requestId);
      if (updated == null) return false;
      _applyMutation(updated);
      resetSearchTimeout();
      ensurePolling();
      return true;
    } catch (e) {
      debugPrint('Error dropping coverage: $e');
      return false;
    }
  }

  /// Attach a photo of the vehicle after the request was created — the
  /// counterpart of [updateDetails] for the "while you wait" card.
  Future<bool> attachPhoto(Uint8List bytes, {String? filename}) async {
    final requestId = _currentRequestId;
    if (requestId == null) return false;
    try {
      final photoUrl = await _apiService.uploadRequestPhoto(
        requestId,
        bytes,
        filename: filename,
      );
      if (photoUrl == null) return false;
      if (_disposed) return true;
      _requestMutationSeq++;
      _currentRequest = _currentRequest?.copyWith(photoUrl: photoUrl);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error uploading request photo: $e');
      return false;
    }
  }

  /// Cancel the current request
  Future<void> cancelRequest() async {
    if (_currentRequestId == null) return;

    _pollingTimer?.cancel();
    _cancelSearchTimeout();
    _requestMutationSeq++;

    try {
      final cancelled = await _apiService.cancelRequest(_currentRequestId!);
      _requestMutationSeq++;
      _clearNotification();
      if (_disposed) return;
      _currentRequest = cancelled;
      notifyListeners();
    } catch (e) {
      debugPrint('Error cancelling request: $e');
    }
  }

  /// Submit an optional rating for the completed service.
  Future<bool> rate(int rating, {String? comment}) async {
    if (_currentRequestId == null) return false;
    try {
      await _apiService.rateRequest(_currentRequestId!, rating, comment: comment);
      return true;
    } catch (e) {
      debugPrint('Error submitting rating: $e');
      return false;
    }
  }

  /// Reset state for new request
  void reset() {
    _pollingTimer?.cancel();
    _cancelSearchTimeout();
    _clearNotification();
    if (_currentRequestId != null) {
      _realtime.leaveRequest(_currentRequestId!);
    }
    for (final evt in const [
      'RequestAccepted',
      'RequestStatusChanged',
      'ProviderLocationUpdated',
      'RequestCancelled',
    ]) {
      _realtime.off(evt, handler: _handleRequestEvent);
    }
    _realtime.off('ChatMessage', handler: _handleChatMessage);
    _requestMutationSeq++;
    _currentRequest = null;
    _currentRequestId = null;
    _nearbyProviders = [];
    _isSearching = false;
    _errorMessage = null;
    _unreadMessages = 0;
    _chatOpen = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // Nothing drives the request once this state is gone, so the pinned row
    // (and this owner's claim on the foreground service) must not outlive it.
    // Unconditional on purpose: a bookkeeping field that disagrees with the
    // shade would otherwise strand an un-dismissable row forever. Clearing by
    // owner leaves a service the driver side is still running alone — it is
    // reference-counted.
    _notifiedKey = null;
    _notifications.clear(owner: TripNotificationOwner.customer);
    _pollingTimer?.cancel();
    _searchTimeoutTimer?.cancel();
    if (_currentRequestId != null) {
      _realtime.leaveRequest(_currentRequestId!);
    }
    _realtime.disconnect();
    super.dispose();
  }
}
