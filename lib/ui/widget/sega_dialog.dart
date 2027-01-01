import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/sega_button.dart';

/// Sega Design System dialog.
///
/// - 0px radius, 2px borderDefault
/// - rainbow ring shadow
/// - header / body / footer structure
/// - body는 자동으로 스크롤되며, 전체 다이얼로그 높이를 화면에 맞춘다.
class SegaDialog extends StatelessWidget {
  final String? kicker;
  final String title;
  final TextStyle titleStyle;
  final Widget body;
  final List<Widget>? actions;
  final bool showCloseButton;

  const SegaDialog({
    super.key,
    this.kicker,
    required this.title,
    this.titleStyle = SegaTextStyles.pixelH4,
    required this.body,
    this.actions,
    this.showCloseButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return Dialog(
      backgroundColor: c.neutralPrimary,
      elevation: 0,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: SegaSpacing.md,
        vertical: SegaSpacing.lg,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: maxHeight,
          maxWidth: 560,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: c.neutralPrimary,
            border: Border.all(
              color: c.borderDefault.withValues(alpha: 0.55),
              width: SegaSpacing.borderEmphasis,
            ),
            boxShadow: SegaShadows.softRing(c),
          ),
          child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Container(
                    padding: const EdgeInsets.fromLTRB(
                      SegaSpacing.md,
                      SegaSpacing.md,
                      SegaSpacing.sm,
                      SegaSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: c.borderDefault.withValues(alpha: 0.45),
                          width: SegaSpacing.borderEmphasis,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (kicker != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: SegaSpacing.xxs),
                                  child: Text(
                                    kicker!.toUpperCase(),
                                    style: SegaTextStyles.kicker.copyWith(
                                      color: c.bodySubtle,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              Text(
                                title,
                                style: titleStyle.copyWith(color: c.heading),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 2,
                              ),
                            ],
                          ),
                        ),
                        if (showCloseButton)
                          SegaButton(
                            label: '',
                            variant: SegaButtonVariant.ghost,
                            size: SegaButtonSize.xs,
                            icon: Icon(Icons.close, color: c.heading),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                      ],
                    ),
                  ),
                  // Body (scrollable)
                  Flexible(
                    child: SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.all(SegaSpacing.md),
                        child: DefaultTextStyle(
                          style: SegaTextStyles.body.copyWith(color: c.body),
                          child: body,
                        ),
                      ),
                    ),
                  ),
                  // Footer
                  if (actions != null && actions!.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(SegaSpacing.md),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: c.borderDefault.withValues(alpha: 0.45),
                            width: SegaSpacing.borderEmphasis,
                          ),
                        ),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: SegaSpacing.sm,
                        runSpacing: SegaSpacing.sm,
                        children: actions!,
                      ),
                    ),
                ],
              )),
        ),
      ),
    );
  }
}

/// 간단한 확인/취소 다이얼로그.
class SegaConfirmDialog extends StatelessWidget {
  final String title;
  final String content;
  final String? confirmText;
  final String? cancelText;
  final bool isDangerous;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;

  const SegaConfirmDialog({
    super.key,
    required this.title,
    required this.content,
    this.confirmText,
    this.cancelText,
    this.isDangerous = false,
    this.onConfirm,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return SegaDialog(
      title: title,
      body: Text(content),
      actions: [
        SegaButton(
          label: cancelText ?? 'common.cancel'.tr(),
          variant: SegaButtonVariant.ghost,
          onPressed: () {
            Navigator.of(context).pop();
            onCancel?.call();
          },
        ),
        SegaButton(
          label: confirmText ?? 'common.confirm'.tr(),
          variant:
              isDangerous ? SegaButtonVariant.danger : SegaButtonVariant.brand,
          onPressed: () {
            Navigator.of(context).pop();
            onConfirm?.call();
          },
        ),
      ],
    );
  }

  static Future<void> show({
    required BuildContext context,
    required String title,
    required String content,
    String? confirmText,
    String? cancelText,
    bool isDangerous = false,
    VoidCallback? onConfirm,
    VoidCallback? onCancel,
  }) {
    return showDialog(
      context: context,
      barrierColor: SegaColorTokens.forBrightness(Theme.of(context).brightness)
          .dark
          .withValues(alpha: 0.6),
      builder: (_) => SegaConfirmDialog(
        title: title,
        content: content,
        confirmText: confirmText,
        cancelText: cancelText,
        isDangerous: isDangerous,
        onConfirm: onConfirm,
        onCancel: onCancel,
      ),
    );
  }
}
