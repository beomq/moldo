import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

const _defaultAppBundleId = 'com.beomseok.moldo';
const _defaultWidgetBundleId = 'com.beomseok.moldo.TimerWidget';
const _defaultAppGroup = 'group.com.beomseok.moldo.shared';

Future<void> main(List<String> arguments) async {
  Directory? extraction;
  try {
    final invocation = _Invocation.parse(arguments);
    final expectations = _Expectations.from(invocation.schema);

    if (invocation.project != null) {
      await _verifyProject(File(invocation.project!), expectations);
      _success(<String, Object?>{
        'surface': 'project',
        'targets': 3,
        'app_extensions': 1,
      });
      return;
    }

    var app = Directory(invocation.app!);
    if (invocation.ipa != null) {
      extraction = await Directory.systemTemp.createTemp(
        'moldo-ios-capabilities-',
      );
      final result = await Process.run(
        'ditto',
        <String>['-x', '-k', invocation.ipa!, extraction.path],
      );
      _require(result.exitCode == 0, 'invalid_ipa');
      final payload = Directory('${extraction.path}/Payload');
      final apps = payload
          .listSync()
          .whereType<Directory>()
          .where((entry) => entry.path.endsWith('.app'))
          .toList();
      _require(apps.length == 1, 'runner_app_count');
      app = apps.single;
    }

    await _verifyApp(
      app,
      expectations,
      expectedMethod: invocation.expectedMethod,
    );
    _success(<String, Object?>{
      'surface': invocation.ipa == null ? 'app' : 'ipa',
      'app_extensions': 1,
      if (invocation.expectedMethod != null)
        'method': invocation.expectedMethod,
    });
  } on _VerificationException catch (error) {
    stderr.writeln(jsonEncode(<String, Object?>{
      'ok': false,
      'error': error.code,
    }));
    exitCode = 1;
  } on FileSystemException {
    stderr.writeln(jsonEncode(<String, Object?>{
      'ok': false,
      'error': 'missing_input',
    }));
    exitCode = 1;
  } on FormatException catch (error) {
    stderr.writeln(jsonEncode(<String, Object?>{
      'ok': false,
      'error': error.message,
    }));
    exitCode = 64;
  } finally {
    if (extraction != null && extraction.existsSync()) {
      extraction.deleteSync(recursive: true);
    }
  }
}

Future<void> _verifyProject(
  File project,
  _Expectations expectations,
) async {
  _require(project.existsSync(), 'missing_project');
  final text = project.readAsStringSync();
  final ios = project.parent.parent;
  final runnerInfo = File('${ios.path}/Runner/Info.plist');
  final runnerEntitlements = File(
    '${ios.path}/Runner/Runner.entitlements',
  );
  final widgetInfo = File('${ios.path}/TimerWidget/Info.plist');
  final widgetEntitlements = File(
    '${ios.path}/TimerWidget/TimerWidget.entitlements',
  );

  for (final file in <File>[
    runnerInfo,
    runnerEntitlements,
    widgetInfo,
    widgetEntitlements,
  ]) {
    _require(file.existsSync(), 'missing_capability_file');
    _requireValidPlist(file);
  }

  final runnerXml = runnerEntitlements.readAsStringSync();
  final widgetXml = widgetEntitlements.readAsStringSync();
  _require(
    _arrayForKey(runnerXml, 'com.apple.developer.applesignin')
        .contains('Default'),
    'runner_apple_sign_in',
  );
  _require(
    _arrayForKey(runnerXml, 'com.apple.security.application-groups')
        .contains(expectations.appGroup),
    'runner_app_group',
  );
  _require(
    _arrayForKey(widgetXml, 'com.apple.security.application-groups')
        .contains(expectations.appGroup),
    'widget_app_group',
  );

  final runnerInfoXml = runnerInfo.readAsStringSync();
  final naverClientSecret =
      _stringForKey(runnerInfoXml, 'NidClientSecret') ?? '';
  _require(
    naverClientSecret.isEmpty || naverClientSecret == r'$(NAVER_CLIENT_SECRET)',
    'provider_secret_value',
  );
  _require(
    runnerInfoXml.contains('<key>NSSupportsLiveActivities</key>'),
    'runner_live_activity',
  );

  final widgetInfoXml = widgetInfo.readAsStringSync();
  _require(
    widgetInfoXml.contains('com.apple.widgetkit-extension'),
    'widget_extension_point',
  );
  _require(
    widgetInfoXml.contains('<key>NSSupportsLiveActivities</key>'),
    'widget_live_activity',
  );

  _require(
    text.contains('productType = "com.apple.product-type.app-extension";'),
    'widget_target',
  );
  _require(
    RegExp(r'TimerWidget\.appex in Embed App Extensions')
            .allMatches(text)
            .length >=
        2,
    'embedded_widget',
  );
  _require(text.contains('dstSubfolderSpec = 13;'), 'embedded_widget');
  _require(
    text.contains('TimerWidget.swift in Sources') &&
        text.contains('TimerWidgetBundle.swift in Sources'),
    'widget_sources',
  );
  _require(
    text.contains(
      'CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;',
    ),
    'runner_entitlements_setting',
  );
  _require(
    text.contains(
      'CODE_SIGN_ENTITLEMENTS = TimerWidget/TimerWidget.entitlements;',
    ),
    'widget_entitlements_setting',
  );
  _require(
    text.contains('com.apple.SignInWithApple') &&
        text.contains('com.apple.ApplicationGroups.iOS'),
    'project_capabilities',
  );
  _require(
    expectations.appBundleId != expectations.widgetBundleId,
    'distinct_bundle_ids',
  );
  final appBundleSetting =
      'PRODUCT_BUNDLE_IDENTIFIER = ${expectations.appBundleId};';
  final widgetBundleSetting =
      'PRODUCT_BUNDLE_IDENTIFIER = ${expectations.widgetBundleId};';
  final appBundleCount =
      RegExp(RegExp.escape(appBundleSetting)).allMatches(text).length;
  final widgetBundleCount =
      RegExp(RegExp.escape(widgetBundleSetting)).allMatches(text).length;
  _require(
    widgetBundleCount > 0 || appBundleCount < 6,
    'distinct_bundle_ids',
  );
  _require(
    appBundleCount >= 3,
    'runner_bundle_id',
  );
  _require(
    widgetBundleCount >= 3,
    'widget_bundle_id',
  );
}

Future<void> _verifyApp(
  Directory app,
  _Expectations expectations, {
  required String? expectedMethod,
}) async {
  _require(app.existsSync(), 'missing_app');
  final info = File('${app.path}/Info.plist');
  _require(info.existsSync(), 'missing_app_info');
  final appBundleId = await _plistRaw(info, 'CFBundleIdentifier');
  _require(appBundleId == expectations.appBundleId, 'runner_bundle_id');

  final plugins = Directory('${app.path}/PlugIns');
  final widgets = plugins.existsSync()
      ? plugins
          .listSync()
          .whereType<Directory>()
          .where((entry) => entry.path.endsWith('.appex'))
          .toList()
      : <Directory>[];
  _require(widgets.length == 1, 'embedded_widget_count');
  final widget = widgets.single;
  final widgetInfo = File('${widget.path}/Info.plist');
  final widgetBundleId = await _plistRaw(widgetInfo, 'CFBundleIdentifier');
  _require(
    appBundleId != widgetBundleId,
    'distinct_bundle_ids',
  );
  _require(
    widgetBundleId == expectations.widgetBundleId,
    'widget_bundle_id',
  );
  _require(
    await _plistRaw(
          widgetInfo,
          'NSExtension.NSExtensionPointIdentifier',
        ) ==
        'com.apple.widgetkit-extension',
    'widget_extension_point',
  );

  await _verifyCodeSignature(app);
  final runnerEntitlements = await _codesignEntitlements(app);
  final widgetEntitlements = await _codesignEntitlements(widget);
  _require(
    _arrayForKey(
      runnerEntitlements,
      'com.apple.developer.applesignin',
    ).contains('Default'),
    'runner_apple_sign_in',
  );
  _require(
    _arrayForKey(
      runnerEntitlements,
      'com.apple.security.application-groups',
    ).contains(expectations.appGroup),
    'runner_app_group',
  );
  _require(
    _arrayForKey(
      widgetEntitlements,
      'com.apple.security.application-groups',
    ).contains(expectations.appGroup),
    'widget_app_group',
  );
  if (expectations.teamId != null) {
    _require(
      _stringForKey(
              runnerEntitlements, 'com.apple.developer.team-identifier') ==
          expectations.teamId,
      'runner_team_id',
    );
    _require(
      _stringForKey(
              widgetEntitlements, 'com.apple.developer.team-identifier') ==
          expectations.teamId,
      'widget_team_id',
    );
  }

  if (expectedMethod != null) {
    await _verifyProvisioning(
      app,
      appBundleId,
      expectedMethod,
      expectations.teamId,
      label: 'runner',
    );
    await _verifyProvisioning(
      widget,
      widgetBundleId,
      expectedMethod,
      expectations.teamId,
      label: 'widget',
    );
  }
}

Future<void> _verifyProvisioning(
  Directory bundle,
  String bundleId,
  String method,
  String? teamId, {
  required String label,
}) async {
  final profile = File('${bundle.path}/embedded.mobileprovision');
  _require(profile.existsSync(), '${label}_profile');
  final result = await Process.run(
    'security',
    <String>['cms', '-D', '-i', profile.path],
  );
  _require(result.exitCode == 0, '${label}_profile');
  final xml = result.stdout.toString();
  final applicationIdentifier = _stringForKey(xml, 'application-identifier');
  _require(
    applicationIdentifier != null &&
        applicationIdentifier.endsWith('.$bundleId'),
    '${label}_application_identifier',
  );
  if (teamId != null) {
    _require(
      _arrayForKey(xml, 'TeamIdentifier').contains(teamId),
      '${label}_profile_team',
    );
  }
  final isDevelopment =
      _boolForKey(xml, 'get-task-allow') && xml.contains('ProvisionedDevices');
  if (method == 'development') {
    _require(isDevelopment, '${label}_export_method');
  } else {
    _require(
      !_boolForKey(xml, 'get-task-allow') &&
          !xml.contains('ProvisionedDevices') &&
          !xml.contains('ProvisionsAllDevices'),
      '${label}_export_method',
    );
  }
}

Future<void> _verifyCodeSignature(Directory bundle) async {
  final result = await Process.run(
    'codesign',
    <String>['--verify', '--deep', '--strict', bundle.path],
  );
  _require(result.exitCode == 0, 'invalid_code_signature');
}

Future<String> _codesignEntitlements(Directory bundle) async {
  final result = await Process.run(
    'codesign',
    <String>['-d', '--entitlements', ':-', bundle.path],
  );
  _require(result.exitCode == 0, 'missing_signed_entitlements');
  final output = '${result.stdout}\n${result.stderr}';
  _require(output.contains('<plist'), 'missing_signed_entitlements');
  return output;
}

Future<String> _plistRaw(File plist, String keyPath) async {
  _require(plist.existsSync(), 'missing_plist');
  final result = await Process.run(
    'plutil',
    <String>['-extract', keyPath, 'raw', '-o', '-', plist.path],
  );
  _require(result.exitCode == 0, 'missing_plist_key');
  return result.stdout.toString().trim();
}

void _requireValidPlist(File plist) {
  try {
    final document = XmlDocument.parse(plist.readAsStringSync());
    final doctype = document.doctypeElement;
    _require(
      doctype == null ||
          (doctype.name == 'plist' && doctype.internalSubset == null),
      'invalid_plist',
    );

    final root = document.rootElement;
    _require(root.name.qualified == 'plist', 'invalid_plist');
    _require(
      root.attributes.length == 1 && root.getAttribute('version') == '1.0',
      'invalid_plist',
    );
    final values = _plistChildElements(root);
    _require(values.length == 1, 'invalid_plist');
    _validatePlistValue(values.single);
  } on XmlException {
    throw const _VerificationException('invalid_plist');
  } on FormatException {
    throw const _VerificationException('invalid_plist');
  } on StateError {
    throw const _VerificationException('invalid_plist');
  }
}

List<XmlElement> _plistChildElements(XmlElement element) {
  final children = <XmlElement>[];
  for (final child in element.children) {
    if (child is XmlElement) {
      children.add(child);
    } else if (child is XmlText) {
      _require(child.value.trim().isEmpty, 'invalid_plist');
    } else if (child is! XmlComment) {
      _require(false, 'invalid_plist');
    }
  }
  return children;
}

void _validatePlistValue(XmlElement element) {
  _require(element.attributes.isEmpty, 'invalid_plist');
  switch (element.name.qualified) {
    case 'dict':
      final children = _plistChildElements(element);
      _require(children.length.isEven, 'invalid_plist');
      for (var index = 0; index < children.length; index += 2) {
        _validatePlistScalar(children[index], expectedTag: 'key');
        _validatePlistValue(children[index + 1]);
      }
    case 'array':
      for (final child in _plistChildElements(element)) {
        _validatePlistValue(child);
      }
    case 'string':
      _validatePlistScalar(element);
    case 'integer':
      final value = _validatePlistScalar(element).trim();
      _require(RegExp(r'^[+-]?[0-9]+$').hasMatch(value), 'invalid_plist');
    case 'real':
      final value = _validatePlistScalar(element).trim();
      _require(
        RegExp(
          r'^[+-]?(?:(?:[0-9]+(?:\.[0-9]*)?)|(?:\.[0-9]+))(?:[eE][+-]?[0-9]+)?$',
        ).hasMatch(value),
        'invalid_plist',
      );
    case 'date':
      final value = _validatePlistScalar(element).trim();
      _require(_isPlistDate(value), 'invalid_plist');
    case 'data':
      final value = _validatePlistScalar(element);
      _require(_isBase64(value), 'invalid_plist');
    case 'true':
    case 'false':
      _require(element.children.isEmpty, 'invalid_plist');
    default:
      _require(false, 'invalid_plist');
  }
}

String _validatePlistScalar(
  XmlElement element, {
  String? expectedTag,
}) {
  if (expectedTag != null) {
    _require(element.name.qualified == expectedTag, 'invalid_plist');
  }
  _require(element.attributes.isEmpty, 'invalid_plist');
  final value = StringBuffer();
  for (final child in element.children) {
    if (child is XmlText || child is XmlCDATA) {
      value.write(child.value);
    } else if (child is! XmlComment) {
      _require(false, 'invalid_plist');
    }
  }
  return value.toString();
}

bool _isPlistDate(String value) {
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})Z$',
  ).firstMatch(value);
  if (match == null) return false;
  final parts = <int>[
    for (var index = 1; index <= 6; index++) int.parse(match.group(index)!),
  ];
  final date = DateTime.utc(
    parts[0],
    parts[1],
    parts[2],
    parts[3],
    parts[4],
    parts[5],
  );
  return date.year == parts[0] &&
      date.month == parts[1] &&
      date.day == parts[2] &&
      date.hour == parts[3] &&
      date.minute == parts[4] &&
      date.second == parts[5];
}

bool _isBase64(String value) {
  final encoded = value.replaceAll(RegExp(r'[\t\n\r ]'), '');
  if (!RegExp(
    r'^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$',
  ).hasMatch(encoded)) {
    return false;
  }
  try {
    base64.decode(encoded);
    return true;
  } on FormatException {
    return false;
  }
}

List<String> _arrayForKey(String xml, String key) {
  final match = RegExp(
    '<key>\\s*${RegExp.escape(key)}\\s*</key>\\s*<array>(.*?)</array>',
    dotAll: true,
  ).firstMatch(xml);
  if (match == null) return const <String>[];
  return RegExp(r'<string>\s*(.*?)\s*</string>', dotAll: true)
      .allMatches(match.group(1)!)
      .map((entry) => entry.group(1)!.trim())
      .toList();
}

String? _stringForKey(String xml, String key) {
  return RegExp(
    '<key>\\s*${RegExp.escape(key)}\\s*</key>\\s*<string>\\s*(.*?)\\s*</string>',
    dotAll: true,
  ).firstMatch(xml)?.group(1)?.trim();
}

bool _boolForKey(String xml, String key) {
  return RegExp(
    '<key>\\s*${RegExp.escape(key)}\\s*</key>\\s*<true\\s*/>',
    dotAll: true,
  ).hasMatch(xml);
}

void _require(bool condition, String code) {
  if (!condition) throw _VerificationException(code);
}

void _success(Map<String, Object?> details) {
  stdout.writeln(jsonEncode(<String, Object?>{'ok': true, ...details}));
}

final class _Invocation {
  const _Invocation({
    required this.project,
    required this.app,
    required this.ipa,
    required this.schema,
    required this.expectedMethod,
  });

  factory _Invocation.parse(List<String> arguments) {
    final values = <String, String>{};
    for (var index = 0; index < arguments.length; index += 2) {
      if (index + 1 >= arguments.length || !arguments[index].startsWith('--')) {
        throw const FormatException('usage_error');
      }
      final option = arguments[index];
      if (!<String>{
        '--project',
        '--app',
        '--ipa',
        '--schema',
        '--expected-method',
      }.contains(option)) {
        throw const FormatException('usage_error');
      }
      if (values.containsKey(option)) {
        throw const FormatException('usage_error');
      }
      values[option] = arguments[index + 1];
    }

    final surfaces = <String>['--project', '--app', '--ipa']
        .where(values.containsKey)
        .toList();
    if (surfaces.length != 1) throw const FormatException('usage_error');
    final expectedMethod = values['--expected-method'];
    if (expectedMethod != null &&
        expectedMethod != 'development' &&
        expectedMethod != 'app-store-connect') {
      throw const FormatException('invalid_export_method');
    }
    if (expectedMethod != null && !values.containsKey('--ipa')) {
      throw const FormatException('expected_method_requires_ipa');
    }
    return _Invocation(
      project: values['--project'],
      app: values['--app'] ?? values['--ipa'],
      ipa: values['--ipa'],
      schema: values['--schema'],
      expectedMethod: expectedMethod,
    );
  }

  final String? project;
  final String? app;
  final String? ipa;
  final String? schema;
  final String? expectedMethod;
}

final class _Expectations {
  const _Expectations({
    required this.appBundleId,
    required this.widgetBundleId,
    required this.appGroup,
    required this.teamId,
  });

  factory _Expectations.from(String? schemaPath) {
    if (schemaPath != null) {
      final schema = File(schemaPath);
      _require(schema.existsSync(), 'missing_schema');
      final decoded = jsonDecode(schema.readAsStringSync());
      _require(decoded is Map<String, Object?>, 'invalid_schema');
      final json = decoded as Map<String, Object?>;
      _require(json['ios'] is Map<String, Object?>, 'missing_ios_schema');
    }
    final environment = Platform.environment;
    return _Expectations(
      appBundleId:
          environment['MOLDO_IOS_APP_BUNDLE_ID'] ?? _defaultAppBundleId,
      widgetBundleId:
          environment['MOLDO_IOS_WIDGET_BUNDLE_ID'] ?? _defaultWidgetBundleId,
      appGroup: environment['MOLDO_IOS_APP_GROUP'] ?? _defaultAppGroup,
      teamId: environment['MOLDO_IOS_TEAM_ID'],
    );
  }

  final String appBundleId;
  final String widgetBundleId;
  final String appGroup;
  final String? teamId;
}

final class _VerificationException implements Exception {
  const _VerificationException(this.code);

  final String code;
}
