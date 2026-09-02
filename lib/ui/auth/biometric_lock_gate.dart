import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:moldo/core/biometric_authenticator.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/ui/widget/sega_button.dart';

class BiometricLockGate extends StatefulWidget {
  BiometricLockGate({
    super.key,
    required this.child,
    BiometricAuthenticator? authenticator,
    Future<bool> Function()? isEnabled,
  })  : _authenticator = authenticator ?? LocalBiometricAuthenticator(),
        _isEnabled = isEnabled ?? _readEnabled;

  final Widget child;
  final BiometricAuthenticator _authenticator;
  final Future<bool> Function() _isEnabled;

  static Future<bool> _readEnabled() async {
    try {
      return Hive.box('moldo_bio_settings')
          .get('is_bio_enabled', defaultValue: false) as bool;
    } catch (_) {
      return false;
    }
  }

  @override
  State<BiometricLockGate> createState() => _BiometricLockGateState();
}

class _BiometricLockGateState extends State<BiometricLockGate>
    with WidgetsBindingObserver {
  bool _isReady = false;
  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _mustRelock = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshLockState(lockWhenEnabled: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        _mustRelock = true;
        break;
      case AppLifecycleState.resumed:
        if (_mustRelock) {
          _mustRelock = false;
          _refreshLockState(lockWhenEnabled: true);
        }
        break;
      case AppLifecycleState.inactive:
        break;
    }
  }

  Future<void> _refreshLockState({required bool lockWhenEnabled}) async {
    final enabled = await widget._isEnabled();
    if (!mounted) {
      return;
    }
    setState(() {
      _isReady = true;
      _isLocked = enabled && lockWhenEnabled;
    });
  }

  Future<void> _unlock() async {
    if (_isAuthenticating) {
      return;
    }

    setState(() => _isAuthenticating = true);
    final isAuthenticated = await widget._authenticator.authenticate();
    if (!mounted) {
      return;
    }
    setState(() {
      _isAuthenticating = false;
      _isLocked = !isAuthenticated;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_isReady) {
      return const _BiometricLockScreen(isLoading: true);
    }
    if (_isLocked) {
      return _BiometricLockScreen(
        isLoading: _isAuthenticating,
        onUnlock: _unlock,
      );
    }
    return widget.child;
  }
}

class _BiometricLockScreen extends StatelessWidget {
  const _BiometricLockScreen({
    this.isLoading = false,
    this.onUnlock,
  });

  final bool isLoading;
  final VoidCallback? onUnlock;

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Scaffold(
      key: const Key('biometric-lock'),
      backgroundColor: c.neutralPrimary,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(SegaSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.face_unlock_rounded, color: c.cyan, size: 48),
              const SizedBox(height: SegaSpacing.md),
              const Text('앱 잠금', style: SegaTextStyles.pixelH3),
              const SizedBox(height: SegaSpacing.xs),
              Text(
                'Face ID 또는 생체 인증으로 잠금을 해제해 주세요.',
                textAlign: TextAlign.center,
                style: SegaTextStyles.bodySmall.copyWith(color: c.bodySubtle),
              ),
              const SizedBox(height: SegaSpacing.lg),
              if (isLoading)
                CircularProgressIndicator(color: c.tertiaryBrand)
              else
                SegaButton(
                  key: const Key('biometric-unlock'),
                  label: '생체 인증으로 잠금 해제',
                  onPressed: onUnlock,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
