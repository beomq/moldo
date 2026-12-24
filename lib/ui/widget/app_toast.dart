import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

enum AppToastType { success, error, info }

/// Overlay 기반 토스트. 모달/다이얼로그 위에도 보인다.
class AppToast {
  AppToast._();

  static OverlayEntry? _current;
  static Timer? _dismissTimer;

  static void show(BuildContext context, String message,
      {AppToastType type = AppToastType.info}) {
    final overlay = Overlay.of(context, rootOverlay: true);
    dismiss();

    final entry = OverlayEntry(
      builder: (ctx) => _ToastWidget(message: message, type: type),
    );
    _current = entry;
    overlay.insert(entry);

    _dismissTimer = Timer(const Duration(milliseconds: 2500), () {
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
  const _ToastWidget({required this.message, required this.type});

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
    return Positioned(
      bottom: MediaQuery.of(context).viewInsets.bottom + 60,
      left: 24 + insets.left,
      right: 24 + insets.right,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _opacity,
          duration: const Duration(milliseconds: 250),
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
              child: Text(
                widget.message,
                textAlign: TextAlign.center,
                style: SegaTextStyles.caption.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
