import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/data/service/social_service.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';

import '../../support/localized_widget.dart';

void main() {
  tearDown(() => Hive.close());

  for (final level in [1, 2]) {
    final title = level == 1 ? '가입 제한 안내' : '비공개 모임 가입 신청';
    testWidgets('모임 가입을 연달아 눌러도 $title 창은 하나만 열린다', (tester) async {
      final box = await Hive.openBox<dynamic>('settings_$currentUserUid',
          bytes: Uint8List(0));
      await box.put('garden_level', level);
      await tester.runAsync(() async => SocialServiceFactory.create());
      await tester.pumpKorean(const MaterialApp(home: SocialFeedScreen()));
      await tester.pumpAndSettle();
      // 공부 모임은 2레벨부터 가입을 신청할 수 있다.
      await tester.tap(find.text('공부').first);
      await tester.pumpAndSettle();
      final join = find.text('모임 가입');
      // 설정을 읽는 동안 같은 프레임에 두 번 누른다.
      final position = tester.getCenter(join);
      for (final pointer in [10, 11]) {
        tester.binding.handlePointerEvent(
            PointerDownEvent(pointer: pointer, position: position));
        tester.binding.handlePointerEvent(
            PointerUpEvent(pointer: pointer, position: position));
      }
      await tester.pumpAndSettle();
      expect(find.text(title, skipOffstage: false), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
      await tester.tap(join);
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
    });
  }
}
