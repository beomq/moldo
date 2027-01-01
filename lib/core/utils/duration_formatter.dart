/// 초 단위 시간을 주어진 단위로 짧게 표시한다.
String formatDurationShort(
  int totalSeconds, {
  String hour = '시간',
  String minute = '분',
  String second = '초',
}) {
  if (totalSeconds <= 0) return '0$minute';
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  final parts = <String>[];
  if (h > 0) parts.add('$h$hour');
  if (m > 0) parts.add('$m$minute');
  if (s > 0) parts.add('$s$second');
  return parts.isEmpty ? '0$minute' : parts.join(' ');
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
