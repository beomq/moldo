import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/avatar_shop_repository.dart';
import 'package:moldo/ui/my_page/widget/avatar_preview.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

typedef AvatarItemAction = Future<AvatarShopActionResult> Function(
  AvatarDecoration item,
);
typedef AvatarUnequipAction = Future<AvatarShopActionResult> Function(
  AvatarDecorationSlot slot,
);

class AvatarShopDialog extends StatefulWidget {
  const AvatarShopDialog({
    super.key,
    required this.level,
    required this.initialState,
    required this.onItemAction,
    required this.onUnequip,
  });

  final int level;
  final AvatarShopState initialState;
  final AvatarItemAction onItemAction;
  final AvatarUnequipAction onUnequip;

  @override
  State<AvatarShopDialog> createState() => _AvatarShopDialogState();
}

class _AvatarShopDialogState extends State<AvatarShopDialog> {
  late AvatarShopState _state = widget.initialState;
  String? _busyItemId;

  @override
  void didUpdateWidget(covariant AvatarShopDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 열려 있는 동안 정산이나 동기화가 잔액을 바꿀 수 있다.
    if (widget.initialState != oldWidget.initialState) {
      _state = widget.initialState;
    }
  }

  SegaColorTokens get _c =>
      SegaColorTokens.forBrightness(Theme.of(context).brightness);

  @override
  Widget build(BuildContext context) {
    final hasActionInFlight = _busyItemId != null;
    return PopScope(
      canPop: !hasActionInFlight,
      child: SegaDialog(
        kicker: context.tr('garden.avatar_shop_kicker'),
        title: context.tr('garden.avatar_shop_title'),
        showCloseButton: !hasActionInFlight,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegaCard(
              backgroundColor: _c.neutralPrimarySoft,
              padding: const EdgeInsets.all(SegaSpacing.sm),
              child: Column(
                children: [
                  SizedBox(
                    width: 104,
                    height: 104,
                    child: AvatarPreview(
                      level: widget.level,
                      equipped: _state.equipped,
                      semanticLabel:
                          context.tr('garden.avatar_preview_semantics'),
                    ),
                  ),
                  const SizedBox(height: SegaSpacing.sm),
                  Text(
                    context.tr('garden.avatar_shop_desc'),
                    textAlign: TextAlign.center,
                    style: SegaTextStyles.bodySmall.copyWith(
                      color: _c.bodySubtle,
                    ),
                  ),
                  const SizedBox(height: SegaSpacing.xs),
                  Text(
                    _state.hasAllAccess
                        ? context.tr('garden.avatar_admin_access')
                        : context.tr(
                            'garden.avatar_gems',
                            args: [_state.gems.toString()],
                          ),
                    style: SegaTextStyles.pixelCaption.copyWith(
                      color: _state.hasAllAccess ? _c.fgCyan : _c.fgPurple,
                    ),
                  ),
                ],
              ),
            ),
            for (final slot in AvatarDecorationSlot.values) ...[
              const SizedBox(height: SegaSpacing.lg),
              Text(
                context.tr('garden.avatar_slot_${slot.storageKey}'),
                style: SegaTextStyles.pixelLabel.copyWith(color: _c.heading),
              ),
              const SizedBox(height: SegaSpacing.sm),
              for (final item in AvatarCatalog.itemsFor(slot))
                Padding(
                  padding: const EdgeInsets.only(bottom: SegaSpacing.sm),
                  child: _itemCard(item),
                ),
            ],
          ],
        ),
        actions: [
          SegaButton(
            label: context.tr('common.confirm'),
            variant: SegaButtonVariant.secondary,
            onPressed: hasActionInFlight ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _itemCard(AvatarDecoration item) {
    final isEquipped = _state.equipped[item.slot] == item.id;
    final isOwned = _state.owns(item.id);
    final hasActionInFlight = _busyItemId != null;
    final previewEquipment =
        Map<AvatarDecorationSlot, String>.from(_state.equipped)
          ..[item.slot] = item.id;

    return SegaCard(
      key: ValueKey('avatar_item_${item.id}'),
      backgroundColor:
          isEquipped ? _c.neutralPrimaryMedium : _c.neutralPrimarySoft,
      padding: const EdgeInsets.symmetric(
        horizontal: SegaSpacing.sm,
        vertical: SegaSpacing.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: AvatarPreview(
              level: widget.level,
              equipped: previewEquipment,
            ),
          ),
          const SizedBox(width: SegaSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(item.nameKey),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SegaTextStyles.caption.copyWith(
                    color: _c.heading,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: SegaSpacing.xxs),
                Text(
                  _state.hasAllAccess
                      ? context.tr('garden.avatar_admin_free')
                      : '💎 ${item.price}',
                  style: SegaTextStyles.pixelCaption.copyWith(
                    color: _c.bodySubtle,
                  ),
                ),
                const SizedBox(height: SegaSpacing.xs),
                Align(
                  alignment: Alignment.centerRight,
                  child: SegaButton(
                    key: ValueKey('avatar_action_${item.id}'),
                    label: _buttonLabel(
                      isEquipped: isEquipped,
                      isOwned: isOwned,
                      item: item,
                    ),
                    variant: isEquipped
                        ? SegaButtonVariant.tertiary
                        : SegaButtonVariant.secondary,
                    size: SegaButtonSize.xs,
                    onPressed: hasActionInFlight
                        ? null
                        : () => _handleAction(item, isEquipped),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _buttonLabel({
    required bool isEquipped,
    required bool isOwned,
    required AvatarDecoration item,
  }) {
    if (isEquipped) return context.tr('garden.avatar_unequip_btn');
    if (isOwned) return context.tr('garden.equip_btn');
    return context.tr('garden.avatar_buy_btn');
  }

  Future<void> _handleAction(
    AvatarDecoration item,
    bool isEquipped,
  ) async {
    if (_busyItemId != null) return;
    setState(() => _busyItemId = item.id);
    try {
      final result = isEquipped
          ? await widget.onUnequip(item.slot)
          : await widget.onItemAction(item);
      if (!mounted) return;
      setState(() => _state = result.state);
      switch (result.status) {
        case AvatarShopActionStatus.insufficientGems:
          AppToast.show(
            context,
            context.tr('garden.not_enough_gems'),
            type: AppToastType.error,
          );
          break;
        case AvatarShopActionStatus.purchased:
          AppToast.show(
            context,
            context.tr('garden.avatar_purchase_success'),
            type: AppToastType.success,
          );
          break;
        case AvatarShopActionStatus.equipped:
          AppToast.show(
            context,
            context.tr('garden.avatar_equip_success'),
            type: AppToastType.success,
          );
          break;
        case AvatarShopActionStatus.unequipped:
          AppToast.show(
            context,
            context.tr('garden.avatar_unequip_success'),
            type: AppToastType.info,
          );
          break;
      }
    } finally {
      if (mounted) setState(() => _busyItemId = null);
    }
  }
}
