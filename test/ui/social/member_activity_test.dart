import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';

import '../../support/localized_widget.dart';
import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  /// 25분 집중의 예정된 끝에서 [sinceEnd]만큼 지난 친구가 있는 모임을 연다.
  Future<void> openGroup(
    WidgetTester tester, {
    Duration sinceEnd = Duration.zero,
    Map<String, Object?> change = const {},
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final start = DateTime.now().subtract(
      const Duration(minutes: 25) + sinceEnd,
    );
    final mate = MateStatus.fromMap({
      'uid': 'friend',
      'nickname': '친구',
      'focusSubject': '수학',
      'statusMessage': '1시간 목표로 집중 중',
      'isFocusing': true,
      'timerState': 'focusing',
      'targetDurationMinutes': 25,
      'startTime': start.toIso8601String(),
      'currentSessionStartTime': start.toIso8601String(),
      'targetGroupIds': ['study'],
      ...change,
    });
    await tester.pumpKorean(MaterialApp(
      home: GroupDetailBoardScreen(
        groupId: 'study',
        socialService: _Service(mate),
        myUid: 'me',
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> closeProfile(WidgetTester tester) async {
    await tester.ensureVisible(find.text('확인'));
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
  }

  Future<void> openRanking(WidgetTester tester) async {
    await tester.ensureVisible(find.text('몰두 랭킹'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('몰두 랭킹'));
    await tester.pumpAndSettle();
  }

  testWidgets('예정보다 조금 늦은 친구는 모든 곳에서 집중 중으로 보인다', (tester) async {
    await openGroup(tester, sinceEnd: const Duration(hours: 2, minutes: 59));
    expect(find.text('수학'), findsOneWidget);
    expect(find.textContaining('+179:'), findsOneWidget);

    await tester.tap(find.text('친구'));
    await tester.pumpAndSettle();
    expect(find.text('수학'), findsNWidgets(2));
    expect(find.textContaining('1시간 목표로 집중 중'), findsOneWidget);
    await closeProfile(tester);

    await openRanking(tester);
    expect(find.text('수학'), findsOneWidget);
  });

  for (final (name, sinceEnd) in const [
    ('세 시간', Duration(hours: 3)),
    ('이틀', Duration(days: 2)),
  ]) {
    testWidgets('예정된 끝에서 $name이 지난 친구는 모든 곳에서 대기 중으로 보인다', (tester) async {
      await openGroup(tester, sinceEnd: sinceEnd);
      expect(find.text('대기 중 💤'), findsOneWidget);
      expect(find.textContaining('초과'), findsNothing);
      expect(find.textContaining('달성'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.text('친구'));
      await tester.pumpAndSettle();
      expect(find.text('열심히 준비 중..'), findsOneWidget);
      expect(find.textContaining('집중 중'), findsNothing);
      await closeProfile(tester);

      await openRanking(tester);
      expect(find.text('대기 중'), findsOneWidget);
      expect(find.text('수학'), findsNothing);
    });
  }

  testWidgets('멈춘 친구는 시계 없이 일시정지로 보인다', (tester) async {
    final paused = {
      'focusSubject': '',
      'statusMessage': '일시정지',
      'isFocusing': false,
      'timerState': 'paused',
      'targetDurationMinutes': 0,
      'currentSessionStartTime': null,
    };
    await openGroup(tester, change: paused);
    expect(find.text('일시정지'), findsOneWidget);
    expect(find.textContaining('남음'), findsNothing);
    expect(find.textContaining('초과'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await openGroup(tester, change: {
      ...paused,
      'targetGroupIds': ['other'],
    });
    expect(find.text('다른 활동 중'), findsOneWidget);
  });
}

class _Service implements SocialService {
  _Service(this.mate);

  final MateStatus mate;

  @override
  Stream<MoldoGroup> getGroupDetailStream(String groupId) =>
      Stream.value(MoldoGroup.fromMap({
        'groupId': groupId,
        'groupName': '공부 모임',
        'category': '공부',
        'creatorUid': 'friend',
        'members': ['friend', 'me'],
        'createdAt': DateTime(2026, 9, 12).toIso8601String(),
        'targetStudySeconds': 3600,
      }));

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
          List<String> memberUids) =>
      Stream.value([mate]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
