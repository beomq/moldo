import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/meet_start_reminder.dart';
import 'package:moldo/core/morning_reminder.dart';
import 'package:moldo/data/model/moldo_group.dart';

// 2027-01-01은 금요일이다.
final _friday = DateTime(2027, 1, 1, 12);

MoldoGroup _group({
  String id = 'g',
  String meetTime = '21:00',
  List<int> meetDays = const [],
  List<String> checkedIn = const [],
  List<String> excused = const [],
}) =>
    MoldoGroup(
      groupId: id,
      groupName: '모임 $id',
      description: '',
      category: '개발',
      isApprovalRequired: false,
      inviteCode: '',
      creatorUid: 'boss',
      members: const ['boss', 'me'],
      waitingMembers: const [],
      guestbook: const [],
      createdAt: _friday,
      meetTime: meetTime,
      meetDays: meetDays,
      checkedInMembers: checkedIn,
      excusedMembers: excused,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<DateTime> starts(List<MoldoGroup> groups, {DateTime? now}) => [
        for (final start
            in upcomingMeetStarts(groups, now: now ?? _friday, uid: 'me'))
          start.at,
      ];

  test('약속한 요일의 시각을 앞으로 7일까지만 고른다', () {
    expect(starts([_group()]), [
      for (var day = 1; day <= 7; day++) DateTime(2027, 1, day, 21),
    ]);
    expect(
        starts([
          _group(meetDays: const [1, 5])
        ]),
        [DateTime(2027, 1, 1, 21), DateTime(2027, 1, 4, 21)]);
    // 오늘 시각이 이미 지났으면 다음 주 같은 요일의 것을 고른다.
    expect(
        starts([
          _group(meetTime: '09:00', meetDays: const [5])
        ]),
        [DateTime(2027, 1, 8, 9)]);
  });

  test('시각을 정하지 않은 모임과 오늘 이미 출석했거나 쉬는 날은 뺀다', () {
    expect(starts([_group(meetTime: 'none')]), isEmpty);
    for (final group in [
      _group(checkedIn: const ['me']),
      _group(excused: const ['me']),
    ]) {
      expect(starts([group]).first, DateTime(2027, 1, 2, 21));
    }
    expect(
        starts([
          _group(checkedIn: const ['boss'])
        ]).first,
        DateTime(2027, 1, 1, 21));
  });

  test('모임이 많으면 이른 것부터 40개만 고른다', () {
    final picked = starts([
      for (var i = 0; i < 10; i++) _group(id: '$i', meetTime: '1$i:30'),
    ]);
    expect(picked, hasLength(40));
    expect(picked, [...picked]..sort());
    expect(picked.last.isBefore(DateTime(2027, 1, 6)), isTrue);
  });

  group('예약', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    late Map<int, Map<Object?, Object?>> pending;
    late bool isAllowed;
    late Box<dynamic> settings;

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      pending = {500: {}};
      isAllowed = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'areNotificationsEnabled':
            return isAllowed;
          case 'zonedSchedule':
            final arguments = call.arguments as Map<Object?, Object?>;
            pending[arguments['id']! as int] = arguments;
            return null;
          case 'pendingNotificationRequests':
            return [
              for (final id in pending.keys) {'id': id},
            ];
          case 'cancel':
            pending.remove((call.arguments as Map)['id']);
            return null;
        }
        return true;
      });
      settings = await Hive.openBox<dynamic>('settings_$currentUserUid',
          bytes: Uint8List(0));
      await updateReminder(MeetStartReminder.clear);
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      await Hive.close();
    });

    Future<void> update(List<MoldoGroup> groups) =>
        MeetStartReminder.update(currentUserUid, groups);
    Iterable<Object?> payloads() => pending.values
        .map((request) => request['payload'])
        .where((payload) => payload != null);

    test('약속이 바뀌거나 모임을 나가면 옛 예약을 남기지 않는다', () async {
      await update([_group(id: 'a'), _group(id: 'b')]);
      expect(payloads(), hasLength(14));
      final notice = GroupNotice.fromPayload(payloads().first! as String)!;
      expect(notice.kind, GroupNoticeKind.meetStart);

      await update([
        _group(id: 'a', meetDays: const [1])
      ]);
      expect(payloads(), hasLength(1));
      await update(const []);
      expect(pending.keys, [500], reason: '아침 알림은 건드리지 않는다');
    });

    test('끄거나 휴대폰이 막으면 지우고, 다시 켜면 마지막 모임으로 예약한다', () async {
      await update([_group()]);
      final key = GroupNoticeKind.meetStart.settingKey;
      for (final (off, on) in [
        (() => settings.put(key, false), () => settings.put(key, true)),
        (() async => isAllowed = false, () async => isAllowed = true),
      ]) {
        await off();
        await MeetStartReminder.replan();
        expect(payloads(), isEmpty);
        await on();
        await MeetStartReminder.replan();
        expect(payloads(), hasLength(7));
      }
    });

    test('모임을 아직 읽지 못했으면 지난번 예약을 그대로 둔다', () async {
      pending[1000] = {'payload': 'kept'};
      await MeetStartReminder.replan();
      expect(payloads(), ['kept']);
    });

    test('로그아웃하면 예약을 모두 지운다', () async {
      await update([_group()]);
      await cancelRemindersOnSignOut();
      expect(pending, isEmpty);
    });
  });
}
