import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/notification_manager.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/social/group_notice_host.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';

import '../../support/localized_widget.dart';

void main() {
  var opened = 0;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => call.method == 'initialize' ? true : null,
    );
    await NotificationManager().init();
    await SocialServiceFactory.create().createGroup(MoldoGroup(
      groupId: 'mine',
      groupName: '아침 코딩',
      description: '',
      category: '개발',
      isApprovalRequired: true,
      inviteCode: 'ABC123',
      creatorUid: currentUserUid,
      members: [currentUserUid],
      waitingMembers: const ['mock_user_3'],
      guestbook: const [],
      createdAt: DateTime(2027),
    ));
  });

  setUp(() async {
    opened = 0;
    tappedGroupNotice.value = null;
    await Hive.openBox<dynamic>('settings_$currentUserUid',
        bytes: Uint8List(0));
  });

  tearDown(() => Hive.close());

  Future<void> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpKorean(MaterialApp(
      home: GroupNoticeHost(
        onOpen: () => opened++,
        child: const Scaffold(body: Text('모임 목록')),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final rooms = find.byType(GroupDetailBoardScreen, skipOffstage: false);

  testWidgets('꺼진 앱을 연 신청 알림은 그 모임의 신청 목록까지 연다', (tester) async {
    tappedGroupNotice.value =
        const GroupNotice(GroupNoticeKind.joinRequest, 'mine');
    await show(tester);

    expect(tester.widget<GroupDetailBoardScreen>(rooms).groupId, 'mine');
    expect(find.text('거절'), findsOneWidget);
    expect(opened, 1);
    expect(tappedGroupNotice.value, isNull);
  });

  testWidgets('켜진 앱에서 누르면 모임방을 열고, 같은 모임방은 겹쳐 열지 않는다', (tester) async {
    await show(tester);
    expect(rooms, findsNothing);
    for (var i = 0; i < 2; i++) {
      tappedGroupNotice.value =
          const GroupNotice(GroupNoticeKind.meetStart, 'mine');
      await tester.pumpAndSettle();
      expect(rooms, findsOneWidget);
    }
    expect(find.text('거절'), findsNothing);

    tappedGroupNotice.value =
        const GroupNotice(GroupNoticeKind.joinRequest, 'mine');
    await tester.pumpAndSettle();
    expect(rooms, findsOneWidget);
    expect(find.text('거절'), findsOneWidget);

    for (var i = 0; i < 2; i++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(find.text('모임 목록'), findsOneWidget);
  });
}
