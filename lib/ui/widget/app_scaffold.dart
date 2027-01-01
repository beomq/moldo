import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_spacing.dart';

/// 모든 화면이 함께 쓰는 골격. 앱바와 안전 영역을 같은 방식으로 처리한다.
///
/// 앱바의 색과 글꼴은 테마의 `appBarTheme`에서 정한다.
/// 스크롤되는 내용이 홈 표시줄 뒤까지 이어지도록 [body]의 아래쪽 안전 영역은 남겨 둔다.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.bottom,
    this.floatingActionButton,
    this.backIcon = Icons.arrow_back_ios_new_rounded,
  });

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Widget? floatingActionButton;
  final IconData backIcon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: (ModalRoute.canPopOf(context) ?? false)
            ? IconButton(
                icon: Icon(backIcon, size: 20),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.maybePop(context),
              )
            : null,
        title: Text(title),
        actions: actions,
        bottom: bottom,
      ),
      body: SafeArea(bottom: false, child: body),
      floatingActionButton: floatingActionButton,
    );
  }
}

/// 카드를 같은 여백으로 쌓는 스크롤 본문. 펼친 Duo나 태블릿처럼 넓으면
/// [secondary]를 옆 단으로 보낸다.
class AppPageBody extends StatelessWidget {
  const AppPageBody({
    super.key,
    required this.primary,
    this.secondary = const [],
  });

  /// 두 단으로 나눌 수 있는 가장 좁은 폭.
  static const double twoColumnMinWidth = 720;
  static const double columnMaxWidth = 560;

  static bool fitsTwoColumns(double width) => width >= twoColumnMinWidth;

  /// 내용이 지나치게 늘어나지 않도록 제한하는 폭.
  static double maxWidthFor({required bool twoColumns}) =>
      twoColumns ? columnMaxWidth * 2 + SegaSpacing.md : columnMaxWidth;

  /// 떠 있는 단추가 차지하는 높이. 단추와 화면 끝 사이의 여백을 포함한다.
  static const double _floatingButtonRoom = 56 + kFloatingActionButtonMargin;

  /// 홈 표시줄과 떠 있는 단추까지 고려한 스크롤 본문의 여백.
  static EdgeInsets paddingOf(BuildContext context) {
    final hasFloatingButton =
        Scaffold.maybeOf(context)?.hasFloatingActionButton ?? false;
    return const EdgeInsets.all(SegaSpacing.sm) +
        EdgeInsets.only(
          bottom: MediaQuery.paddingOf(context).bottom +
              (hasFloatingButton ? _floatingButtonRoom : 0),
        );
  }

  final List<Widget> primary;
  final List<Widget> secondary;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns =
            secondary.isNotEmpty && fitsTwoColumns(constraints.maxWidth);
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: paddingOf(context),
          child: Center(
            child: ConstrainedBox(
              constraints:
                  BoxConstraints(maxWidth: maxWidthFor(twoColumns: twoColumns)),
              child: twoColumns
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: SegaSpacing.md,
                      children: [
                        Expanded(child: _column(primary)),
                        Expanded(child: _column(secondary)),
                      ],
                    )
                  : _column([...primary, ...secondary]),
            ),
          ),
        );
      },
    );
  }

  Widget _column(List<Widget> cards) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: SegaSpacing.md,
        children: cards,
      );
}

/// 같은 모양의 카드를 늘어놓는 목록. 펼친 Duo나 태블릿처럼 넓으면 한 줄에 두 장씩 놓는다.
class AppCardList extends StatelessWidget {
  const AppCardList({
    super.key,
    this.header,
    required this.itemCount,
    required this.itemBuilder,
  });

  /// 카드 위에 전체 폭으로 놓는 머리말.
  final Widget? header;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = AppPageBody.fitsTwoColumns(constraints.maxWidth);
        final columns = twoColumns ? 2 : 1;
        final headerCount = header == null ? 0 : 1;
        final sideMargin = (constraints.maxWidth -
                AppPageBody.maxWidthFor(twoColumns: twoColumns)) /
            2;
        return ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: AppPageBody.paddingOf(context) +
              EdgeInsets.symmetric(
                  horizontal: math.max(0, sideMargin - SegaSpacing.sm)),
          itemCount: headerCount + (itemCount / columns).ceil(),
          separatorBuilder: (_, __) => const SizedBox(height: SegaSpacing.sm),
          itemBuilder: (context, index) {
            if (index < headerCount) return header;
            final first = (index - headerCount) * columns;
            if (!twoColumns) return itemBuilder(context, first);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: SegaSpacing.md,
              children: [
                Expanded(child: itemBuilder(context, first)),
                Expanded(
                  child: first + 1 < itemCount
                      ? itemBuilder(context, first + 1)
                      : const SizedBox.shrink(),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
