import 'dart:math';

import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/data/service/profile_restore.dart';

/// 서버가 기록한 젬 지급(양수) 또는 벌금(음수) 한 건.
class GemGrant {
  const GemGrant({required this.id, required this.amount});

  factory GemGrant.fromMap(Map<dynamic, dynamic> map) => GemGrant(
        id: (map['id'] as num).toInt(),
        amount: (map['amount'] as num).toInt(),
      );

  final int id;
  final int amount;
}

const appliedGemGrantsKey = 'applied_gem_grants_v1';

/// 기기에 더한 것 가운데 그 값이 서버에도 올라간 지급.
const uploadedGemGrantsKey = 'uploaded_gem_grants_v1';

/// 지급 내역을 로컬 잔액에 정확히 한 번 반영하고 바뀐 잔액을 반환한다.
///
/// 반영한 ID를 잔액과 같은 쓰기로 저장하므로, 서버 확인([ack]) 전에 앱이
/// 꺼져도 다음 실행에서 중복 지급되지 않는다. 바뀐 것이 없으면 null.
///
/// 서버 프로필을 읽기 전에는 잔액을 올릴 수 없으므로 지급 내역을 그대로 둔다.
Future<int?> applyGemGrants({
  required Box<dynamic> box,
  required List<GemGrant> grants,
  required Future<void> Function(List<int> ids) ack,
}) async {
  if (grants.isEmpty || isServerProfileUnread(box)) return null;
  final applied = <int>{
    ...(box.get(appliedGemGrantsKey) as Iterable? ?? const []).cast<int>(),
  };
  final before = box.get('moldo_gems', defaultValue: 0) as int;
  var gems = before;
  for (final grant in grants) {
    if (applied.add(grant.id)) gems = max(0, gems + grant.amount);
  }
  await box.putAll({
    'moldo_gems': gems,
    appliedGemGrantsKey:
        applied.skip(max(0, applied.length - 500)).toList(growable: false),
  });
  await ack(grants.map((grant) => grant.id).toList(growable: false));
  return gems == before ? null : gems;
}
