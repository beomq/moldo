import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:moldo/core/biometric_authenticator.dart';
import 'package:moldo/ui/settings/settings_view_model.dart';

class _Authenticator implements BiometricAuthenticator {
  _Authenticator({
    required this.supported,
    required this.authenticationResult,
  });

  final bool supported;
  final bool authenticationResult;
  var authenticateCalls = 0;

  @override
  Future<bool> authenticate() async {
    authenticateCalls++;
    return authenticationResult;
  }

  @override
  Future<bool> isSupported() async => supported;
}

void main() {
  late Directory hiveDirectory;

  setUpAll(() async {
    hiveDirectory = await Directory.systemTemp.createTemp('moldo-bio-test-');
    Hive.init(hiveDirectory.path);
    await Hive.openBox('moldo_bio_settings');
  });

  tearDown(() async {
    final box = Hive.box('moldo_bio_settings');
    await box.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    await hiveDirectory.delete(recursive: true);
  });

  test('생체인식 설정은 실제 인증이 성공한 뒤에만 저장한다', () async {
    final authenticator = _Authenticator(
      supported: true,
      authenticationResult: true,
    );
    final viewModel =
        SettingsViewModel(biometricAuthenticator: authenticator);

    final result = await viewModel.setBiometricsEnabled(true);

    expect(result, isTrue);
    expect(authenticator.authenticateCalls, 1);
    expect(viewModel.isBiometricEnabled(), isTrue);
  });

  test('생체 인증이 취소되면 활성화 상태를 저장하지 않는다', () async {
    final authenticator = _Authenticator(
      supported: true,
      authenticationResult: false,
    );
    final viewModel =
        SettingsViewModel(biometricAuthenticator: authenticator);

    final result = await viewModel.setBiometricsEnabled(true);

    expect(result, isFalse);
    expect(viewModel.isBiometricEnabled(), isFalse);
  });

  test('생체 인증 안내는 처음 한 번만 표시한다', () async {
    final viewModel = SettingsViewModel(
      biometricAuthenticator: _Authenticator(
        supported: true,
        authenticationResult: true,
      ),
    );

    expect(await viewModel.shouldPromptBiometricEnrollment(), isTrue);

    await viewModel.dismissBiometricEnrollmentPrompt();

    expect(await viewModel.shouldPromptBiometricEnrollment(), isFalse);
  });
}
