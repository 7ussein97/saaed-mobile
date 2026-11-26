import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:signalr_netcore/signalr_client.dart';

import '../constants/api_constants.dart';

/// Signature of a server-sent event handler.
typedef RealtimeHandler = void Function(List<Object?>?);

/// A queued [HubConnection.off], remembered together with the connection it was
/// queued against so it is dropped when that connection is replaced.
typedef _PendingDetach = ({
  String event,
  RealtimeHandler? handler,
  HubConnection connection,
});

/// Thin wrapper around the SignalR hub (`/hubs/requests`).
///
/// Usage:
///   final rt = RealtimeService();
///   await rt.connect();
///   await rt.joinProviders();
///   rt.on('RequestCreated', handler);
///   rt.off('RequestCreated', handler: handler);
///
/// Subscriptions are tracked per handler, so several listeners (e.g. a state
/// manager's badge counter and an open chat screen) can share one event on the
/// same connection without removing each other. Joined groups are tracked too
/// and re-joined whenever a connection is (re)established, since group
/// membership is bound to the connection id.
///
/// The built-in automatic reconnect gives up after ~42s; once it does, this
/// service keeps retrying on its own bounded backoff so a screen with no
/// polling fallback (the chat) doesn't go silently dead.
///
/// Polling is still kept as a fallback in [ProviderState] / [RequesterState]
/// so a dropped websocket doesn't stop updates entirely.
class RealtimeService {
  HubConnection? _connection;

  /// Last token passed to [connect] — reused by internal reconnects so they
  /// keep authenticating against the [Authorize]d hub.
  String? _token;

  /// In-flight [connect] — concurrent callers share it instead of building a
  /// second connection (which would duplicate every delivered event).
  Future<void>? _connecting;

  /// Handlers registered through [on], kept per event so a single one can be
  /// removed and so they can be re-applied to a rebuilt connection.
  final Map<String, List<RealtimeHandler>> _handlers = {};

  /// Removals waiting to be applied to the underlying connection. signalr_netcore
  /// dispatches an event by iterating the very list `HubConnection.off` mutates,
  /// so removing a subscription from inside a handler would throw
  /// ConcurrentModificationError — which the websocket transport turns into a
  /// full connection teardown. This service's own registry is updated
  /// immediately; only the hub call is deferred out of the dispatch.
  final List<_PendingDetach> _pendingDetach = [];
  bool _detachScheduled = false;

  /// Groups joined through this service — re-joined after a reconnect.
  bool _joinedProviders = false;
  final Set<int> _joinedProviderChannels = {};
  final Set<int> _joinedRequests = {};

  /// Set by [disconnect] so a scheduled retry can't resurrect a connection
  /// after teardown; cleared by the next explicit [connect].
  bool _stopped = false;

  /// Pending self-scheduled reconnect (only armed once the built-in policy has
  /// given up, or when a fresh start failed outright).
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;

  static const _reconnectDelays = [
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 20),
    Duration(seconds: 30),
    Duration(seconds: 60),
  ];

  /// Every hub round-trip is bounded, the way the API client bounds its HTTP.
  /// A socket that opens but never completes its handshake — a captive portal,
  /// a half-open connection the OS hasn't given up on — would otherwise leave
  /// whatever user action is waiting on it awaiting forever, which is how a
  /// driver who tapped Accept ends up latched on a spinner. A bounded failure
  /// just falls through to the fallback polls.
  static const Duration _connectTimeout = Duration(seconds: 15);
  static const Duration _invokeTimeout = Duration(seconds: 10);

  String get _hubUrl => '${ApiConstants.serverRoot}/hubs/requests';

  bool get isConnected =>
      _connection?.state == HubConnectionState.Connected;

  /// True while the existing connection is negotiating or retrying on its own —
  /// it will come back without help, and rebuilding would orphan a live socket.
  bool get _isSettling =>
      _connection?.state == HubConnectionState.Connecting ||
      _connection?.state == HubConnectionState.Reconnecting;

  Future<void> connect({String? token}) async {
    if (token != null && token.isNotEmpty) _token = token;
    _stopped = false;
    await _ensureConnection();
  }

  /// Bring the connection up if it isn't already. Kept separate from [connect]
  /// so internal retries can't undo a [disconnect] that landed meanwhile.
  Future<void> _ensureConnection() async {
    if (_stopped || isConnected) return;
    final pending = _connecting;
    if (pending != null) {
      await pending;
      return;
    }
    if (_isSettling) return;
    final attempt = _openConnection();
    _connecting = attempt;
    try {
      await attempt;
    } finally {
      _connecting = null;
    }
  }

  Future<void> _openConnection() async {
    // Never drop the reference to a previous connection without stopping it —
    // an abandoned one keeps retrying and can hold a live authenticated socket
    // for the rest of the process lifetime.
    final previous = _connection;
    _connection = null;
    if (previous != null) await _stopQuietly(previous);
    if (_stopped) return;

    // The backend reads the JWT from the access_token query string for /hubs.
    var url = _hubUrl;
    if (_token != null && _token!.isNotEmpty) {
      url = '$url?access_token=$_token';
    }
    final connection = HubConnectionBuilder()
        .withUrl(url)
        .withAutomaticReconnect()
        .build();
    connection.onreconnected(({String? connectionId}) {
      _reconnectAttempt = 0;
      _cancelScheduledReconnect();
      _rejoinGroups();
    });
    // Fired when the built-in retry policy is exhausted (~42s) — from there on
    // nothing else would ever rebuild the connection.
    connection.onclose(({Exception? error}) {
      if (_connection != connection || _stopped) return;
      debugPrint('SignalR closed: ${error ?? 'no error'}');
      _scheduleReconnect();
    });
    _connection = connection;
    // A fresh connection carries no subscriptions — re-apply everything that
    // is still registered so open screens keep receiving events.
    _handlers.forEach((event, handlers) {
      for (final handler in handlers) {
        connection.on(event, handler);
      }
    });
    try {
      await connection.start()?.timeout(_connectTimeout);
      // Torn down while the handshake was in flight — don't leave a live
      // authenticated socket behind.
      if (_stopped) {
        if (identical(_connection, connection)) _connection = null;
        await _stopQuietly(connection);
        return;
      }
      _reconnectAttempt = 0;
      _cancelScheduledReconnect();
      debugPrint('SignalR connected');
      // A rebuilt connection is a member of nothing — the tracked groups have
      // to be re-joined here just as they are after an automatic reconnect.
      await _rejoinGroups();
    } on TimeoutException catch (e) {
      // The handshake is abandoned, not merely unawaited: a connection that
      // came up afterwards would be a member of no group, so every pushed
      // event would silently miss it. Dropped here, the backoff builds a fresh
      // one that re-joins.
      debugPrint('SignalR connect timed out: $e');
      if (identical(_connection, connection)) _connection = null;
      unawaited(_stopQuietly(connection));
      _scheduleReconnect();
    } catch (e) {
      debugPrint('SignalR connect failed: $e');
      _scheduleReconnect();
    }
  }

  /// Stop a connection without ever throwing — and without waiting on a
  /// teardown that is itself stuck, since a hung `stop` sits directly on the
  /// path of the next [connect].
  Future<void> _stopQuietly(HubConnection connection) async {
    try {
      await connection.stop().timeout(_connectTimeout);
    } catch (e) {
      debugPrint('SignalR stop failed: $e');
    }
  }

  /// Single chokepoint for hub calls, so none of them — including ones added
  /// later — can outlast [_invokeTimeout].
  Future<void> _invoke(String method, {List<Object>? args}) async {
    final connection = _connection;
    if (connection == null) return;
    await connection.invoke(method, args: args).timeout(_invokeTimeout);
  }

  /// Arm the next self-scheduled reconnect attempt with a bounded backoff.
  void _scheduleReconnect() {
    if (_stopped || _reconnectTimer != null) return;
    final index = _reconnectAttempt < _reconnectDelays.length
        ? _reconnectAttempt
        : _reconnectDelays.length - 1;
    final delay = _reconnectDelays[index];
    _reconnectAttempt++;
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      _retryConnection();
    });
  }

  void _cancelScheduledReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  Future<void> _retryConnection() async {
    if (_stopped) return;
    if (isConnected) {
      _reconnectAttempt = 0;
      return;
    }
    try {
      await _ensureConnection();
    } catch (e) {
      debugPrint('SignalR reconnect attempt failed: $e');
    }
    if (_stopped || isConnected) return;
    _scheduleReconnect();
  }

  Future<void> disconnect() async {
    _stopped = true;
    _cancelScheduledReconnect();
    _reconnectAttempt = 0;
    _handlers.clear();
    _pendingDetach.clear();
    _joinedProviders = false;
    _joinedProviderChannels.clear();
    _joinedRequests.clear();
    final connection = _connection;
    _connection = null;
    if (connection != null) await _stopQuietly(connection);
  }

  /// Register a handler for a server-sent event. Registering the same handler
  /// twice is a no-op, so callers can arm their subscription idempotently.
  void on(String event, RealtimeHandler handler) {
    final handlers = _handlers.putIfAbsent(event, () => <RealtimeHandler>[]);
    if (handlers.contains(handler)) return;
    handlers.add(handler);
    _connection?.on(event, handler);
  }

  /// Remove a subscription. With [handler] given only that callback is dropped
  /// — other listeners on the same event keep working. Without it every handler
  /// for the event is removed.
  ///
  /// Safe to call from inside a handler: this service's registry is updated
  /// synchronously (so [on]/[off] bookkeeping and the dedupe stay correct), and
  /// the hub call is applied on a microtask, after the dispatch that is
  /// iterating the handler list has finished. A handler may therefore be invoked
  /// once more before the removal lands.
  void off(String event, {RealtimeHandler? handler}) {
    if (handler != null) {
      final handlers = _handlers[event];
      if (handlers != null) {
        handlers.remove(handler);
        if (handlers.isEmpty) _handlers.remove(event);
      }
      _detachFromConnection(event, handler);
      return;
    }
    final removed = _handlers.remove(event);
    if (removed == null || removed.isEmpty) {
      _detachFromConnection(event, null);
      return;
    }
    // Queue each removed handler individually — a re-registration landing
    // before the microtask must not be dropped along with them.
    for (final removedHandler in removed) {
      _detachFromConnection(event, removedHandler);
    }
  }

  void _detachFromConnection(String event, RealtimeHandler? handler) {
    final connection = _connection;
    if (connection == null) return;
    _pendingDetach
        .add((event: event, handler: handler, connection: connection));
    if (_detachScheduled) return;
    _detachScheduled = true;
    scheduleMicrotask(_flushPendingDetach);
  }

  /// Apply the queued hub removals. Each one is skipped when it no longer
  /// applies: after a [disconnect]/teardown, once the connection it was queued
  /// against has been replaced (a fresh connection only carries what is still
  /// registered), or when the same handler was re-registered meanwhile.
  void _flushPendingDetach() {
    _detachScheduled = false;
    final pending = List<_PendingDetach>.of(_pendingDetach);
    _pendingDetach.clear();
    for (final item in pending) {
      final connection = _connection;
      if (connection == null || !identical(item.connection, connection)) {
        continue;
      }
      final handler = item.handler;
      if (handler != null) {
        if (_handlers[item.event]?.contains(handler) ?? false) continue;
        connection.off(item.event, method: handler);
      } else {
        if (_handlers.containsKey(item.event)) continue;
        connection.off(item.event);
      }
    }
  }

  /// Re-join every tracked group whenever a connection is (re)established (the
  /// new connection id is not a member of anything). Failures are logged only —
  /// the fallback polls still cover the gap.
  Future<void> _rejoinGroups() async {
    if (!_joinedProviders &&
        _joinedProviderChannels.isEmpty &&
        _joinedRequests.isEmpty) {
      return;
    }
    try {
      if (_joinedProviders) await _invoke('JoinProviders');
      for (final id in _joinedProviderChannels.toList()) {
        await _invoke('JoinProviderChannel', args: [id]);
      }
      for (final id in _joinedRequests.toList()) {
        await _invoke('JoinRequest', args: [id]);
      }
      debugPrint('SignalR groups re-joined');
    } catch (e) {
      debugPrint('SignalR group re-join failed: $e');
    }
  }

  Future<void> joinProviders() async {
    _joinedProviders = true;
    try {
      if (!isConnected) await connect();
      await _invoke('JoinProviders');
    } catch (e) {
      debugPrint('SignalR JoinProviders failed: $e');
    }
  }

  Future<void> leaveProviders() async {
    _joinedProviders = false;
    try {
      await _invoke('LeaveProviders');
    } catch (e) {
      debugPrint('SignalR LeaveProviders failed: $e');
    }
  }

  /// Join the targeted per-provider group ("provider:{id}") so this provider
  /// receives only the requests dispatched to them.
  Future<void> joinProviderChannel(int providerId) async {
    _joinedProviderChannels.add(providerId);
    try {
      if (!isConnected) await connect();
      await _invoke('JoinProviderChannel', args: [providerId]);
    } catch (e) {
      debugPrint('SignalR JoinProviderChannel failed: $e');
    }
  }

  Future<void> leaveProviderChannel(int providerId) async {
    _joinedProviderChannels.remove(providerId);
    try {
      await _invoke('LeaveProviderChannel', args: [providerId]);
    } catch (e) {
      debugPrint('SignalR LeaveProviderChannel failed: $e');
    }
  }

  Future<void> joinRequest(int requestId) async {
    _joinedRequests.add(requestId);
    try {
      if (!isConnected) await connect();
      await _invoke('JoinRequest', args: [requestId]);
    } catch (e) {
      debugPrint('SignalR JoinRequest failed: $e');
    }
  }

  Future<void> leaveRequest(int requestId) async {
    _joinedRequests.remove(requestId);
    try {
      await _invoke('LeaveRequest', args: [requestId]);
    } catch (e) {
      debugPrint('SignalR LeaveRequest failed: $e');
    }
  }
}
