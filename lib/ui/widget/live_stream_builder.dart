import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/sega_button.dart';

/// 화면이 다시 그려져도 구독을 유지하는 StreamBuilder.
///
/// [queryKey]가 바뀔 때만 [create]로 스트림을 새로 만든다. build 안에서
/// 스트림을 만들어 StreamBuilder에 넘기면 매번 다시 구독하면서 화면이
/// 로딩 상태로 돌아가므로, 서버 스트림에는 이 위젯을 쓴다.
class LiveStreamBuilder<T> extends StatefulWidget {
  const LiveStreamBuilder({
    super.key,
    required this.queryKey,
    required this.create,
    required this.builder,
    this.errorBuilder,
  });

  final Object queryKey;
  final Stream<T> Function() create;
  final AsyncWidgetBuilder<T> builder;

  /// 보여 줄 데이터 없이 실패했을 때의 화면. 기본값은 [LoadFailureView]다.
  final Widget Function(BuildContext context, Object error, VoidCallback retry)?
      errorBuilder;

  @override
  State<LiveStreamBuilder<T>> createState() => _LiveStreamBuilderState<T>();
}

class _LiveStreamBuilderState<T> extends State<LiveStreamBuilder<T>> {
  late Stream<T> _stream = widget.create();

  @override
  void didUpdateWidget(LiveStreamBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.queryKey != widget.queryKey) _stream = widget.create();
  }

  void _retry() => setState(() => _stream = widget.create());

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
        stream: _stream,
        builder: (context, snapshot) {
          final error = snapshot.error;
          if (error != null && !snapshot.hasData) {
            return widget.errorBuilder?.call(context, error, _retry) ??
                LoadFailureView(message: '$error', onRetry: _retry);
          }
          return widget.builder(context, snapshot);
        },
      );
}

class LoadFailureView extends StatelessWidget {
  const LoadFailureView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SegaSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, size: 40, color: c.bodySubtle),
            const SizedBox(height: SegaSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: SegaTextStyles.bodySmall.copyWith(color: c.body),
            ),
            const SizedBox(height: SegaSpacing.sm),
            SegaButton(
              label: 'focus_ui.retry'.tr(),
              size: SegaButtonSize.sm,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}
