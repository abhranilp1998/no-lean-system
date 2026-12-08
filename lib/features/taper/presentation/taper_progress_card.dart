import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/action_tile.dart';
import '../../../core/widgets/glass_card.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/domain/dose_units.dart';
import 'taper_screen.dart';

/// Dashboard entry: progress while a taper runs, otherwise a way in.
class TaperProgressCard extends ConsumerWidget {
  const TaperProgressCard({super.key, this.now});

  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(recoveryProvider).taper.active;
    if (plan == null) {
      return ActionTile(
        key: const ValueKey('dashboard-taper-start'),
        icon: Icons.trending_down,
        title: 'SELF TAPER',
        subtitle: 'Cut down step by step, at home, safely',
        color: toxic,
        onTap: () => TaperScreen.open(context),
      );
    }
    final at = now ?? DateTime.now();
    final checked = plan.checkInFor(at) != null;
    return InkWell(
      key: const ValueKey('dashboard-taper-card'),
      borderRadius: BorderRadius.circular(16),
      onTap: () => TaperScreen.open(context),
      child: GlassCard(
        accent: toxic,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.trending_down, color: toxic, size: 18),
                const SizedBox(width: 8),
                Text('SELF TAPER', style: eyebrowStyle.copyWith(color: toxic)),
                const Spacer(),
                Text(
                  checked ? 'CHECKED IN' : 'CHECK-IN DUE',
                  style: microStyle.copyWith(color: checked ? toxic : magenta),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Today ${plan.currentStep.targetLabel} · step '
              '${plan.stepIndex + 1}/${plan.steps.length} · '
              '${plan.daysLeft(at)} days left',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: plan.progress,
                minHeight: 6,
                color: toxic,
                backgroundColor: panelRaised,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Down from ${formatMl(plan.originalStartMl)} a day · '
              '${(plan.progress * 100).round()}% of the way',
              style: microStyle,
            ),
          ],
        ),
      ),
    );
  }
}
