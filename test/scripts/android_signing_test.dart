import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _androidEnvironment = <String>[
  'MOLDO_ANDROID_KEYSTORE_B64',
  'MOLDO_ANDROID_KEYSTORE_PASSWORD',
  'MOLDO_ANDROID_KEY_ALIAS',
  'MOLDO_ANDROID_KEY_PASSWORD',
  'MOLDO_ANDROID_CERT_SHA256',
  'MOLDO_ANDROID_APPLICATION_ID',
];

const _gradleEnvironment = <String>[
  'MOLDO_ANDROID_KEYSTORE_PATH',
  'MOLDO_ANDROID_KEYSTORE_PASSWORD',
  'MOLDO_ANDROID_KEY_ALIAS',
  'MOLDO_ANDROID_KEY_PASSWORD',
];

void main() {
  final root = Directory.current.path;
  final materializer = '$root/scripts/ci/materialize_signing.dart';

  test('schema declares the exact Android signing environment', () {
    final schema = jsonDecode(
      File('$root/config/release-signing.schema.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final android = schema['android']! as Map<String, Object?>;

    expect(android['requiredEnvironment'], _androidEnvironment);
  });

  test('materializer fails closed when a required value is missing', () async {
    final temp = Directory.systemTemp.createTempSync('moldo-signing-test.');
    addTearDown(() => temp.deleteSync(recursive: true));
    final environment = _validEnvironment()..remove(_androidEnvironment.first);

    final result = await Process.run(
      'dart',
      <String>[
        materializer,
        'android',
        '--schema',
        '$root/config/release-signing.schema.json',
        '--output',
        '${temp.path}/signing',
      ],
      environment: environment,
    );

    expect(result.exitCode, isNonZero);
    expect(
      result.stderr,
      contains(
        'missing release signing configuration: '
        'MOLDO_ANDROID_KEYSTORE_B64',
      ),
    );
    expect(Directory('${temp.path}/signing').existsSync(), isFalse);
  });

  test('materializer rejects malformed base64 without residual output',
      () async {
    final temp = Directory.systemTemp.createTempSync('moldo-signing-test.');
    addTearDown(() => temp.deleteSync(recursive: true));
    final environment = _validEnvironment()
      ..['MOLDO_ANDROID_KEYSTORE_B64'] = '***not-base64***';

    final result = await Process.run(
      'dart',
      <String>[
        materializer,
        'android',
        '--schema',
        '$root/config/release-signing.schema.json',
        '--output',
        '${temp.path}/signing',
      ],
      environment: environment,
    );

    expect(result.exitCode, isNonZero);
    expect(result.stderr, contains('invalid release signing configuration'));
    expect(result.stderr, isNot(contains('***not-base64***')));
    expect(result.stdout, isNot(contains('***not-base64***')));
    expect(Directory('${temp.path}/signing').existsSync(), isFalse);
  });

  test('materializer writes restrictive files and redacts stdout', () async {
    if (Platform.isWindows) return;
    final temp = Directory.systemTemp.createTempSync('moldo-signing-test.');
    addTearDown(() => temp.deleteSync(recursive: true));
    final output = '${temp.path}/signing';
    final environment = _validEnvironment();

    final result = await Process.run(
      'dart',
      <String>[
        materializer,
        'android',
        '--schema',
        '$root/config/release-signing.schema.json',
        '--output',
        output,
      ],
      environment: environment,
    );

    expect(result.exitCode, 0, reason: '${result.stderr}');
    final payload = jsonDecode(result.stdout as String) as Map<String, Object?>;
    final exported = payload['environment']! as Map<String, Object?>;
    expect(exported['MOLDO_ANDROID_KEYSTORE_PATH'], '$output/upload.jks');
    expect(_mode(output), '700');
    expect(_mode('$output/upload.jks'), '600');
    expect(_mode('$output/ks.pass'), '600');
    expect(_mode('$output/key.pass'), '600');
    for (final value in environment.values) {
      expect(result.stdout, isNot(contains(value)));
    }
  });

  test('Gradle consumes only materialized signing values and gates task graph',
      () {
    final gradle = File('$root/android/app/build.gradle').readAsStringSync();

    expect(gradle, isNot(contains('signingConfig signingConfigs.debug')));
    expect(gradle, contains('missing release signing configuration'));
    for (final name in _gradleEnvironment) {
      expect(gradle, contains(name));
    }
    expect(gradle, isNot(contains('MOLDO_ANDROID_KEYSTORE_B64')));
    expect(gradle, isNot(contains('MOLDO_ANDROID_CERT_SHA256')));
    expect(gradle, isNot(contains('MOLDO_ANDROID_APPLICATION_ID')));
    expect(gradle, contains('gradle.taskGraph.whenReady'));
    expect(gradle, contains('graph.allTasks.any'));
  });

  test('Android workflows materialize, build production, and always clean up',
      () {
    final staging = File(
      '$root/.github/workflows/build-staging.yaml',
    ).readAsStringSync();
    final production = File(
      '$root/.github/workflows/deploy-prod.yaml',
    ).readAsStringSync();

    for (final workflow in <String>[staging, production]) {
      for (final name in _androidEnvironment) {
        expect(workflow, contains(name));
      }
      expect(workflow, contains('materialize_signing.dart android'));
      expect(workflow, contains(r'$RUNNER_TEMP'));
      expect(workflow, contains('MOLDO_ANDROID_KEYSTORE_PATH='));
      expect(workflow, contains('--dart-define=ENV=prod'));
      expect(workflow, contains('--dart-define=SENTRY_DSN='));
      expect(workflow, contains('if: always()'));
    }

    final verification = production.indexOf('verify_android_artifact.dart');
    final upload = production.indexOf('r0adkll/upload-google-play@v1');
    expect(verification, greaterThan(0));
    expect(upload, greaterThan(verification));
  });
}

Map<String, String> _validEnvironment() => <String, String>{
      'MOLDO_ANDROID_KEYSTORE_B64': base64Encode(<int>[1, 2, 3, 4]),
      'MOLDO_ANDROID_KEYSTORE_PASSWORD': 'fixture-store-password',
      'MOLDO_ANDROID_KEY_ALIAS': 'fixture-upload',
      'MOLDO_ANDROID_KEY_PASSWORD': 'fixture-key-password',
      'MOLDO_ANDROID_CERT_SHA256': List<String>.filled(32, 'AA').join(),
      'MOLDO_ANDROID_APPLICATION_ID': 'com.beomseok.moldo',
    };

String _mode(String path) {
  final result = Process.runSync('stat', <String>['-f', '%Lp', path]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return (result.stdout as String).trim();
}
