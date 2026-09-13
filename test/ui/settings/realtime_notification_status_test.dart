import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moldo/core/live_activity_manager.dart';
import 'package:moldo/ui/settings/settings_screen.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDirectory;

  setUp(() async {
    tempDirectory =
        await Directory.systemTemp.createTemp('realtime_status_test_');
    Hive.init(tempDirectory.path);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  test('typed ActivityKit disabled result reaches the specific UI status',
      () async {
    final viewModel = SettingsViewModel(
      liveActivityAuthorization: () async => LiveActivityAuthorization.disabled,
    );

    final result = await viewModel.setRealtimeNotificationEnabled(true);

    expect(result.enabled, isFalse);
    expect(result.status, RealtimeNotificationStatus.liveActivityDisabled);
    expect(
      realtimeNotificationMessageKey(result.status),
      'settings.live_activity_disabled',
    );
    expect(await viewModel.isRealtimeNotificationEnabled(), isFalse);
  });
}
