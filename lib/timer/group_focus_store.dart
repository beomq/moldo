import 'package:hive_ce/hive_ce.dart';

/// 그날 모임마다 집중한 시간(초).
///
/// 자동 종료와 출석, 모임에 보이는 시간이 모두 이 값을 읽어 서로 어긋나지 않는다.
class GroupFocusStore {
  const GroupFocusStore();

  static const settlementsKey = 'group_focus_settlements_v1';

  static String keyFor(String day) => 'group_focus_seconds_$day';

  Map<String, int> read(Box<dynamic> box, String day) {
    final raw = box.get(keyFor(day));
    if (raw is! Map) return {};
    return raw.map((key, value) => MapEntry('$key', (value as num).toInt()));
  }

  /// 집중한 시간을 이미 더한 정산.
  Set<String> settled(Box<dynamic> box) =>
      Set<String>.from(box.get(settlementsKey) as Iterable? ?? const []);
}

const groupFocusStore = GroupFocusStore();
