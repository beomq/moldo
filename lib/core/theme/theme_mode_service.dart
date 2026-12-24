import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// 앱 테마 모드(시스템/라이트/다크) 저장 및 변경 알림 서비스.
///
/// 기본값은 시스템 설정을 따른다. 선택값은 Hive에 영구 저장되며,
/// [ValueNotifier]를 통해 전체 앱에 즉시 반영된다.
class ThemeModeService {
  ThemeModeService._();

  static const String _boxName = 'moldo_app_settings';
  static const String _key = 'theme_mode';
  static const MethodChannel _platformChannel =
      MethodChannel('com.beomseok.moldo/app_theme');

  static final ValueNotifier<ThemeMode> themeModeNotifier =
      ValueNotifier<ThemeMode>(ThemeMode.system);

  /// 저장된 테마 모드로 초기화한다.
  static Future<void> init() async {
    final box = await Hive.openBox<String>(_boxName);
    final value = box.get(_key, defaultValue: 'system') ?? 'system';
    final mode = _fromString(value);
    await _syncAndroidNightMode(mode);
    themeModeNotifier.value = mode;
  }

  /// 현재 테마 모드를 반환한다.
  static ThemeMode get current => themeModeNotifier.value;

  /// 테마 모드를 변경하고 저장한다.
  static Future<void> set(ThemeMode mode) async {
    final box = await Hive.openBox<String>(_boxName);
    await box.put(_key, _toString(mode));
    await _syncAndroidNightMode(mode);
    themeModeNotifier.value = mode;
  }

  static Future<void> _syncAndroidNightMode(ThemeMode mode) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    await _platformChannel.invokeMethod<void>(
      'setApplicationNightMode',
      {'mode': _toString(mode)},
    );
  }

  static ThemeMode _fromString(String value) {
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  static String _toString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}
