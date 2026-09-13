import 'package:flutter/material.dart';
import 'package:moldo/core/theme/app_text_styles.dart';
import 'package:moldo/timer/session_recovery.dart';
import 'package:moldo/ui/widget/sega_button.dart';
import 'package:moldo/ui/widget/sega_dialog.dart';

enum SessionRecoveryChoice { continueSession, finishAndSave }

Future<SessionRecoveryChoice?> showSessionRecoveryDialog({
  required BuildContext context,
  required SessionRecoveryDecision decision,
}) async {
  final choice = await showDialog<SessionRecoveryChoice>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: SessionRecoveryDialog(decision: decision),
    ),
  );
  // A parent navigator teardown can still complete without a value. Callers
  // must leave the snapshot paused in that case.
  return choice;
}

class SessionRecoveryDialog extends StatelessWidget {
  const SessionRecoveryDialog({
    super.key,
    required this.decision,
  });

  final SessionRecoveryDecision decision;

  String _duration(Duration value) {
    final hours = value.inHours;
    final minutes = value.inMinutes.remainder(60);
    final seconds = value.inSeconds.remainder(60);
    if (hours > 0) return '$hours시간 $minutes분 $seconds초';
    if (minutes > 0) return '$minutes분 $seconds초';
    return '$seconds초';
  }

  @override
  Widget build(BuildContext context) {
    return SegaDialog(
      kicker: '복구 대기',
      title: '이어서 몰두할까요?',
      showCloseButton: false,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '집중 ${_duration(decision.creditedFocus)} · 휴식 ${_duration(decision.creditedBreak)}',
            style: SegaTextStyles.body.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            '선택하기 전에는 시간이 흐르거나 보상과 미션에 반영되지 않아요.',
            style: SegaTextStyles.bodySmall,
          ),
        ],
      ),
      actions: [
        SegaButton(
          key: const ValueKey('recovery_finish_button'),
          label: '종료하고 저장',
          variant: SegaButtonVariant.ghost,
          onPressed: () => Navigator.pop(
            context,
            SessionRecoveryChoice.finishAndSave,
          ),
        ),
        SegaButton(
          key: const ValueKey('recovery_continue_button'),
          label: '이어하기',
          variant: SegaButtonVariant.brand,
          onPressed: () => Navigator.pop(
            context,
            SessionRecoveryChoice.continueSession,
          ),
        ),
      ],
    );
  }
}
