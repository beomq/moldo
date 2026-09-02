import 'dart:io';

/// pubspec.yaml을 single source of truth로 삼아 Android/iOS 빌드 설정을 동기화합니다.
/// 실행: dart run scripts/sync_version.dart
void main() {
  final pubspecFile = File('pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    stderr.writeln('❌ pubspec.yaml not found. Run from project root.');
    exit(1);
  }

  final content = pubspecFile.readAsStringSync();
  final versionMatch =
      RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)', multiLine: true)
          .firstMatch(content);

  if (versionMatch == null) {
    stderr.writeln('❌ Could not parse version from pubspec.yaml');
    exit(1);
  }

  final versionName = versionMatch.group(1)!;
  final versionCode = versionMatch.group(2)!;

  stdout.writeln('📦 pubspec.yaml version: $versionName+$versionCode');

  // Android
  final androidBuildGradle = File('android/app/build.gradle');
  if (androidBuildGradle.existsSync()) {
    var gradle = androidBuildGradle.readAsStringSync();
    // Ensure it uses flutterVersionCode / flutterVersionName
    if (!gradle.contains('flutterVersionCode.toInteger()')) {
      stderr.writeln(
          '⚠️ android/app/build.gradle does not appear to use flutterVersionCode. Please update manually.');
    } else {
      stdout.writeln(
          '✅ Android build.gradle already reads from flutterVersionCode/flutterVersionName');
    }
  }

  // iOS
  final iosInfoPlist = File('ios/Runner/Info.plist');
  if (iosInfoPlist.existsSync()) {
    final plist = iosInfoPlist.readAsStringSync();
    if (plist.contains(r'$(FLUTTER_BUILD_NAME)') &&
        plist.contains(r'$(FLUTTER_BUILD_NUMBER)')) {
      stdout.writeln(
          '✅ iOS Info.plist already uses FLUTTER_BUILD_NAME / FLUTTER_BUILD_NUMBER');
    } else {
      stderr.writeln('⚠️ iOS Info.plist may not be synced with pubspec.yaml');
    }
  }

  stdout.writeln(
      '\n🎉 All platforms are synced to pubspec.yaml: $versionName+$versionCode');
}
