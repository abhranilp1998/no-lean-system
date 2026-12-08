import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/action_tile.dart';
import '../../recovery/application/recovery_provider.dart';
import '../domain/promise_ledger.dart';
import '../domain/reflection_models.dart';
import 'reflection_hub_screen.dart';

/// Dashboard entry. Its subtitle says what's owed without opening sealed
/// content: autopsy owed, reflection due, or promises to check.
class ReflectionDashboardTile extends ConsumerWidget {
  const ReflectionDashboardTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recoveryProvider);
    final now = DateTime.now();
    final c = r.reflectionContent;
    final tone = r.reflectionSettings.tone;
    final owed = latestUnexaminedSlip(r.events, c, now: now) != null;
    final done = c.entries.any(
      (e) =>
          e.kind == ReflectionKind.nightly &&
          DateUtils.isSameDay(e.createdAt.toLocal(), now),
    );
    final checks = promisesToCheck(c.promises, now).length;
    final subtitle = owed
        ? 'Autopsy owed for your last slip'
        : checks > 0
        ? '$checks ${checks == 1 ? 'promise' : 'promises'} waiting: kept or broken?'
        : done
        ? 'Reflection done tonight. Receipts, plan, calendar'
        : tone.say(
            '3 hard questions. Your receipts. No lying.',
            '3 questions, your receipts, your plan',
          );
    return ActionTile(
      key: const ValueKey('dashboard-reflection'),
      icon: Icons.psychology_alt,
      title: tone.say('FACE IT // REFLECT', 'REFLECT'),
      subtitle: subtitle,
      color: owed || checks > 0 ? red : magenta,
      onTap: () => ReflectionHubScreen.open(context, ref),
    );
  }
}
