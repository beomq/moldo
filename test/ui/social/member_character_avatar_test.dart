import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/ui/my_page/widget/avatar_preview.dart';
import 'package:moldo/ui/social/widget/mate_profile_dialog.dart';

void main() {
  testWidgets('멤버 상세는 소셜 사진 대신 장착한 원석 캐릭터를 표시한다', (tester) async {
    final mate = MateStatus(
      uid: 'mate',
      nickname: '메이트',
      profileUrl: 'https://example.com/social-photo.png',
      focusSubject: '',
      statusMessage: '',
      category: '기타',
      isFocusing: false,
      startTime: DateTime(2026, 9, 12),
      todayFocusMinutes: 0,
      weeklyGardenData: const [0, 0, 0, 0, 0, 0, 0],
      reactionCount: 0,
      avatarLevel: 3,
      equippedAvatar: const {
        AvatarDecorationSlot.head: 'head_crown',
      },
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: MateProfileDialog(mate: mate)),
    ));

    expect(find.byType(AvatarPreview), findsOneWidget);
    expect(find.byType(CircleAvatar), findsNothing);
    final preview = tester.widget<AvatarPreview>(find.byType(AvatarPreview));
    expect(preview.level, 3);
    expect(preview.equipped[AvatarDecorationSlot.head], 'head_crown');
  });
}
