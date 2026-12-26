import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/admin_access.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:moldo/ui/my_page/widget/focus_garden_widget.dart';
import 'package:moldo/ui/widget/app_toast.dart';

import '../../data/service/fake_profile_server.dart';

void main() {
  late Box<dynamic> box;
  late FakeProfileServer server;

  setUp(() async {
    // 화면이 쓰는 동안에도 끝나도록 저장소를 메모리에 둔다.
    box = await Hive.openBox<dynamic>(
      'settings_local_test_user',
      bytes: Uint8List(0),
    );
    await box.put(
      'daily_quest_completed_date',
      DateTime.now().toIso8601String().substring(0, 10),
    );
    server = FakeProfileServer();
  });

  tearDown(() => Hive.close());

  Future<void> open(
    WidgetTester tester, {
    AssetLoader labels = const _GardenLabels(),
  }) async {
    addTearDown(AppToast.dismiss);
    tester.view.physicalSize = const Size(560, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('ko')],
        path: 'assets/translations',
        startLocale: const Locale('ko'),
        assetLoader: labels,
        child: Builder(
          builder: (context) => MaterialApp(
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.appLocalizationDelegates,
            theme: ThemeData.dark(),
            home: Scaffold(
              body: FocusGardenWidget(
                adminAccessProvider: const _NoAdmin(),
                socialService: server,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
    AppToast.dismiss();
    await tester.pumpAndSettle();
  }

  Future<void> buyFirstTheme(WidgetTester tester) async {
    await tap(tester, find.byIcon(Icons.storefront_rounded));
    await tap(tester, find.text('buy').first);
  }

  testWidgets('서버 프로필을 읽기 전에는 화면에서 바꾼 것을 보내지 않는다', (tester) async {
    await box.putAll({
      serverProfileUnreadKey: profileRestoreBaseline(box),
      'moldo_gems': 600,
      'avatar_pending_gem_sync_v1': 600,
      'quest_progress_1': 30,
    });
    await open(tester);

    await tap(tester, find.text('claim'));
    await buyFirstTheme(tester);
    await tap(tester, find.byKey(const ValueKey('garden_avatar_shop_button')));
    await tap(tester, find.byIcon(Icons.checkroom_rounded));
    await tap(tester, find.byKey(const ValueKey('avatar_action_head_beanie')));

    expect(box.get('moldo_gems'), 115);
    expect(box.get('unlocked_themes'), ['default', 'cyber']);
    expect(box.get('avatar_owned_items_v1'), ['head_beanie']);
    expect(server.updates, isEmpty);
  });

  testWidgets('미션 버튼에 적힌 만큼 젬을 받는다', (tester) async {
    await box.putAll({'moldo_gems': 100, 'quest_progress_2': 1});
    await open(tester, labels: const _ShippedClaimLabel());

    final claim = find.textContaining('보상 획득');
    final shown = RegExp(r'\+(\d+)')
        .firstMatch(tester.widget<Text>(claim).data!)!
        .group(1)!;
    await tap(tester, claim);

    expect(box.get('moldo_gems'), 100 + int.parse(shown));
  });

  testWidgets('집중 정산 뒤 정원을 다시 열지 않아도 젬과 미션이 바뀐다', (tester) async {
    await box.put('moldo_gems', 300);
    await open(tester);
    expect(find.text('💎 300'), findsOneWidget);
    expect(find.text('claim'), findsNothing);

    await box.put('moldo_gems', 400);
    await tester.pumpAndSettle();
    expect(find.text('💎 400'), findsOneWidget);

    await box.put('quest_progress_2', 1);
    await tester.pumpAndSettle();
    expect(find.text('claim'), findsOneWidget);
  });

  testWidgets('미션 보상도 서버에 보낼 증감으로 남긴다', (tester) async {
    await box.put('quest_progress_2', 1);
    await open(tester);

    await tap(tester, find.text('claim'));

    final queued = (box.get('shop_pending_v1') as List).single as Map;
    expect((queued['gems'], queued['exp']), ('15', '0'));
  });

  testWidgets('수령 표시를 잃고 다시 받아도 같은 연산 ID로 한 번만 간다', (tester) async {
    await box.put('quest_progress_2', 1);
    await open(tester);
    await tap(tester, find.text('claim'));

    // 대기열만 쓰이고 꺼진 것처럼 표시를 되돌리면 받기 버튼이 다시 보인다.
    await box.put('quest_claimed_2', false);
    await tester.pumpAndSettle();
    await tap(tester, find.text('claim'));

    final queued = (box.get('shop_pending_v1') as List).single as Map;
    expect(queued['opId'], 'quest-${box.get('daily_quest_completed_date')}-2');
  });

  testWidgets('첫 동기화로 복원된 젬이 정원과 열린 상점에 바로 보인다', (tester) async {
    await rememberServerProfileState(box);
    server = FakeProfileServer({'gems': 1000});
    await open(tester);
    await tap(tester, find.byIcon(Icons.storefront_rounded));

    await synchronizeUserProfileData(
      box: box,
      uid: 'local_test_user',
      socialNickname: null,
      socialService: server,
    );
    await tester.pumpAndSettle();

    expect(box.get('moldo_gems'), 1000);
    expect(find.text('💎 1000'), findsNWidgets(2));
  });

  testWidgets('첫 동기화로 복원된 젬이 열린 장식 상점에도 바로 보인다', (tester) async {
    await rememberServerProfileState(box);
    server = FakeProfileServer({'gems': 1000});
    await open(tester);
    await tap(tester, find.byIcon(Icons.checkroom_rounded));
    expect(find.text('own 0'), findsOneWidget);

    await synchronizeUserProfileData(
      box: box,
      uid: 'local_test_user',
      socialNickname: null,
      socialService: server,
    );
    await tester.pumpAndSettle();

    expect(find.text('own 1000'), findsOneWidget);
  });

  testWidgets('화면을 연 뒤 복원된 젬에서 테마 값을 뺀다', (tester) async {
    await box.put('moldo_gems', 400);
    await open(tester);
    await box.put('moldo_gems', 1400);

    await buyFirstTheme(tester);

    expect(box.get('moldo_gems'), 1100);
    expect(server.updates, [
      {'gems': 1100},
    ]);
  });

  testWidgets('밀린 장식 젬은 지금 잔액으로 올린다', (tester) async {
    await box.putAll({'moldo_gems': 105, 'avatar_pending_gem_sync_v1': 5});
    await open(tester);

    expect(server.updates, [
      {'gems': 105},
    ]);
    expect(box.containsKey('avatar_pending_gem_sync_v1'), isFalse);
  });
}

final class _NoAdmin implements AvatarAdminAccessProvider {
  const _NoAdmin();

  @override
  Future<bool> hasAllAccess() async => false;
}

/// 보상 버튼 문구만 앱이 싣는 것을 쓴다.
class _ShippedClaimLabel extends AssetLoader {
  const _ShippedClaimLabel();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async {
    final labels = await const _GardenLabels().load(path, locale);
    final shipped = jsonDecode(
      File('assets/translations/ko.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    (labels['garden'] as Map)['quest_claim'] =
        (shipped['garden'] as Map)['quest_claim'];
    return labels;
  }
}

class _GardenLabels extends AssetLoader {
  const _GardenLabels();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) async => {
        'common': {'confirm': 'ok'},
        'garden': {
          'gems_label': 'gems',
          'shop_btn': 'shop',
          'avatar_shop_btn': 'avatar',
          'buy_btn': 'buy',
          'quest_claim': 'claim',
          'quest_claimed': 'done',
          'avatar_buy_btn': 'unlock',
          'avatar_gems': 'own {}',
        },
      };
}
