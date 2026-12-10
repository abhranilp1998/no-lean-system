import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/services/save_action.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../settings/presentation/widgets/settings_controls.dart';
import '../domain/reality_check_state.dart';
import '../domain/reality_facts.dart';
import '../domain/reality_stats.dart';
import '../domain/receipts.dart';
import '../domain/recovery_receipts.dart';
import '../../reflection/presentation/fix_your_life_screen.dart';
import 'body_baseline_screen.dart';
import 'reality_check_widgets.dart';

/// Every fact, grouped by category, each with its source. Works offline.
class RealityCheckScreen extends ConsumerWidget {
  const RealityCheckScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const RealityCheckScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recovery = ref.watch(recoveryProvider);
    final rc = recovery.realityCheck;
    final stats = recovery.realityStats;
    final List<Receipt> receipts = recovery.receipts;
    final moneyGoal = recovery.reflection.content.life.moneyGoal;
    final money = moneyGoal == null
        ? null
        : moneyToThing(stats.spent30, moneyGoal.item, moneyGoal.price);
    final court = weeklyCourt(recovery.events, DateTime.now());
    final v = stats.values;
    final numbers = <(String, String?)>[
      ('Spent', v['spentTotal']),
      ('Last 30 days', v['spent30']),
      ('Yearly pace', v['spentYearPace']),
      ('Logged', v['totalMl']),
      ('Codeine', v['codeineMg']),
      ('Sugar (if sugar syrup)', v['sugarG']),
      ('Sedated', v['hoursSedated']),
      (
        'Use days',
        v['usePct'] == null ? null : '${v['useDays']} (${v['usePct']})',
      ),
      ('In risk window', v['windowPct']),
      ('Mixed with benzos', v['benzoMixDays']),
      ('Mixed with alcohol', v['alcoholMixDays']),
    ].where((e) => e.$2 != null).toList();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('REALITY CHECK')),
      body: ListView(
        key: const ValueKey('reality-screen'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text(
            'No comfort. Sourced facts, your numbers where the app has them. Everything is on this phone.',
            style: TextStyle(color: muted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 14),
          const WeekOneReceiptCard(),
          GlassCard(
            key: const ValueKey('reality-numbers'),
            accent: red,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('YOUR NUMBERS', style: eyebrowStyle.copyWith(color: red)),
                const SizedBox(height: 8),
                if (numbers.isEmpty)
                  const Text(
                    'Log uses with amount and cost, or set a daily spend. The numbers appear here.',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                for (final (label, value) in numbers)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: const TextStyle(fontSize: 12, color: muted),
                          ),
                        ),
                        Text(
                          value!,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (rc.receipts && receipts.isNotEmpty) ...[
            const SizedBox(height: 12),
            GlassCard(
              key: const ValueKey('reality-receipts'),
              accent: red,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'YOUR RECEIPTS',
                    style: eyebrowStyle.copyWith(color: red),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Worked out from your own log on this phone. Nothing leaves it.',
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                  for (final r in receipts)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        r.text,
                        key: ValueKey('reality-receipt-${r.id}'),
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (rc.receipts) ...[
            const SizedBox(height: 12),
            GlassCard(
              key: const ValueKey('weekly-court'),
              accent: red,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'WEEKLY COURT',
                    style: eyebrowStyle.copyWith(color: red),
                  ),
                  const SizedBox(height: 8),
                  for (final line in court.evidence)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(line),
                    ),
                  Text('VERDICT', style: eyebrowStyle.copyWith(color: red)),
                  const SizedBox(height: 5),
                  Text(court.verdict),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              key: const ValueKey('money-to-things'),
              accent: toxic,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'WHAT THAT MONEY COULD BUY',
                    style: eyebrowStyle.copyWith(color: toxic),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    money ??
                        (moneyGoal == null
                            ? 'Add something you want and its price to compare it with your spend.'
                            : 'Log a cost or set your daily spend to see the comparison.'),
                  ),
                  if (moneyGoal == null)
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const FixYourLifeScreen(),
                        ),
                      ),
                      child: const Text('SET A MONEY GOAL'),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _WeightCard(state: rc),
          const SizedBox(height: 12),
          SettingToggle(
            key: const ValueKey('reality-toggle-home'),
            title: 'Fact on Home',
            subtitle: 'A new one every 6 hours or on NEXT',
            value: rc.homeCard,
            color: red,
            onChanged: (on) => saveAction(
              context,
              () =>
                  ref.read(recoveryProvider).setRealityCheckPrefs(homeCard: on),
            ),
          ),
          const SizedBox(height: 8),
          SettingToggle(
            key: const ValueKey('reality-toggle-after-log'),
            title: 'Fact after logging use',
            subtitle: 'One hard fact right after you log',
            value: rc.afterLog,
            color: red,
            onChanged: (on) => saveAction(
              context,
              () =>
                  ref.read(recoveryProvider).setRealityCheckPrefs(afterLog: on),
            ),
          ),
          const SizedBox(height: 8),
          SettingToggle(
            key: const ValueKey('reality-toggle-friend-lines'),
            title: 'Lines from AP',
            subtitle:
                "AP's own words mixed in: every 3rd on Home, under the fact after a log, alternating in the daily notification",
            value: rc.friendLines,
            color: cyan,
            onChanged: (on) => saveAction(
              context,
              () => ref
                  .read(recoveryProvider)
                  .setRealityCheckPrefs(friendLines: on),
            ),
          ),
          const SizedBox(height: 8),
          SettingToggle(
            key: const ValueKey('reality-toggle-receipts'),
            title: 'Receipts from your own log',
            subtitle:
                'Your own times, streaks, spend and words, thrown back at you: on Home, after a log, and in the daily notification (no quotes, no places there)',
            value: rc.receipts,
            color: red,
            onChanged: (on) => saveAction(
              context,
              () =>
                  ref.read(recoveryProvider).setRealityCheckPrefs(receipts: on),
            ),
          ),
          const SizedBox(height: 8),
          SettingToggle(
            key: const ValueKey('reality-toggle-notify'),
            title: 'Daily fact notification',
            subtitle:
                'Inside your risk window (${recovery.riskWindow.label}). Never names the substance; neutral when private notifications are on',
            value: rc.notify,
            color: red,
            onChanged: (on) => saveAction(
              context,
              () => ref.read(recoveryProvider).setRealityCheckPrefs(notify: on),
            ),
          ),
          const SizedBox(height: 8),
          SettingToggle(
            key: const ValueKey('reality-toggle-ambush'),
            title: 'Evening ambush',
            subtitle: rc.receipts
                ? 'One check-in near your most common logged hours, unless you already checked in.'
                : 'Enable receipts to schedule a check-in from your history.',
            value: rc.ambush && rc.receipts,
            color: red,
            onChanged: (on) => saveAction(
              context,
              () => ref
                  .read(recoveryProvider)
                  .setRealityCheckPrefs(ambush: on, receipts: on ? true : null),
            ),
          ),
          for (final category in RealityCategory.values) ...[
            const SizedBox(height: 20),
            Text(
              category.label,
              style: eyebrowStyle.copyWith(color: realityColor(category)),
            ),
            const SizedBox(height: 8),
            if (category == RealityCategory.body) ...[
              const BodyThenNowCard(),
              const SizedBox(height: 8),
            ],
            for (final fact in realityFacts.where(
              (f) => f.category == category,
            ))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  key: ValueKey('reality-fact-${fact.id}'),
                  accent: realityColor(category),
                  child: RealityFactTile(fact: fact, stats: stats),
                ),
              ),
          ],
          const SizedBox(height: 12),
          const Text(
            'General information, not medical or legal advice. Danger signs: call your SOS contact, a doctor, or go to a hospital.',
            style: TextStyle(fontSize: 10.5, color: muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _WeightCard extends ConsumerWidget {
  const _WeightCard({required this.state});

  final RealityCheckState state;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final kg = await showDialog<double>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Log weight'),
        content: TextField(
          key: const ValueKey('reality-weight-field'),
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'kg'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            key: const ValueKey('reality-weight-save'),
            onPressed: () {
              final v = double.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (v != null && WeightEntry.isValidKg(v)) {
                Navigator.pop(dialog, v);
              }
            },
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
    if (kg == null || !context.mounted) return;
    await saveAction(context, () => ref.read(recoveryProvider).addWeight(kg));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weights = state.sortedWeights.reversed.take(5).toList();
    return GlassCard(
      key: const ValueKey('reality-weight'),
      accent: magenta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'WEIGHT (OPTIONAL)',
                  style: eyebrowStyle.copyWith(color: magenta),
                ),
              ),
              TextButton(
                key: const ValueKey('reality-weight-add'),
                onPressed: () => _add(context, ref),
                child: const Text('LOG'),
              ),
            ],
          ),
          if (weights.isEmpty)
            const Text(
              'Log it weekly. The fat facts use your real numbers.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          for (final w in weights)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${DateFormat('d MMM yyyy').format(w.at.toLocal())}  ${w.kg.toStringAsFixed(1)} kg',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  iconSize: 18,
                  icon: const Icon(Icons.close, color: muted),
                  onPressed: () => saveAction(
                    context,
                    () => ref.read(recoveryProvider).removeWeight(w.id),
                  ),
                ),
              ],
            ),
          if (state.weights.length >= 2)
            Text(
              RealityStats.compute(
                    events: const [],
                    now: DateTime.now(),
                    weights: state.weights,
                  ).values['weightChange'] ??
                  '',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
        ],
      ),
    );
  }
}
