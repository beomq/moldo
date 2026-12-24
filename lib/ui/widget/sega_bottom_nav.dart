import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/theme/app_colors.dart';

/// Sega Design System bottom navigation bar.
///
/// 하단 탭을 Sega 색상/타이포그래피로 스타일링.
class SegaBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<SegaBottomNavItem> items;

  const SegaBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      height: 60 + bottomPadding,
      decoration: BoxDecoration(
        color: c.neutralPrimaryStrong,
        border: Border(
          top: BorderSide(
              color: c.borderDefault.withValues(alpha: 0.15), width: 1.5),
        ),
        boxShadow: [
          BoxShadow(
            color: c.dark.withValues(alpha: 0.3),
            blurRadius: 0,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: List.generate(items.length, (index) {
            final item = items[index];
            final selected = index == currentIndex;
            return Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(index),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: selected ? 22 : 6,
                      height: 6,
                      margin: const EdgeInsets.only(bottom: 5),
                      decoration: BoxDecoration(
                        color: selected
                            ? c.brand
                            : c.heading.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                    ),
                    Text(
                      item.label,
                      style: TextStyle(
                        fontFamily: 'NeoDunggeunmoPro',
                        fontSize: selected ? 12 : 11,
                        letterSpacing: 1.2,
                        color: selected ? c.brandMedium : c.bodySubtle,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class SegaBottomNavItem {
  final String label;

  const SegaBottomNavItem({required this.label});
}
