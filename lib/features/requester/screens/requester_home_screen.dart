import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/services/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../../activity/activity_screen.dart';
import '../../coverage/screens/coverage_screen.dart';
import '../../coverage/screens/vehicles_screen.dart';
import '../../provider/screens/provider_home_screen.dart';
import '../../provider/screens/provider_registration_screen.dart';
import 'location_picker_screen.dart';
import 'request_tracking_screen.dart';

/// Main screen for users requesting roadside assistance.
///
/// Stitch "Request Help" layout: full-screen map, a top app bar with the
/// SAAED wordmark + EMERGENCY shortcut, and a bottom sheet where the customer
/// picks the service they need and taps "Request Help Now".
///
/// "Request Help Now" is ONE tap: the request is created straight from the GPS
/// fix this screen already holds, with no picker and no details form in the
/// way. Refining the pin, booking for later and filling in the vehicle /
/// problem are all optional and happen either side of that tap.
/// How much this screen actually knows about the customer's cover. "Nothing
/// came back" is kept apart from "nothing is on file": only the second one is
/// an answer, and only the second one may ever put a bill in front of someone
/// whose tow is already paid for.
enum _CoverageStatus { loading, failed, loaded }

/// A list read that answers honestly. [ApiService] folds a dropped connection,
/// a 401 and a 500 into the same empty list, so an empty list from it is no
/// evidence of anything and no screen-level flag can tell the cases apart. The
/// GET is made here instead: null means the read failed, and a list — empty or
/// not — is the backend's own answer.
Future<List<T>?> _readList<T>(
  Uri uri,
  String? token,
  T Function(Map<String, dynamic>) parse,
) async {
  try {
    final response = await http.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) return null;
    return (jsonDecode(response.body) as List<dynamic>)
        .map((json) => parse(json as Map<String, dynamic>))
        .toList();
  } catch (_) {
    return null;
  }
}

/// The grab bar every bottom sheet on this screen opens with, so they all
/// announce themselves the same way.
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.outline,
          borderRadius: BorderRadius.circular(100),
        ),
      ),
    );
  }
}

class RequesterHomeScreen extends StatefulWidget {
  const RequesterHomeScreen({super.key});

  @override
  State<RequesterHomeScreen> createState() => _RequesterHomeScreenState();
}

class _RequesterHomeScreenState extends State<RequesterHomeScreen> {
  late RequesterState _requesterState;
  bool _isInitialized = false;
  bool _autoOpened = false;
  ServiceType _selectedService = ServiceType.towing;

  /// A pickup the customer refined with "adjust pin". Null = dispatch from the
  /// live GPS fix, which is the one-tap case.
  LocationModel? _pickupOverride;

  /// True from the tap until the request exists — drives the button's inline
  /// busy state so no extra screen is needed to show progress.
  bool _dispatching = false;

  /// An in-flight request the customer can resume (drives the resume banner).
  TowRequestModel? _activeRequest;

  /// True when [_activeRequest] came from the local cache (offline) and we only
  /// know its id — resume by id and let polling backfill details.
  bool _activeFromCache = false;

  final _storage = const FlutterSecureStorage();
  static const _activeReqKey = 'saaed_active_request';

  /// Distance (km) to the nearest AVAILABLE provider — drives the real arrival
  /// estimate (40 km/h average). Null after load = none nearby.
  double? _nearestProviderKm;
  bool _etaLoaded = false;

  /// True when the nearby-provider lookup threw. A lookup that never answered
  /// is not "no trucks near you", so the estimate line says nothing instead.
  bool _etaFailed = false;

  /// The customer's usable policies. Empty = nothing to choose between, so the
  /// dispatch stays exactly as it was: one tap, no extra control.
  List<CoverageProfileModel> _coverage = const [];

  /// The policy the next dispatch will be billed to. Null means "pay myself" —
  /// either because the customer said so or because nothing covers the service
  /// they picked.
  CoverageProfileModel? _selectedCoverage;

  /// Which car goes on a request that is NOT covered; a covered one always
  /// carries the car named on the policy.
  VehicleModel? _defaultVehicle;

  /// What the last read of the policies and cars established. The covered /
  /// paid choice waits for it; the dispatch button never does.
  _CoverageStatus _coverageStatus = _CoverageStatus.loading;

  /// The read in flight, so a tap that beats it can still resolve the cover
  /// before the request is created instead of sending a covered job as a paid
  /// one.
  Future<void>? _coverageLoad;

  /// True only when the customer deliberately chose to pay. A policy dropped
  /// because it does not pay for the selected service is NOT that choice, so
  /// it comes back the moment they pick a service it does cover.
  bool _payMyself = false;

  /// True when [_selectedCoverage] was named by the customer rather than
  /// picked for them. Such a choice survives a service switch and a reload of
  /// the policies; it is only ever replaced out loud.
  bool _coverageExplicit = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      final appState = context.read<AppState>();
      _requesterState = RequesterState(
        apiService: appState.apiService,
        locationService: appState.locationService,
        notifications: context.read<TripNotificationService>(),
      );
      _isInitialized = true;

      appState.refreshLocation().then((_) => _loadEta());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkActive();
        _loadCoverage();
      });
    }
    // The state writes the pinned trip notification outside the widget tree,
    // so hand it the current locale's strings (and again when it changes).
    _requesterState.strings = AppLocalizations.of(context);
  }

  Future<void> _loadEta() async {
    if (!mounted) return;
    final appState = context.read<AppState>();
    final loc = _effectivePickup(appState);
    if (loc == null) return;
    try {
      final providers = await appState.apiService.findNearbyProviders(
        latitude: loc.latitude,
        longitude: loc.longitude,
        radiusKm: AppConstants.maxSearchRadiusKm,
      );
      double? nearest;
      for (final p in providers.where((p) => p.isAvailable)) {
        final d = p.currentLocation.distanceTo(loc);
        if (nearest == null || d < nearest) nearest = d;
      }
      if (mounted) {
        setState(() {
          _nearestProviderKm = nearest;
          _etaLoaded = true;
          _etaFailed = false;
        });
      }
    } catch (_) {
      // A lookup that failed says nothing about who is nearby, so the line
      // below the button stays empty rather than telling a stranded customer
      // that nobody is coming.
      if (mounted) {
        setState(() {
          _etaLoaded = true;
          _etaFailed = true;
        });
      }
    }
  }

  /// Load the policies and cars the dispatch can use. Expired or deactivated
  /// policies are dropped here so they can never be offered. The read is kept
  /// so a dispatch that beats it can wait for the answer.
  Future<void> _loadCoverage() => _coverageLoad = _readCoverage();

  Future<void> _readCoverage() async {
    if (!mounted) return;
    final token = context.read<AppState>().apiService.authToken;
    if (_coverageStatus == _CoverageStatus.failed) {
      setState(() => _coverageStatus = _CoverageStatus.loading);
    }
    final coverage = await _readList(
      Uri.parse(ApiConstants.coverage),
      token,
      CoverageProfileModel.fromJson,
    );
    final vehicles = await _readList(
      Uri.parse(ApiConstants.vehicles),
      token,
      VehicleModel.fromJson,
    );
    if (!mounted) return;
    // The cars are a separate read: losing them costs the non-covered dispatch
    // its default car, which is not a reason to call the cover unknown — and a
    // coverage read that failed is no reason to drop cars that did arrive.
    var defaultVehicle = _defaultVehicle;
    if (vehicles != null) {
      defaultVehicle = null;
      for (final vehicle in vehicles) {
        if (vehicle.isDefault) {
          defaultVehicle = vehicle;
          break;
        }
      }
      defaultVehicle ??= vehicles.isEmpty ? null : vehicles.first;
    }
    // Only a 200 settles whether this customer is covered. Dispatch never
    // depends on the read succeeding, but a read that did not succeed is kept
    // as an unknown rather than folded into "no insurance".
    if (coverage == null) {
      setState(() {
        _defaultVehicle = defaultVehicle;
        _coverageStatus = _CoverageStatus.failed;
      });
      return;
    }
    final previous = _selectedCoverage;
    setState(() {
      _coverage = coverage.where((c) => c.isUsable).toList();
      _defaultVehicle = defaultVehicle;
      _coverageStatus = _CoverageStatus.loaded;
      _selectedCoverage = _coverageFor(_selectedService);
    });
    if (previous != null && _selectedCoverage?.id != previous.id) {
      _announceCoverageChange(previous, _selectedCoverage);
    }
  }

  /// The first policy that pays for [type]. Null when none does — the customer
  /// is then paying for this one themselves.
  CoverageProfileModel? _bestCoverageFor(ServiceType type) {
    for (final profile in _coverage) {
      if (profile.covers(type)) return profile;
    }
    return null;
  }

  CoverageProfileModel? _coverageById(int id) {
    for (final profile in _coverage) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  /// The policy the dispatch should bill for [type]: the one the customer
  /// named by hand whenever it still pays for that service, otherwise the
  /// first that does. An explicit choice is never dropped for a different
  /// insurer and a different car behind the customer's back.
  CoverageProfileModel? _coverageFor(ServiceType type) {
    if (_payMyself) return null;
    final chosen = _selectedCoverage;
    if (_coverageExplicit && chosen != null) {
      final current = _coverageById(chosen.id);
      if (current != null && current.isUsable && current.covers(type)) {
        return current;
      }
    }
    return _bestCoverageFor(type);
  }

  /// The policy behind the next dispatch is no longer the one the customer was
  /// looking at. Who pays and which car is on the job both just changed, so it
  /// is said out loud with a way straight back into the picker.
  void _announceCoverageChange(
    CoverageProfileModel previous,
    CoverageProfileModel? next,
  ) {
    final l10n = AppLocalizations.of(context);
    final message = next == null
        ? '${previous.payer.name} · ${l10n.coverageNotApplicable}'
        : '${l10n.coverageNotApplicable} · ${l10n.coveredBy} '
            '${next.payer.name} (${next.vehicle.plateNumber})';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 8),
          action: _coverage.length > 1
              ? SnackBarAction(
                  label: l10n.useMyInsurance,
                  onPressed: _pickCoverage,
                )
              : null,
        ),
      );
  }

  /// Changing the service can take it outside the chosen policy, so the cover
  /// is worked out again on every change — switching away from a covered
  /// service and back must return the customer to covered, never leave them
  /// silently paying. A customer who deliberately chose "pay myself" is left
  /// alone, and a policy they picked themselves either survives the switch or
  /// is visibly replaced.
  void _onServiceSelected(ServiceType service) {
    final previous = _selectedCoverage;
    final next = _coverageFor(service);
    setState(() {
      _selectedService = service;
      _selectedCoverage = next;
      if (next?.id != previous?.id) _coverageExplicit = false;
    });
    if (previous != null && next?.id != previous.id) {
      _announceCoverageChange(previous, next);
    }
  }

  /// "Use my insurance". When nothing on file pays for the service that is
  /// selected, say so rather than silently sending a job no approved truck can
  /// bill. Tapping it again with more than one policy opens the picker.
  Future<void> _useInsurance() async {
    final l10n = AppLocalizations.of(context);
    if (_selectedCoverage != null) {
      if (_coverage.length > 1) await _pickCoverage();
      return;
    }
    // Nothing was read, so there is nothing to rule out. Offering the read
    // again beats answering "you are not covered" on the strength of a GET
    // that never came back.
    if (_coverageStatus != _CoverageStatus.loaded) {
      _showCoverageUnknown();
      return;
    }
    final best = _bestCoverageFor(_selectedService);
    if (best == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.coverageNotApplicable)),
      );
      return;
    }
    setState(() {
      _payMyself = false;
      _coverageExplicit = true;
      _selectedCoverage = best;
    });
  }

  /// The policies could not be read. Say that and offer the read again rather
  /// than leaving "pay myself" standing as the settled answer.
  void _showCoverageUnknown() {
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${l10n.myInsurance} · ${l10n.noConnection}'),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(label: l10n.retry, onPressed: _loadCoverage),
        ),
      );
  }

  Future<void> _pickCoverage() async {
    final l10n = AppLocalizations.of(context);
    final picked = await showModalBottomSheet<CoverageProfileModel>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(
                l10n.useMyInsurance,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
            ),
            ..._coverage.map(
              (profile) {
                final covers = profile.covers(_selectedService);
                return ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  leading: Icon(
                    Icons.verified_user,
                    color: covers
                        ? Theme.of(sheetContext).colorScheme.primary
                        : Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                  ),
                  title: Text(
                    profile.payer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // A policy that cannot pay for the selected service says so
                  // rather than sitting there greyed out with no reason given.
                  subtitle: Text(
                    covers
                        ? profile.vehicle.plateNumber
                        : '${profile.vehicle.plateNumber} · '
                            '${l10n.coverageNotApplicable}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: profile.id == _selectedCoverage?.id
                      ? const Icon(Icons.check_circle,
                          color: AppColors.success)
                      : null,
                  enabled: covers,
                  onTap: () => Navigator.of(sheetContext).pop(profile),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _payMyself = false;
      _coverageExplicit = true;
      _selectedCoverage = picked;
    });
  }

  /// Look up any active request. Keeps the resume banner in sync, and on the
  /// FIRST app open auto-opens tracking so a force-quit lands the user back on
  /// their live request. Falls back to a locally-cached marker when offline so
  /// the request is never hidden / lost.
  Future<void> _checkActive() async {
    final appState = context.read<AppState>();
    try {
      final active = await appState.apiService.getMyActiveRequest();
      if (!mounted) return;
      final resumable = (active != null &&
              active.status != RequestStatus.completed &&
              active.status != RequestStatus.cancelled)
          ? active
          : null;
      if (resumable != null) {
        await _cacheActive(resumable);
      } else {
        await _clearCache();
      }
      if (!mounted) return;
      setState(() {
        _activeRequest = resumable;
        _activeFromCache = false;
      });
      // A booking for later is never auto-opened: the customer who breaks down
      // today must land on the dispatch screen, not inside next Tuesday's trip.
      if (resumable != null &&
          resumable.status != RequestStatus.scheduled &&
          !_autoOpened) {
        _autoOpened = true;
        _openTracking(resumable);
      }
    } catch (_) {
      // Offline / server unreachable — show the cached request (if any) so the
      // user can still see and reopen it; do NOT auto-open with stale data.
      final cached = await _readCache();
      if (mounted && cached != null) {
        setState(() {
          _activeRequest = cached;
          _activeFromCache = true;
        });
      }
    }
  }

  Future<void> _cacheActive(TowRequestModel r) async {
    await _storage.write(
      key: _activeReqKey,
      value: jsonEncode({
        'id': r.id,
        'status': r.status.apiValue,
        'lat': r.pickupLocation.latitude,
        'lng': r.pickupLocation.longitude,
        'service': r.serviceType?.apiValue,
      }),
    );
  }

  Future<void> _clearCache() => _storage.delete(key: _activeReqKey);

  Future<TowRequestModel?> _readCache() async {
    final raw = await _storage.read(key: _activeReqKey);
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return TowRequestModel(
        id: m['id'].toString(),
        pickupLocation: LocationModel(
          latitude: (m['lat'] ?? 0).toDouble(),
          longitude: (m['lng'] ?? 0).toDouble(),
          timestamp: DateTime.now(),
        ),
        serviceType: ServiceType.fromApi(m['service'] as String?),
        status: _statusFromApi(m['status'] as String?),
        createdAt: DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  RequestStatus _statusFromApi(String? s) => RequestStatus.values.firstWhere(
        (v) => v.apiValue == s,
        orElse: () => RequestStatus.searching,
      );

  /// Resume the request and open the tracking screen; re-sync the banner when
  /// the user comes back (so backing out never "loses" the request). When the
  /// request is only known from cache (offline), resume by id and let polling
  /// fill in the rest.
  Future<void> _openTracking(TowRequestModel request) async {
    if (_activeFromCache) {
      _requesterState.resumeById(int.tryParse(request.id) ?? 0);
    } else {
      _requesterState.resume(request);
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ChangeNotifierProvider.value(
          value: _requesterState,
          child: const RequestTrackingScreen(),
        ),
      ),
    );
    if (mounted) _checkActive();
  }

  @override
  void dispose() {
    _requesterState.dispose();
    super.dispose();
  }

  /// The pickup the next dispatch will use: the refined pin if the customer
  /// set one, otherwise the live GPS fix.
  LocationModel? _effectivePickup(AppState appState) =>
      _pickupOverride ?? appState.currentLocation;

  /// ONE TAP. Create the request from the fix we already have and go straight
  /// to tracking — no picker, no details form. Without a fix, retry once and
  /// then fall back to the location-permission UI rather than failing silently.
  Future<void> _dispatchNow() async {
    final appState = context.read<AppState>();
    var pickup = _effectivePickup(appState);
    if (pickup == null) {
      setState(() => _dispatching = true);
      await appState.retryLocation();
      if (!mounted) return;
      setState(() => _dispatching = false);
      pickup = _effectivePickup(appState);
    }
    if (pickup == null) {
      _showLocationNeeded(appState);
      return;
    }
    await _createAndTrack(pickup: pickup);
  }

  /// Optional refinement — never on the critical path. Opens the picker and
  /// keeps the result as the pickup for the next dispatch.
  Future<void> _adjustPin() async {
    final appState = context.read<AppState>();
    final picked = await Navigator.of(context).push<LocationModel>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLocation: _effectivePickup(appState),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _pickupOverride = picked);
    _loadEta();
  }

  /// The non-emergency path: pick the spot, pick a time (earliest 30 minutes
  /// out) and book a Scheduled request. Deliberately kept out of the one-tap
  /// flow — nobody schedules a breakdown.
  Future<void> _bookForLater() async {
    final appState = context.read<AppState>();
    final l10n = AppLocalizations.of(context);
    final pickup = await Navigator.of(context).push<LocationModel>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLocation: _effectivePickup(appState),
          title: l10n.bookForLater,
        ),
      ),
    );
    if (pickup == null || !mounted) return;

    final now = DateTime.now();
    final earliest = now.add(const Duration(minutes: 30));
    final date = await showDatePicker(
      context: context,
      initialDate: earliest,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(earliest),
    );
    if (time == null || !mounted) return;

    var scheduledAt =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (scheduledAt.isBefore(earliest)) scheduledAt = earliest;

    await _createAndTrack(pickup: pickup, scheduledAt: scheduledAt);
  }

  /// A tap that lands before the policies are in must not cost the customer
  /// their cover, so the dispatch resolves it one last time here — a read that
  /// failed earlier is tried again rather than taken as "not covered". The
  /// wait is bounded and an unresolved read is never billed as a certainty:
  /// insurance never holds up an emergency, and the card above the button goes
  /// on saying the question is open.
  Future<void> _resolveCoverageForDispatch() async {
    if (_payMyself || _coverageStatus == _CoverageStatus.loaded) return;
    final load = _coverageStatus == _CoverageStatus.failed
        ? _loadCoverage()
        : (_coverageLoad ?? _loadCoverage());
    try {
      await load.timeout(const Duration(seconds: 5));
    } catch (_) {/* dispatch anyway with whatever we know */}
    if (!mounted) return;
    final best = _coverageFor(_selectedService);
    if (best?.id != _selectedCoverage?.id) {
      setState(() => _selectedCoverage = best);
    }
  }

  Future<void> _createAndTrack({
    required LocationModel pickup,
    DateTime? scheduledAt,
  }) async {
    setState(() => _dispatching = true);
    await _resolveCoverageForDispatch();
    if (!mounted) return;
    final coverage = _selectedCoverage;
    // The policies still have not answered, so this request leaves with no
    // payer on it — a billable job for someone who may well be covered. The tap
    // is never held up for an insurer, but it does not go out without a word
    // either: the question is put back in front of the customer the moment help
    // is on its way.
    final coverageUnknown = coverage == null &&
        !_payMyself &&
        _coverageStatus != _CoverageStatus.loaded;
    final previousId = _requesterState.currentRequest?.id;
    await _requesterState.requestTowing(
      userLocation: pickup,
      serviceType: _selectedService,
      scheduledAt: scheduledAt,
      coverageProfileId: coverage?.id,
      vehicleId: coverage?.vehicle.id ?? _defaultVehicle?.id,
    );
    if (!mounted) return;
    setState(() => _dispatching = false);

    // Only a confirmed request opens tracking. A failed create leaves the
    // PREVIOUS request on the state, and walking the customer into that trip
    // would tell them help is coming when nothing was created. A request that
    // carries a NEW id did reach the backend, even when the provider search
    // that follows it failed.
    final created = _requesterState.currentRequest;
    if (created != null &&
        (created.id != previousId || _requesterState.errorMessage == null)) {
      // The backend answers a create with the caller's existing active
      // request, and a booking counts as active — so a tap made while one is
      // open comes back as that request instead of the one that was asked
      // for. What came back is checked against the ASK, never against the
      // local banner: that can be stale (an offline _checkActive, a booking
      // made on another device) and a stale id would wave somebody else's
      // trip through as though this one had just been created.
      final isWhatWasAsked = scheduledAt == null
          ? created.status != RequestStatus.scheduled
          : created.status == RequestStatus.scheduled &&
              created.scheduledAt != null &&
              created.scheduledAt!
                      .toLocal()
                      .difference(scheduledAt)
                      .abs() <=
                  const Duration(minutes: 2);
      if (!isWhatWasAsked) {
        _showBookingBlocked(created);
        return;
      }
      if (coverageUnknown) _showCoverageUnknown();
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => ChangeNotifierProvider.value(
            value: _requesterState,
            child: const RequestTrackingScreen(),
          ),
        ),
      );
      if (mounted) _checkActive();
      return;
    }

    final l10n = AppLocalizations.of(context);
    final code = _requesterState.errorMessage;
    // A policy that does not pay for this service is explained, not swallowed —
    // the customer can switch to "pay myself" and tap again.
    final message = code == 'coverage_not_applicable'
        ? l10n.coverageNotApplicable
        : code == 'network'
            ? requesterErrorText(l10n, code)
            : l10n.requestFailedRetry;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        duration: const Duration(seconds: 8),
        action: code == 'coverage_not_applicable'
            ? null
            : SnackBarAction(
                label: l10n.retry,
                textColor: Colors.white,
                onPressed: () =>
                    _createAndTrack(pickup: pickup, scheduledAt: scheduledAt),
              ),
      ),
    );
  }

  /// The open booking came back instead of the request that was asked for.
  /// Show it as the active request and point at the only way through: cancel
  /// it, from the booking's own screen.
  void _showBookingBlocked(TowRequestModel booking) {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _activeRequest = booking;
      _activeFromCache = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.finishJobFirst),
        backgroundColor: AppColors.error,
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: l10n.cancelRequest,
          textColor: Colors.white,
          onPressed: () => _openTracking(booking),
        ),
      ),
    );
  }

  void _showLocationNeeded(AppState appState) {
    final l10n = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.locationPermissionMessage),
        backgroundColor: AppColors.error,
        action: SnackBarAction(
          label: l10n.openSettings,
          textColor: Colors.white,
          onPressed: appState.openLocationSettings,
        ),
      ),
    );
  }

  /// Quiet secondary route out of the customer flow. A customer is never asked
  /// to pick a role, so this is where becoming (or returning to) a provider
  /// lives when this screen is the root — and, since the top bar has no width
  /// left for it beside the map controls, where the language switch lives too.
  void _openSecondaryActions() {
    final auth = context.read<AuthService>();
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        // Resolved against the sheet's own context: switching the language
        // from the first row leaves the sheet standing, and it has to come
        // back relabelled and flipped rather than frozen in the old locale.
        final l10n = AppLocalizations.of(sheetContext);
        return SafeArea(
          // A short phone caps a plain bottom sheet at 9/16 of its height,
          // which this list reaches at a large text scale.
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _SheetHandle(),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  leading: Icon(Icons.language,
                      color: Theme.of(sheetContext).colorScheme.primary),
                  title: Text(l10n.changeLanguage),
                  // The switcher itself, not a stand-in for it: the same pill
                  // the customer taps on every other screen.
                  trailing: const LanguageSwitcher(),
                  onTap: () =>
                      sheetContext.read<LocaleProvider>().toggleLocale(),
                ),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  leading: Icon(Icons.history,
                      color: Theme.of(sheetContext).colorScheme.primary),
                  title: Text(l10n.activity),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openActivity();
                  },
                ),
                const Divider(height: 16, indent: 20, endIndent: 20),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  leading: Icon(Icons.directions_car,
                      color: Theme.of(sheetContext).colorScheme.primary),
                  title: Text(l10n.myVehicles),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openCoverageArea(const VehiclesScreen());
                  },
                ),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  leading: Icon(Icons.verified_user,
                      color: Theme.of(sheetContext).colorScheme.primary),
                  title: Text(l10n.myInsurance),
                  subtitle: Text(
                    l10n.youPayNothing,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openCoverageArea(const CoverageScreen());
                  },
                ),
                const Divider(height: 16, indent: 20, endIndent: 20),
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  leading: Icon(Icons.local_shipping,
                      color: Theme.of(sheetContext).colorScheme.primary),
                  title: Text(
                    auth.hasProviderProfile
                        ? l10n.imAProvider
                        : l10n.becomeAProvider,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _goProvider(auth);
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openActivity() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ActivityScreen()),
    );
  }

  /// Anything the customer changes in there can change what the next tap
  /// dispatches, so re-read the policies on the way back.
  Future<void> _openCoverageArea(Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted) await _loadCoverage();
  }

  void _goProvider(AuthService auth) {
    if (auth.hasProviderProfile) {
      auth.setRole(AppRole.provider);
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProviderHomeScreen(providerId: auth.providerId),
        ),
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ProviderRegistrationScreen()),
      );
    }
  }

  int _etaMinutes() {
    // Straight-line distance at an average 40 km/h.
    final minutes = ((_nearestProviderKm ?? 0) / 40.0 * 60).ceil();
    return minutes < 1 ? 1 : minutes;
  }

  Future<void> _callEmergency() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // Oman national emergency number.
    const number = '9999';
    final uri = Uri(scheme: 'tel', path: number);
    try {
      final launched = await launchUrl(uri);
      if (!launched) throw Exception('dialer unavailable');
    } catch (_) {
      // A dialer that never opened must not look like a call that was placed:
      // hand over the number itself.
      messenger.showSnackBar(
        SnackBar(
          content: Text('${l10n.calling} $number'),
          action: SnackBarAction(
            label: l10n.copy,
            onPressed: () =>
                Clipboard.setData(const ClipboardData(text: number)),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _requesterState,
      child: Scaffold(
        body: Consumer2<AppState, RequesterState>(
          builder: (context, appState, requesterState, _) {
            return Stack(
              children: [
                AppMap(
                  userLocation: appState.currentLocation,
                  showUserMarker: true,
                  showProviderMarker: false,
                  attributionOnTop: true,
                ),
                Positioned(
                  top: MediaQuery.of(context).padding.top + 8,
                  left: 16,
                  right: 16,
                  child: _buildTopBar(context, appState),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _buildBottomPanel(context, appState, requesterState),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, AppState appState) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final canPop = Navigator.of(context).canPop();
    final hasApiError = appState.apiError != null;
    // The band between the 16dp gutters is 328dp on a 360dp phone, and the
    // EMERGENCY pill alone takes ~130 of it in English. That pays for the
    // wordmark and two circles, no more — so the language switch moved into
    // the secondary-actions sheet, and the way into that sheet takes the end
    // slot whenever the leading one owes the customer a back arrow.
    return Row(
      children: [
        // Root of the customer flow (the usual case now) → a quiet menu
        // instead of a back arrow that would lead nowhere.
        _circleButton(
          icon: canPop ? Icons.arrow_back : Icons.more_horiz,
          tooltip: canPop ? l10n.goBack : l10n.moreOptions,
          onTap: () {
            if (canPop) {
              Navigator.of(context).pop();
            } else {
              _openSecondaryActions();
            }
          },
        ),
        const SizedBox(width: 8),
        // The wordmark rides its own brand pill: over a map tile, text on its
        // own would be at the mercy of whatever is underneath it.
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Stack(
              children: [
                Container(
                  padding: EdgeInsetsDirectional.only(
                    start: 14,
                    // The connectivity dot is parked in this padding instead
                    // of the text run, so a dropped connection never costs
                    // the wordmark a letter.
                    end: hasApiError ? 22 : 14,
                    top: 9,
                    bottom: 9,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  // A brand cut down to a glyph and an ellipsis is worse than
                  // a small one: on anything narrower than the budget above,
                  // the wordmark shrinks rather than truncates.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      l10n.appName,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: colorScheme.onPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ),
                // A bad connection gets a dot here and the full sentence —
                // with the way to fix it — in the panel below. The top bar
                // stays down to the two things a stranded driver reaches for.
                if (hasApiError)
                  PositionedDirectional(
                    end: 6,
                    top: 0,
                    bottom: 0,
                    // widthFactor: the dot is centred on the pill's height,
                    // not stretched across what is left of its width.
                    child: Center(
                      widthFactor: 1,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: colorScheme.onPrimary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        // The sheet is the only way to the language switch now, so it has to
        // stay reachable when the leading slot is spoken for; the activity
        // shortcut is listed inside it either way.
        if (canPop)
          _circleButton(
            icon: Icons.more_horiz,
            tooltip: l10n.moreOptions,
            onTap: _openSecondaryActions,
          )
        else
          _circleButton(
            icon: Icons.history,
            tooltip: l10n.activity,
            onTap: _openActivity,
          ),
        const SizedBox(width: 8),
        // EMERGENCY shortcut — the 9999 call, kept deliberately smaller than
        // the dispatch button below so only one thing on screen shouts.
        Material(
          color: AppColors.error,
          borderRadius: BorderRadius.circular(100),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _callEmergency,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.call, size: 16, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    l10n.emergency,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _circleButton({
    required IconData icon,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final button = Material(
      color: Theme.of(context).colorScheme.surface,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(
            icon,
            size: 22,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  /// The resume banner for a LIVE request (filled, primary) and the quieter
  /// card for a booking ([secondary]), which sits beside the dispatch UI
  /// instead of replacing it.
  Widget _buildResumeBanner(
    BuildContext context,
    TowRequestModel request, {
    bool secondary = false,
  }) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final isScheduled = request.status == RequestStatus.scheduled;
    // The customer reads one of the four trip states, never a raw enum.
    final tripState = isScheduled
        ? (request.scheduledAt != null
            ? '${l10n.scheduledFor} ${DateFormat('MMM d • h:mm a').format(request.scheduledAt!.toLocal())}'
            : l10n.statusScheduled)
        : l10n.tripStatusLabel(request.status.apiValue);
    // Drawn from the offline cache: this is the last state we were told, not
    // the live one, and it is labelled rather than presented as current.
    final subtitle =
        _activeFromCache ? '$tripState · ${l10n.noConnection}' : tripState;
    final onColor = secondary ? colorScheme.onSurface : colorScheme.onPrimary;
    final accentColor =
        secondary ? colorScheme.primary : colorScheme.onPrimary;
    return Material(
      color:
          secondary ? colorScheme.surfaceContainerHighest : colorScheme.primary,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openTracking(request),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                isScheduled ? Icons.calendar_month : Icons.assistant_navigation,
                size: 22,
                color: accentColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isScheduled
                          ? l10n.requestScheduled
                          : l10n.activeRequestBanner,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: onColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: onColor.withValues(alpha: 0.85),
                        fontSize: 13,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.resume,
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              Icon(Icons.chevron_right, size: 20, color: accentColor),
            ],
          ),
        ),
      ),
    );
  }

  /// One shape for everything that interrupts the dispatch flow: a tinted
  /// panel, an icon, a headline, an optional sentence and the actions that
  /// clear it. None of them is ever a gate — the button below stays live.
  Widget _noticeCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    String? message,
    List<Widget> actions = const [],
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        message,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (actions.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: actions,
            )
          else
            const SizedBox(height: 4),
        ],
      ),
    );
  }

  /// The launch health check only INFORMS. A blip on opening the app must
  /// never take "Request Help Now" away, so this says the connection looked
  /// bad and offers a re-check — the button stays live either way.
  Widget _buildConnectionWarning(BuildContext context, AppState appState) {
    final l10n = AppLocalizations.of(context);
    return _noticeCard(
      context,
      icon: Icons.cloud_off,
      color: AppColors.warning,
      title: l10n.noConnection,
      actions: [
        TextButton(onPressed: appState.initialize, child: Text(l10n.retry)),
      ],
    );
  }

  /// The policies could not be read. A covered customer must not be shown
  /// "pay myself" as the settled answer because a GET failed, so the question
  /// is left open on screen with the read one tap away. The dispatch button
  /// stays live underneath and resolves the cover one more time on its way
  /// out — an emergency is never gated on an insurer.
  Widget _buildCoverageUnknownCard(
      BuildContext context, AppLocalizations l10n) {
    return _noticeCard(
      context,
      icon: Icons.verified_user,
      color: AppColors.warning,
      title: l10n.myInsurance,
      message: l10n.noConnection,
      actions: [
        TextButton(onPressed: _loadCoverage, child: Text(l10n.retry)),
      ],
    );
  }

  Widget _buildLocationDeniedBanner(BuildContext context, AppState appState) {
    final l10n = AppLocalizations.of(context);
    return _noticeCard(
      context,
      icon: Icons.location_off,
      color: Theme.of(context).colorScheme.error,
      title: l10n.locationPermissionTitle,
      message: l10n.locationPermissionMessage,
      actions: [
        TextButton(
          onPressed: () => appState.openLocationSettings(),
          child: Text(l10n.openSettings),
        ),
        TextButton(
          onPressed: () => appState.retryLocation().then((_) => _loadEta()),
          child: Text(l10n.retry),
        ),
      ],
    );
  }

  /// One control, two answers: let the insurer be billed, or pay for it. The
  /// choice decides which trucks can ever see the request, so it sits right
  /// above the button rather than behind a menu.
  Widget _buildPayerChoice(BuildContext context, AppLocalizations l10n) {
    final covered = _selectedCoverage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _payerPill(
                context,
                selected: covered != null,
                icon: Icons.verified_user,
                title: l10n.useMyInsurance,
                subtitle: covered?.payer.name,
                showMore: covered != null && _coverage.length > 1,
                onTap: _useInsurance,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _payerPill(
                context,
                selected: covered == null,
                icon: Icons.account_balance_wallet_outlined,
                title: l10n.payMyself,
                onTap: () => setState(() {
                  _payMyself = true;
                  _coverageExplicit = false;
                  _selectedCoverage = null;
                }),
              ),
            ),
          ],
        ),
        if (covered != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check_circle,
                    size: 16, color: AppColors.success),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${l10n.coveredBy} ${covered.payer.name} · '
                    '${l10n.youPayNothing}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _payerPill(
    BuildContext context, {
    required bool selected,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    String? subtitle,
    bool showMore = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? colorScheme.primary.withValues(alpha: 0.12)
          : colorScheme.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? colorScheme.primary : colorScheme.outline,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? colorScheme.onSurface
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              if (showMore)
                Icon(Icons.expand_more,
                    size: 18, color: colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  /// What to show in place of an address when there is no fix yet.
  ///
  /// "Getting location..." is only true while an attempt is actually running.
  /// Once the permission was refused, or the attempt failed for another reason,
  /// repeating it reads as a spinner that never resolves and leaves the
  /// customer waiting on something that will never arrive. The denied case gets
  /// the banner above this panel for the remedy, so the line itself only has to
  /// stop lying.
  String _noFixLabel(AppLocalizations l10n, AppState appState) {
    if (appState.isLoading) return l10n.gettingLocation;
    if (appState.locationPermissionDenied) return l10n.locationPermissionTitle;
    if (appState.lastLocationError != null) return l10n.unableToGetLocation;
    return l10n.gettingLocation;
  }

  Widget _buildBottomPanel(
    BuildContext context,
    AppState appState,
    RequesterState requesterState,
  ) {
    final l10n = AppLocalizations.of(context);
    final pickup = _effectivePickup(appState);
    final busy = _dispatching || requesterState.isSearching;
    // A booking for later is not an emergency in progress: it shows as a
    // secondary card and the one-tap path stays exactly where it was. Only a
    // LIVE request takes the dispatch UI's place, because that one is resumed
    // from the banner instead.
    final active = _activeRequest;
    final isBooking = active?.status == RequestStatus.scheduled;
    final liveRequest = isBooking ? null : active;
    final booking = isBooking ? active : null;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return ConstrainedBox(
      // The panel grows with its content but never swallows the map, and
      // scrolls instead of overflowing on a short screen.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.72,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F000000),
              blurRadius: 24,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _SheetHandle(),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  MediaQuery.of(context).padding.bottom + 20,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // GPS permission denial — offer "open settings" / "retry"
                    // instead of silently showing a map centred on nothing.
                    if (appState.locationPermissionDenied) ...[
                      _buildLocationDeniedBanner(context, appState),
                      const SizedBox(height: 16),
                    ],

                    // Backend looked unreachable at launch — a warning, never
                    // a gate.
                    if (appState.apiError != null) ...[
                      _buildConnectionWarning(context, appState),
                      const SizedBox(height: 16),
                    ],

                    // Resume banner — shown whenever there's a live request so
                    // backing out of tracking never loses it.
                    if (liveRequest != null) ...[
                      _buildResumeBanner(context, liveRequest),
                      const SizedBox(height: 16),
                    ],

                    // A booking for later never stands between the customer
                    // and a truck: it sits above the untouched emergency path
                    // as a quiet card.
                    if (booking != null) ...[
                      _buildResumeBanner(context, booking, secondary: true),
                      const SizedBox(height: 16),
                    ],

                    // Where the truck is being sent.
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color:
                                  colorScheme.primary.withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _pickupOverride != null
                                  ? Icons.location_on
                                  : Icons.my_location,
                              size: 20,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.yourLocation,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  pickup != null
                                      ? (pickup.address ??
                                          '${pickup.latitude.toStringAsFixed(4)}, ${pickup.longitude.toStringAsFixed(4)}')
                                      : _noFixLabel(l10n, appState),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.refresh,
                                color: colorScheme.primary, size: 20),
                            tooltip: l10n.useMyCurrentLocation,
                            onPressed: () {
                              setState(() => _pickupOverride = null);
                              appState
                                  .refreshLocation()
                                  .then((_) => _loadEta());
                            },
                          ),
                        ],
                      ),
                    ),

                    // Optional refinement — never in the way of the main
                    // button.
                    if (liveRequest == null) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: _adjustPin,
                          icon: const Icon(Icons.edit_location_alt, size: 18),
                          label: Text(l10n.adjustPin),
                          style: TextButton.styleFrom(
                            foregroundColor: colorScheme.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    ],

                    // New-request UI is hidden only while a request is LIVE —
                    // the customer resumes that one via the banner above
                    // (never orphan a request). A booking for later leaves it
                    // fully available.
                    if (liveRequest == null) ...[
                      const SizedBox(height: 16),

                      // Service selector.
                      Text(
                        l10n.selectService,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      ServiceSelector(
                        selected: _selectedService,
                        onSelected: _onServiceSelected,
                      ),

                      // Who pays, in three states and never two. While the
                      // policies are still being read, say so. When the read
                      // FAILED, say that too and offer it again — "pay myself"
                      // as the only thing on screen would turn a dropped
                      // connection into a bill on a tow the customer's insurer
                      // owes. Only once the backend has actually answered is
                      // the choice shown, and then only to a customer who has
                      // cover, so the one-tap dispatch is never slowed down for
                      // everybody else. A tap during any of the three still
                      // resolves the cover before the request is created.
                      if (_coverageStatus == _CoverageStatus.failed) ...[
                        const SizedBox(height: 16),
                        _buildCoverageUnknownCard(context, l10n),
                        // Policies from an earlier good read are still a real
                        // answer — only the refresh failed, so the choice stays
                        // usable.
                        if (_coverage.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _buildPayerChoice(context, l10n),
                        ],
                      ] else if (_coverageStatus ==
                          _CoverageStatus.loading) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                l10n.myInsurance,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ] else if (_coverage.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _buildPayerChoice(context, l10n),
                      ],

                      const SizedBox(height: 24),

                      // ONE TAP — creates the request from the fix above and
                      // opens tracking. Nothing else stands between the
                      // customer and a truck: a cached health result is a
                      // warning above, never a gate here, and a real failure
                      // comes back from the call itself with a retry.
                      EmergencyButton(
                        label: l10n.requestHelpNow,
                        icon: Icons.arrow_forward,
                        isLoading: busy,
                        onPressed: busy ? null : _dispatchNow,
                      ),

                      const SizedBox(height: 12),
                      _buildStatusLine(context, l10n, busy: busy),

                      // Non-emergency path. Scheduling lives here only — it
                      // must never slow the tap above down.
                      Center(
                        child: TextButton.icon(
                          onPressed: busy ? null : _bookForLater,
                          icon: const Icon(Icons.calendar_month, size: 18),
                          label: Text(l10n.bookForLater),
                          style: TextButton.styleFrom(
                            foregroundColor: colorScheme.onSurfaceVariant,
                            minimumSize: const Size(0, 44),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The one line under the dispatch button: what is happening right now, or
  /// how long the nearest truck is likely to be. A lookup that never answered
  /// says nothing at all — silence beats telling a stranded customer that
  /// nobody is coming.
  Widget _buildStatusLine(
    BuildContext context,
    AppLocalizations l10n, {
    required bool busy,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    IconData? icon;
    String? text;
    if (busy) {
      icon = Icons.autorenew;
      text = l10n.requestingHelp;
    } else if (_etaLoaded && !_etaFailed) {
      if (_nearestProviderKm != null) {
        icon = Icons.schedule;
        text = '${l10n.estArrival}: ~${_etaMinutes()} ${l10n.min}';
      } else {
        icon = Icons.search_off;
        text = l10n.noProvidersNearby;
      }
    }
    if (text == null) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
