import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:local_auth/local_auth.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';
import 'package:moldo/ui/widget/custom_confirm_dialog.dart';
import 'package:moldo/ui/widget/app_toast.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _viewModel = SettingsViewModel();
  bool _isBioEnabled = false;
  bool _isDeviceSupported = false;

  @override
  void initState() {
    super.initState();
    _isBioEnabled = _viewModel.isBiometricEnabled();
    _checkDeviceBiometrics();
  }

  Future<void> _checkDeviceBiometrics() async {
    final auth = LocalAuthentication();
    try {
      final canCheck = await auth.canCheckBiometrics;
      final isSupported = await auth.isDeviceSupported();
      setState(() {
        _isDeviceSupported = canCheck || isSupported;
      });
    } catch (_) {
      setState(() {
        _isDeviceSupported = false;
      });
    }
  }

  void _showErrorSnackBar(String message) {
    AppToast.show(context, message, type: AppToastType.error);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      body: SafeArea(
        child: Column(
          children: [
            // 상단 헤더 영역 (Back 버튼 + 타이틀)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 12.0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    context.tr('settings.title'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontFamily: 'MavenPro',
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),

                    // 1. 일반 설정 섹션
                    _buildSectionHeader(context.tr('settings.general_settings')),
                    const SizedBox(height: 12),

                    // 언어 설정 카드
                    _buildSettingCard(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(Icons.language_rounded, color: Colors.cyanAccent, size: 22),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        context.tr('main.app_language_label'),
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        context.tr('main.app_language_desc'),
                                        style: const TextStyle(color: Colors.grey, fontSize: 11),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // 언어 변경 세그먼트 버튼
                          Row(
                            children: [
                              _buildLanguageButton('ko', '한국어'),
                              const SizedBox(width: 8),
                              _buildLanguageButton('en', 'English'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 생체 인증 카드
                    _buildSettingCard(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(Icons.face_unlock_rounded, color: Colors.cyanAccent, size: 22),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        context.tr('settings.biometric_label'),
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        context.tr('settings.biometric_desc'),
                                        style: const TextStyle(color: Colors.grey, fontSize: 11),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: _isBioEnabled,
                            activeColor: Colors.cyanAccent,
                            activeTrackColor: Colors.cyanAccent.withOpacity(0.3),
                            inactiveThumbColor: Colors.grey.shade400,
                            inactiveTrackColor: Colors.white.withOpacity(0.08),
                            onChanged: (bool value) async {
                              if (value && !_isDeviceSupported) {
                                _showErrorSnackBar(
                                  context.locale.languageCode == 'ko'
                                      ? '기기가 Face ID 또는 생체 인증 기능을 지원하지 않거나 설정되어 있지 않습니다.'
                                      : 'Device does not support biometrics or it is not configured.',
                                );
                                return;
                              }
                              final isKo = context.locale.languageCode == 'ko';
                              await _viewModel.toggleBiometrics(value);
                              setState(() {
                                _isBioEnabled = value;
                              });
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

                    const SizedBox(height: 32),

                    // 2. 계정 설정 섹션
                    _buildSectionHeader(context.tr('settings.account_settings')),
                    const SizedBox(height: 12),

                    // 계정 행동 카드 (로그아웃 / 회원탈퇴)
                    _buildSettingCard(
                      child: Column(
                        children: [
                          _buildAccountOption(
                            icon: Icons.logout_rounded,
                            title: context.tr('main.logout'),
                            color: Colors.white70,
                            onTap: () {
                              final navigator = Navigator.of(context);
                              CustomConfirmDialog.show(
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
                          Divider(color: Colors.white.withOpacity(0.05), height: 24),
                          _buildAccountOption(
                            icon: Icons.no_accounts_rounded,
                            title: context.tr('main.unregister'),
                            color: Colors.redAccent,
                            onTap: () {
                              final navigator = Navigator.of(context);
                              CustomConfirmDialog.show(
                                context: context,
                                title: context.tr('main.unregister'),
                                content: context.tr('main.unregister_confirm'),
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

                    const SizedBox(height: 32),

                    // 3. 앱 정보
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          context.tr('settings.app_version'),
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                        ),
                        Text(
                          context.tr('settings.app_version_val'),
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontFamily: 'MavenPro'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.0),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Colors.white70,
        ),
      ),
    );
  }

  Widget _buildSettingCard({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: const Color(0xFF16162A),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: child,
    );
  }

  Widget _buildLanguageButton(String code, String label) {
    final isSelected = context.locale.languageCode == code;
    return GestureDetector(
      onTap: () {
        if (context.locale.languageCode != code) {
          context.setLocale(Locale(code));
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.deepPurpleAccent : Colors.white.withOpacity(0.03),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? Colors.deepPurpleAccent : Colors.white.withOpacity(0.08),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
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
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 4.0),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Text(
              title,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            Icon(Icons.arrow_forward_ios_rounded, color: color.withOpacity(0.4), size: 14),
          ],
        ),
      ),
    );
  }
}
