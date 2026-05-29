import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_colors.dart';

enum AppToastType { success, error, info }

/// Overlay 기반 토스트. 모달/다이얼로그 위에도 보인다.
class AppToast {
  AppToast._();

  static OverlayEntry? _current;

  static void show(BuildContext context, String message,
      {AppToastType type = AppToastType.info}) {
    final overlay = Overlay.of(context, rootOverlay: true);
    _current?.remove();
    _current = null;

    final entry = OverlayEntry(
      builder: (ctx) => _ToastWidget(message: message, type: type),
    );
    _current = entry;
    overlay.insert(entry);

    Future.delayed(const Duration(milliseconds: 2500), () {
      if (_current == entry) {
        entry.remove();
        _current = null;
      }
    });
  }

  static Color colorFor(AppToastType type) {
    switch (type) {
      case AppToastType.success:
        return AppColors.secondary;
      case AppToastType.error:
        return AppColors.error;
      case AppToastType.info:
        return AppColors.primary;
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
    final color = AppToast.colorFor(widget.type);
    return Positioned(
      bottom: MediaQuery.of(context).viewInsets.bottom + 60,
      left: 24,
      right: 24,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _opacity,
          duration: const Duration(milliseconds: 250),
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color, width: 1.5),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4), blurRadius: 12),
                ],
              ),
              child: Text(
                widget.message,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: color, fontSize: 13, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
