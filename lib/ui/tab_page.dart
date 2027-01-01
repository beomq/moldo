import 'package:material_ui/material_ui.dart';
import 'package:moldo/core/ios_home_widget_service.dart';
import 'package:moldo/ui/timer/timer_screen.dart';
import 'package:moldo/ui/my_page/my_page_screen.dart';
import 'package:moldo/ui/garden/garden_screen.dart';
import 'package:moldo/ui/social/group_notice_host.dart';
import 'package:moldo/ui/social/social_feed_screen.dart';
import 'package:moldo/ui/widget/sega_bottom_nav.dart';
import 'package:easy_localization/easy_localization.dart';

class TabPage extends StatefulWidget {
  const TabPage({super.key});

  @override
  State<TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<TabPage> {
  int _currentIndex = 0;
  Duration? totalStudyTime;
  Duration? minBreakTime;
  Duration? maxBreakTime;
  String? presetType;
  bool _isTimerRunning = false;
  late int _widgetStartSettingsRequest;

  @override
  void initState() {
    super.initState();
    _widgetStartSettingsRequest =
        IosHomeWidgetService.startSettingsRequests.value;
    IosHomeWidgetService.startSettingsRequests.addListener(
      _handleWidgetStartSettingsRequest,
    );
  }

  void _handleWidgetStartSettingsRequest() {
    if (!mounted) return;
    setState(() {
      _widgetStartSettingsRequest =
          IosHomeWidgetService.startSettingsRequests.value;
      _currentIndex = 0;
    });
  }

  @override
  void dispose() {
    IosHomeWidgetService.startSettingsRequests.removeListener(
      _handleWidgetStartSettingsRequest,
    );
    super.dispose();
  }

  void _onStudyStart(
      Duration total, Duration min, Duration max, String preset) {
    setState(() {
      totalStudyTime = total;
      minBreakTime = min;
      maxBreakTime = max;
      presetType = preset;
      _currentIndex = 0;
    });
  }

  void _onMyPage() {
    setState(() {
      _currentIndex = 3; // My Page is index 3
    });
  }

  void _onGarden() {
    setState(() {
      _currentIndex = 2; // Garden is index 2
    });
  }

  @override
  Widget build(BuildContext context) {
    // 다국어 실시간 갱신을 위해 BuildContext locale 구독
    context.locale;

    return GroupNoticeHost(
      onOpen: () => setState(() => _currentIndex = 1),
      child: _buildTabs(context),
    );
  }

  Widget _buildTabs(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          TimerScreen(
            isActive: _currentIndex == 0,
            totalStudyTime: totalStudyTime ?? const Duration(),
            minBreakTime: minBreakTime ?? const Duration(),
            maxBreakTime: maxBreakTime ?? const Duration(),
            presetType: presetType ?? 'study',
            onMyPage: _onMyPage,
            onGarden: _onGarden,
            onStudyStart: _onStudyStart,
            openStartSettingsRequest: _widgetStartSettingsRequest,
            onStatusChanged: (isRunning) {
              if (_isTimerRunning != isRunning) {
                setState(() {
                  _isTimerRunning = isRunning;
                });
              }
            },
          ),
          const SocialFeedScreen(),
          const GardenScreen(),
          MyPageScreen(isActive: _currentIndex == 3),
        ],
      ),
      bottomNavigationBar: SegaBottomNav(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        items: [
          SegaBottomNavItem(label: context.tr('tab.timer')),
          SegaBottomNavItem(label: context.tr('tab.square')),
          SegaBottomNavItem(label: context.tr('tab.garden')),
          SegaBottomNavItem(label: context.tr('tab.mypage')),
        ],
      ),
    );
  }
}
