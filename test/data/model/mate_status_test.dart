import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/data/model/mate_status.dart';
import 'package:moldo/garden/avatar_catalog.dart';

void main() {
  MateStatus status({
    List<String>? targetGroupIds,
    Map<String, int>? groupFocusSeconds,
  }) =>
      MateStatus(
        uid: 'me',
        nickname: '돌고래',
        focusSubject: '기본 목표',
        statusMessage: '집중 중',
        category: '기타',
        isFocusing: true,
        startTime: DateTime(2026, 9, 3),
        todayFocusMinutes: 30,
        weeklyGardenData: const [0, 1, 2, 3, 4, 0, 1],
        reactionCount: 0,
        timerState: 'focusing',
        targetDurationMinutes: 25,
        targetGroupIds: targetGroupIds,
        groupFocusSeconds: groupFocusSeconds,
        groupFocusDate: '2026-09-03',
      );

  test('선택한 복수 모임을 직렬화하고 복원한다', () {
    final restored = MateStatus.fromMap(status(
      targetGroupIds: ['a', 'b'],
      groupFocusSeconds: {'a': 1800, 'b': 900},
    ).toMap());

    expect(restored.targetGroupIds, ['a', 'b']);
    expect(restored.groupFocusSeconds, {'a': 1800, 'b': 900});
  });

  test('구버전 문서는 모임 선택 정보가 없는 상태로 복원한다', () {
    final map = status().toMap()..remove('targetGroupIds');

    expect(MateStatus.fromMap(map).targetGroupIds, isNull);
  });

  test('새 문서의 빈 목록은 어떤 모임에도 반영하지 않는 뜻이다', () {
    final restored = MateStatus.fromMap(status(targetGroupIds: []).toMap());

    expect(restored.targetGroupIds, isEmpty);
    expect(restored.targetsGroup('a'), isFalse);
  });

  test('구버전 상태는 모든 모임 활동으로 호환한다', () {
    expect(status().targetsGroup('any-group'), isTrue);
  });

  test('원석 레벨과 장착 ID를 멤버 스트림 문서에 직렬화한다', () {
    final restored = MateStatus.fromMap(
      status().copyWith(
        avatarLevel: 4,
        equippedAvatar: const {
          AvatarDecorationSlot.head: 'head_crown',
          AvatarDecorationSlot.face: 'face_glasses',
        },
      ).toMap(),
    );

    expect(restored.avatarLevel, 4);
    expect(restored.equippedAvatar, {
      AvatarDecorationSlot.head: 'head_crown',
      AvatarDecorationSlot.face: 'face_glasses',
    });
  });

  test('캐릭터 렌더링 단계보다 높은 실제 진행 레벨도 보존한다', () {
    final restored = MateStatus.fromMap(
      status().copyWith(avatarLevel: 12).toMap(),
    );

    expect(restored.avatarLevel, 12);
  });

  test('구버전 또는 잘못된 캐릭터 데이터는 기본 원석으로 안전하게 복원한다', () {
    final map = status().toMap()
      ..remove('avatarLevel')
      ..remove('startTime')
      ..['equippedAvatarItems'] = {
        'head': 'missing_item',
        'wrong': 'head_crown',
      };

    final restored = MateStatus.fromMap(map);

    expect(restored.avatarLevel, 1);
    expect(restored.equippedAvatar, isEmpty);
    expect(restored.startTime.isBefore(DateTime(2000)), isTrue);
  });
}
