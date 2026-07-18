import 'dart:convert';
import 'dart:io';

const _androidEnvironment = <String>[
  'MOLDO_ANDROID_KEYSTORE_B64',
  'MOLDO_ANDROID_KEYSTORE_PASSWORD',
  'MOLDO_ANDROID_KEY_ALIAS',
  'MOLDO_ANDROID_KEY_PASSWORD',
  'MOLDO_ANDROID_CERT_SHA256',
  'MOLDO_ANDROID_APPLICATION_ID',
];

void main(List<String> arguments) {
  const iosEnvironment = <String>[
    'MOLDO_IOS_TEAM_ID',
    'MOLDO_IOS_APP_BUNDLE_ID',
    'MOLDO_IOS_WIDGET_BUNDLE_ID',
    'MOLDO_IOS_DISTRIBUTION_P12_B64',
    'MOLDO_IOS_DISTRIBUTION_P12_PASSWORD',
    'MOLDO_IOS_APPSTORE_PROFILE_B64',
    'MOLDO_IOS_DEVELOPMENT_P12_B64',
    'MOLDO_IOS_DEVELOPMENT_P12_PASSWORD',
    'MOLDO_IOS_DEVELOPMENT_PROFILE_B64',
  ];

  void verifyIosSchema(String path) {
    final source = File(path);
    if (FileSystemEntity.typeSync(source.path) != FileSystemEntityType.file) {
      throw const _SigningException(
        'invalid release signing configuration: schema unavailable',
      );
    }
    final schema =
        jsonDecode(source.readAsStringSync()) as Map<String, Object?>;
    final ios = schema['ios'] as Map<String, Object?>?;
    final declared = ios?['requiredEnvironment'];
    if (declared is! List ||
        declared.length != iosEnvironment.length ||
        !_sameStrings(declared, iosEnvironment)) {
      throw const _SigningException(
        'invalid release signing configuration: iOS schema contract',
      );
    }
  }

  Map<String, String> readIosEnvironment() {
    final values = <String, String>{};
    for (final name in iosEnvironment) {
      final value = Platform.environment[name];
      if (value == null || value.isEmpty) {
        throw _SigningException('missing release signing configuration: $name');
      }
      values[name] = value;
    }
    if (!RegExp(r'^[A-Z0-9]{10}$').hasMatch(values['MOLDO_IOS_TEAM_ID']!)) {
      throw const _SigningException(
        'invalid release signing configuration: MOLDO_IOS_TEAM_ID',
      );
    }
    final bundlePattern = RegExp(
      r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$',
    );
    final appBundleId = values['MOLDO_IOS_APP_BUNDLE_ID']!;
    final widgetBundleId = values['MOLDO_IOS_WIDGET_BUNDLE_ID']!;
    if (!bundlePattern.hasMatch(appBundleId)) {
      throw const _SigningException(
        'invalid release signing configuration: MOLDO_IOS_APP_BUNDLE_ID',
      );
    }
    if (!bundlePattern.hasMatch(widgetBundleId) ||
        !widgetBundleId.startsWith('$appBundleId.')) {
      throw const _SigningException(
        'invalid release signing configuration: MOLDO_IOS_WIDGET_BUNDLE_ID',
      );
    }
    return values;
  }

  List<int> decodeSigningBase64(String value, String name) {
    try {
      if (value.trim() != value || value.isEmpty) {
        throw const FormatException();
      }
      return base64Decode(value);
    } on FormatException {
      throw _SigningException('invalid release signing configuration: $name');
    }
  }

  String extractProfileValue(List<int> profileBytes, String key) {
    final text = latin1.decode(profileBytes);
    final match = RegExp(
      '<key>$key</key>\\s*<string>([^<]+)</string>',
    ).firstMatch(text);
    if (match == null) {
      throw _SigningException(
        'invalid release signing configuration: provisioning profile $key',
      );
    }
    return match.group(1)!;
  }

  String randomHexToken(int byteCount) {
    final source = File('/dev/urandom').openSync();
    try {
      final bytes = source.readSync(byteCount);
      return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    } finally {
      source.closeSync();
    }
  }

  void runSecurityTool(List<String> securityArguments) {
    final result = Process.runSync('security', securityArguments);
    if (result.exitCode != 0) {
      throw const _SigningException(
        'invalid release signing configuration: keychain operation failed',
      );
    }
  }

  void writeExportOptions({
    required File file,
    required String method,
    required String teamId,
    required String certificateName,
  }) {
    final contents =
        StringBuffer()
          ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
          ..writeln(
            '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" '
            '"http://www.apple.com/DTDs/PropertyList-1.0.dtd">',
          )
          ..writeln('<plist version="1.0">')
          ..writeln('<dict>')
          ..writeln('\t<key>method</key>')
          ..writeln('\t<string>$method</string>')
          ..writeln('\t<key>teamID</key>')
          ..writeln('\t<string>$teamId</string>')
          ..writeln('\t<key>signingStyle</key>')
          ..writeln('\t<string>automatic</string>')
          ..writeln('\t<key>signingCertificate</key>')
          ..writeln('\t<string>$certificateName</string>')
          ..writeln('\t<key>destination</key>')
          ..writeln('\t<string>export</string>')
          ..writeln('\t<key>stripSwiftSymbols</key>')
          ..writeln('\t<true/>')
          ..writeln('</dict>')
          ..writeln('</plist>');
    _writePrivateText(file, contents.toString());
  }

  try {
    final options = _Options.parse(arguments);
    if (options.platform == 'android') {
      _verifySchema(options.schema);
      final environment = _readAndroidEnvironment();
      final keystore = _decodeKeystore(environment);
      final output = _createPrivateDirectory(options.output);

      try {
        final keystoreFile = File('${output.path}/upload.jks');
        final keystorePasswordFile = File('${output.path}/ks.pass');
        final keyPasswordFile = File('${output.path}/key.pass');
        _writePrivateBytes(keystoreFile, keystore);
        _writePrivateText(
          keystorePasswordFile,
          environment['MOLDO_ANDROID_KEYSTORE_PASSWORD']!,
        );
        _writePrivateText(
          keyPasswordFile,
          environment['MOLDO_ANDROID_KEY_PASSWORD']!,
        );

        stdout.writeln(
          jsonEncode(<String, Object>{
            'ok': true,
            'platform': 'android',
            'output': output.absolute.path,
            'environment': <String, String>{
              'MOLDO_ANDROID_KEYSTORE_PATH': keystoreFile.absolute.path,
            },
            'files': <String, String>{
              'keystore': keystoreFile.absolute.path,
              'keystorePassword': keystorePasswordFile.absolute.path,
              'keyPassword': keyPasswordFile.absolute.path,
            },
          }),
        );
      } catch (_) {
        if (output.existsSync()) output.deleteSync(recursive: true);
        rethrow;
      }
      return;
    }
    if (options.platform != 'ios') {
      throw const _SigningException('unsupported signing platform');
    }
    if (!Platform.isMacOS) {
      throw const _SigningException(
        'invalid release signing configuration: iOS signing requires macOS',
      );
    }
    verifyIosSchema(options.schema);
    final environment = readIosEnvironment();
    final teamId = environment['MOLDO_IOS_TEAM_ID']!;
    final distributionP12 = decodeSigningBase64(
      environment['MOLDO_IOS_DISTRIBUTION_P12_B64']!,
      'MOLDO_IOS_DISTRIBUTION_P12_B64',
    );
    final developmentP12 = decodeSigningBase64(
      environment['MOLDO_IOS_DEVELOPMENT_P12_B64']!,
      'MOLDO_IOS_DEVELOPMENT_P12_B64',
    );
    final appStoreProfile = decodeSigningBase64(
      environment['MOLDO_IOS_APPSTORE_PROFILE_B64']!,
      'MOLDO_IOS_APPSTORE_PROFILE_B64',
    );
    final developmentProfile = decodeSigningBase64(
      environment['MOLDO_IOS_DEVELOPMENT_PROFILE_B64']!,
      'MOLDO_IOS_DEVELOPMENT_PROFILE_B64',
    );
    final appStoreProfileName = extractProfileValue(appStoreProfile, 'Name');
    final appStoreProfileUuid = extractProfileValue(appStoreProfile, 'UUID');
    final developmentProfileName = extractProfileValue(
      developmentProfile,
      'Name',
    );
    final developmentProfileUuid = extractProfileValue(
      developmentProfile,
      'UUID',
    );
    final output = _createPrivateDirectory(options.output);
    final installedProfiles = <File>[];

    try {
      final keychainPassword = randomHexToken(16);
      final keychainFile = File('${output.path}/moldo-signing.keychain-db');
      final keychainPasswordFile = File('${output.path}/keychain.pass');
      _writePrivateText(keychainPasswordFile, keychainPassword);
      runSecurityTool(<String>[
        'create-keychain',
        '-p',
        keychainPassword,
        keychainFile.path,
      ]);
      runSecurityTool(<String>[
        'unlock-keychain',
        '-p',
        keychainPassword,
        keychainFile.path,
      ]);

      final distributionP12File = File('${output.path}/distribution.p12');
      final developmentP12File = File('${output.path}/development.p12');
      _writePrivateBytes(distributionP12File, distributionP12);
      _writePrivateBytes(developmentP12File, developmentP12);
      runSecurityTool(<String>[
        'import',
        distributionP12File.path,
        '-k',
        keychainFile.path,
        '-P',
        environment['MOLDO_IOS_DISTRIBUTION_P12_PASSWORD']!,
        '-T',
        '/usr/bin/codesign',
      ]);
      runSecurityTool(<String>[
        'import',
        developmentP12File.path,
        '-k',
        keychainFile.path,
        '-P',
        environment['MOLDO_IOS_DEVELOPMENT_P12_PASSWORD']!,
        '-T',
        '/usr/bin/codesign',
      ]);
      runSecurityTool(<String>[
        'set-key-partition-list',
        '-S',
        'apple-tool:,apple:',
        '-s',
        '-k',
        keychainPassword,
        keychainFile.path,
      ]);

      final home = Platform.environment['HOME'];
      if (home == null || home.isEmpty) {
        throw const _SigningException(
          'invalid release signing configuration: HOME unavailable',
        );
      }
      final profilesDirectory = Directory(
        '$home/Library/MobileDevice/Provisioning Profiles',
      )..createSync(recursive: true);
      for (final (bytes, uuid) in <(List<int>, String)>[
        (appStoreProfile, appStoreProfileUuid),
        (developmentProfile, developmentProfileUuid),
      ]) {
        final profileFile = File(
          '${profilesDirectory.path}/$uuid.mobileprovision',
        );
        profileFile.writeAsBytesSync(bytes, flush: true);
        installedProfiles.add(profileFile);
      }

      final appStoreExportOptions = File(
        '${output.path}/ExportOptions.app-store-connect.plist',
      );
      final developmentExportOptions = File(
        '${output.path}/ExportOptions.development.plist',
      );
      writeExportOptions(
        file: appStoreExportOptions,
        method: 'app-store-connect',
        teamId: teamId,
        certificateName: 'Apple Distribution',
      );
      writeExportOptions(
        file: developmentExportOptions,
        method: 'development',
        teamId: teamId,
        certificateName: 'Apple Development',
      );

      stdout.writeln(
        jsonEncode(<String, Object>{
          'ok': true,
          'platform': 'ios',
          'output': output.absolute.path,
          'files': <String, String>{
            'keychain': keychainFile.absolute.path,
            'keychainPassword': keychainPasswordFile.absolute.path,
            'distributionP12': distributionP12File.absolute.path,
            'developmentP12': developmentP12File.absolute.path,
            'exportOptionsAppStoreConnect': appStoreExportOptions.absolute.path,
            'exportOptionsDevelopment': developmentExportOptions.absolute.path,
          },
          'profiles': <String, Object>{
            'appStoreConnect': <String, String>{
              'name': appStoreProfileName,
              'uuid': appStoreProfileUuid,
              'installed': installedProfiles[0].absolute.path,
            },
            'development': <String, String>{
              'name': developmentProfileName,
              'uuid': developmentProfileUuid,
              'installed': installedProfiles[1].absolute.path,
            },
          },
        }),
      );
    } catch (_) {
      for (final profileFile in installedProfiles) {
        if (profileFile.existsSync()) profileFile.deleteSync();
      }
      if (output.existsSync()) output.deleteSync(recursive: true);
      rethrow;
    }
  } on _SigningException catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
  } on FileSystemException {
    stderr.writeln('invalid release signing configuration: filesystem error');
    exitCode = 74;
  } on FormatException {
    stderr.writeln('invalid release signing configuration: malformed schema');
    exitCode = 65;
  } catch (_) {
    stderr.writeln('invalid release signing configuration');
    exitCode = 70;
  }
}

void _verifySchema(String path) {
  final source = File(path);
  if (FileSystemEntity.typeSync(source.path) != FileSystemEntityType.file) {
    throw const _SigningException(
      'invalid release signing configuration: schema unavailable',
    );
  }
  final schema = jsonDecode(source.readAsStringSync()) as Map<String, Object?>;
  final android = schema['android'] as Map<String, Object?>?;
  final declared = android?['requiredEnvironment'];
  if (declared is! List ||
      declared.length != _androidEnvironment.length ||
      !_sameStrings(declared, _androidEnvironment)) {
    throw const _SigningException(
      'invalid release signing configuration: Android schema contract',
    );
  }
}

bool _sameStrings(List<Object?> actual, List<String> expected) {
  for (var index = 0; index < expected.length; index++) {
    if (actual[index] != expected[index]) return false;
  }
  return true;
}

Map<String, String> _readAndroidEnvironment() {
  final values = <String, String>{};
  for (final name in _androidEnvironment) {
    final value = Platform.environment[name];
    if (value == null || value.isEmpty) {
      throw _SigningException('missing release signing configuration: $name');
    }
    values[name] = value;
  }
  final digest = values['MOLDO_ANDROID_CERT_SHA256']!.replaceAll(':', '');
  if (!RegExp(r'^[0-9A-Fa-f]{64}$').hasMatch(digest)) {
    throw const _SigningException(
      'invalid release signing configuration: MOLDO_ANDROID_CERT_SHA256',
    );
  }
  if (!RegExp(
    r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$',
  ).hasMatch(values['MOLDO_ANDROID_APPLICATION_ID']!)) {
    throw const _SigningException(
      'invalid release signing configuration: MOLDO_ANDROID_APPLICATION_ID',
    );
  }
  return values;
}

List<int> _decodeKeystore(Map<String, String> environment) {
  final encoded = environment['MOLDO_ANDROID_KEYSTORE_B64']!;
  try {
    if (encoded.trim() != encoded || encoded.isEmpty) {
      throw const FormatException();
    }
    return base64Decode(encoded);
  } on FormatException {
    throw const _SigningException(
      'invalid release signing configuration: MOLDO_ANDROID_KEYSTORE_B64',
    );
  }
}

Directory _createPrivateDirectory(String path) {
  final entityType = FileSystemEntity.typeSync(path, followLinks: false);
  if (entityType != FileSystemEntityType.notFound) {
    throw const _SigningException(
      'invalid release signing configuration: output already exists',
    );
  }
  final output = Directory(path)..createSync(recursive: false);
  _chmod(output.path, '700');
  return output;
}

void _writePrivateBytes(File file, List<int> contents) {
  file.writeAsBytesSync(contents, flush: true);
  _chmod(file.path, '600');
}

void _writePrivateText(File file, String contents) {
  file.writeAsStringSync(contents, flush: true);
  _chmod(file.path, '600');
}

void _chmod(String path, String mode) {
  if (Platform.isWindows) return;
  final result = Process.runSync('chmod', <String>[mode, path]);
  if (result.exitCode != 0) {
    throw const FileSystemException('chmod failed');
  }
}

final class _Options {
  const _Options({
    required this.platform,
    required this.schema,
    required this.output,
  });

  final String platform;
  final String schema;
  final String output;

  static _Options parse(List<String> arguments) {
    if (arguments.length != 5 ||
        arguments[1] != '--schema' ||
        arguments[3] != '--output' ||
        arguments[0].startsWith('-') ||
        arguments[2].isEmpty ||
        arguments[4].isEmpty) {
      throw const _SigningException(
        'usage: materialize_signing.dart android '
        '--schema PATH --output PATH',
      );
    }
    return _Options(
      platform: arguments[0],
      schema: arguments[2],
      output: arguments[4],
    );
  }
}

final class _SigningException implements Exception {
  const _SigningException(this.message);

  final String message;
}
