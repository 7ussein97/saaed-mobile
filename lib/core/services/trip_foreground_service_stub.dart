/// Web / unsupported-platform stand-in for the Android foreground service.
///
/// `flutter_foreground_task` pulls in `dart:isolate`, `dart:ui`'s
/// [IsolateNameServer] and `package:platform` (which is `dart:io` backed), so
/// importing it unconditionally breaks the `flutter build web` target. The
/// conditional import in `trip_notification_service.dart` resolves to this
/// no-op library on the web, and to `trip_foreground_service_io.dart`
/// everywhere else.
library;

Future<void> initTripForegroundTask({
  required String channelId,
  required String channelName,
  required String channelDescription,
}) async {}

Future<bool> isTripForegroundTaskRunning() async => false;

Future<bool> startTripForegroundTask({
  required int serviceId,
  required String title,
  required String text,
}) async =>
    false;

Future<bool> updateTripForegroundTask({
  required String title,
  required String text,
}) async =>
    false;

Future<void> stopTripForegroundTask() async {}
