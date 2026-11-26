import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'trip_foreground_service_stub.dart'
    if (dart.library.io) 'trip_foreground_service_io.dart';

/// One notification id per role, reused for every update of that role's trip.
///
/// Reusing one id is what makes an update *replace* the notification in the
/// shade instead of stacking a new one underneath — Android's
/// `NotificationManager.notify(id, …)` and iOS' `UNNotificationRequest`
/// identifier both key off it. Two ids keep the roles apart: on a device used
/// as both (a driver who is also a customer) neither can rewrite or cancel the
/// other's row. Whichever role starts the Android foreground service lends it
/// its id, so the service's mandatory notification and that role's row stay a
/// single row.
const int kCustomerTripNotificationId = 1001;
const int kProviderTripNotificationId = 1002;

/// Android notification channel used for live trip/job updates.
const String kTripChannelId = 'saaed_trip';

/// Who a live notification belongs to — the customer's trip or the driver's
/// job. Both can be live at once on one device.
enum TripNotificationOwner { customer, provider }

/// The text an owner currently wants pinned. Kept so the foreground service
/// can be re-homed onto the other role's row without losing what it says.
class _OngoingTrip {
  const _OngoingTrip({required this.title, required this.body});

  final String title;
  final String body;
}

/// Live trip notification, driven by the app itself (no FCM / push backend).
///
/// Uber/Talabat behaviour: while a request or job is active a single
/// high-importance notification sits pinned at the top of the shade and is
/// rewritten in place on every status change; on Android it is backed by a
/// `dataSync` foreground service so it survives backgrounding. Tapping it
/// reopens the app.
///
/// The service is reference-counted across the two owners: the first owner
/// that needs an ongoing notification starts it and it stops only once no
/// owner needs one, so one role ending its trip can never kill the service the
/// other role is still running on.
///
/// Every method is safe to call before [init], safe on the web (where it is a
/// no-op) and never throws into the caller — failures are swallowed and
/// reported with [debugPrint], because a notification must never take down a
/// request that is already in flight.
class TripNotificationService {
  TripNotificationService() {
    _shared = this;
  }

  static TripNotificationService? _shared;

  /// Shared instance for call sites without a [BuildContext] (the
  /// `ChangeNotifier` states). Returns the instance built in `main()` when
  /// there is one, otherwise lazily creates it.
  static TripNotificationService get instance =>
      _shared ??= TripNotificationService();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Invoked when the customer taps the notification. Android and iOS both
  /// bring the app to the front on their own; this is only for routing.
  void Function(String? payload)? onTap;

  bool _initialized = false;
  bool _permissionAsked = false;
  bool _permissionGranted = false;
  bool _foregroundRunning = false;

  /// Owners with an ongoing notification right now — the foreground service's
  /// reference count.
  final Map<TripNotificationOwner, _OngoingTrip> _ongoing = {};

  /// The owner whose notification id the running service was started with.
  /// Null when no service is running.
  TripNotificationOwner? _serviceOwner;

  String _channelName = 'Trip updates';
  String _channelDescription = 'Live updates about your roadside assistance.';

  bool get isInitialized => _initialized;

  bool get isPermissionGranted => _permissionGranted;

  int _idFor(TripNotificationOwner owner) =>
      owner == TripNotificationOwner.provider
          ? kProviderTripNotificationId
          : kCustomerTripNotificationId;

  /// Creates the notification channel and installs the tap handler.
  ///
  /// [channelName] / [channelDescription] should come from
  /// `AppLocalizations.notifChannelName` / `.notifChannelDesc`. Android only
  /// applies a channel's name and description; its importance is fixed the
  /// first time the channel is created.
  Future<void> init({String? channelName, String? channelDescription}) async {
    _channelName = channelName ?? _channelName;
    _channelDescription = channelDescription ?? _channelDescription;
    if (kIsWeb) {
      _initialized = true;
      return;
    }
    try {
      if (!_initialized) {
        await _plugin.initialize(
          settings: InitializationSettings(
            android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
            iOS: const DarwinInitializationSettings(
              requestAlertPermission: false,
              requestBadgePermission: false,
              requestSoundPermission: false,
            ),
            macOS: const DarwinInitializationSettings(
              requestAlertPermission: false,
              requestBadgePermission: false,
              requestSoundPermission: false,
            ),
          ),
          onDidReceiveNotificationResponse: _handleResponse,
        );
        _initialized = true;
      }

      if (defaultTargetPlatform == TargetPlatform.android) {
        await _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.createNotificationChannel(
              AndroidNotificationChannel(
                kTripChannelId,
                _channelName,
                description: _channelDescription,
                importance: Importance.high,
                playSound: true,
                enableVibration: true,
                showBadge: false,
              ),
            );
        await initTripForegroundTask(
          channelId: kTripChannelId,
          channelName: _channelName,
          channelDescription: _channelDescription,
        );
      }

      await _clearOrphaned();
    } catch (e) {
      debugPrint('TripNotificationService.init failed: $e');
    }
  }

  /// A crash, a force-stop or an OS kill can leave the previous process's
  /// notifications — and its service — pinned in the shade with no live state
  /// object that would ever call [clear]. Startup is the only place that can
  /// reap them. A genuinely active trip or job re-posts within a frame of its
  /// state restoring, so this cannot swallow a live one.
  Future<void> _clearOrphaned() async {
    try {
      if (await isTripForegroundTaskRunning()) {
        await stopTripForegroundTask();
      }
      _foregroundRunning = false;
      _serviceOwner = null;
      _ongoing.clear();
      await _plugin.cancel(id: kCustomerTripNotificationId);
      await _plugin.cancel(id: kProviderTripNotificationId);
    } catch (e) {
      debugPrint('TripNotificationService._clearOrphaned failed: $e');
    }
  }

  /// Serializes [showTrip]/[clear]. Both await several platform round-trips
  /// and are called unawaited from the state notifiers, so two overlapping
  /// calls would otherwise race: each sees the service as not running, both
  /// take the start path, and the reference count ends up describing neither.
  Future<void> _queue = Future<void>.value();

  Future<void> _serialized(Future<void> Function() op) {
    final next = _queue.then((_) => op()).catchError(
      (Object e) => debugPrint('TripNotificationService op failed: $e'),
    );
    _queue = next;
    return next;
  }

  /// Asks for the POST_NOTIFICATIONS runtime permission (Android 13+) or
  /// shows the iOS authorization prompt. Returns false on the web and when the
  /// user declines.
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    _permissionAsked = true;
    try {
      if (!_initialized) await init();
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          _permissionGranted = await _plugin
                  .resolvePlatformSpecificImplementation<
                      AndroidFlutterLocalNotificationsPlugin>()
                  ?.requestNotificationsPermission() ??
              false;
        case TargetPlatform.iOS:
          _permissionGranted = await _plugin
                  .resolvePlatformSpecificImplementation<
                      IOSFlutterLocalNotificationsPlugin>()
                  ?.requestPermissions(alert: true, badge: true, sound: true) ??
              false;
        case TargetPlatform.macOS:
          _permissionGranted = await _plugin
                  .resolvePlatformSpecificImplementation<
                      MacOSFlutterLocalNotificationsPlugin>()
                  ?.requestPermissions(alert: true, badge: true, sound: true) ??
              false;
        default:
          _permissionGranted = true;
      }
    } catch (e) {
      debugPrint('TripNotificationService.requestPermission failed: $e');
      _permissionGranted = false;
    }
    return _permissionGranted;
  }

  /// Posts — or rewrites, since [owner]'s id is reused — that owner's trip
  /// notification.
  ///
  /// With [ongoing] true (an active trip or job) Android pins the row and, if
  /// no role is running the `dataSync` foreground service yet, starts it under
  /// this owner's id, so backgrounding the app does not drop the update. With
  /// [ongoing] false the row is a normal dismissible notification, which is
  /// what a finished trip — or a booking for a date days away — wants.
  ///
  /// [requestPermission] is run on the first call if no screen asked already —
  /// a dispatch in progress is the moment the prompt makes sense.
  Future<void> showTrip({
    required String title,
    required String body,
    bool ongoing = true,
    String? payload,
    required TripNotificationOwner owner,
  }) {
    if (kIsWeb) return Future<void>.value();
    return _serialized(() => _showTrip(
          title: title,
          body: body,
          ongoing: ongoing,
          payload: payload,
          owner: owner,
        ));
  }

  Future<void> _showTrip({
    required String title,
    required String body,
    required bool ongoing,
    required TripNotificationOwner owner,
    String? payload,
  }) async {
    try {
      if (!_initialized) await init();
      if (!_permissionAsked && !_permissionGranted) await requestPermission();

      if (ongoing && defaultTargetPlatform == TargetPlatform.android) {
        _ongoing[owner] = _OngoingTrip(title: title, body: body);
        if (_serviceOwner == owner &&
            (_foregroundRunning || await isTripForegroundTaskRunning())) {
          _foregroundRunning = true;
          if (await updateTripForegroundTask(title: title, text: body)) return;
          _foregroundRunning = false;
          _serviceOwner = null;
        }
        await _post(
          id: _idFor(owner),
          title: title,
          body: body,
          ongoing: true,
          payload: payload,
        );
        if (_serviceOwner == null) await _startServiceFor(owner);
        return;
      }

      await _releaseService(owner);
      await _post(
        id: _idFor(owner),
        title: title,
        body: body,
        ongoing: false,
        payload: payload,
      );
    } catch (e) {
      debugPrint('TripNotificationService.showTrip failed: $e');
    }
  }

  /// Starts the service under [owner]'s notification id, so the row Android
  /// forces a foreground service to show IS that owner's row.
  Future<void> _startServiceFor(TripNotificationOwner owner) async {
    final pinned = _ongoing[owner];
    if (pinned == null) return;
    if (_foregroundRunning || await isTripForegroundTaskRunning()) {
      await stopTripForegroundTask();
      _foregroundRunning = false;
    }
    _foregroundRunning = await startTripForegroundTask(
      serviceId: _idFor(owner),
      title: pinned.title,
      text: pinned.body,
    );
    _serviceOwner = _foregroundRunning ? owner : null;
  }

  /// Drops [owner]'s claim on the foreground service.
  ///
  /// The service is reference-counted: it is stopped only once NO owner still
  /// needs an ongoing notification, so a customer trip ending never kills the
  /// service a driver's live job is running on, and vice versa. When the
  /// leaving owner is the one that lent the service its notification id the
  /// service is re-homed onto the remaining owner's row — `startForeground()`
  /// fixes the id for the life of the service, so handing it over is the only
  /// way to let go of a row that is about to be cancelled.
  Future<void> _releaseService(TripNotificationOwner owner) async {
    _ongoing.remove(owner);
    if (_serviceOwner != null && _serviceOwner != owner) return;
    _serviceOwner = null;
    if (_ongoing.isNotEmpty) {
      await _startServiceFor(_ongoing.keys.first);
      return;
    }
    if (_foregroundRunning || await isTripForegroundTaskRunning()) {
      await stopTripForegroundTask();
    }
    _foregroundRunning = false;
  }

  /// Removes [owner]'s trip notification and releases its claim on the
  /// foreground service. Called when that role's request/job reaches Completed
  /// or Cancelled, is reset, or its state is disposed.
  Future<void> clear({required TripNotificationOwner owner}) {
    if (kIsWeb) return Future<void>.value();
    return _serialized(() => _clear(owner));
  }

  Future<void> _clear(TripNotificationOwner owner) async {
    try {
      await _releaseService(owner);
      await _plugin.cancel(id: _idFor(owner));
    } catch (e) {
      debugPrint('TripNotificationService.clear failed: $e');
    }
  }

  Future<void> _post({
    required int id,
    required String title,
    required String body,
    required bool ongoing,
    String? payload,
  }) async {
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          kTripChannelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.service,
          visibility: NotificationVisibility.public,
          ongoing: ongoing,
          autoCancel: !ongoing,
          onlyAlertOnce: true,
          showWhen: false,
          channelShowBadge: false,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentBadge: false,
          presentSound: false,
          interruptionLevel: InterruptionLevel.timeSensitive,
          threadIdentifier: kTripChannelId,
        ),
        macOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentBadge: false,
          presentSound: false,
          threadIdentifier: kTripChannelId,
        ),
      ),
    );
  }

  void _handleResponse(NotificationResponse response) {
    try {
      onTap?.call(response.payload);
    } catch (e) {
      debugPrint('TripNotificationService.onTap failed: $e');
    }
  }
}
