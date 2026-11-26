import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_localizations.dart';
import '../../data/models/models.dart';
import '../../core/services/services.dart';

/// Why an active job disappeared from under the provider. The two cases look
/// identical on the wire (the request is `Searching` again) but read very
/// differently to a driver, so the UI picks its wording from this.
enum ProviderJobEndReason {
  /// The customer cancelled the request outright.
  customerCancelled,

  /// The proposal ended without a confirmation — the customer declined, or the
  /// 90s expiry worker put the request back in front of every nearby provider.
  returnedToPool,
}

/// State manager for service providers (tow truck operators).
///
/// Now connects to the real ASP.NET backend API.
class ProviderState extends ChangeNotifier {
  final ApiService _apiService;
  final RealLocationService? _locationService;
  final RealtimeService _realtime = RealtimeService();

  /// Pinned "you have an active job" notification + Android foreground service.
  /// The service is what keeps the 5s GPS stream alive while the driver is in
  /// their navigation app, so it is started for the whole life of a job.
  final TripNotificationService _notifications;

  /// Exposed so the chat screen can subscribe to live `ChatMessage` events on
  /// the same hub connection.
  RealtimeService? get realtime => _realtime;

  /// Set in [dispose]. Guards against async continuations (polling / location
  /// streaming) that resolve AFTER the state is disposed — e.g. if the provider
  /// hardware-backs out mid-job while a `getRequestById` await is in flight.
  bool _disposed = false;

  ProviderState({
    required ApiService apiService,
    RealLocationService? locationService,
    TripNotificationService? notifications,
    String languageCode = 'en',
  })  : _apiService = apiService,
        _locationService = locationService,
        _notifications = notifications ?? TripNotificationService.instance,
        _languageCode = languageCode;

  /// Never notify after disposal — avoids "used after being disposed" crashes.
  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  /// Adopt the app's current language and rewrite the pinned notification in
  /// it. Called by the dashboard, which watches the locale.
  void setLanguage(String languageCode) {
    if (_languageCode == languageCode) return;
    _languageCode = languageCode;
    if (_activeJob == null) return;
    _notifiedStatus = null;
    _syncJobNotification();
  }

  /// Mirror the active job into the pinned notification.
  ///
  /// Uber/Talabat behaviour for the driver: one row at the top of the shade for
  /// as long as there is a job, rewritten in place on every step, backed on
  /// Android by the `dataSync` foreground service — which is what keeps the 5s
  /// GPS stream running while the driver is in their navigation app. It is
  /// cleared the moment the job ends.
  void _syncJobNotification() {
    // Single chokepoint for every post/clear on this owner, and it is reached
    // from continuations after awaits, timer ticks and hub handlers alike.
    // Nothing may pin a row — or start the foreground service behind it —
    // once this state is gone: there would be no live object left to ever take
    // it down, leaving an un-dismissable row. [dispose] does the clearing.
    if (_disposed) return;
    final job = _activeJob;
    final jobId = _activeJobId;
    if (job == null ||
        jobId == null ||
        job.status == RequestStatus.completed ||
        job.status == RequestStatus.cancelled) {
      if (_notifiedStatus == null && _notifiedJobId == null) return;
      _notifiedStatus = null;
      _notifiedJobId = null;
      _notifications.clear(owner: TripNotificationOwner.provider);
      return;
    }
    if (_notifiedStatus == job.status && _notifiedJobId == jobId) return;
    _notifiedStatus = job.status;
    _notifiedJobId = jobId;
    final strings = AppLocalizations.forLanguage(_languageCode);
    _notifications.showTrip(
      title: job.status == RequestStatus.awaitingCustomer
          ? strings.notifJobAwaitingCustomer
          : strings.notifJobActive,
      body: _jobNotificationBody(strings, job),
      owner: TripNotificationOwner.provider,
    );
  }

  /// Where the job is, plus what the customer is being told right now, so the
  /// driver can read the state of the trip without opening the app.
  String _jobNotificationBody(AppLocalizations strings, TowRequestModel job) {
    final where = job.pickupLocation.address ?? strings.customerLocation;
    if (job.status == RequestStatus.awaitingCustomer) return where;
    return '${strings.tripStatusLabel(job.status.apiValue)} · $where';
  }

  // Current provider profile
  ServiceProviderModel? _currentProvider;
  ServiceProviderModel? get currentProvider => _currentProvider;

  /// Admin approval state — unverified providers cannot go online or receive
  /// jobs (the backend enforces this with 403 not_verified).
  bool get isVerified => _currentProvider?.isVerified ?? false;

  /// Set when going online was refused because the account isn't approved
  /// yet — the UI localizes the actual message.
  bool _needsApproval = false;
  bool get needsApproval => _needsApproval;

  void clearNeedsApproval() {
    _needsApproval = false;
    notifyListeners();
  }

  // Provider ID (int for API)
  int? _currentProviderId;
  int? get currentProviderId => _currentProviderId;

  // Availability status
  bool _isAvailable = false;
  bool get isAvailable => _isAvailable;

  // Incoming requests
  List<TowRequestModel> _incomingRequests = [];
  List<TowRequestModel> get incomingRequests => _incomingRequests;

  // Active job
  TowRequestModel? _activeJob;
  TowRequestModel? get activeJob => _activeJob;

  // Active job ID
  int? _activeJobId;

  // Loading state
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  // Cancellation notification
  bool _jobWasCancelled = false;
  bool get jobWasCancelled => _jobWasCancelled;
  String? _cancellationMessage;
  String? get cancellationMessage => _cancellationMessage;

  /// Unread chat messages from the customer on the active job — drives the
  /// badge on the chat buttons. Raised by pushed `ChatMessage` events and
  /// reconciled with the backend by the fallback poll.
  int _unreadMessages = 0;
  int get unreadMessages => _unreadMessages;

  /// True while the chat screen is on top: it reads (and marks read) every
  /// message itself, so arrivals must not raise the badge.
  bool _chatOpen = false;

  /// Bumped every time the backend confirms a locally-proposed fare. A fallback
  /// poll whose GET was already in flight cannot see that fare, so its payload
  /// must not revert [activeJob] to the pre-save price.
  int _fareMutationSeq = 0;

  /// Bumped by every local change to the badge (a pushed message, the chat
  /// screen opening). A count GET already in flight cannot see those, so its
  /// answer must not overwrite the newer local value.
  int _unreadMutationSeq = 0;

  /// Why the last job action was refused: the backend's machine-readable code
  /// (e.g. 'fare_required') when it sent one, otherwise 'error'. The job screens
  /// read this after a `false` return so the driver gets a specific message
  /// instead of a silent no-op. Cleared when the next action starts.
  String? _lastActionError;
  String? get lastActionError => _lastActionError;

  /// Language the notification text is built in. The states live outside the
  /// widget tree, so they cannot reach `AppLocalizations.of(context)` — the
  /// dashboard hands the current locale down instead.
  String _languageCode;

  /// What the pinned notification currently shows. An update that doesn't move
  /// the job forward (a GPS tick, a fare revision) must not rewrite the row.
  RequestStatus? _notifiedStatus;
  int? _notifiedJobId;

  /// True when the job reached `Arrived` through the server's 100m geofence
  /// instead of the driver tapping "I've Arrived" — the job screens then
  /// confirm what happened instead of showing the generic on-site banner.
  bool _arrivalWasAutomatic = false;
  bool get arrivalWasAutomatic => _arrivalWasAutomatic;

  /// Why [activeJob] went away, read by the dashboard while [jobWasCancelled]
  /// is set so an expired proposal doesn't read like a cancellation.
  ProviderJobEndReason? _jobEndReason;
  ProviderJobEndReason? get jobEndReason => _jobEndReason;

  /// Id of the job whose completion THIS client confirmed. The screen then runs
  /// the rate-customer flow and calls [resetJob] itself, so a pushed/polled
  /// `Completed` for the same job must not unwind it underneath that flow.
  int? _completedJobId;

  /// Id whose completion the backend actually settled — answered with 200, or
  /// refused because it is already `Completed`. The confirm dialog pops before
  /// the await, so Finish can be tapped twice: the losing call's 400 must not
  /// disarm the winner's [_completedJobId] latch.
  int? _confirmedCompletionId;

  /// Completion PATCHes still in flight for [_completedJobId]. While another is
  /// outstanding a refusal proves nothing about the job, so the latch stays.
  int _completionAttempts = 0;

  /// True while a [_streamLocation] tick is still awaiting GPS or its PATCH.
  /// A high-accuracy fix can take longer than the 5s timer period, and two
  /// overlapping pushes can answer out of order — the older snapshot would
  /// regress [activeJob]'s status.
  bool _streamingLocation = false;

  /// Identifies the current GPS stream. Bumped on every start/stop so a reply
  /// belonging to a cancelled stream (or a different job) is dropped instead of
  /// being adopted into [activeJob].
  int _locationStreamSeq = 0;

  Timer? _requestPollingTimer;
  Timer? _activeJobPollingTimer;
  Timer? _locationStreamTimer;
  Timer? _onlineLocationTimer;

  /// Initialize with a provider profile from API
  /// If providerId is given, load that specific provider
  /// Otherwise, get all providers and let user select one
  Future<void> initialize({int? providerId}) async {
    _isLoading = true;
    notifyListeners();

    try {
      // A real provider always arrives with their own id (from AuthGate). We
      // deliberately do NOT fall back to "the last registered provider" — that
      // demo shortcut would load a stranger's profile/job onto this device.
      if (providerId != null) {
        final provider = await _apiService.getProviderById(providerId);
        if (provider != null) {
          _currentProvider = provider;
          _currentProviderId = providerId;
          _isAvailable = provider.isAvailable;
        }
      }
    } catch (e) {
      debugPrint('Error initializing provider state: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
      // Resume an in-progress job after a relaunch/force-quit, otherwise (if
      // available) resume listening for new requests.
      await _resumeOrListen();
    }
  }

  /// On (re)launch: if this provider has a job still in progress on the backend,
  /// restore it locally so the dashboard shell shows the active-job screen and
  /// polling/streaming continue. Otherwise resume listening when available.
  Future<void> _resumeOrListen() async {
    final id = _currentProviderId;
    if (id == null) return;
    try {
      final job = await _apiService.getProviderActiveJob(id);
      if (_disposed) return;
      if (job != null) {
        _resumeActiveJob(job);
        return;
      }
    } catch (e) {
      debugPrint('Error resuming active job: $e');
    }
    if (_disposed) return;
    // Unverified providers receive no broadcasts and get 403 on the pending
    // feed — never start listening for them, even if availability is stale.
    if (_isAvailable && isVerified) _startListeningForRequests();
  }

  /// Restore an active job into local state and (re)start its timers.
  void _resumeActiveJob(TowRequestModel job) {
    _activeJob = job;
    _activeJobId = int.tryParse(job.id);
    _isAvailable = false;
    _stopListeningForRequests();
    _joinActiveJobChannel();
    _startActiveJobPolling();
    // Only stream live GPS once the customer has confirmed (Accepted onward).
    if (job.status == RequestStatus.accepted ||
        job.status == RequestStatus.arrived ||
        job.status == RequestStatus.inProgress) {
      _startLocationStreaming();
    }
    _syncJobNotification();
    notifyListeners();
  }

  /// Update the provider's editable profile fields (radius / vehicle / plate /
  /// name / offered services / approved payers). Returns true on success.
  ///
  /// An empty [acceptedPayers] is a real choice — it takes the provider out of
  /// every insurer's pool — so it is forwarded, not skipped.
  Future<bool> updateProfile({
    double? serviceRadiusKm,
    String? vehicleType,
    String? vehiclePlate,
    String? name,
    List<String>? offeredServices,
    Set<int>? acceptedPayers,
  }) async {
    if (_currentProviderId == null) return false;
    _isLoading = true;
    notifyListeners();
    try {
      _currentProvider = await _apiService.updateProviderProfile(
        _currentProviderId!,
        serviceRadiusKm: serviceRadiusKm,
        vehicleType: vehicleType,
        vehiclePlate: vehiclePlate,
        name: name,
        offeredServices: offeredServices,
        acceptedPayers: acceptedPayers,
      );
      return true;
    } catch (e) {
      debugPrint('Error updating profile: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Toggle availability status via API. Returns true on success.
  ///
  /// Going online requires admin approval: refused locally when the loaded
  /// profile is unverified, and a server-side 403 (stale local profile) is
  /// treated the same way — the profile is refreshed and availability stays
  /// off, with [needsApproval] set so the UI can explain why.
  Future<bool> toggleAvailability() async {
    if (_currentProviderId == null) return false;

    final goingOnline = !_isAvailable;
    if (goingOnline && !isVerified) {
      _needsApproval = true;
      notifyListeners();
      return false;
    }

    _isLoading = true;
    notifyListeners();

    try {
      _isAvailable = goingOnline;

      _currentProvider = await _apiService.updateProviderAvailability(
        _currentProviderId!,
        _isAvailable,
      );

      // Branch on the value actually sent to the server — a concurrent
      // refreshProfile may have rewritten _isAvailable while we awaited.
      if (goingOnline) {
        _isAvailable = true;
        _startListeningForRequests();
      } else {
        _isAvailable = false;
        _stopListeningForRequests();
      }
      return true;
    } catch (e) {
      debugPrint('Error toggling availability: $e');
      _isAvailable = !goingOnline; // Revert
      if (goingOnline) {
        // A 403 not_verified means the admin revoked approval after this
        // profile was loaded — re-fetch so the UI reflects the real state.
        await refreshProfile();
        if (!isVerified) _needsApproval = true;
      }
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Re-fetch the provider profile (approval status included). When the admin
  /// has just approved the account, [needsApproval] clears and normal
  /// listening can start on the next availability toggle.
  Future<void> refreshProfile() async {
    final id = _currentProviderId;
    if (id == null) return;
    try {
      final provider = await _apiService.getProviderById(id);
      if (_disposed || provider == null) return;
      _currentProvider = provider;
      if (!provider.isVerified) {
        // Revoked mid-session: tear down listening entirely (poll, GPS push,
        // hub groups) — the awaiting-approval card has no toggle to do it.
        _isAvailable = false;
        _stopListeningForRequests();
      } else if (_activeJob == null) {
        final wasAvailable = _isAvailable;
        _isAvailable = provider.isAvailable;
        _needsApproval = false;
        // Keep listening in lockstep with the adopted availability so the
        // dashboard never shows an online toggle with no listeners armed.
        if (_isAvailable && !wasAvailable) {
          _startListeningForRequests();
        } else if (!_isAvailable && wasAvailable) {
          _stopListeningForRequests();
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Error refreshing provider profile: $e');
    }
  }

  /// Start listening for incoming requests.
  ///
  /// Primary channel: SignalR push (`RequestCreated`) — the event payload IS
  /// the request, applied directly without a refetch.
  /// Fallback: a slow safety-net poll ([AppConstants.fallbackPollInterval]) in
  /// case the websocket dropped or the provider joined after the broadcast.
  void _startListeningForRequests() async {
    // Reachable from continuations after awaits (toggleAvailability,
    // refreshProfile, resetJob, handleCancelledJob) — a timer armed after
    // dispose is never cancelled, and it drives the notification sync.
    if (_disposed) return;
    _requestPollingTimer?.cancel();

    // Fallback poll first — armed before any hub work so a transient SignalR
    // failure can never leave the provider blind to new requests.
    _requestPollingTimer = Timer.periodic(
      AppConstants.fallbackPollInterval,
      (_) => _checkForRequests(),
    );
    _checkForRequests();

    // Push the driver's CURRENT location so request filtering and the
    // distance shown are based on where they are now — not where they
    // registered. Then keep it fresh every 10s while online.
    await _pushProviderLocation();
    if (_disposed) return;
    _startOnlineLocationUpdates();

    // Real-time push
    try {
      await _realtime.connect(token: _apiService.authToken);
      if (_disposed) return;
      await _realtime.joinProviders();
      if (_disposed) return;
      final providerId = _currentProviderId;
      if (providerId != null) {
        await _realtime.joinProviderChannel(providerId);
        if (_disposed) return;
      }
      // Named handlers (not closures) so they can be removed individually —
      // the active job shares 'RequestCancelled' on this connection.
      _realtime.on('RequestCreated', _onRequestCreated);
      _realtime.on('RequestTaken', _onRequestTaken);
      _realtime.on('RequestCancelled', _onIncomingRequestCancelled);
    } catch (e) {
      debugPrint('Realtime setup failed — fallback poll stays active: $e');
    }
  }

  void _onRequestCreated(List<Object?>? args) {
    // The legacy providers-group broadcast may carry only { requestId } —
    // treat anything without a full entity as a signal to refetch.
    final first = (args != null && args.isNotEmpty) ? args.first : null;
    final request =
        (first is Map && first['id'] != null) ? _requestFromArgs(args) : null;
    if (request == null) {
      _checkForRequests();
      return;
    }
    _mergeIncomingRequest(request);
  }

  void _onRequestTaken(List<Object?>? args) {
    final first = (args != null && args.isNotEmpty) ? args.first : null;
    final requestId =
        first is Map ? first['requestId']?.toString() : first?.toString();
    if (requestId == null) {
      _checkForRequests();
      return;
    }
    _incomingRequests =
        _incomingRequests.where((r) => r.id != requestId).toList();
    notifyListeners();
  }

  void _onIncomingRequestCancelled(List<Object?>? args) {
    final first = (args != null && args.isNotEmpty) ? args.first : null;
    final request =
        (first is Map && first['id'] != null) ? _requestFromArgs(args) : null;
    final requestId =
        request?.id ?? (first is Map ? first['requestId']?.toString() : null);
    if (requestId == null) {
      _checkForRequests();
      return;
    }
    _incomingRequests =
        _incomingRequests.where((r) => r.id != requestId).toList();
    notifyListeners();
  }

  void _stopListeningForRequests() {
    _requestPollingTimer?.cancel();
    _stopOnlineLocationUpdates();
    _realtime.off('RequestCreated', handler: _onRequestCreated);
    _realtime.off('RequestTaken', handler: _onRequestTaken);
    _realtime.off('RequestCancelled', handler: _onIncomingRequestCancelled);
    _realtime.leaveProviders();
    final providerId = _currentProviderId;
    if (providerId != null) {
      _realtime.leaveProviderChannel(providerId);
    }
    _incomingRequests = [];
    notifyListeners();
  }

  /// Parse a SignalR event payload (full request entity, camelCase) into the
  /// model. Returns null when the payload is missing/malformed so callers can
  /// fall back to a refetch.
  TowRequestModel? _requestFromArgs(List<Object?>? args) {
    final first = (args != null && args.isNotEmpty) ? args.first : null;
    if (first is Map) {
      try {
        return ApiService.requestFromJson(Map<String, dynamic>.from(first));
      } catch (e) {
        debugPrint('Error parsing request payload: $e');
      }
    }
    return null;
  }

  /// Distance cap for a request the customer escalated. The obligation to come
  /// outweighs the declared zone, but it must never reach every truck in the
  /// country — mirrors the backend's `CoverageMatcher.EscalationRadiusKm`.
  static const double _escalationRadiusKm = 100;

  /// Whether this request may be put in front of the signed-in provider — the
  /// same two rules the backend matches on, kept client-side as a safety net.
  ///
  /// The payer rule is hard: a job billed to an insurer that has not approved
  /// this provider is one he cannot invoice, so he must never see it. An
  /// escalated request ignores his service radius (that is the point of the
  /// escalation) but stays inside [_escalationRadiusKm].
  bool _isEligible(ServiceProviderModel me, TowRequestModel request) {
    if (!me.acceptsPayer(request.payerId)) return false;
    if (!me.offers(request.serviceType)) return false;
    final distanceKm = me.currentLocation.distanceTo(request.pickupLocation);
    final limit =
        request.isEscalated ? _escalationRadiusKm : me.serviceRadiusKm;
    return distanceKm <= limit;
  }

  /// Apply a pushed request to the incoming list. The backend already targets
  /// broadcasts per provider, but the payer/radius/service filter is kept
  /// client-side as a safety net.
  void _mergeIncomingRequest(TowRequestModel request) {
    final me = _currentProvider;
    if (me == null || !_isAvailable || _activeJob != null) return;
    if (!_isEligible(me, request)) return;
    _incomingRequests = [
      request,
      ..._incomingRequests.where((r) => r.id != request.id),
    ];
    notifyListeners();
  }

  /// Keep the provider's own location fresh on the backend while they are
  /// online and idle (every 10s). This fixes both the stale-registration
  /// location and the out-of-range requests showing up.
  void _startOnlineLocationUpdates() {
    if (_disposed) return;
    _onlineLocationTimer?.cancel();
    _onlineLocationTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _pushProviderLocation(),
    );
  }

  void _stopOnlineLocationUpdates() {
    _onlineLocationTimer?.cancel();
    _onlineLocationTimer = null;
  }

  /// Read real GPS and persist it as the provider's current location.
  Future<void> _pushProviderLocation() async {
    final id = _currentProviderId;
    if (id == null || _locationService == null) return;
    try {
      final loc = await _locationService.getCurrentLocation();
      await _apiService.updateProviderLocation(id, loc.latitude, loc.longitude);
      if (_currentProvider != null) {
        _currentProvider = _currentProvider!.copyWith(currentLocation: loc);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error updating provider location: $e');
    }
  }

  Future<void> _checkForRequests() async {
    final me = _currentProvider;
    // A pushed event can still reach a handler once after it was removed (the
    // hub removal is applied after the current dispatch), so the job guard is
    // needed here too — the same one [_mergeIncomingRequest] applies.
    if (me == null || !_isAvailable || _activeJob != null) return;

    try {
      final all = await _apiService.getPendingRequests();
      if (_disposed || !_isAvailable || _activeJob != null) return;
      // Only show requests this provider is actually eligible for: approved by
      // the payer who will be invoiced, offering the service, and close enough
      // (see [_isEligible]). The backend returns its own filtered feed; we
      // filter again per-provider.
      _incomingRequests = all.where((r) => _isEligible(me, r)).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('Error checking for requests: $e');
    }
  }

  /// Manually refresh the requests list (also re-pushes current location so the
  /// radius filter uses an up-to-date position).
  Future<void> refreshRequests() async {
    await _pushProviderLocation();
    await _checkForRequests();
  }

  /// Accept an incoming request at the price agreed for it.
  ///
  /// The proposal carries the price: the customer's confirm card is the moment
  /// they decide, so it must always show what the job costs. The UI collects
  /// [fare] (0.5..500 OMR) before calling, and a dismissed price dialog never
  /// reaches here — there is no path that proposes a provider without one.
  Future<bool> acceptRequest(
    TowRequestModel request, {
    required double fare,
  }) async {
    if (_currentProviderId == null) return false;

    _isLoading = true;
    _lastActionError = null;
    notifyListeners();

    try {
      final requestId = int.tryParse(request.id);
      if (requestId == null) return false;

      debugPrint('Accepting request $requestId as provider $_currentProviderId');

      final assigned = await _apiService.assignProvider(
        requestId,
        _currentProviderId!,
        fare: fare,
      );
      // The driver backed out of the dashboard while the assign was in flight.
      // The backend took the job, but there is no live state left to drive it:
      // adopting it here would arm timers nothing cancels and pin an ongoing
      // row (plus the foreground service) nothing would ever clear.
      if (_disposed) return true;
      _activeJob = assigned;
      _activeJobId = requestId;
      _arrivalWasAutomatic = false;
      _jobEndReason = null;

      debugPrint('Request accepted successfully. Status: ${_activeJob?.status}');

      // Remove from incoming requests
      _incomingRequests.removeWhere((r) => r.id == request.id);
      
      // Stop listening for new requests while on a job
      _stopListeningForRequests();

      // Update provider availability to busy
      await _apiService.updateProviderAvailability(_currentProviderId!, false);
      if (_disposed) return true;
      _isAvailable = false;

      // Mutual accept: the request is now AwaitingCustomer. The request group
      // pushes the customer's confirm/decline live; a slow poll stays as a
      // safety net. Live GPS streaming only starts once the customer confirms
      // (status → Accepted) — see _applyActiveJobUpdate. The poll is armed
      // first and the hub join is left to finish on its own: the server-side
      // assign already succeeded, so neither a hub failure nor a handshake
      // that never answers may fail — or hold up — the accept.
      _startActiveJobPolling();
      _joinActiveJobChannel();
      _syncJobNotification();

      return true;

    } catch (e) {
      debugPrint('Error accepting request: $e');
      _recordActionError(e);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Join the request group so status changes / cancellation / chat arrive as
  /// pushed payloads instead of being discovered by polling.
  ///
  /// Never awaited by a caller and never throws: the hub is only the fast
  /// path, and the active-job poll is what guarantees the job is driven at
  /// all, so nothing the hub does may reach the action that started the job.
  Future<void> _joinActiveJobChannel() async {
    final id = _activeJobId;
    if (id == null || _disposed) return;
    try {
      await _realtime.connect(token: _apiService.authToken);
      if (_disposed || _activeJobId != id) return;
      await _realtime.joinRequest(id);
      if (_disposed || _activeJobId != id) return;
      _realtime.on('RequestStatusChanged', _onActiveJobEvent);
      _realtime.on('RequestAccepted', _onActiveJobEvent);
      _realtime.on('RequestCancelled', _onActiveJobEvent);
      _armChatSubscription();
      refreshUnread();
    } catch (e) {
      debugPrint('Error joining active job channel: $e');
    }
  }

  void _leaveActiveJobChannel() {
    _realtime.off('RequestStatusChanged', handler: _onActiveJobEvent);
    _realtime.off('RequestAccepted', handler: _onActiveJobEvent);
    _realtime.off('RequestCancelled', handler: _onActiveJobEvent);
    _realtime.off('ChatMessage', handler: _onChatMessage);
    final id = _activeJobId;
    if (id != null) _realtime.leaveRequest(id);
  }

  /// Listen for customer messages on the request group so the badge rises
  /// without the chat screen being open. Registration is per-handler (and
  /// idempotent), so the chat screen's own `ChatMessage` subscription on this
  /// shared connection neither replaces nor removes this one.
  void _armChatSubscription() {
    if (_activeJobId == null) return;
    _realtime.on('ChatMessage', _onChatMessage);
  }

  void _onChatMessage(List<Object?>? args) {
    final first = (args != null && args.isNotEmpty) ? args.first : null;
    if (first is! Map) return;
    if ((first['requestId'] as num?)?.toInt() != _activeJobId) return;
    // Only the customer's messages count, and only while the chat is closed.
    if (first['senderIsProvider'] == true || _chatOpen) return;
    _unreadMessages++;
    _unreadMutationSeq++;
    notifyListeners();
  }

  /// Called around every chat launch: `setChatOpen(true)` before pushing the
  /// screen, `setChatOpen(false)` after it pops.
  void setChatOpen(bool open) {
    _chatOpen = open;
    if (open) _unreadMessages = 0;
    _unreadMutationSeq++;
    notifyListeners();
  }

  /// Reconcile the badge with the backend for the active job. Zero when there
  /// is no job in a status where chatting is possible.
  Future<void> refreshUnread() async {
    final id = _activeJobId;
    final job = _activeJob;
    final chattable = job != null &&
        (job.status == RequestStatus.awaitingCustomer ||
            job.status == RequestStatus.accepted ||
            job.status == RequestStatus.arrived ||
            job.status == RequestStatus.inProgress);
    if (id == null || !chattable || _chatOpen) {
      if (_unreadMessages != 0) {
        _unreadMessages = 0;
        notifyListeners();
      }
      return;
    }
    final seq = _unreadMutationSeq;
    final count = await _apiService.getUnreadCount(id);
    // null means the fetch itself failed — keep whatever the badge already
    // shows instead of wiping a real count.
    if (count == null) return;
    // The chat screen marks messages read fire-and-forget: a count fetched
    // before that landed must not re-light the badge. A message pushed while
    // this GET was in flight isn't in its answer either — adopting it would
    // silently drop the badge the customer's message just raised.
    if (_disposed ||
        _chatOpen ||
        _activeJobId != id ||
        _unreadMutationSeq != seq ||
        _unreadMessages == count) {
      return;
    }
    _unreadMessages = count;
    notifyListeners();
  }

  /// Propose (or revise) the price for the active job after agreeing it with
  /// the customer in chat. Returns true when the backend accepted it.
  Future<bool> setFare(double amount) async {
    final id = _activeJobId;
    if (id == null) return false;
    final updated = await _apiService.setRequestFare(id, amount);
    if (updated == null) return false;
    if (_disposed || _activeJobId != id) return true;
    _activeJob = updated;
    _fareMutationSeq++;
    notifyListeners();
    return true;
  }

  void _onActiveJobEvent(List<Object?>? args) {
    final updated = _requestFromArgs(args);
    if (updated == null) {
      _checkActiveJobStatus();
      return;
    }
    _applyActiveJobUpdate(updated);
  }

  /// Start the safety-net poll for active job updates (SignalR push is the
  /// primary channel — see [_joinActiveJobChannel]).
  void _startActiveJobPolling() {
    if (_disposed) return;
    _activeJobPollingTimer?.cancel();
    _activeJobPollingTimer = Timer.periodic(
      AppConstants.fallbackPollInterval,
      (_) {
        _checkActiveJobStatus();
        refreshUnread();
      },
    );
    // Check immediately
    _checkActiveJobStatus();
    refreshUnread();
  }

  void _stopActiveJobPolling() {
    _activeJobPollingTimer?.cancel();
    _activeJobPollingTimer = null;
  }

  /// Stream the driver's real GPS location to the backend every 5 seconds.
  void _startLocationStreaming() {
    if (_disposed) return;
    _locationStreamTimer?.cancel();
    // A tick still in flight from a previous stream belongs to the old
    // generation: it can no longer clear the flag, so reset it here.
    _locationStreamSeq++;
    _streamingLocation = false;
    final seq = _locationStreamSeq;
    _locationStreamTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _streamLocation(seq),
    );
    _streamLocation(seq); // push one immediately
  }

  void _stopLocationStreaming() {
    _locationStreamTimer?.cancel();
    _locationStreamTimer = null;
    _locationStreamSeq++;
    _streamingLocation = false;
  }

  Future<void> _streamLocation(int seq) async {
    final id = _activeJobId;
    if (id == null || _locationService == null) return;
    // Skip the tick while the previous push is still outstanding — overlapping
    // PATCHes can answer out of order and the older status would win.
    if (_streamingLocation || seq != _locationStreamSeq) return;
    _streamingLocation = true;
    final fareSeq = _fareMutationSeq;
    try {
      final loc = await _locationService.getCurrentLocation();
      if (_disposed || _activeJobId != id || seq != _locationStreamSeq) return;
      // Push to backend → broadcast to the customer's tracking screen. The
      // answer is the refreshed request: this endpoint is also where the server
      // auto-flips Accepted → Arrived within 100m, and it announces that on an
      // event this state doesn't subscribe to — so adopt it here instead of
      // waiting for the fallback poll.
      final updated = await _apiService.updateProviderLocationInRequest(
        id,
        loc.latitude,
        loc.longitude,
      );
      // The stream may have been stopped (job finished/cancelled) while the
      // PATCH was in flight — a late answer must not be adopted, or a stale
      // status regresses the job and re-arms streaming on a closed one.
      if (_disposed || _activeJobId != id || seq != _locationStreamSeq) return;
      // Update our own marker so the driver's map follows them too.
      if (_currentProvider != null) {
        _currentProvider = _currentProvider!.copyWith(currentLocation: loc);
        notifyListeners();
      }
      // A fare confirmed while this PATCH was in flight isn't in its answer —
      // same guard the fallback poll uses, so the price can't flip back.
      final localFare = _activeJob?.estimatedFare;
      _applyActiveJobUpdate((_fareMutationSeq != fareSeq && localFare != null)
          ? updated.copyWith(estimatedFare: localFare)
          : updated);
    } catch (e) {
      // The job is closed on the server (completed/cancelled elsewhere) — stop
      // pushing and converge the local state instead of retrying every 5s.
      if (e is ApiException && e.errorCode == 'request_not_active') {
        _stopLocationStreaming();
        _checkActiveJobStatus();
        return;
      }
      debugPrint('Error streaming provider location: $e');
    } finally {
      if (seq == _locationStreamSeq) _streamingLocation = false;
    }
  }

  /// Safety-net refetch of the active job (primary channel is the pushed
  /// payload handled by [_applyActiveJobUpdate]).
  Future<void> _checkActiveJobStatus() async {
    if (_activeJobId == null) return;
    final fareSeq = _fareMutationSeq;

    try {
      final fetched = await _apiService.getRequestById(_activeJobId!);
      if (fetched == null) return;
      // A fare confirmed while this GET was in flight isn't in its response —
      // keep the saved value instead of flipping back to "price not set".
      final localFare = _activeJob?.estimatedFare;
      final updated = (_fareMutationSeq != fareSeq && localFare != null)
          ? fetched.copyWith(estimatedFare: localFare)
          : fetched;
      _applyActiveJobUpdate(updated);
    } catch (e) {
      debugPrint('Error checking active job status: $e');
    }
  }

  /// Apply an updated active job (pushed payload or fallback poll) and drive
  /// the customer-driven transitions:
  /// - Cancelled  → customer cancelled the request.
  /// - Searching  → customer DECLINED us (mutual accept); the job is gone.
  /// - Accepted   → customer CONFIRMED us; begin live GPS streaming + navigation.
  void _applyActiveJobUpdate(TowRequestModel updated) {
    // The job may have been finished/reset (or the state disposed) WHILE the
    // update was in flight — bail so a late response can't resurrect a phantom
    // activeJob after completion.
    if (_disposed || _activeJobId == null) return;
    if (updated.id != _activeJobId.toString()) return;

    // The proposal may already have ended for this provider while the update
    // was in flight — the 90s expiry re-opened the request and another driver
    // took it. A job that is no longer ours is never adopted back into
    // [activeJob]; if we are only learning about it now, let it go properly.
    if (!_stillAssignedToMe(updated)) {
      if (_activeJob != null) {
        _releaseActiveJob(ProviderJobEndReason.returnedToPool);
      }
      return;
    }

    // Terminal status. When THIS client confirmed the completion the screen is
    // mid rate-customer flow and calls resetJob itself — leave it alone.
    // Otherwise the server committed a completion we never saw the response to
    // (dropped connection, backgrounded app): converge to the same end state,
    // or the job stays wedged until the app is restarted.
    if (updated.status == RequestStatus.completed) {
      _recoverMissedCompletion();
      return;
    }

    // Customer cancelled outright. Null activeJob DIRECTLY (like the decline
    // branch) so the dashboard-shell unwind is self-sufficient and doesn't
    // depend on the _handleCancelled post-frame; the message is localized at
    // the UI layer via l10n.customerCancelled.
    if (updated.status == RequestStatus.cancelled) {
      _releaseActiveJob(ProviderJobEndReason.customerCancelled);
      return;
    }

    // The proposal ended without a confirmation: the customer declined, or it
    // sat unanswered for 90s and the server's expiry worker put the request
    // back in front of every nearby provider. Either way the job is gone and
    // we are free again — the dashboard says so with [jobEndReason].
    if (updated.status == RequestStatus.searching ||
        updated.status == RequestStatus.pending) {
      _releaseActiveJob(ProviderJobEndReason.returnedToPool);
      return;
    }

    // A location PATCH answer or poll GET already in flight cannot see a status
    // this client has since advanced (markArrived / startJob). Adopt the rest of
    // the payload but never move the job BACKWARD: among the statuses still live
    // here the server only ever advances — decline and cancel returned above.
    final previousStatus = _activeJob?.status;
    final localRank = _jobProgressRank(previousStatus);
    final incomingRank = _jobProgressRank(updated.status);
    var adopted = (localRank != null &&
            incomingRank != null &&
            incomingRank < localRank)
        ? updated.copyWith(status: _activeJob!.status)
        : updated;

    // [_fareMutationSeq] retires a GET or PATCH answer that LEFT before
    // [setFare] landed, but a pushed payload has no "before" to capture — the
    // server can build it ahead of the fare and deliver it after. A live job
    // never loses its price, so a payload without one predates the save and
    // must not flip the driver back to "price not set".
    final localFare = _activeJob?.estimatedFare;
    if (adopted.estimatedFare == null && localFare != null) {
      adopted = adopted.copyWith(estimatedFare: localFare);
    }
    _activeJob = adopted;

    // Customer confirmed → start streaming our real GPS so the tow truck
    // marker moves toward them, and the route appears.
    if (_activeJob!.status == RequestStatus.accepted &&
        _locationStreamTimer == null) {
      _startLocationStreaming();
    }

    // Arrival we never asked for: the server flipped it from the streamed GPS
    // being within 100m of the customer. [markArrived] clears the flag first,
    // so only the geofence can raise it.
    if (_activeJob!.status == RequestStatus.arrived &&
        previousStatus != RequestStatus.arrived) {
      _arrivalWasAutomatic = true;
    }

    _syncJobNotification();
    notifyListeners();
  }

  /// Whether an incoming payload still describes THIS provider's job.
  ///
  /// Once the job has been let go — the customer declined, or the 90s expiry
  /// put the request back in front of every nearby provider — [activeJob] is
  /// null while the request group is still joined, so a late payload for a
  /// request another driver has since taken must never re-adopt it. A payload
  /// naming a different provider says the same thing outright; not every
  /// payload carries one, so an absent provider proves nothing either way.
  bool _stillAssignedToMe(TowRequestModel updated) {
    if (_activeJob == null) return false;
    final assignedId = updated.assignedProvider?.id;
    if (assignedId == null) return true;
    return assignedId == _currentProviderId?.toString();
  }

  /// Let go of an active job that was never completed: the customer cancelled
  /// it, the proposal ended without a confirmation, or the request has since
  /// been handed to another provider. The dashboard words it from [reason].
  void _releaseActiveJob(ProviderJobEndReason reason) {
    _jobWasCancelled = true;
    _jobEndReason = reason;
    _cancellationMessage = null;
    _activeJob = null;
    _unreadMessages = 0;
    _stopActiveJobPolling();
    _stopLocationStreaming();
    _syncJobNotification();
    notifyListeners();
  }

  /// Forward-only ordering of the statuses an active job passes through, used to
  /// drop a stale in-flight payload that would regress [activeJob]. Null for any
  /// status handled before that point (cancelled / declined / completed).
  static int? _jobProgressRank(RequestStatus? status) => switch (status) {
        RequestStatus.awaitingCustomer => 0,
        RequestStatus.accepted => 1,
        RequestStatus.arrived => 2,
        RequestStatus.inProgress => 3,
        _ => null,
      };

  /// Finish a job the backend already completed without this client seeing the
  /// confirmation: stop the poll and the GPS stream, clear the active job so the
  /// dashboard shell unwinds, and restore availability — exactly what a
  /// successful [completeJob] + [resetJob] does. Runs once per job.
  ///
  /// The teardown is scheduled instead of run inline: this can be reached from a
  /// hub handler, and [resetJob] removes hub subscriptions.
  void _recoverMissedCompletion() {
    final id = _activeJobId;
    if (id == null || _completedJobId == id) return;
    _completedJobId = id;
    // The server has declared this job Completed, so a later refusal from an
    // overlapping completeJob cannot mean "nothing was completed".
    _confirmedCompletionId = id;
    _stopActiveJobPolling();
    _stopLocationStreaming();
    scheduleMicrotask(() {
      if (_disposed || _activeJobId != id) return;
      resetJob();
    });
  }

  /// Clear cancellation notification
  void clearCancellation() {
    _jobWasCancelled = false;
    _cancellationMessage = null;
    notifyListeners();
  }


  /// Adopt the reason the backend refused an action, so the UI can be specific.
  void _recordActionError(Object error) {
    _lastActionError =
        (error is ApiException ? error.errorCode : null) ?? 'error';
    notifyListeners();
  }

  /// True when a refused completion proves the job is ALREADY `Completed`
  /// rather than "nothing was completed": the backend answers a repeat
  /// transition with 400 `Cannot change status from 'Completed' to
  /// 'Completed'.`, which is exactly what the losing half of a double-tap
  /// sees. A refusal from any other source status (e.g. a regressed
  /// `Accepted`) really did complete nothing.
  bool _refusedBecauseAlreadyCompleted(Object error) {
    if (error is! ApiException || error.statusCode != 400) return false;
    final detail = (error.errorCode ?? error.message).toLowerCase();
    return detail.contains("from 'completed'");
  }

  /// Mark arrival at user location. Returns true only when the backend
  /// confirmed the transition; on false [lastActionError] carries the reason.
  Future<bool> markArrived() async {
    final id = _activeJobId;
    if (id == null) return false;
    _lastActionError = null;
    // This arrival is the driver's own — not the geofence's.
    _arrivalWasAutomatic = false;

    try {
      final updated = await _apiService.updateRequestStatus(id, 'Arrived');
      // The job may have been cancelled/declined mid-await — don't resurrect it.
      if (_disposed || _activeJobId != id) return true;
      _activeJob = updated;
      _syncJobNotification();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error marking arrived: $e');
      _recordActionError(e);
      return false;
    }
  }

  /// Start the towing job. Returns true only when the backend confirmed the
  /// transition; on false [lastActionError] carries the reason.
  Future<bool> startJob() async {
    final id = _activeJobId;
    if (id == null) return false;
    _lastActionError = null;

    try {
      final updated = await _apiService.updateRequestStatus(id, 'InProgress');
      if (_disposed || _activeJobId != id) return true;
      _activeJob = updated;
      _syncJobNotification();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error starting job: $e');
      _recordActionError(e);
      return false;
    }
  }

  /// Complete the job. Returns true only if the backend confirmed completion —
  /// callers should gate [resetJob] on this so a failed update doesn't leave the
  /// provider "free" while the server still shows the job in progress.
  Future<bool> completeJob() async {
    final id = _activeJobId;
    if (id == null) return false;
    _lastActionError = null;
    // The backend broadcasts `Completed` BEFORE answering this PATCH, so the
    // push regularly arrives while the call is still in flight. Latch the id
    // first, otherwise recovery treats our own completion as a missed one and
    // resets the job underneath the rate-customer flow.
    if (_completedJobId != id) {
      _completedJobId = id;
      _confirmedCompletionId = null;
      _completionAttempts = 0;
    }
    _completionAttempts++;

    try {
      final updated = await _apiService.updateRequestStatus(id, 'Completed');
      _confirmedCompletionId = id;
      if (_disposed || _activeJobId != id) return true;
      _activeJob = updated;
      _unreadMessages = 0;
      _stopActiveJobPolling();
      _stopLocationStreaming();
      _syncJobNotification();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error completing job: $e');
      if (_refusedBecauseAlreadyCompleted(e)) _confirmedCompletionId = id;
      // Release the latch only when nothing was completed: no call for this id
      // settled it, and none is still outstanding whose answer could. An
      // overlapping double-tap's 400 therefore cannot disarm the successful
      // call's latch and let recovery unwind the rate-customer flow.
      if (_completedJobId == id &&
          _confirmedCompletionId != id &&
          _completionAttempts <= 1) {
        _completedJobId = null;
      }
      _recordActionError(e);
      return false;
    } finally {
      if (_completionAttempts > 0) _completionAttempts--;
    }
  }

  /// Reset after job completion and update provider's location
  Future<void> resetJob({double? newLatitude, double? newLongitude}) async {
    _stopActiveJobPolling();
    _stopLocationStreaming();
    _leaveActiveJobChannel();
    _activeJob = null;
    _activeJobId = null;
    _completedJobId = null;
    _confirmedCompletionId = null;
    _completionAttempts = 0;
    _lastActionError = null;
    _jobWasCancelled = false;
    _jobEndReason = null;
    _cancellationMessage = null;
    _unreadMessages = 0;
    _chatOpen = false;
    _arrivalWasAutomatic = false;
    _syncJobNotification();
    notifyListeners();

    // Make provider available again
    if (_currentProviderId != null) {
      try {
        // Update location if new coordinates provided
        if (newLatitude != null && newLongitude != null) {
          await _apiService.updateProviderLocation(_currentProviderId!, newLatitude, newLongitude);
          if (_disposed) return;
          // Update local provider model with new location
          if (_currentProvider != null) {
            _currentProvider = _currentProvider!.copyWith(
              currentLocation: LocationModel(
                latitude: newLatitude,
                longitude: newLongitude,
                timestamp: DateTime.now(),
              ),
            );
          }
        }

        if (isVerified) {
          await _apiService.updateProviderAvailability(
              _currentProviderId!, true);
          if (_disposed) return;
          _isAvailable = true;
          _startListeningForRequests();
        }
      } catch (e) {
        debugPrint('Error resetting job: $e');
      }
    }

    notifyListeners();
  }

  /// Handle when customer cancels while provider is on the way
  Future<void> handleCancelledJob() async {
    _stopActiveJobPolling();
    _stopLocationStreaming();
    _leaveActiveJobChannel();
    _activeJob = null;
    _activeJobId = null;
    _completedJobId = null;
    _confirmedCompletionId = null;
    _completionAttempts = 0;
    _lastActionError = null;
    _jobWasCancelled = false;
    _jobEndReason = null;
    _cancellationMessage = null;
    _unreadMessages = 0;
    _chatOpen = false;
    _arrivalWasAutomatic = false;
    _syncJobNotification();

    // Make provider available again
    if (_currentProviderId != null && isVerified) {
      try {
        await _apiService.updateProviderAvailability(_currentProviderId!, true);
        if (_disposed) return;
        _isAvailable = true;
        _startListeningForRequests();
      } catch (e) {
        debugPrint('Error handling cancelled job: $e');
      }
    }

    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // Nothing drives the job once this state is gone, so the pinned row (and
    // this owner's claim on the foreground service) must not outlive it.
    // Unconditional on purpose: a bookkeeping field that disagrees with the
    // shade would otherwise strand an un-dismissable row forever. Clearing by
    // owner leaves a service the customer side is still running alone — it is
    // reference-counted.
    _notifiedStatus = null;
    _notifiedJobId = null;
    _notifications.clear(owner: TripNotificationOwner.provider);
    _requestPollingTimer?.cancel();
    _activeJobPollingTimer?.cancel();
    _locationStreamTimer?.cancel();
    _onlineLocationTimer?.cancel();
    _realtime.disconnect();
    super.dispose();
  }
}
