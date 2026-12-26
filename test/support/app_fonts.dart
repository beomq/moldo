import 'dart:convert';

import 'package:flutter/services.dart';

/// 테스트 기본 글꼴은 실제보다 넓어서, 넘침을 볼 때는 앱의 글꼴을 읽는다.
Future<void> loadAppFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json'))
      as List<dynamic>;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List).cast<Map>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}
