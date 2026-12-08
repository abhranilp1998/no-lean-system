import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/app_notice.dart';
import '../../../core/services/save_action.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/glow_button.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/presentation/relapse_log_sheet.dart';

Future<void> showPledgeDialog(BuildContext context, WidgetRef ref) async {
  final receipt = ref.read(recoveryProvider).pledgeReceipt;
  final confirm =
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AppDialog(
          title: 'LOCK TODAY\'S DECISION',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'You do not need to feel ready. You need to make one clean decision before the risk window makes it for you.',
                style: TextStyle(fontSize: 12, color: muted, height: 1.45),
              ),
              if (receipt != null) ...[
                const SizedBox(height: 10),
                Text(receipt, key: const ValueKey('pledge-receipt')),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('NOT YET'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    style: FilledButton.styleFrom(backgroundColor: magenta),
                    child: const Text('LOCK IT'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ) ??
      false;
  if (confirm && context.mounted) {
    if (!await saveAction(context, () => ref.read(recoveryProvider).pledge())) {
      return;
    }
    if (!context.mounted) return;
    AppNotice.show(
      context,
      'PLEDGE LOCKED // KEEP MOVING.',
      type: AppNoticeType.success,
    );
  }
}

enum _CheckInAnswer { safe, used, help }

Future<void> showCheckInDialog(
  BuildContext context,
  WidgetRef ref, {
  String? coaching,
  VoidCallback? onHelp,
}) async {
  final answer = await showDialog<_CheckInAnswer>(
    context: context,
    builder: (dialogContext) => AppDialog(
      title: 'EVENING CHECK-IN',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (coaching != null) ...[
            Text(coaching, key: const ValueKey('adaptive-check-in-coaching')),
            const SizedBox(height: 12),
          ],
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Did you stay clean today?',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: GlowButton(
              label: 'YES — I STAYED CLEAN',
              color: toxic,
              icon: Icons.check,
              onTap: () => Navigator.pop(dialogContext, _CheckInAnswer.safe),
            ),
          ),
          if (onHelp != null)
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, _CheckInAnswer.help),
              child: const Text('OPEN SOS'),
            ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, _CheckInAnswer.used),
            child: const Text(
              'NO — RECORD A RELAPSE',
              style: TextStyle(color: red),
            ),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (answer == _CheckInAnswer.safe) {
    if (!await saveAction(
      context,
      () => ref.read(recoveryProvider).recordEveningCheckIn(),
    )) {
      return;
    }
    if (context.mounted) {
      AppNotice.show(
        context,
        'CHECK-IN SAVED // SAME DECISION TOMORROW.',
        type: AppNoticeType.success,
      );
    }
  } else if (answer == _CheckInAnswer.help) {
    onHelp?.call();
  } else if (answer == _CheckInAnswer.used) {
    await showRelapseDialog(context, ref);
  }
}

Future<void> showRelapseDialog(BuildContext context, WidgetRef ref) =>
    showRelapseLogSheet(context);
