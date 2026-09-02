import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const projectPath = 'ios/Runner.xcodeproj/project.pbxproj';

  test('release project has Runner and TimerWidget capabilities', () async {
    final result = await _verifyProject(projectPath);

    expect(result.exitCode, 0, reason: _resultDetails(result));
    expect(result.stdout, contains('"ok":true'));
  });

  test('validator rejects malformed capability projects', () async {
    final fixture = await _copyIosFixture();
    addTearDown(() => fixture.delete(recursive: true));

    final project = File(
      '${fixture.path}/ios/Runner.xcodeproj/project.pbxproj',
    );
    final runnerEntitlements = File(
      '${fixture.path}/ios/Runner/Runner.entitlements',
    );

    final originalProject = project.readAsStringSync();
    final originalEntitlements = runnerEntitlements.readAsStringSync();

    runnerEntitlements.writeAsStringSync(
      originalEntitlements.replaceFirst(
        '<string>group.com.beomseok.moldo.shared</string>',
        '',
      ),
    );
    var result = await _verifyProject(project.path);
    expect(result.exitCode, isNot(0), reason: _resultDetails(result));
    expect(result.stderr, contains('runner_app_group'));

    runnerEntitlements.writeAsStringSync(originalEntitlements);
    project.writeAsStringSync(
      originalProject.replaceFirst(
          'TimerWidget.appex in Embed App Extensions', ''),
    );
    result = await _verifyProject(project.path);
    expect(result.exitCode, isNot(0), reason: _resultDetails(result));
    expect(result.stderr, contains('embedded_widget'));

    project.writeAsStringSync(
      originalProject.replaceAll(
        'com.beomseok.moldo.TimerWidget',
        'com.beomseok.moldo',
      ),
    );
    result = await _verifyProject(project.path);
    expect(result.exitCode, isNot(0), reason: _resultDetails(result));
    expect(result.stderr, contains('distinct_bundle_ids'));
  });
}

Future<ProcessResult> _verifyProject(String projectPath) {
  return Process.run(
    'dart',
    <String>[
      'scripts/ci/verify_ios_capabilities.dart',
      '--project',
      projectPath,
    ],
    workingDirectory: Directory.current.path,
  );
}

Future<Directory> _copyIosFixture() async {
  final fixture = await Directory.systemTemp.createTemp(
    'moldo-ios-capabilities-',
  );
  final paths = <String>[
    'ios/Runner.xcodeproj/project.pbxproj',
    'ios/Runner/Info.plist',
    'ios/Runner/Runner.entitlements',
    'ios/TimerWidget/Info.plist',
    'ios/TimerWidget/TimerWidget.entitlements',
  ];
  for (final path in paths) {
    final destination = File('${fixture.path}/$path');
    destination.parent.createSync(recursive: true);
    File(path).copySync(destination.path);
  }
  return fixture;
}

String _resultDetails(ProcessResult result) {
  return 'exit=${result.exitCode}\nstdout=${result.stdout}\nstderr=${result.stderr}';
}
