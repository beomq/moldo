/// 초 단위 Duration을 짧은 한국어 문자열로 변환 (예: 1시간 30분 15초)
String formatDurationShort(int totalSeconds) {
  if (totalSeconds <= 0) return '0분';
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  final parts = <String>[];
  if (h > 0) parts.add('$h시간');
  if (m > 0) parts.add('$m분');
  if (s > 0) parts.add('$s초');
  return parts.isEmpty ? '0분' : parts.join(' ');
}

/// 공부 기록에 담긴 시:분:초와 최대 여섯 자리의 소수 초를 읽는다.
Duration? tryParseStudyDuration(String value) {
  final parts = value.split(':');
  if (parts.length != 3) return null;
  final secondsParts = parts[2].split('.');
  if (secondsParts.length > 2 ||
      parts[1].length != 2 ||
      secondsParts.first.length != 2) {
    return null;
  }
  final hours = int.tryParse(parts[0]);
  final minutes = int.tryParse(parts[1]);
  final seconds = int.tryParse(secondsParts.first);
  final rawFraction = secondsParts.length == 2 ? secondsParts.last : '';
  if (hours == null ||
      minutes == null ||
      seconds == null ||
      hours < 0 ||
      minutes > 59 ||
      seconds > 59 ||
      rawFraction.length > 6 ||
      (rawFraction.isNotEmpty && int.tryParse(rawFraction) == null)) {
    return null;
  }
  final fraction = rawFraction.padRight(6, '0');
  return Duration(
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    microseconds: fraction.isEmpty ? 0 : int.parse(fraction),
  );
}
