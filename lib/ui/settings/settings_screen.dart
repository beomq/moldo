import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/group_notice.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _viewModel = SettingsViewModel();
  bool _isRealtimeNotiEnabled = true;
  bool _isMorningReminderEnabled = true;
  Map<String, bool> _groupNotices = const {};
  bool _isChangingMorningReminder = false;
  ThemeMode _themeMode = ThemeMode.system;
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    _loadRealtimeNoti();
    _loadMorningReminder();
    _loadGroupNotices();
    _loadAppVersion();
    _themeMode = _viewModel.currentThemeMode;
  }

  Future<void> _loadRealtimeNoti() async {
    final enabled = await _viewModel.isRealtimeNotificationEnabled();
    if (mounted) {
      setState(() => _isRealtimeNotiEnabled = enabled);
    }
  }

  Future<void> _changeRealtimeNoti(bool value) async {
    final result = await _viewModel.setRealtimeNotificationEnabled(value);
    if (!mounted) return;
    setState(() => _isRealtimeNotiEnabled = result);
    final message = result
        ? 'settings.live_notification_enabled'
        : value
            ? 'settings.live_notification_denied'
            : 'settings.live_notification_disabled';
    AppToast.show(
      context,
      context.tr(message),
      type: value && !result ? AppToastType.error : AppToastType.success,
    );
  }

  bool _isGroupNoticeOn(String key) => _groupNotices[key] ?? true;

  Future<void> _loadGroupNotices() async {
    final settings = await _viewModel.groupNoticeSettings();
    if (mounted) setState(() => _groupNotices = settings);
  }

  Future<void> _changeGroupNotice(String key, bool value) async {
    setState(() => _groupNotices = {..._groupNotices, key: value});
    final arrives = await _viewModel.setGroupNotice(key, value);
    if (!mounted || arrives) return;
    AppToast.show(context, context.tr('group_notice.blocked'),
        type: AppToastType.error);
  }

  Future<void> _loadMorningReminder() async {
    final enabled = await _viewModel.isMorningReminderEnabled();
    if (mounted) {
      setState(() => _isMorningReminderEnabled = enabled);
    }
  }

  Future<void> _changeMorningReminder(bool value) async {
    setState(() {
      _isMorningReminderEnabled = value;
      _isChangingMorningReminder = true;
    });
    String? problem;
    try {
      if (!await _viewModel.setMorningReminderEnabled(value)) {
        problem = 'settings.morning_reminder_blocked';
      }
    } on Object catch (error) {
      debugPrint('[MorningReminder] 설정 실패: $error');
      problem = 'settings.morning_reminder_failed';
      _isMorningReminderEnabled = !value;
    }
    if (!mounted) return;
    setState(() => _isChangingMorningReminder = false);
    if (problem != null) {
      AppToast.show(context, context.tr(problem), type: AppToastType.error);
    }
  }

  Future<void> _loadAppVersion() async {
    final version = await _viewModel.appVersion();
    if (mounted) {
      setState(() => _appVersion = version);
    }
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    await _viewModel.setThemeMode(mode);
    if (mounted) {
      setState(() => _themeMode = mode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return AppScaffold(
      title: context.tr('settings.title'),
      body: AppPageBody(
        primary: [
          // 1. 일반 설정 섹션
          _buildSection(
            title: context.tr('settings.general_settings'),
            c: c,
            children: [
              // 언어 설정 카드
              _buildSelectionSettingCard(
                icon: Icons.language_rounded,
                title: context.tr('main.app_language_label'),
                description: context.tr('main.app_language_desc'),
                backgroundColor: c.neutralPrimaryMedium,
                border: Border.all(color: c.borderBrand, width: 1),
                choices: [
                  _buildLanguageButton('ko', 'settings_copy.ko'.tr()),
                  _buildLanguageButton('en', 'English'),
                ],
              ),
              const SizedBox(height: SegaSpacing.sm),

              // 테마 모드 설정 카드
              _buildSelectionSettingCard(
                icon: Icons.brightness_6_rounded,
                title: context.tr('settings.theme_label'),
                description: context.tr('settings.theme_desc'),
                backgroundColor: c.neutralPrimaryMedium,
                border: Border.all(color: c.borderBrand, width: 1),
                choices: [
                  _buildThemeButton(
                    ThemeMode.system,
                    context.tr('settings.theme_system'),
                  ),
                  _buildThemeButton(
                    ThemeMode.light,
                    context.tr('settings.theme_light'),
                  ),
                  _buildThemeButton(
                    ThemeMode.dark,
                    context.tr('settings.theme_dark'),
                  ),
                ],
              ),

              const SizedBox(height: SegaSpacing.sm),

              // 실시간(진행 중) 알림 카드
              _buildSettingCard(
                backgroundColor: c.neutralPrimaryMedium,
                border: Border.all(color: c.borderBrand, width: 1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSwitch(
                      icon: Icons.notifications_active_rounded,
                      label: context.tr('settings.live_notification_label'),
                      description:
                          context.tr('settings.live_notification_desc'),
                      value: _isRealtimeNotiEnabled,
                      onChanged: _changeRealtimeNoti,
                    ),
                    const SizedBox(height: SegaSpacing.sm),
                    _buildSwitch(
                      key: const ValueKey('morning_reminder_switch'),
                      icon: Icons.wb_sunny_rounded,
                      label: context.tr('settings.morning_reminder_label'),
                      description: context.tr('settings.morning_reminder_desc'),
                      value: _isMorningReminderEnabled,
                      onChanged: _isChangingMorningReminder
                          ? null
                          : _changeMorningReminder,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: SegaSpacing.sm),

              // 모임 알림 카드
              _buildSettingCard(
                backgroundColor: c.neutralPrimaryMedium,
                border: Border.all(color: c.borderBrand, width: 1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildGroupNoticeSwitch(
                      groupNoticesEnabledKey,
                      icon: Icons.groups_rounded,
                      name: 'all',
                    ),
                    for (final (kind, icon) in const [
                      (GroupNoticeKind.joinRequest, Icons.person_add_rounded),
                      (GroupNoticeKind.joinApproved, Icons.how_to_reg_rounded),
                      (GroupNoticeKind.meetStart, Icons.alarm_rounded),
                    ]) ...[
                      const SizedBox(height: SegaSpacing.sm),
                      _buildGroupNoticeSwitch(
                        kind.settingKey,
                        icon: icon,
                        name: kind.id,
                        isAvailable: _isGroupNoticeOn(groupNoticesEnabledKey),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
        secondary: [
          // 2. 계정 설정 섹션
          _buildSection(
            title: context.tr('settings.account_settings'),
            c: c,
            children: [
              // 계정 행동 카드 (로그아웃 / 회원탈퇴)
              _buildSettingCard(
                backgroundColor: c.neutralPrimaryMedium,
                border: Border.all(color: c.borderPurple, width: 1),
                child: Column(
                  children: [
                    _buildAccountOption(
                      icon: Icons.logout_rounded,
                      title: context.tr('main.logout'),
                      color: c.heading,
                      onTap: () {
                        final navigator = Navigator.of(context);
                        SegaConfirmDialog.show(
                          context: context,
                          title: context.tr('main.logout'),
                          content: context.tr('main.logout_confirm'),
                          confirmText: context.tr('main.logout'),
                          onConfirm: () async {
                            await _viewModel.logout();
                            navigator.popUntil((route) => route.isFirst);
                          },
                        );
                      },
                    ),
                    Divider(color: c.borderDefaultSubtle, height: 24),
                    _buildAccountOption(
                      icon: Icons.no_accounts_rounded,
                      title: context.tr('main.unregister'),
                      color: c.fgDanger,
                      onTap: () {
                        final navigator = Navigator.of(context);
                        SegaConfirmDialog.show(
                          context: context,
                          title: context.tr('main.unregister'),
                          content: context.tr('main.unregister_confirm'),
                          confirmText: context.tr('main.unregister'),
                          isDangerous: true,
                          onConfirm: () async {
                            try {
                              await _viewModel.unregister();
                            } on Object catch (error) {
                              debugPrint('[Account] 탈퇴 실패: $error');
                              if (!context.mounted) return;
                              AppToast.show(
                                context,
                                context.tr('main.unregister_failed'),
                                type: AppToastType.error,
                              );
                              return;
                            }
                            navigator.popUntil((route) => route.isFirst);
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),

          // 3. 앱 정보
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                context.tr('settings.app_version'),
                style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
              ),
              Text(
                _appVersion,
                style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGroupNoticeSwitch(
    String key, {
    required IconData icon,
    required String name,
    bool isAvailable = true,
  }) =>
      _buildSwitch(
        key: ValueKey(key),
        icon: icon,
        label: context.tr('group_notice.${name}_label'),
        description: context.tr('group_notice.${name}_desc'),
        value: _isGroupNoticeOn(key),
        onChanged:
            isAvailable ? (value) => _changeGroupNotice(key, value) : null,
      );

  Widget _buildSwitch({
    Key? key,
    required IconData icon,
    required String label,
    required String description,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Row(
            children: [
              Icon(icon, color: c.cyan, size: 22),
              const SizedBox(width: SegaSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: SegaTextStyles.bodySmall.copyWith(
                    color: c.heading,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: SegaSpacing.xs),
              Switch(
                key: key,
                value: value,
                activeThumbColor: c.tertiaryBrand,
                activeTrackColor: c.brandSoft,
                inactiveThumbColor: c.gray,
                inactiveTrackColor: c.neutralPrimaryMedium,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
        const SizedBox(height: SegaSpacing.xxs),
        Text(
          description,
          style: SegaTextStyles.caption.copyWith(color: c.bodySubtle),
        ),
      ],
    );
  }

  Widget _buildSection({
    required String title,
    required List<Widget> children,
    required SegaColorTokens c,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(title, c),
        const SizedBox(height: SegaSpacing.sm),
        ...children,
      ],
    );
  }

  Widget _buildSectionHeader(String title, SegaColorTokens c) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SegaSpacing.xxs),
      child: Text(
        title,
        style: SegaTextStyles.bodySmall.copyWith(
          color: c.heading,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildSettingCard({
    required Widget child,
    required Color backgroundColor,
    BoxBorder? border,
  }) {
    return SegaCard(
      backgroundColor: backgroundColor,
      border: border,
      padding: const EdgeInsets.symmetric(
        horizontal: SegaSpacing.sm,
        vertical: SegaSpacing.sm,
      ),
      child: child,
    );
  }

  Widget _buildSelectionSettingCard({
    required IconData icon,
    required String title,
    required String description,
    required Color backgroundColor,
    required List<Widget> choices,
    BoxBorder? border,
  }) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return _buildSettingCard(
      backgroundColor: backgroundColor,
      border: border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: c.cyan, size: 22),
              const SizedBox(width: SegaSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: SegaTextStyles.bodySmall.copyWith(
                        color: c.heading,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: SegaSpacing.xxs),
                    Text(
                      description,
                      style: SegaTextStyles.caption.copyWith(
                        color: c.bodySubtle,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: SegaSpacing.sm),
          Wrap(
            spacing: SegaSpacing.xs,
            runSpacing: SegaSpacing.xs,
            children: choices,
          ),
        ],
      ),
    );
  }

  Widget _buildThemeButton(ThemeMode mode, String label) {
    final isSelected = _themeMode == mode;
    return Semantics(
      button: true,
      selected: isSelected,
      child: SegaButton(
        label: label,
        variant: isSelected ? SegaButtonVariant.brand : SegaButtonVariant.ghost,
        size: SegaButtonSize.xs,
        onPressed: () => _setThemeMode(mode),
      ),
    );
  }

  Widget _buildLanguageButton(String code, String label) {
    final isSelected = context.locale.languageCode == code;
    return Semantics(
      button: true,
      selected: isSelected,
      child: SegaButton(
        label: label,
        variant: isSelected ? SegaButtonVariant.brand : SegaButtonVariant.ghost,
        size: SegaButtonSize.xs,
        onPressed: () {
          if (context.locale.languageCode != code) {
            context.setLocale(Locale(code));
          }
        },
      ),
    );
  }

  Widget _buildAccountOption({
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: SegaSpacing.xxs,
          horizontal: SegaSpacing.xxs,
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: SegaSpacing.sm),
            Expanded(
              child: Text(
                title,
                style: SegaTextStyles.bodySmall.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: SegaSpacing.xs),
            Icon(Icons.arrow_forward_ios_rounded,
                color: color.withValues(alpha: 0.4), size: 14),
          ],
        ),
      ),
    );
  }
}
