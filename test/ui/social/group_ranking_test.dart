import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';
import 'package:moldo/ui/widget/sega_button.dart';

import '../../support/localized_widget.dart';
import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> openRanking(WidgetTester tester, String tab) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _RankingService();
    await tester.pumpKorean(MaterialApp(
      home: Builder(builder: (context) {
        return Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => GroupDetailBoardScreen(
                  groupId: 'study',
                  socialService: service,
                  myUid: 'me',
                ),
              ),
            ),
            child: const Text('모임 열기'),
          ),
        );
      }),
    ));
    await tester.tap(find.text('모임 열기'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(tab));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tab));
    await tester.pumpAndSettle();
  }

  testWidgets('게임 랭킹에서 게임 존을 열고 돌아와도 같은 모임과 종목이 남는다', (tester) async {
    await Hive.openBox<dynamic>('settings_$currentUserUid',
        bytes: Uint8List(0));
    addTearDown(() => Hive.close());
    await openRanking(tester, '게임 랭킹');
    await tester.tap(find.text('스트루프'));
    await tester.pumpAndSettle();
    final group = tester.widget<GroupDetailBoardScreen>(
      find.byType(GroupDetailBoardScreen),
    );
    await tester.tap(find.text('게임 존'));
    await tester.pumpAndSettle();
    expect(find.byType(GameZoneScreen), findsOneWidget);
    final zone = tester.widget<GameZoneScreen>(find.byType(GameZoneScreen));
    expect(zone.groupId, 'study');
    expect(zone.socialService, same(group.socialService));
    expect(find.text('시작'), findsWidgets);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byType(GroupDetailBoardScreen), findsOneWidget);
    expect(find.text('게임 존'), findsOneWidget);
    expect(find.textContaining('스트루프 컬러 매처'), findsOneWidget);

    // 같은 버튼 동작이 연달아 들어와도 한 번만 돌아가면 된다.
    final open = tester
        .widgetList<SegaButton>(find.byType(SegaButton))
        .singleWhere((button) => button.label == '게임 존')
        .onPressed!;
    open();
    open();
    await tester.pumpAndSettle();
    expect(find.byType(GameZoneScreen), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('게임 존'), findsOneWidget);
  });

  testWidgets('오늘 25분이 어제 180분보다 먼저 나온다', (tester) async {
    await openRanking(tester, '몰두 랭킹');
    expect(tester.getTopLeft(find.text('오늘 공부')).dy,
        lessThan(tester.getTopLeft(find.text('어제 공부')).dy));
  });

  testWidgets('날짜가 지난 사람은 순위표의 점수와 시간이 모두 0이다', (tester) async {
    await openRanking(tester, '몰두 랭킹');
    expect(find.text('25 P'), findsOneWidget);
    expect(find.text('25분 집중'), findsOneWidget);
    expect(find.text('0 P'), findsOneWidget);
    expect(find.text('0분 집중'), findsOneWidget);
    expect(find.text('180 P'), findsNothing);
    expect(find.text('180분 집중'), findsNothing);
  });
}

class _RankingService implements SocialService {
  @override
  Stream<MoldoGroup> getGroupDetailStream(String groupId) => Stream.value(
        MoldoGroup(
          groupId: groupId,
          groupName: '테스트 모임',
          description: '',
          category: '기타',
          isApprovalRequired: false,
          inviteCode: 'ABC123',
          creatorUid: 'other',
          members: const ['other', 'me'],
          waitingMembers: const [],
          guestbook: const [],
          createdAt: DateTime(2026, 9, 12),
        ),
      );

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
      List<String> memberUids) {
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    return Stream.value([
      MateStatus.fromMap({
        'uid': 'other',
        'nickname': '어제 공부',
        'todayFocusMinutes': 180,
        'groupFocusDate': yesterday.toIso8601String().substring(0, 10),
      }),
      MateStatus.fromMap({
        'uid': 'me',
        'nickname': '오늘 공부',
        'todayFocusMinutes': 25,
        'groupFocusDate': now.toIso8601String().substring(0, 10),
      }),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
