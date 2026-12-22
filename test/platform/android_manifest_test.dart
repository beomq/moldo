import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const resources = 'android/app/src/main/res';
  final manifest = File('android/app/src/main/AndroidManifest.xml');

  test('매니페스트에 로그인 제공자의 비밀키 항목이 없다', () {
    expect(
      manifest.readAsStringSync().toLowerCase(),
      isNot(contains('clientsecret')),
    );
  });

  test('매니페스트가 참조하는 문자열은 저장소에 있는 파일에 정의돼 있다', () {
    // values/strings.xml은 Git에서 제외된 로컬 파일이라 CI 빌드에는 없다.
    final defined = Directory('$resources/values')
        .listSync()
        .whereType<File>()
        .where((file) => !file.path.endsWith('/strings.xml'))
        .expand((file) => RegExp(r'<string name="([^"]+)"')
            .allMatches(file.readAsStringSync()))
        .map((match) => match.group(1))
        .toSet();
    final referenced = RegExp(r'@string/(\w+)')
        .allMatches(manifest.readAsStringSync())
        .map((match) => match.group(1))
        .toSet();

    expect(referenced.difference(defined), isEmpty);
  });
}
