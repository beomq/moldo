import 'package:hive_ce/hive_ce.dart';

/// 그날 모임마다 집중한 시간(초).
///
/// 자동 종료와 출석, 모임에 보이는 시간이 모두 이 값을 읽어 서로 어긋나지 않는다.
class GroupFocusStore {
  const GroupFocusStore();

  static String keyFor(String day) => 'group_focus_seconds_$day';

  Map<String, int> read(Box<dynamic> box, String day) {
    final raw = box.get(keyFor(day));
    if (raw is! Map) return {};
    return raw.map((key, value) => MapEntry('$key', (value as num).toInt()));
  }
}

const groupFocusStore = GroupFocusStore();
