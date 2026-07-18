/// 초 단위 Duration을 짧은 한국어 문자열로 변환 (예: 1시간 30분 15초)
String formatDurationShort(int totalSeconds) {
  if (totalSeconds <= 0) return '0분';
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  final parts = <String>[];
  if (h > 0) parts.add('${h}시간');
  if (m > 0) parts.add('${m}분');
  if (s > 0) parts.add('${s}초');
  return parts.isEmpty ? '0분' : parts.join(' ');
}
