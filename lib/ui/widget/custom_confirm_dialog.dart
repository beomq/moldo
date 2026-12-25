import 'package:material_ui/material_ui.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

/// 하위호환용 확인 다이얼로그.
///
/// 낸부 구현은 [SegaConfirmDialog]로 위임한다.
@Deprecated('Use SegaConfirmDialog from design_system.dart instead')
class CustomConfirmDialog extends StatelessWidget {
  final String title;
  final String content;
  final String confirmText;
  final String cancelText;
  final VoidCallback onConfirm;
  final VoidCallback? onCancel;
  final bool isDangerous;

  const CustomConfirmDialog({
    super.key,
    required this.title,
    required this.content,
    required this.confirmText,
    this.cancelText = '취소',
    required this.onConfirm,
    this.onCancel,
    this.isDangerous = false,
  });

  static Future<void> show({
    required BuildContext context,
    required String title,
    required String content,
    required String confirmText,
    String cancelText = '취소',
    required VoidCallback onConfirm,
    VoidCallback? onCancel,
    bool isDangerous = false,
  }) {
    return SegaConfirmDialog.show(
      context: context,
      title: title,
      content: content,
      confirmText: confirmText,
      cancelText: cancelText,
      isDangerous: isDangerous,
      onConfirm: onConfirm,
      onCancel: onCancel,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SegaConfirmDialog(
      title: title,
      content: content,
      confirmText: confirmText,
      cancelText: cancelText,
      isDangerous: isDangerous,
      onConfirm: onConfirm,
      onCancel: onCancel,
    );
  }
}
