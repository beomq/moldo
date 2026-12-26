import 'dart:async';
import 'dart:typed_data';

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

    await tester.pumpWidget(MaterialApp(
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

    await tester.pumpWidget(MaterialApp(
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

    await tester.pumpWidget(MaterialApp(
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

  Future<void> openExit(WidgetTester tester, _GroupService service,
      {String option = '모임 나가기'}) async {
    await tester.pumpWidget(MaterialApp(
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
