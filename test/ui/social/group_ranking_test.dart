import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';

import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> openRanking(WidgetTester tester, String tab) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _RankingService();
    await tester.pumpWidget(MaterialApp(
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
  Stream<List<MateStatus>> getGroupMembersStatusStream(List<String> memberUids) {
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
