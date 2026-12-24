import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldo/core/app_localizations.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/ui/my_page/widget/avatar_shop_dialog.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';

void main() {
  testWidgets('일반 사용자는 비니를 젬으로 해금하고 즉시 장착한다', (tester) async {
    addTearDown(AppToast.dismiss);
    final requestedItem = Completer<AvatarDecoration>();
    final actionResult = Completer<AvatarShopActionResult>();
    final initialState = AvatarShopState(
      gems: 500,
      ownedItemIds: <String>{},
      equipped: <AvatarDecorationSlot, String>{},
      hasAllAccess: false,
    );

    await _pumpDialog(
      tester,
      state: initialState,
      onItemAction: (item) {
        requestedItem.complete(item);
        return actionResult.future;
      },
    );

    final action = find.byKey(const ValueKey('avatar_action_head_beanie'));
    await tester.ensureVisible(action);
    await tester.pump();
    await tester.tap(action);
    final item = await requestedItem.future;
    expect(item.id, 'head_beanie');
    actionResult.complete(
      AvatarShopActionResult(
        status: AvatarShopActionStatus.purchased,
        state: AvatarShopState(
          gems: 300,
          ownedItemIds: <String>{item.id},
          equipped: <AvatarDecorationSlot, String>{item.slot: item.id},
          hasAllAccess: false,
        ),
      ),
    );
    await tester.pump();
    AppToast.dismiss();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('관리자는 젬이 없어도 모든 장식을 장착할 수 있다', (tester) async {
    addTearDown(AppToast.dismiss);
    final requestedItem = Completer<AvatarDecoration>();
    final actionResult = Completer<AvatarShopActionResult>();
    final initialState = AvatarShopState(
      gems: 0,
      ownedItemIds: <String>{},
      equipped: <AvatarDecorationSlot, String>{},
      hasAllAccess: true,
    );

    await _pumpDialog(
      tester,
      state: initialState,
      onItemAction: (item) {
        requestedItem.complete(item);
        return actionResult.future;
      },
    );

    expect(find.text('관리자 · 모든 장식 무료 사용'), findsOneWidget);
    final action = find.byKey(const ValueKey('avatar_action_back_wings'));
    await tester.ensureVisible(action);
    await tester.pump();
    await tester.tap(action);
    final item = await requestedItem.future;
    expect(item.id, 'back_wings');
    actionResult.complete(
      AvatarShopActionResult(
        status: AvatarShopActionStatus.equipped,
        state: AvatarShopState(
          gems: 0,
          ownedItemIds: <String>{},
          equipped: <AvatarDecorationSlot, String>{item.slot: item.id},
          hasAllAccess: true,
        ),
      ),
    );
    await tester.pump();
    AppToast.dismiss();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('구매 처리 중에는 다른 장식 액션도 잠긴다', (tester) async {
    addTearDown(AppToast.dismiss);
    final requestedItem = Completer<AvatarDecoration>();
    final actionResult = Completer<AvatarShopActionResult>();
    final initialState = AvatarShopState(
      gems: 500,
      ownedItemIds: <String>{},
      equipped: <AvatarDecorationSlot, String>{},
      hasAllAccess: false,
    );

    await _pumpDialog(
      tester,
      state: initialState,
      onItemAction: (item) {
        requestedItem.complete(item);
        return actionResult.future;
      },
    );

    final action = find.byKey(const ValueKey('avatar_action_head_beanie'));
    await tester.ensureVisible(action);
    await tester.pump();
    await tester.tap(action);
    await requestedItem.future;
    await tester.pump();

    final otherAction = tester.widget<SegaButton>(
      find.byKey(const ValueKey('avatar_action_back_flame')),
    );
    expect(otherAction.onPressed, isNull);
    expect(find.byIcon(Icons.close), findsNothing);
    final confirmAction = tester
        .widgetList<SegaButton>(find.byType(SegaButton))
        .singleWhere((button) => button.label == '확인');
    expect(confirmAction.onPressed, isNull);

    final item = AvatarCatalog.find('head_beanie')!;
    actionResult.complete(
      AvatarShopActionResult(
        status: AvatarShopActionStatus.purchased,
        state: AvatarShopState(
          gems: 300,
          ownedItemIds: <String>{item.id},
          equipped: <AvatarDecorationSlot, String>{item.slot: item.id},
          hasAllAccess: false,
        ),
      ),
    );
    await tester.pump();
    AppToast.dismiss();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpDialog(
  WidgetTester tester, {
  required AvatarShopState state,
  required AvatarItemAction onItemAction,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    EasyLocalization(
      supportedLocales: const [Locale('ko')],
      path: 'assets/translations',
      fallbackLocale: const Locale('ko'),
      startLocale: const Locale('ko'),
      assetLoader: const _AvatarShopAssetLoader(),
      child: Builder(
        builder: (context) => MaterialApp(
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.appLocalizationDelegates,
          theme: ThemeData.dark(),
          home: AvatarShopDialog(
            level: 2,
            initialState: state,
            onItemAction: onItemAction,
            onUnequip: (slot) async => AvatarShopActionResult(
              status: AvatarShopActionStatus.unequipped,
              state: state,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _AvatarShopAssetLoader extends AssetLoader {
  const _AvatarShopAssetLoader();

  @override
  Future<Map<String, dynamic>> load(String path, Locale locale) {
    return Future.value({
      'common': {'confirm': '확인'},
      'garden': {
        'avatar_shop_kicker': '아바타 상점',
        'avatar_shop_title': '원석 옷장',
        'avatar_shop_desc': '몰두 젬으로 장식을 해금하고\n원석을 꾸며 보세요.',
        'avatar_preview_semantics': '현재 꾸민 원석',
        'avatar_admin_access': '관리자 · 모든 장식 무료 사용',
        'avatar_admin_free': '관리자 무료 사용',
        'avatar_gems': '보유 젬 {}',
        'avatar_slot_back': '등 장식',
        'avatar_slot_neck': '목 장식',
        'avatar_slot_head': '머리 장식',
        'avatar_slot_face': '얼굴 장식',
        'avatar_unequip_btn': '해제',
        'avatar_buy_btn': '해금하기',
        'avatar_purchase_success': '장식을 해금하고 장착했습니다!',
        'avatar_equip_success': '장식을 장착했습니다!',
        'avatar_unequip_success': '장식을 해제했습니다.',
        'not_enough_gems': '젬이 부족합니다!',
        'equip_btn': '적용하기',
        'buy_btn': '해금하기 ({} 💎)',
        for (final item in AvatarCatalog.items)
          item.nameKey.split('.').last: item.id,
      },
    });
  }
}
