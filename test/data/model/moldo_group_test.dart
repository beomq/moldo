import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/data/model/moldo_group.dart';

void main() {
  MoldoGroup base() => MoldoGroup(
        groupId: 'g1',
        groupName: '테스트',
        description: '설명',
        category: '공부',
        isApprovalRequired: false,
        inviteCode: 'ABC123',
        creatorUid: 'u1',
        members: ['u1'],
        waitingMembers: [],
        guestbook: [],
        createdAt: DateTime(2026, 5, 30),
      );

  test('meetDays / targetStudySeconds / 자유 meetTime round-trip', () {
    final g = base().copyWith(
      meetDays: [1, 3, 5],
      meetTime: '21:30',
      targetStudySeconds: 0,
      focusSchedules: ['09:00', '14:00'],
    );
    final restored = MoldoGroup.fromMap(g.toMap());
    expect(restored.meetDays, [1, 3, 5]);
    expect(restored.meetTime, '21:30');
    expect(restored.targetStudySeconds, 0);
    expect(restored.focusSchedules, ['09:00', '14:00']);
  });

  test('meetDays 누락 시 빈 리스트로 복원 (하위호환)', () {
    final map = base().toMap()..remove('meetDays');
    final restored = MoldoGroup.fromMap(map);
    expect(restored.meetDays, isEmpty);
  });

  test('targetStudyMinutes(legacy) → targetStudySeconds 마이그레이션 (하위호환)', () {
    final map = base().toMap()
      ..remove('targetStudySeconds')
      ..['targetStudyMinutes'] = 45;
    final restored = MoldoGroup.fromMap(map);
    expect(restored.targetStudySeconds, 45 * 60);
  });

  test('focusSchedules 누락 시 빈 리스트로 복원 (하위호환)', () {
    final map = base().toMap()..remove('focusSchedules');
    final restored = MoldoGroup.fromMap(map);
    expect(restored.focusSchedules, isEmpty);
  });
}
