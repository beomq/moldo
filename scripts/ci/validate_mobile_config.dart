import 'dart:convert';
import 'dart:io';

void main(List<String> arguments) {
  final root = _parseRoot(arguments);
  final issues = <String>[];
  final androidJson = _read(root, 'android/app/google-services.json', issues);
  final iosPlist = _read(root, 'ios/Runner/GoogleService-Info.plist', issues);
  final firebaseOptions = _read(root, 'lib/firebase_options.dart', issues);
  final gradle = _read(root, 'android/app/build.gradle', issues);
  final pbxproj = _read(
    root,
    'ios/Runner.xcodeproj/project.pbxproj',
    issues,
  );
  final infoPlist = _read(root, 'ios/Runner/Info.plist', issues);

  final safeIdentifiers = <Map<String, String>>[];
  if (androidJson != null && firebaseOptions != null && gradle != null) {
    _validateAndroid(
      androidJson,
      firebaseOptions,
      gradle,
      issues,
      safeIdentifiers,
    );
  }
  if (iosPlist != null &&
      firebaseOptions != null &&
      pbxproj != null &&
      infoPlist != null) {
    _validateIos(
      iosPlist,
      firebaseOptions,
      pbxproj,
      infoPlist,
      issues,
      safeIdentifiers,
    );
  }

  if (issues.isNotEmpty) {
    for (final issue in issues.toSet()) {
      stderr.writeln(issue);
    }
    stderr.writeln(jsonEncode(<String, Object>{
      'ok': false,
      'issue_count': issues.toSet().length,
    }));
    exitCode = 1;
    return;
  }

  stdout.writeln(jsonEncode(<String, Object>{
    'ok': true,
    'configs': safeIdentifiers,
  }));
}

Directory _parseRoot(List<String> arguments) {
  if (arguments.isEmpty) {
    return Directory.current;
  }
  if (arguments.length == 2 && arguments.first == '--root') {
    return Directory(arguments.last).absolute;
  }
  stderr.writeln('usage: dart run scripts/ci/validate_mobile_config.dart '
      '[--root DIR]');
  exit(64);
}

String? _read(Directory root, String path, List<String> issues) {
  final file = File('${root.path}/$path');
  if (!file.existsSync()) {
    issues.add('missing_config: $path');
    return null;
  }
  return file.readAsStringSync();
}

void _validateAndroid(
  String source,
  String firebaseOptions,
  String gradle,
  List<String> issues,
  List<Map<String, String>> safeIdentifiers,
) {
  Map<String, Object?> json;
  try {
    json = (jsonDecode(source) as Map).cast<String, Object?>();
  } on Object {
    issues.add('malformed_config: android/app/google-services.json');
    return;
  }
  if (_containsServerSecret(json)) {
    issues.add('server_secret_present: android/app/google-services.json');
  }

  final project = _map(json['project_info']);
  final clients = _list(json['client']);
  final packageId = _firstMatch(
    gradle,
    RegExp(r'''applicationId\s+["']([^"']+)["']'''),
  );
  final client = clients
      .map(_map)
      .where((item) =>
          _map(_map(item['client_info'])['android_client_info'])[
              'package_name'] ==
          packageId)
      .firstOrNull;
  if (client == null) {
    issues.add('bundle_id_mismatch: android package/client config');
    return;
  }

  final info = _map(client['client_info']);
  final dart = _firebaseBlock(firebaseOptions, 'android', issues);
  _same(
      'project_id_mismatch', project['project_id'], dart['projectId'], issues);
  _same(
    'project_id_mismatch',
    project['project_number'],
    dart['messagingSenderId'],
    issues,
  );
  _same('app_id_mismatch', info['mobilesdk_app_id'], dart['appId'], issues);
  _same(
    'storage_bucket_mismatch',
    project['storage_bucket'],
    dart['storageBucket'],
    issues,
  );
  final apiKeys = _list(client['api_key']);
  if (apiKeys.isNotEmpty) {
    _same('api_key_mismatch', _map(apiKeys.first)['current_key'],
        dart['apiKey'], issues);
  }
  safeIdentifiers.add(<String, String>{
    'platform': 'android',
    'project': _redact(project['project_id']),
    'app': _redact(info['mobilesdk_app_id']),
    'package': _redact(packageId),
  });
}

void _validateIos(
  String plist,
  String firebaseOptions,
  String pbxproj,
  String infoPlist,
  List<String> issues,
  List<Map<String, String>> safeIdentifiers,
) {
  final values = <String, String?>{
    for (final key in <String>[
      'API_KEY',
      'BUNDLE_ID',
      'CLIENT_ID',
      'REVERSED_CLIENT_ID',
      'GCM_SENDER_ID',
      'GOOGLE_APP_ID',
      'PROJECT_ID',
      'STORAGE_BUCKET',
    ])
      key: _plistValue(plist, key),
  };
  if (values.values.any((value) => value == null)) {
    issues.add('malformed_config: ios/Runner/GoogleService-Info.plist');
    return;
  }
  final runnerBundleIds = RegExp(
    r'PRODUCT_BUNDLE_IDENTIFIER\s*=\s*([^;]+);',
  ).allMatches(pbxproj).map((match) => match.group(1)!.trim()).where(
        (value) => !value.endsWith('.RunnerTests'),
      );
  if (!runnerBundleIds.contains(values['BUNDLE_ID'])) {
    issues.add('bundle_id_mismatch: ios bundle/client config');
  }
  final schemes = _plistArrayValues(infoPlist, 'CFBundleURLSchemes');
  if (!schemes.contains(values['REVERSED_CLIENT_ID'])) {
    issues.add('url_scheme_mismatch: ios reversed client id');
  }

  final dart = _firebaseBlock(firebaseOptions, 'ios', issues);
  _same('project_id_mismatch', values['PROJECT_ID'], dart['projectId'], issues);
  _same(
    'project_id_mismatch',
    values['GCM_SENDER_ID'],
    dart['messagingSenderId'],
    issues,
  );
  _same('app_id_mismatch', values['GOOGLE_APP_ID'], dart['appId'], issues);
  _same('bundle_id_mismatch', values['BUNDLE_ID'], dart['iosBundleId'], issues);
  _same('client_id_mismatch', values['CLIENT_ID'], dart['iosClientId'], issues);
  _same(
    'storage_bucket_mismatch',
    values['STORAGE_BUCKET'],
    dart['storageBucket'],
    issues,
  );
  _same('api_key_mismatch', values['API_KEY'], dart['apiKey'], issues);
  safeIdentifiers.add(<String, String>{
    'platform': 'ios',
    'project': _redact(values['PROJECT_ID']),
    'app': _redact(values['GOOGLE_APP_ID']),
    'package': _redact(values['BUNDLE_ID']),
  });
}

Map<String, String?> _firebaseBlock(
  String source,
  String platform,
  List<String> issues,
) {
  final block = RegExp(
    'static const FirebaseOptions $platform = FirebaseOptions\\('
    r'([\s\S]*?)\n\s*\);',
  ).firstMatch(source)?.group(1);
  if (block == null) {
    issues.add('malformed_config: lib/firebase_options.dart ($platform)');
    return const <String, String?>{};
  }
  return <String, String?>{
    for (final key in <String>[
      'apiKey',
      'appId',
      'messagingSenderId',
      'projectId',
      'storageBucket',
      'iosClientId',
      'iosBundleId',
    ])
      key: _firstMatch(block, RegExp("$key:\\s*'([^']+)'")),
  };
}

void _same(String code, Object? left, Object? right, List<String> issues) {
  if (left == null || right == null || left.toString() != right.toString()) {
    issues.add('$code: mobile config/firebase options');
  }
}

String? _plistValue(String source, String key) => _firstMatch(
      source,
      RegExp('<key>$key</key>\\s*<string>([^<]+)</string>'),
    );

Set<String> _plistArrayValues(String source, String key) {
  final values = <String>{};
  for (final match in RegExp(
    '<key>$key</key>\\s*<array>([\\s\\S]*?)</array>',
  ).allMatches(source)) {
    values.addAll(RegExp(r'<string>([^<]+)</string>')
        .allMatches(match.group(1)!)
        .map((item) => item.group(1)!));
  }
  return values;
}

String? _firstMatch(String source, RegExp pattern) =>
    pattern.firstMatch(source)?.group(1);

Map<String, Object?> _map(Object? value) =>
    value is Map ? value.cast<String, Object?>() : const <String, Object?>{};

List<Object?> _list(Object? value) =>
    value is List ? value.cast<Object?>() : const <Object?>[];

bool _containsServerSecret(Object? value) {
  if (value is Map) {
    for (final entry in value.entries) {
      final key = entry.key.toString().toLowerCase();
      if (key == 'private_key' || key == 'client_secret') {
        return true;
      }
      if (_containsServerSecret(entry.value)) {
        return true;
      }
    }
  } else if (value is List) {
    return value.any(_containsServerSecret);
  }
  return false;
}

String _redact(Object? value) {
  final text = value?.toString() ?? '';
  var hash = 0xcbf29ce484222325;
  for (final byte in utf8.encode(text)) {
    hash ^= byte;
    hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
  }
  final prefix = text.substring(0, text.length < 3 ? text.length : 3);
  return '$prefix…(${text.length})#${hash.toRadixString(16).padLeft(16, '0')}';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
