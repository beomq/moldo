import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/settings/game/distraction_slasher_game.dart';
import 'package:moldo/ui/settings/game_zone_screen.dart';
import 'package:moldo/ui/widget/app_toast.dart';

import '../../support/localized_widget.dart';
import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);
  _leaveWhileSaving();

  testWidgets('모임에서 연 게임의 점수를 게임 랭킹에 올린다', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final uid = currentUserUid;
    await Hive.openBox<dynamic>('settings_$uid', bytes: Uint8List(0));
    final service = _ScoreService();

    await tester.pumpKorean(MaterialApp(
      home: GameZoneScreen(groupId: 'group-1', socialService: service),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('시작').first);
    // 첫 pump가 화면 전환을 시작하고, 다음 pump에서 게임 화면이 그려진다.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    tester
        .widget<DistractionSlasherScreen>(find.byType(DistractionSlasherScreen))
        .onGameComplete(300);
    await tester.pump(const Duration(seconds: 1));

    expect(service.reported, [('group-1', uid, 'slasher', 300)]);

    AppToast.dismiss();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}

void _leaveWhileSaving() {
  testWidgets('점수를 저장하는 동안 화면을 나가도 랭킹에 올린다', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await Hive.openBox<dynamic>('settings_$currentUserUid',
        bytes: Uint8List(0));
    final service = _ScoreService();

    await tester.pumpKorean(MaterialApp(
      home: GameZoneScreen(groupId: 'group-1', socialService: service),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('시작').first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final finish = tester
        .widget<DistractionSlasherScreen>(find.byType(DistractionSlasherScreen))
        .onGameComplete;
    await tester.pumpWidget(const SizedBox());
    finish(900);
    await tester.pump(const Duration(seconds: 1));

    expect(tester.takeException(), isNull);
    expect(service.reported.map((call) => call.$4), [900]);
    await tester.pump(const Duration(seconds: 30));
  });
}

class _ScoreService implements SocialService {
  final reported = <(String, String, String, int)>[];

  @override
  Future<void> reportGameScore(
      String groupId, String uid, String gameId, int score) async {
    reported.add((groupId, uid, gameId, score));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
