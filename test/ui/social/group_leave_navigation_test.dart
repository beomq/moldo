import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/data/model/moldo_group.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';
import 'package:moldo/ui/widget/app_toast.dart';

void main() {
  for (final isOwner in [false, true]) {
    testWidgets('탈퇴 후 목록 유지 (방장: $isOwner)', (tester) async {
      final group = MoldoGroup(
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
      final service = _GroupService(group);

      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) {
          return Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => GroupDetailBoardScreen(
                    groupId: group.groupId,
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
      await tester.tap(find.text('메뉴'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('모임 나가기'));
      await tester.pumpAndSettle();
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
