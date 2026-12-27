import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

enum AppToastType { success, error, info }

/// 토스트 안의 버튼. 누르면 토스트가 먼저 사라지고 [onPressed]를 부른다.
typedef AppToastAction = ({String label, VoidCallback onPressed});

/// Overlay 기반 토스트. 모달/다이얼로그 위에도 보인다.
class AppToast {
  AppToast._();

  static OverlayEntry? _current;
  static Timer? _dismissTimer;

  /// [action]이 있으면 누를 시간을 주려고 더 오래 보인다.
  static void show(BuildContext context, String message,
      {AppToastType type = AppToastType.info, AppToastAction? action}) {
    final overlay = Overlay.of(context, rootOverlay: true);
    dismiss();

    final entry = OverlayEntry(
      builder: (ctx) =>
          _ToastWidget(message: message, type: type, action: action),
    );
    _current = entry;
    overlay.insert(entry);

    final duration = action == null
        ? const Duration(milliseconds: 2500)
        : const Duration(seconds: 5);
    _dismissTimer = Timer(duration, () {
      if (_current == entry) {
        entry.remove();
        _current = null;
        _dismissTimer = null;
      }
    });
  }

  static void dismiss() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    _current?.remove();
    _current = null;
  }

  static Color colorFor(AppToastType type,
      [Brightness brightness = Brightness.dark]) {
    final c = SegaColorTokens.forBrightness(brightness);
    switch (type) {
      case AppToastType.success:
        return c.success;
      case AppToastType.error:
        return c.danger;
      case AppToastType.info:
        return c.brand;
    }
  }
}

class _ToastWidget extends StatefulWidget {
  final String message;
  final AppToastType type;
  final AppToastAction? action;
  const _ToastWidget({required this.message, required this.type, this.action});

  @override
  State<_ToastWidget> createState() => _ToastWidgetState();
}

class _ToastWidgetState extends State<_ToastWidget> {
  double _opacity = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _opacity = 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final color = AppToast.colorFor(widget.type, brightness);
    final c = SegaColorTokens.forBrightness(brightness);
    final insets = MediaQuery.paddingOf(context);
    final action = widget.action;
    final message = Text(
      widget.message,
      textAlign: action == null ? TextAlign.center : TextAlign.start,
      style: SegaTextStyles.caption.copyWith(
        color: color,
        fontWeight: FontWeight.bold,
      ),
    );
    return Positioned(
      bottom: MediaQuery.of(context).viewInsets.bottom + 60,
      left: 24 + insets.left,
      right: 24 + insets.right,
      child: AnimatedOpacity(
        opacity: _opacity,
        duration: const Duration(milliseconds: 250),
        // 버튼만 눌리고, 나머지는 뒤 화면으로 누름을 넘긴다.
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.neutralPrimaryStrong,
                      borderRadius: BorderRadius.zero,
                      border: Border.all(
                        color: color.withValues(alpha: 0.5),
                        width: SegaSpacing.borderDefault,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: c.black.withValues(alpha: 0.4),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: (action == null
                        ? const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12)
                        : const EdgeInsets.fromLTRB(16, 4, 4, 4)) +
                    const EdgeInsets.all(SegaSpacing.borderDefault),
                child: Row(
                  children: [
                    Expanded(child: IgnorePointer(child: message)),
                    if (action != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(64, 48),
                        ),
                        onPressed: () {
                          AppToast.dismiss();
                          action.onPressed();
                        },
                        child: Text(action.label),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
