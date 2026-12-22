import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  IOSFlutterLocalNotificationsPlugin.registerWith();
  await testMain();
}
