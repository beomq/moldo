import 'package:flutter/material.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';
import 'package:moldo/ui/widget/app_toast.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

class BiometricEnrollmentGate extends StatefulWidget {
  BiometricEnrollmentGate({
    super.key,
    required this.child,
    Future<bool> Function()? shouldPrompt,
    Future<bool> Function()? isSupported,
    Future<bool> Function()? enable,
    Future<void> Function()? dismiss,
  })  : _shouldPrompt =
            shouldPrompt ?? SettingsViewModel().shouldPromptBiometricEnrollment,
        _isSupported =
            isSupported ?? SettingsViewModel().isBiometricSupported,
        _enable =
            enable ?? (() => SettingsViewModel().setBiometricsEnabled(true)),
        _dismiss = dismiss ??
            (() => SettingsViewModel().dismissBiometricEnrollmentPrompt());

  final Widget child;
  final Future<bool> Function() _shouldPrompt;
  final Future<bool> Function() _isSupported;
  final Future<bool> Function() _enable;
  final Future<void> Function() _dismiss;

  @override
  State<BiometricEnrollmentGate> createState() =>
      _BiometricEnrollmentGateState();
}

class _BiometricEnrollmentGateState extends State<BiometricEnrollmentGate> {
  bool _isShowingPrompt = false;
  bool _isEnabling = false;

  @override
  void initState() {
    super.initState();
    _schedulePrompt();
  }

  Future<void> _schedulePrompt() async {
    if (!await widget._shouldPrompt() || !await widget._isSupported()) {
      return;
    }
    if (!mounted || _isShowingPrompt) {
      return;
    }
    _isShowingPrompt = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _showPrompt();
      }
    });
  }

  Future<void> _showPrompt() {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => SegaDialog(
        kicker: '보안 설정',
        title: '다음 로그인도 생체 인증으로 할까요?',
        showCloseButton: false,
        body: const Text(
          '다음부터 Face ID 또는 지문 인증으로 빠르고 안전하게 앱을 열 수 있어요. 언제든 설정에서 변경할 수 있습니다.',
        ),
        actions: [
          SegaButton(
            label: '나중에',
            variant: SegaButtonVariant.ghost,
            onPressed: () async {
              await widget._dismiss();
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
            },
          ),
          SegaButton(
            label: _isEnabling ? '인증 중...' : '생체 인증 켜기',
            onPressed: _enableBiometrics,
          ),
        ],
      ),
    ).whenComplete(() => _isShowingPrompt = false);
  }

  Future<void> _enableBiometrics() async {
    if (_isEnabling) {
      return;
    }
    setState(() => _isEnabling = true);
    final enabled = await widget._enable();
    if (!mounted) {
      return;
    }
    setState(() => _isEnabling = false);

    if (!enabled) {
      AppToast.show(
        context,
        '생체 인증을 완료하지 않아 설정을 변경하지 않았습니다.',
        type: AppToastType.error,
      );
      return;
    }

    await widget._dismiss();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
