import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/ui/social/widget/group_notice_offer.dart';
import 'package:moldo/ui/widget/app_toast.dart';

import '../../support/localized_widget.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');
const _request = 'requestNotificationsPermission';

void main() {
  late List<String> calls;
  late bool isAllowed;
  late bool willAllow;
  late Box<dynamic> settings;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async => true);
    // 알림 관리자는 초기화를 한 번만 해서, 테스트의 가짜 시간 밖에서 먼저 해 둔다.
    await NotificationManager().init();
  });

  setUp(() async {
    calls = [];
    isAllowed = false;
    willAllow = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      if (call.method == 'areNotificationsEnabled') return isAllowed;
      if (call.method == _request) return isAllowed = willAllow;
      if (call.method == 'pendingNotificationRequests') return <Object>[];
      return true;
    });
    settings = await Hive.openBox<dynamic>('settings_$currentUserUid',
        bytes: Uint8List(0));
  });

  tearDown(() => Hive.close());

  Future<void> offer(WidgetTester tester) async {
    await tester.pumpKorean(const MaterialApp(home: Scaffold()));
    await tester.runAsync(() async {
      final done = offerGroupNotices(tester.element(find.byType(Scaffold)));
      await Future.any([done, Future<void>.delayed(Duration.zero)]);
    });
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }
  }

  final question = find.text('모임 소식 받기');

  testWidgets('받겠다고 하면 휴대폰 권한만 한 번 묻는다', (tester) async {
    await offer(tester);
    expect(question, findsOneWidget);
    expect(calls, isNot(contains(_request)));

    await choose(tester, '알림 받기');
    expect(calls.where((call) => call == _request), hasLength(1));
    expect(calls, isNot(contains('requestExactAlarmsPermission')));
    expect(settings.get('notification_permission_prompted'), isTrue);
  });

  testWidgets('나중에를 고르면 다시 묻지 않고, 타이머는 제 이유로 물을 수 있다', (tester) async {
    await offer(tester);
    await choose(tester, '나중에');
    expect(calls, isNot(contains(_request)));
    expect(settings.get('notification_permission_prompted'), isNull);

    await offer(tester);
    expect(question, findsNothing);
  });

  testWidgets('휴대폰이 막으면 어디서 켜는지 알려 준다', (tester) async {
    willAllow = false;
    await offer(tester);
    await choose(tester, '알림 받기');
    expect(find.textContaining('기기 설정에서 알림을 허용해 주세요'), findsOneWidget);
    AppToast.dismiss();
    await tester.pumpAndSettle();
  });

  for (final (name, prepare) in [
    ('이미 허용했으면', () async => isAllowed = true),
    (
      '타이머에서 이미 물었으면',
      () => settings.put('notification_permission_prompted', true)
    ),
    ('모임 알림을 껐으면', () => settings.put(groupNoticesEnabledKey, false)),
  ]) {
    testWidgets('$name 묻지 않는다', (tester) async {
      await prepare();
      await offer(tester);
      expect(question, findsNothing);
    });
  }
}
