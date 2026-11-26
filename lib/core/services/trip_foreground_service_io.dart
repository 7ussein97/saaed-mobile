import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Android foreground service backing an active trip/job.
///
/// Service type is `dataSync` (request state + GPS are synced over SignalR),
/// deliberately NOT `location` — that would force
/// `ACCESS_BACKGROUND_LOCATION` into the manifest and trigger Google Play's
/// background-location review.
///
/// The `serviceId` passed to [startTripForegroundTask] is the Android
/// notification id used by `startForeground()`, so sharing it with
/// [TripNotificationService]'s own id keeps a single notification in the shade
/// instead of two.
bool get _supported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<void> initTripForegroundTask({
  required String channelId,
  required String channelName,
  required String channelDescription,
}) async {
  if (!_supported) return;
  FlutterForegroundTask.init(
    androidNotificationOptions: AndroidNotificationOptions(
      channelId: channelId,
      channelName: channelName,
      channelDescription: channelDescription,
      channelImportance: NotificationChannelImportance.HIGH,
      priority: NotificationPriority.HIGH,
      enableVibration: true,
      playSound: true,
      onlyAlertOnce: true,
      showWhen: false,
      showBadge: false,
      visibility: NotificationVisibility.VISIBILITY_PUBLIC,
    ),
    iosNotificationOptions: const IOSNotificationOptions(
      showNotification: false,
      playSound: false,
    ),
    foregroundTaskOptions: ForegroundTaskOptions(
      eventAction: ForegroundTaskEventAction.nothing(),
      autoRunOnBoot: false,
      autoRunOnMyPackageReplaced: false,
      allowWakeLock: true,
      allowWifiLock: true,
      // Both MUST stay false/true as set here. Letting the service outlive the
      // app task (stopWithTask: false) or restart itself (allowAutoRestart)
      // strands the notification: once the Dart isolate is gone nothing can
      // call stopService(), so the row stays pinned and un-dismissable until
      // the user force-stops the app. Dying with the task is the correct
      // trade-off while there is no push channel to restore state.
      allowAutoRestart: false,
      stopWithTask: true,
    ),
  );
}

Future<bool> isTripForegroundTaskRunning() async {
  if (!_supported) return false;
  try {
    return await FlutterForegroundTask.isRunningService;
  } catch (e) {
    debugPrint('TripForegroundService.isRunning failed: $e');
    return false;
  }
}

Future<bool> startTripForegroundTask({
  required int serviceId,
  required String title,
  required String text,
}) async {
  if (!_supported) return false;
  final result = await FlutterForegroundTask.startService(
    serviceId: serviceId,
    serviceTypes: const [ForegroundServiceTypes.dataSync],
    notificationTitle: title,
    notificationText: text,
  );
  if (result is ServiceRequestFailure) {
    debugPrint('TripForegroundService.start failed: ${result.error}');
    return false;
  }
  return true;
}

Future<bool> updateTripForegroundTask({
  required String title,
  required String text,
}) async {
  if (!_supported) return false;
  final result = await FlutterForegroundTask.updateService(
    notificationTitle: title,
    notificationText: text,
  );
  if (result is ServiceRequestFailure) {
    debugPrint('TripForegroundService.update failed: ${result.error}');
    return false;
  }
  return true;
}

Future<void> stopTripForegroundTask() async {
  if (!_supported) return;
  final result = await FlutterForegroundTask.stopService();
  if (result is ServiceRequestFailure) {
    debugPrint('TripForegroundService.stop failed: ${result.error}');
  }
}
