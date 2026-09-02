import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';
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
  bool _isBioEnabled = false;
  bool _isDeviceSupported = false;
  bool _isRealtimeNotiEnabled = true;
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _isBioEnabled = _viewModel.isBiometricEnabled();
    _checkDeviceBiometrics();
    _loadRealtimeNoti();
    _themeMode = _viewModel.currentThemeMode;
  }

  Future<void> _loadRealtimeNoti() async {
    final enabled = await _viewModel.isRealtimeNotificationEnabled();
    if (mounted) {
      setState(() => _isRealtimeNotiEnabled = enabled);
    }
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    await _viewModel.setThemeMode(mode);
    if (mounted) {
      setState(() => _themeMode = mode);
    }
  }

  Future<void> _checkDeviceBiometrics() async {
    final isSupported = await _viewModel.isBiometricSupported();
    if (mounted) {
      setState(() => _isDeviceSupported = isSupported);
    }
  }

  void _showErrorSnackBar(String message) {
    AppToast.show(context, message, type: AppToastType.error);
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: c.dark,
      body: SafeArea(
        child: Column(
          children: [
            // 상단 헤더 영역 (Back 버튼 + 타이틀)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: SegaSpacing.sm,
                vertical: SegaSpacing.sm,
              ),
              child: Row(
                children: [
                  SegaButton(
                    label: '',
                    variant: SegaButtonVariant.ghost,
                    size: SegaButtonSize.xs,
                    icon: const Icon(Icons.arrow_back_ios_new_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: SegaSpacing.xs),
                  Text(
                    context.tr('settings.title'),
                    style: SegaTextStyles.pixelH4.copyWith(color: c.heading),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: SegaSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: SegaSpacing.sm),

                    // 1. 일반 설정 섹션
                    _buildSection(
                      title: context.tr('settings.general_settings'),
                      backgroundColor: c.dark,
                      cardBackgroundColor: c.brandSofter,
                      c: c,
                      children: [
                        // 언어 설정 카드
                        _buildSettingCard(
                          backgroundColor: c.neutralPrimaryMedium,
                          border: Border.all(color: c.borderBrand, width: 1),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(Icons.language_rounded,
                                        color: c.cyan, size: 22),
                                    const SizedBox(width: SegaSpacing.sm),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            context
                                                .tr('main.app_language_label'),
                                            style: SegaTextStyles.bodySmall
                                                .copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(
                                              height: SegaSpacing.xxs),
                                          Text(
                                            context
                                                .tr('main.app_language_desc'),
                                            style: SegaTextStyles.caption
                                                .copyWith(color: c.bodySubtle),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: SegaSpacing.xs),
                              Row(
                                children: [
                                  _buildLanguageButton('ko', '한국어'),
                                  const SizedBox(width: SegaSpacing.xs),
                                  _buildLanguageButton('en', 'English'),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: SegaSpacing.sm),

                        // 테마 모드 설정 카드
                        _buildSettingCard(
                          backgroundColor: c.neutralPrimaryMedium,
                          border: Border.all(color: c.borderBrand, width: 1),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(Icons.brightness_6_rounded,
                                        color: c.cyan, size: 22),
                                    const SizedBox(width: SegaSpacing.sm),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            context.locale.languageCode == 'ko'
                                                ? '화면 모드'
                                                : 'Theme',
                                            style: SegaTextStyles.bodySmall
                                                .copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(
                                              height: SegaSpacing.xxs),
                                          Text(
                                            context.locale.languageCode == 'ko'
                                                ? '시스템 설정에 따라 자동으로 전환됩니다'
                                                : 'Follows system setting by default',
                                            style: SegaTextStyles.caption
                                                .copyWith(color: c.bodySubtle),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: SegaSpacing.xs),
                              Row(
                                children: [
                                  _buildThemeButton(
                                    ThemeMode.system,
                                    context.locale.languageCode == 'ko'
                                        ? '시스템'
                                        : 'System',
                                  ),
                                  const SizedBox(width: SegaSpacing.xs),
                                  _buildThemeButton(
                                    ThemeMode.light,
                                    context.locale.languageCode == 'ko'
                                        ? '라이트'
                                        : 'Light',
                                  ),
                                  const SizedBox(width: SegaSpacing.xs),
                                  _buildThemeButton(
                                    ThemeMode.dark,
                                    context.locale.languageCode == 'ko'
                                        ? '다크'
                                        : 'Dark',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: SegaSpacing.sm),

                        // 생체 인증 카드
                        _buildSettingCard(
                          backgroundColor: c.neutralPrimaryMedium,
                          border: Border.all(color: c.borderBrand, width: 1),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(Icons.face_unlock_rounded,
                                        color: c.cyan, size: 22),
                                    const SizedBox(width: SegaSpacing.sm),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            context
                                                .tr('settings.biometric_label'),
                                            style: SegaTextStyles.bodySmall
                                                .copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(
                                              height: SegaSpacing.xxs),
                                          Text(
                                            context
                                                .tr('settings.biometric_desc'),
                                            style: SegaTextStyles.caption
                                                .copyWith(color: c.bodySubtle),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: SegaSpacing.xs),
                              Switch(
                                value: _isBioEnabled,
                                activeThumbColor: c.tertiaryBrand,
                                activeTrackColor: c.brandSoft,
                                inactiveThumbColor: c.gray,
                                inactiveTrackColor: c.neutralPrimaryMedium,
                                onChanged: (bool value) async {
                                  if (value && !_isDeviceSupported) {
                                    _showErrorSnackBar(
                                      context.locale.languageCode == 'ko'
                                          ? '기기가 Face ID 또는 생체 인증 기능을 지원하지 않거나 설정되어 있지 않습니다.'
                                          : 'Device does not support biometrics or it is not configured.',
                                    );
                                    return;
                                  }
                                  final isKo =
                                      context.locale.languageCode == 'ko';
                                  final didUpdate = await _viewModel
                                      .setBiometricsEnabled(value);
                                  if (!context.mounted) return;
                                  if (!didUpdate) {
                                    _showErrorSnackBar(
                                      isKo
                                          ? '생체 인증을 완료하지 않아 Face ID 로그인을 켤 수 없습니다.'
                                          : 'Complete biometric authentication to enable Face ID login.',
                                    );
                                    return;
                                  }
                                  setState(() {
                                    _isBioEnabled = value;
                                  });
                                  if (!context.mounted) return;
                                  AppToast.show(
                                    context,
                                    value
                                        ? (isKo
                                            ? 'Face ID 생체 인증 로그인이 활성화되었습니다.'
                                            : 'Biometric login has been enabled.')
                                        : (isKo
                                            ? 'Face ID 생체 인증 로그인이 비활성화되었습니다.'
                                            : 'Biometric login has been disabled.'),
                                    type: AppToastType.success,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: SegaSpacing.sm),

                        // 실시간(진행 중) 알림 카드
                        _buildSettingCard(
                          backgroundColor: c.neutralPrimaryMedium,
                          border: Border.all(color: c.borderBrand, width: 1),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(Icons.notifications_active_rounded,
                                        color: c.cyan, size: 22),
                                    const SizedBox(width: SegaSpacing.sm),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            context.locale.languageCode == 'ko'
                                                ? '실시간 알림'
                                                : 'Live notification',
                                            style: SegaTextStyles.bodySmall
                                                .copyWith(
                                              color: c.heading,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(
                                              height: SegaSpacing.xxs),
                                          Text(
                                            context.locale.languageCode == 'ko'
                                                ? '백그라운드에서 남은 시간을 실시간으로 알려드려요'
                                                : 'Shows remaining time live in the background',
                                            style: SegaTextStyles.caption
                                                .copyWith(color: c.bodySubtle),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: SegaSpacing.xs),
                              Switch(
                                value: _isRealtimeNotiEnabled,
                                activeThumbColor: c.tertiaryBrand,
                                activeTrackColor: c.brandSoft,
                                inactiveThumbColor: c.gray,
                                inactiveTrackColor: c.neutralPrimaryMedium,
                                onChanged: (bool value) async {
                                  final isKo =
                                      context.locale.languageCode == 'ko';
                                  final result = await _viewModel
                                      .setRealtimeNotificationEnabled(value);
                                  if (!context.mounted) return;
                                  setState(
                                      () => _isRealtimeNotiEnabled = result);
                                  if (value && !result) {
                                    if (!context.mounted) return;
                                    AppToast.show(
                                      context,
                                      isKo
                                          ? '알림 권한이 거부되어 실시간 알림을 켤 수 없습니다. 기기 설정에서 알림을 허용해 주세요.'
                                          : 'Notification permission denied. Please enable notifications in system settings.',
                                      type: AppToastType.error,
                                    );
                                    return;
                                  }
                                  if (!context.mounted) return;
                                  AppToast.show(
                                    context,
                                    result
                                        ? (isKo
                                            ? '실시간 알림이 켜졌습니다.'
                                            : 'Live notification enabled.')
                                        : (isKo
                                            ? '실시간 알림이 꺼졌습니다.'
                                            : 'Live notification disabled.'),
                                    type: AppToastType.success,
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: SegaSpacing.lg),

                    // 2. 계정 설정 섹션
                    _buildSection(
                      title: context.tr('settings.account_settings'),
                      backgroundColor: c.dark,
                      cardBackgroundColor: c.secondaryBrandSofter,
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
                                      navigator.pop(); // 설정화면 닫기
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
                                    content:
                                        context.tr('main.unregister_confirm'),
                                    confirmText: context.tr('main.unregister'),
                                    isDangerous: true,
                                    onConfirm: () async {
                                      await _viewModel.unregister();
                                      navigator.pop(); // 설정화면 닫기
                                    },
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: SegaSpacing.lg),

                    // 3. 앱 정보
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          context.tr('settings.app_version'),
                          style: SegaTextStyles.caption
                              .copyWith(color: c.bodySubtle),
                        ),
                        Text(
                          context.tr('settings.app_version_val'),
                          style: SegaTextStyles.caption
                              .copyWith(color: c.bodySubtle),
                        ),
                      ],
                    ),
                    const SizedBox(height: SegaSpacing.md),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required Color backgroundColor,
    required Color cardBackgroundColor,
    required List<Widget> children,
    required SegaColorTokens c,
  }) {
    return Container(
      decoration: BoxDecoration(color: backgroundColor),
      padding: const EdgeInsets.all(SegaSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSectionHeader(title, c),
          const SizedBox(height: SegaSpacing.sm),
          ...children,
        ],
      ),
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

  Widget _buildThemeButton(ThemeMode mode, String label) {
    final isSelected = _themeMode == mode;
    return SegaButton(
      label: label,
      variant: isSelected ? SegaButtonVariant.brand : SegaButtonVariant.ghost,
      size: SegaButtonSize.xs,
      onPressed: () => _setThemeMode(mode),
    );
  }

  Widget _buildLanguageButton(String code, String label) {
    final isSelected = context.locale.languageCode == code;
    return SegaButton(
      label: label,
      variant: isSelected ? SegaButtonVariant.brand : SegaButtonVariant.ghost,
      size: SegaButtonSize.xs,
      onPressed: () {
        if (context.locale.languageCode != code) {
          context.setLocale(Locale(code));
        }
      },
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
            Text(
              title,
              style: SegaTextStyles.bodySmall.copyWith(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            Icon(Icons.arrow_forward_ios_rounded,
                color: color.withValues(alpha: 0.4), size: 14),
          ],
        ),
      ),
    );
  }
}
