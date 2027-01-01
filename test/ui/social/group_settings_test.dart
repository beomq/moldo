import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/data/service/supabase_social_service.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';

import '../../support/localized_widget.dart';
import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  final dialog = find.byType(Dialog);
  final fields = find.descendant(
    of: dialog,
    matching: find.byType(TextFormField),
  );
  final saving = find.widgetWithText(SegaButton, '저장 중');

  Future<_Backend> openSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(AppToast.dismiss);
    final backend = _Backend();
    await tester.pumpKorean(MaterialApp(
      home: GroupDetailBoardScreen(
        groupId: 'study',
        socialService: SupabaseSocialService(backend: backend),
        myUid: 'me',
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('메뉴'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('모임 설정'));
    await tester.pumpAndSettle();
    return backend;
  }

  /// 이름과 소개, 요일을 고치고 저장을 누른다.
  Future<void> changeAndSave(WidgetTester tester) async {
    await tester.enterText(fields.first, '새 이름');
    await tester.enterText(fields.at(1), '새 소개');
    final monday = find.descendant(of: dialog, matching: find.text('월'));
    await tester.ensureVisible(monday);
    await tester.tap(monday);
    await tester.pump();
    await tester.tap(find.text('변경 적용'));
    await tester.pump();
  }

  void expectKept(WidgetTester tester) {
    expect(dialog, findsOneWidget);
    expect(find.widgetWithText(TextFormField, '새 이름'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '새 소개'), findsOneWidget);
  }

  testWidgets('저장에 실패하면 창과 고친 내용이 남아 그대로 다시 저장한다', (tester) async {
    final backend = await openSettings(tester);
    await changeAndSave(tester);
    expectKept(tester);
    expect(saving, findsOneWidget);

    backend.reply.completeError(StateError('offline'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('네트워크 연결을 확인해 주세요.'), findsOneWidget);
    expectKept(tester);

    backend.reply = Completer<void>();
    await tester.tap(find.text('변경 적용'));
    await tester.pump();
    expect(backend.updates, hasLength(2));
    expect(backend.updates.last, backend.updates.first);
    expect(backend.updates.last, containsPair('groupName', '새 이름'));
    expect(backend.updates.last, containsPair('description', '새 소개'));
    expect(backend.updates.last, containsPair('meetDays', [1]));
    expect(dialog, findsOneWidget);

    backend.reply.complete();
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.text('모임 설정 및 규칙이 변경됐어요.'), findsOneWidget);
  });

  testWidgets('저장하는 동안에는 다시 보내거나 창을 닫지 못한다', (tester) async {
    final backend = await openSettings(tester);
    await tester.enterText(fields.first, '새 이름');
    await tester.enterText(fields.at(1), '새 소개');
    final press = tester
        .widget<SegaButton>(find.widgetWithText(SegaButton, '변경 적용'))
        .onPressed!;
    // 다시 그려지기 전에 두 번 눌린 경우다.
    press();
    press();
    await tester.pump();
    await tester.tap(saving);
    await tester.tap(find.widgetWithText(SegaButton, '취소'));
    await tester.tapAt(const Offset(4, 4));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));

    expect(backend.updates, hasLength(1));
    expect(find.descendant(of: dialog, matching: find.byIcon(Icons.close)),
        findsNothing);
    expectKept(tester);

    backend.reply.complete();
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.text('공부 모임'), findsOneWidget);
  });

  testWidgets('답이 없으면 창이 풀리고 고친 내용이 남는다', (tester) async {
    await openSettings(tester);
    await changeAndSave(tester);
    await tester.pump(const Duration(seconds: 9));
    expect(saving, findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('네트워크 연결을 확인해 주세요.'), findsOneWidget);
    expect(saving, findsNothing);
    expectKept(tester);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
  });

  testWidgets('이름을 비우면 보내지 않고 창에서 알려 준다', (tester) async {
    final backend = await openSettings(tester);
    await tester.enterText(fields.first, '  ');
    // 키보드가 올라온 작은 화면처럼, 아래로 내리면 이름 칸이 보이지 않는다.
    tester.view.physicalSize = const Size(390, 560);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(195, 300), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(fields.first.hitTestable(), findsNothing);
    final reason = find.text('모임 이름을 입력해 주세요.').hitTestable();

    await tester.tap(find.text('변경 적용'));
    await tester.pumpAndSettle();
    expect(reason, findsOneWidget);
    // 이름 칸의 위쪽 선에 걸친 이름표도 잘리지 않아야 한다.
    final body = find.descendant(
      of: dialog,
      matching: find.byType(SingleChildScrollView),
    );
    final label = find.descendant(
      of: fields.first,
      matching: find.text('모임 이름'),
    );
    for (var i = 0; i < label.evaluate().length; i++) {
      expect(
        tester.getRect(label.at(i)).top,
        greaterThanOrEqualTo(tester.getRect(body.first).top),
      );
    }
    expect(backend.updates, isEmpty);

    await tester.enterText(fields.first, '새 이름');
    await tester.pump();
    expect(find.text('모임 이름을 입력해 주세요.'), findsNothing);
    await tester.tap(find.text('변경 적용'));
    await tester.pump();
    expect(backend.updates, hasLength(1));
    backend.reply.complete();
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
  });
}

class _Backend implements SocialBackend {
  @override
  Future<void> sendPush() async {}

  final updates = <Map<String, dynamic>>[];
  Completer<void> reply = Completer<void>();

  @override
  String get currentUid => 'me';

  @override
  Future<dynamic> rpc(String function, Map<String, dynamic> params) async {
    if (function == 'update_group_settings') {
      updates.add(Map<String, dynamic>.from(params['p_updates'] as Map));
      return reply.future;
    }
    return {
      'groupId': 'study',
      'groupName': '공부 모임',
      'description': '함께 공부해요',
      'category': '공부',
      'creatorUid': 'me',
      'members': ['me'],
      'createdAt': DateTime(2026, 9, 12).toIso8601String(),
      'targetStudySeconds': 3600,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMates(List<String> uids) async => [];

  @override
  Unsubscribe watchGroup(String groupId, void Function() onChange) =>
      () async {};

  @override
  Unsubscribe watchMates(List<String> uids, void Function() onChange) =>
      () async {};
}
