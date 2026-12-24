import 'dart:io';

/// 커버리지 리포트를 읽어 지정한 디렉토리의 커버리지가 임계값을 넘는지 검사합니다.
/// `dart run scripts/check_coverage.dart <dir1> <dir2> ... <threshold_percent>`
void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln(
        'Usage: dart run scripts/check_coverage.dart <dir>... <threshold>');
    exit(1);
  }

  final threshold = int.parse(args.last);
  final dirs = args.sublist(0, args.length - 1);
  final lcovFile = File('coverage/lcov.info');

  if (!lcovFile.existsSync()) {
    stderr.writeln(
        '❌ coverage/lcov.info not found. Run flutter test --coverage first.');
    exit(1);
  }

  final content = lcovFile.readAsStringSync();
  var totalLines = 0;
  var hitLines = 0;

  final records = content.split('end_of_record');
  for (final record in records) {
    final sourceLine = RegExp(r'SF:(.+)').firstMatch(record);
    if (sourceLine == null) continue;
    final path = sourceLine.group(1)!;

    final shouldInclude = dirs.any((d) => path.startsWith(d));
    if (!shouldInclude) continue;

    for (final match in RegExp(r'LF:(\d+)').allMatches(record)) {
      totalLines += int.parse(match.group(1)!);
    }
    for (final match in RegExp(r'LH:(\d+)').allMatches(record)) {
      hitLines += int.parse(match.group(1)!);
    }
  }

  if (totalLines == 0) {
    stderr.writeln('⚠️ No lines found in ${dirs.join(', ')}');
    exit(1);
  }

  final percent = (hitLines / totalLines * 100).round();
  stdout.writeln(
      '📊 Coverage for ${dirs.join(', ')}: $hitLines / $totalLines = $percent% (threshold: $threshold%)');

  if (percent < threshold) {
    stderr.writeln('❌ Coverage $percent% is below threshold $threshold%');
    exit(1);
  }

  stdout.writeln('✅ Coverage check passed');
}
