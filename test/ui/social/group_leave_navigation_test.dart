import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';
import 'package:moldo/ui/widget/app_toast.dart';

import '../../support/localized_widget.dart';
import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('모임에서 게임을 열면 그 모임의 랭킹에 올릴 수 있게 모임을 넘긴다', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await Hive.openBox<dynamic>('settings_$currentUserUid',
        bytes: Uint8List(0));
    final group = MoldoGroup(
      groupId: 'group-1',
      groupName: '테스트 모임',
      description: '',
      category: '기타',
      isApprovalRequired: false,
      inviteCode: 'ABC123',
      creatorUid: 'owner',
      members: const ['owner', 'me'],
      waitingMembers: const [],
      guestbook: const [],
      createdAt: DateTime(2026, 9, 12),
    );

    await tester.pumpKorean(MaterialApp(
      home: GroupDetailBoardScreen(
        groupId: group.groupId,
        socialService: _NamedGroupService(group),
        myUid: 'me',
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('몬스터'));
    await tester.pumpAndSettle();
    final play = find.byIcon(Icons.sports_esports_rounded);
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pumpAndSettle();

    expect(
      tester.widget<GameZoneScreen>(find.byType(GameZoneScreen)).groupId,
      'group-1',
    );
  });

  testWidgets('닉네임을 못 읽어도 승인, 거절, 내보내기는 남는다', (tester) async {
    final group = MoldoGroup(
      groupId: 'group-1',
      groupName: '테스트 모임',
      description: '',
      category: '기타',
      isApprovalRequired: true,
      inviteCode: 'ABC123',
      creatorUid: 'me',
      members: const ['me', 'friend'],
      waitingMembers: const ['applicant'],
      guestbook: const [],
      createdAt: DateTime(2026, 9, 12),
    );

    await tester.pumpKorean(MaterialApp(
      home: GroupDetailBoardScreen(
        groupId: group.groupId,
        socialService: _NamelessGroupService(group),
        myUid: 'me',
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('승인 1'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    Finder inDialog(Finder matching) =>
        find.descendant(of: dialog, matching: matching);

    expect(inDialog(find.text('승인')), findsOneWidget);
    expect(inDialog(find.text('거절')), findsOneWidget);
    await tester.tap(find.textContaining('참여 멤버'));
    await tester.pumpAndSettle();
    expect(inDialog(find.byType(IconButton)), findsAtLeastNWidgets(1));
    expect(inDialog(find.text('팀원 메이트')), findsOneWidget);
  });

  testWidgets('관리 창에서 신청자와 멤버의 닉네임을 본다', (tester) async {
    final group = MoldoGroup(
      groupId: 'group-1',
      groupName: '테스트 모임',
      description: '',
      category: '기타',
      isApprovalRequired: true,
      inviteCode: 'ABC123',
      creatorUid: 'me',
      members: const ['me', 'friend'],
      waitingMembers: const ['applicant'],
      guestbook: const [],
      createdAt: DateTime(2026, 9, 12),
    );

    await tester.pumpKorean(MaterialApp(
      home: GroupDetailBoardScreen(
        groupId: group.groupId,
        socialService: _NamedGroupService(group),
        myUid: 'me',
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('승인 1'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    expect(
      find.descendant(of: dialog, matching: find.text('신청한 사람')),
      findsOneWidget,
    );

    await tester.tap(find.textContaining('참여 멤버'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: dialog, matching: find.text('함께하는 사람')),
      findsOneWidget,
    );
  });

  group('모임 요약의 고정 집중 시간대', () {
    Future<void> openGroup(
      WidgetTester tester, {
      required List<int> meetDays,
      required List<String> focusSchedules,
    }) async {
      final group = MoldoGroup(
        groupId: 'group-1',
        groupName: '테스트 모임',
        description: '함께 집중해요',
        category: '기타',
        isApprovalRequired: false,
        inviteCode: 'ABC123',
        creatorUid: 'owner',
        members: const ['owner', 'me'],
        waitingMembers: const [],
        guestbook: const [],
        createdAt: DateTime(2026, 9, 12),
        meetDays: meetDays,
        focusSchedules: focusSchedules,
      );
      await tester.pumpKorean(MaterialApp(
        home: GroupDetailBoardScreen(
          groupId: group.groupId,
          socialService: _GroupService(group),
          myUid: 'me',
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('방장이 아닌 멤버도 정한 요일과 시각을 본다', (tester) async {
      await openGroup(tester,
          meetDays: [1, 3, 5], focusSchedules: ['07:00', '21:00']);

      expect(find.text('고정 집중 시간대 월·수·금 07:00, 21:00'), findsOneWidget);
    });

    testWidgets('모이는 날이 아니어도 보인다', (tester) async {
      // 이틀 뒤 요일이라 테스트 중에 자정을 넘겨도 모이는 날이 되지 않는다.
      final otherDay = (DateTime.now().weekday + 1) % 7 + 1;
      await openGroup(tester, meetDays: [otherDay], focusSchedules: ['07:00']);

      expect(find.text('오늘 출석'), findsNothing);
      expect(find.textContaining('고정 집중 시간대'), findsOneWidget);
    });

    testWidgets('요일을 고르지 않은 모임은 매일로 보인다', (tester) async {
      await openGroup(tester, meetDays: [], focusSchedules: ['07:00']);

      expect(find.text('고정 집중 시간대 매일 07:00'), findsOneWidget);
    });

    testWidgets('시간대를 정하지 않은 모임에는 보이지 않는다', (tester) async {
      await openGroup(tester, meetDays: [1, 3, 5], focusSchedules: []);

      expect(find.text('함께 집중해요'), findsOneWidget);
      expect(find.textContaining('고정 집중 시간대'), findsNothing);
    });

    testWidgets('좁은 화면에서도 시각 24개가 잘리지 않고 모두 보인다', (tester) async {
      tester.view.physicalSize = const Size(320, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final times = [
        for (var hour = 0; hour < 24; hour++)
          '${hour.toString().padLeft(2, '0')}:00',
      ];
      await openGroup(tester, meetDays: [1, 3, 5], focusSchedules: times);

      final line = find.text('고정 집중 시간대 월·수·금 ${times.join(', ')}');
      expect(line, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: line, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.getRect(line).right, lessThanOrEqualTo(320));
      expect(tester.takeException(), isNull);
    });
  });

  Future<void> openExit(WidgetTester tester, _GroupService service,
      {String option = '모임 나가기'}) async {
    await tester.pumpKorean(MaterialApp(
      home: Builder(builder: (context) {
        return Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => GroupDetailBoardScreen(
                  groupId: service.group.groupId,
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

    for (final label in ['모임 열기', '메뉴', option]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
  }

  MoldoGroup room({required bool isOwner}) => MoldoGroup(
        groupId: 'group-1',
        groupName: '테스트 모임',
        description: '',
        category: '기타',
        isApprovalRequired: false,
        inviteCode: 'ABC123',
        creatorUid: isOwner ? 'me' : 'owner',
        members: const ['owner', 'me'],
        waitingMembers: const [],
        guestbook: const [],
        createdAt: DateTime(2026, 9, 12),
      );

  for (final delete in [false, true]) {
    final option = delete ? '모임 해체' : '모임 나가기';
    testWidgets('$option 요청이 뒤늦게 실패하면 상세에 남아 이유를 본다', (tester) async {
      final service = _DelayedService(room(isOwner: delete));
      addTearDown(AppToast.dismiss);
      await openExit(tester, service, option: option);
      await tester.tap(find.text(delete ? '해체하기' : '나가기').last);
      await tester.pumpAndSettle();

      service.reply.completeError(const SocialException('network', '연결 끊김'));
      await tester.pumpAndSettle();

      expect(find.textContaining('연결 끊김'), findsOneWidget);
      expect(find.text('메뉴'), findsOneWidget);
    });
  }

  testWidgets('탈퇴 응답 전에 연 다음 화면은 닫지 않는다', (tester) async {
    final service = _DelayedService(room(isOwner: false));
    addTearDown(AppToast.dismiss);
    await openExit(tester, service);
    await tester.tap(find.text('나가기').last);
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('다음 화면')),
    ));
    await tester.pumpAndSettle();

    service.reply.complete();
    await tester.pumpAndSettle();
    expect(find.text('다음 화면'), findsOneWidget);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.text('모임 열기'), findsOneWidget);
  });

  for (final isOwner in [false, true]) {
    testWidgets('탈퇴 후 목록 유지 (방장: $isOwner)', (tester) async {
      final service = _GroupService(room(isOwner: isOwner));
      await openExit(tester, service);
      if (isOwner) {
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('다른 멤버').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('위임 후 나가기'));
      } else {
        await tester.tap(find.text('나가기').last);
      }
      await tester.pumpAndSettle();

      expect(service.left, isTrue);
      expect(find.text('모임 열기'), findsOneWidget);
      AppToast.dismiss();
    });
  }
}

class _DelayedService extends _GroupService {
  _DelayedService(super.group);

  final reply = Completer<void>();

  @override
  Future<void> leaveGroup(String groupId, String uid) => reply.future;

  @override
  Future<void> deleteGroup(String groupId) => reply.future;
}

class _NamelessGroupService extends _GroupService {
  _NamelessGroupService(super.group);

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
          List<String> memberUids) =>
      Stream<List<MateStatus>>.error(const SocialException('network', '끊김'));
}

class _NamedGroupService extends _GroupService {
  _NamedGroupService(super.group);

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
          List<String> memberUids) =>
      Stream<List<MateStatus>>.value([
        for (final entry in const {
          'applicant': '신청한 사람',
          'friend': '함께하는 사람',
        }.entries)
          if (memberUids.contains(entry.key))
            MateStatus.fromMap({'uid': entry.key, 'nickname': entry.value}),
      ]);
}

class _GroupService implements SocialService {
  _GroupService(this.group);

  final MoldoGroup group;
  bool left = false;

  @override
  Stream<MoldoGroup> getGroupDetailStream(String groupId) =>
      Stream<MoldoGroup>.value(group);

  @override
  Stream<List<MateStatus>> getGroupMembersStatusStream(
          List<String> memberUids) =>
      Stream<List<MateStatus>>.value([
        MateStatus.fromMap({'uid': 'owner', 'nickname': '다른 멤버'}),
      ]);

  @override
  Future<void> delegateCreator(
      String groupId, String currentUid, String newUid) async {}

  @override
  Future<void> leaveGroup(String groupId, String uid) {
    left = true;
    return Future<void>.value();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
