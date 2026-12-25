import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:moldo/core/current_user.dart';
import 'package:moldo/core/social_auth_service.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_spacing.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/core/user_session.dart';
import 'package:moldo/data/service/legacy_account_importer.dart';
import 'package:moldo/data/service/profile_restore.dart';
import 'package:moldo/data/service/user_profile_sync.dart';
import 'package:moldo/ui/tab_page.dart';
import 'package:moldo/ui/widget/live_stream_builder.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_card.dart';

/// 로그인한 사용자의 저장소를 연 다음 앱 본문을 보여 준다.
///
/// 로컬 저장소만 열리면 화면을 띄우고 서버 동기화는 뒤에서 한다. 이
/// 기기에 처음 로그인한 경우에만 서버 프로필을 잠깐 기다린다.
class SignedInHome extends StatefulWidget {
  const SignedInHome({
    super.key,
    required this.uid,
    this.importer,
    this.syncProfile,
    this.firstSyncTimeout = const Duration(seconds: 4),
    this.child = const TabPage(),
  });

  final String uid;
  final LegacyAccountImporter? importer;
  final Future<void> Function()? syncProfile;
  final Duration firstSyncTimeout;
  final Widget child;

  @override
  State<SignedInHome> createState() => _SignedInHomeState();
}

enum _Stage { loading, chooseLegacy, ready, failed }

class _SignedInHomeState extends State<SignedInHome> {
  late final LegacyAccountImporter _importer =
      widget.importer ?? LegacyAccountImporter();
  _Stage _stage = _Stage.loading;
  List<LegacyAccount> _candidates = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    if (_stage != _Stage.loading) setState(() => _stage = _Stage.loading);
    try {
      await UserSession.open(widget.uid);
      await _importer.resume(widget.uid);
      final candidates = await _importer.findCandidates(widget.uid);
      if (candidates.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _candidates = candidates;
          _stage = _Stage.chooseLegacy;
        });
        return;
      }
      await _enter();
    } on Object catch (error) {
      debugPrint('[Session] 로컬 저장소를 열지 못했습니다: $error');
      if (mounted) setState(() => _stage = _Stage.failed);
    }
  }

  Future<void> _choose(LegacyAccount? account) async {
    setState(() => _stage = _Stage.loading);
    try {
      if (account == null) {
        await _importer.skip(widget.uid);
      } else {
        await _importer.importInto(uid: widget.uid, legacyId: account.id);
      }
      await _enter();
    } on Object catch (error) {
      debugPrint('[Session] 이전 기록을 가져오지 못했습니다: $error');
      if (mounted) setState(() => _stage = _Stage.failed);
    }
  }

  Future<void> _enter() async {
    final settings = Hive.box<dynamic>('settings_${widget.uid}');
    final isFirstLogin = !settings.containsKey('nickname');
    // 앱 본문이 진행 값을 쓰기 전에 정해 둔다.
    await rememberServerProfileState(settings);
    final sync = _syncProfile();
    if (isFirstLogin) {
      await sync.timeout(widget.firstSyncTimeout, onTimeout: () {});
    }
    if (mounted) setState(() => _stage = _Stage.ready);
  }

  Future<void> _syncProfile() async {
    try {
      await (widget.syncProfile?.call() ??
          synchronizeUserProfile(
            uid: widget.uid,
            socialNickname: SocialAuthService.takePendingDisplayName() ??
                currentUserDisplayName,
          ));
    } on Object catch (error) {
      debugPrint('[ProfileSync] 다음 실행 때 다시 동기화합니다: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return switch (_stage) {
      _Stage.ready => widget.child,
      _Stage.loading => Scaffold(
          backgroundColor: c.neutralPrimary,
          body: Center(child: CircularProgressIndicator(color: c.brand)),
        ),
      _Stage.failed => Scaffold(
          backgroundColor: c.neutralPrimary,
          body: LoadFailureView(
            message: 'legacy_import.failed'.tr(),
            onRetry: () => unawaited(_open()),
          ),
        ),
      _Stage.chooseLegacy => _buildLegacyChoice(c),
    };
  }

  Widget _buildLegacyChoice(SegaColorTokens c) {
    return Scaffold(
      backgroundColor: c.neutralPrimary,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(SegaSpacing.md),
          children: [
            Text(
              'legacy_import.title'.tr(),
              style: SegaTextStyles.pixelH4.copyWith(color: c.heading),
            ),
            const SizedBox(height: SegaSpacing.xs),
            Text(
              'legacy_import.description'.tr(),
              style: SegaTextStyles.bodySmall.copyWith(color: c.body),
            ),
            const SizedBox(height: SegaSpacing.md),
            for (final account in _candidates) ...[
              SegaCard(
                backgroundColor: c.neutralPrimaryMedium,
                padding: const EdgeInsets.all(SegaSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      account.nickname,
                      style: SegaTextStyles.body.copyWith(color: c.heading),
                    ),
                    const SizedBox(height: SegaSpacing.xxs),
                    Text(
                      'legacy_import.summary'.tr(namedArgs: {
                        'days': '${account.studyDays}',
                        'level': '${account.level}',
                        'gems': '${account.gems}',
                      }),
                      style: SegaTextStyles.bodySmall.copyWith(color: c.body),
                    ),
                    const SizedBox(height: SegaSpacing.sm),
                    SegaButton(
                      key: Key('legacy-import-${account.id}'),
                      label: 'legacy_import.import'.tr(),
                      fullWidth: true,
                      onPressed: () => unawaited(_choose(account)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: SegaSpacing.md),
            ],
            SegaButton(
              key: const Key('legacy-import-skip'),
              label: 'legacy_import.skip'.tr(),
              variant: SegaButtonVariant.ghost,
              fullWidth: true,
              onPressed: () => unawaited(_choose(null)),
            ),
          ],
        ),
      ),
    );
  }
}
