import 'dart:io';
import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:moldo/main.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/shared_preferences'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'getAll') {
          return <String, Object>{};
        }
        return null;
      },
    );
    await EasyLocalization.ensureInitialized();
    final tempDir = Directory.systemTemp.createTempSync();
    Hive.init(tempDir.path);
  });

  testWidgets('App loading smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('ko'), Locale('en')],
        path: 'assets/translations',
        fallbackLocale: const Locale('ko'),
        child: const MyApp(),
      ),
    );

    // 크래시 없이 앱 위젯 트리가 렌더링되는지 기본 확인
    expect(find.byType(MyApp), findsOneWidget);
  });

  testWidgets('시간 선택 창 같은 기본 화면도 한국어로 나온다', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('ko'), Locale('en')],
          path: 'assets/translations',
          startLocale: const Locale('ko'),
          child: const MyApp(),
        ),
      );
      for (var i = 0;
          i < 40 && find.byType(Navigator).evaluate().isEmpty;
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });

    final context = tester.state(find.byType(Navigator).first).context;
    expect(MaterialLocalizations.of(context).cancelButtonLabel, '취소');
    expect(MaterialLocalizations.of(context).backButtonTooltip, '뒤로');
  });
}
