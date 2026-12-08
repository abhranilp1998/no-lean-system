import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../recovery/application/recovery_provider.dart';
import '../domain/hobbies.dart';
import '../domain/life_insights.dart';
import '../domain/life_models.dart';
import 'hobby_picker_screen.dart';
import 'plan_block_editor.dart';
import 'reflection_common.dart';
import 'work_alerts_milestones.dart';

IconData moveIcon(MoveKind k) => switch (k) {
  MoveKind.walk => Icons.directions_walk,
  MoveKind.jog => Icons.directions_run,
  MoveKind.gym => Icons.fitness_center,
  MoveKind.outside => Icons.park,
  MoveKind.sport => Icons.sports_soccer,
  MoveKind.cycle => Icons.directions_bike,
  MoveKind.swim => Icons.pool,
};

/// "Fix your life": firm, motivating, about doing — not about blame.
class FixYourLifeScreen extends ConsumerWidget {
  const FixYourLifeScreen({this.nowOverride, super.key});
  final DateTime? nowOverride;

  static Future<void> open(BuildContext context, {DateTime? now}) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => FixYourLifeScreen(nowOverride: now)),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recoveryProvider);
    final now = nowOverride ?? DateTime.now();
    final life = r.reflectionContent.life;
    final today = dayOnly(now);
    final shift = life.work.shiftOn(today);
    final placed = placePlan(life, today);
    final active = life.challenges.where((c) => c.isActive(now)).toList();
    final week = weekStartKey(now);
    final goals = life.goals.where((g) => g.weekStart == week).toList();
    final movesToday = life.moves
        .where((m) => DateUtils.isSameDay(m.at.toLocal(), now))
        .toList();
    Future<void> save(LifeState Function(LifeState l) f) => saveOrWarn(
      context,
      () => r.updateReflection(content: (c) => c.copyWith(life: f(c.life))),
    );

    return RfPage(
      title: 'FIX YOUR LIFE',
      children: [
        const Text(
          'Blame doesn\'t fill an evening. A plan does. Small, specific, checked tomorrow.',
          style: TextStyle(color: muted, height: 1.4),
        ),
        RfLabel('TONIGHT\'S PLAN · ${r.riskWindow.label}', color: cyan),
        Text(
          shift == null
              ? (life.work.enabled
                    ? 'Off day — go big.'
                    : 'No work schedule set.')
              : 'Workday ${life.work.label}. Small blocks that fit.',
          style: const TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 6),
        if (placed.isEmpty)
          const Text(
            'No blocks yet. Add from the suggestions below.',
            style: TextStyle(color: Colors.white),
          ),
        for (final p in placed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GlassCard(
              accent: p.fits ? cyan : muted,
              child: Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(
                      PlanBlock.rangeLabel(
                        p.start.hour * 60 + p.start.minute,
                        p.end.difference(p.start).inMinutes,
                      ),
                      style: const TextStyle(
                        color: cyan,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      p.block.activity,
                      style: TextStyle(color: p.fits ? Colors.white : muted),
                    ),
                  ),
                  if (!p.fits)
                    const Text(
                      'clashes with work',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  IconButton(
                    key: ValueKey('edit-block-${p.block.id}'),
                    tooltip: 'Change time',
                    icon: const Icon(Icons.schedule, size: 18, color: cyan),
                    onPressed: () =>
                        PlanBlockEditorScreen.open(context, block: p.block),
                  ),
                  IconButton(
                    tooltip: 'Remove block',
                    icon: const Icon(Icons.close, size: 18, color: muted),
                    onPressed: () => save(
                      (l) => l.copyWith(
                        plan: [
                          for (final b in l.plan)
                            if (b.id != p.block.id) b,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (life.plan.any((b) => !b.runsOn(today)))
          Text(
            'Not today: ${life.plan.where((b) => !b.runsOn(today)).map((b) => b.activity).join(', ')}',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        const RfLabel('ALL MY BLOCKS · TAP TO CHANGE TIME'),
        for (final b in life.plan)
          ListTile(
            key: ValueKey('block-row-${b.id}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              '${b.timeLabel}  ${b.activity}',
              style: const TextStyle(color: Colors.white),
            ),
            subtitle: Text(
              [
                b.days.length == 7
                    ? 'Every day'
                    : [
                        for (final d in b.days.toList()..sort())
                          weekdayShort[d - 1],
                      ].join(' '),
                if (b.hasOffDayTime && life.work.enabled)
                  'days off ${PlanBlock.rangeLabel(b.timesFor(offDay: true).start, b.timesFor(offDay: true).minutes)}',
                if (b.remind) 'reminder on',
              ].join(' · '),
              style: const TextStyle(color: muted),
            ),
            trailing: const Icon(Icons.edit_outlined, color: cyan, size: 18),
            onTap: () => PlanBlockEditorScreen.open(context, block: b),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('add-own-block'),
            onPressed: life.plan.length >= PlanBlock.maxBlocks
                ? null
                : () => PlanBlockEditorScreen.open(context),
            icon: const Icon(Icons.add, color: toxic),
            label: const Text(
              'ADD MY OWN ITEM',
              style: TextStyle(color: toxic),
            ),
          ),
        ),
        const RfLabel('SUGGESTED TO FIT TODAY'),
        for (final s in suggestBlocks(
          window: r.riskWindow,
          work: life.work,
          day: today,
          hobby: active.isEmpty ? null : hobbyById(active.first.hobbyId),
        ))
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              '${s.timeLabel}  ${s.activity}',
              style: const TextStyle(color: Colors.white),
            ),
            subtitle: Text(s.why, style: const TextStyle(color: muted)),
            trailing: IconButton(
              tooltip: 'Add to plan',
              icon: const Icon(Icons.add_circle_outline, color: toxic),
              onPressed: life.plan.length >= PlanBlock.maxBlocks
                  ? null
                  : () => PlanBlockEditorScreen.open(
                      context,
                      seed: PlanBlock.create(
                        s.activity,
                        startMinutes: s.startMinutes,
                        durationMinutes: s.minutes,
                        at: now,
                      ),
                    ),
            ),
          ),
        const RfLabel('MOVE LOG · ONE TAP', color: toxic),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in MoveKind.values)
              ActionChip(
                avatar: Icon(moveIcon(k), size: 18),
                label: Text(k.label),
                onPressed: () => saveOrWarn(
                  context,
                  () => r.updateReflection(
                    content: (c) => c.copyWith(
                      life: c.life.copyWith(
                        moves: [
                          ...c.life.moves,
                          MoveEntry.create(k, at: now),
                        ],
                      ),
                    ),
                  ),
                  done: '${k.label} logged. That counts.',
                ),
              ),
          ],
        ),
        if (movesToday.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Today (tap to fix the time):',
                  style: TextStyle(color: toxic),
                ),
                for (final m in movesToday)
                  InputChip(
                    key: ValueKey('move-${m.id}'),
                    label: Text(
                      '${m.kind.label} ${DateFormat('HH:mm').format(m.at.toLocal())}',
                    ),
                    onPressed: () async {
                      final t = m.at.toLocal();
                      final picked = await pickMinutes(
                        context,
                        t.hour * 60 + t.minute,
                      );
                      if (picked == null || !context.mounted) return;
                      final at = DateTime(
                        t.year,
                        t.month,
                        t.day,
                        picked ~/ 60,
                        picked % 60,
                      );
                      await save(
                        (l) => l.copyWith(
                          moves: [
                            for (final x in l.moves)
                              x.id == m.id
                                  ? MoveEntry(id: x.id, kind: x.kind, at: at)
                                  : x,
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        const RfLabel('HOBBY', color: purple),
        if (active.isEmpty)
          RfButton(
            'PICK A HOBBY (60-SECOND QUIZ)',
            color: purple,
            icon: Icons.explore,
            onPressed: () => HobbyPickerScreen.open(context),
          )
        else
          for (final c in active) _ChallengeCard(challenge: c, now: now),
        RfLabel('THIS WEEK\'S 3 GOALS', color: magenta),
        for (final g in goals)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: g.status == GoalStatus.kept,
            tristate: false,
            title: Text(
              g.text,
              style: TextStyle(
                color: g.status == GoalStatus.broken ? red : Colors.white,
                decoration: g.status == GoalStatus.broken
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            secondary: IconButton(
              tooltip: 'Mark broken',
              icon: const Icon(Icons.close, color: red),
              onPressed: () => save(
                (l) => l.copyWith(
                  goals: [
                    for (final x in l.goals)
                      x.id == g.id ? x.mark(GoalStatus.broken) : x,
                  ],
                ),
              ),
            ),
            onChanged: (v) => save(
              (l) => l.copyWith(
                goals: [
                  for (final x in l.goals)
                    x.id == g.id
                        ? x.mark(
                            v == true ? GoalStatus.kept : GoalStatus.pending,
                          )
                        : x,
                ],
              ),
            ),
          ),
        if (goals.length < LifeGoal.perWeek)
          TextButton.icon(
            onPressed: () async {
              final text = await _ask(
                context,
                'A small goal for this week',
                'e.g. 3 jogs before 18:00',
              );
              if (text != null) {
                await save(
                  (l) => l.copyWith(
                    goals: [
                      ...l.goals,
                      LifeGoal.create(text, weekStart: week),
                    ],
                  ),
                );
              }
            },
            icon: const Icon(Icons.add),
            label: Text('ADD GOAL (${goals.length}/3)'),
          ),
        const RfLabel('MONEY TO LIFE', color: toxic),
        _MoneyToLife(
          kept: r.moneySaved,
          goal: life.moneyGoal,
          onSet: (g) => save(
            (l) => g == null
                ? l.copyWith(clearMoneyGoal: true)
                : l.copyWith(moneyGoal: g),
          ),
        ),
        const RfLabel('MORE'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.work_outline, color: cyan),
          title: const Text(
            'Work schedule',
            style: TextStyle(color: Colors.white),
          ),
          subtitle: Text(
            life.work.enabled
                ? '${life.work.label} · ${life.work.workdays.length} days/week'
                : 'Off — plans assume you\'re free',
            style: const TextStyle(color: muted),
          ),
          onTap: () => WorkScheduleScreen.open(context),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.alarm, color: magenta),
          title: const Text(
            'My own alerts',
            style: TextStyle(color: Colors.white),
          ),
          subtitle: Text(
            '${life.alerts.length} set',
            style: const TextStyle(color: muted),
          ),
          onTap: () => CustomAlertsScreen.open(context),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.flag_outlined, color: toxic),
          title: const Text(
            'My own milestones',
            style: TextStyle(color: Colors.white),
          ),
          subtitle: Text(
            '${life.milestones.where((m) => m.achievedAt != null).length}/${life.milestones.length} hit',
            style: const TextStyle(color: muted),
          ),
          onTap: () => CustomMilestonesScreen.open(context),
        ),
      ],
    );
  }
}

Future<String?> _ask(BuildContext context, String title, String hint) async {
  final c = TextEditingController();
  final v = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: panel,
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: 160,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('CANCEL'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text.trim()),
          child: const Text('ADD'),
        ),
      ],
    ),
  );
  c.dispose();
  return v == null || v.isEmpty ? null : v;
}

class _ChallengeCard extends ConsumerWidget {
  const _ChallengeCard({required this.challenge, required this.now});
  final HobbyChallenge challenge;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.read(recoveryProvider);
    final hobby = hobbyById(challenge.hobbyId);
    final day = challenge.dayIndex(now).clamp(0, HobbyChallenge.days - 1);
    Future<void> update(HobbyChallenge next) => saveOrWarn(
      context,
      () => r.updateReflection(
        content: (c) => c.copyWith(
          life: c.life.copyWith(
            challenges: [
              for (final x in c.life.challenges) x.id == next.id ? next : x,
            ],
          ),
        ),
      ),
    );
    return RfCard(
      title:
          '${hobby?.name.toUpperCase() ?? challenge.hobbyId} · DAY ${day + 1}/7',
      accent: purple,
      lines: [
        'Today: ${hobby?.steps[day] ?? ''}',
        '${challenge.daysDone.length}/7 steps done.',
      ],
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => update(
                challenge.markDay(day, !challenge.daysDone.contains(day)),
              ),
              child: Text(
                challenge.daysDone.contains(day)
                    ? 'UNDO TODAY'
                    : 'DID TODAY\'S STEP',
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => update(challenge.end(now)),
            child: const Text('STOP'),
          ),
        ],
      ),
    );
  }
}

class _MoneyToLife extends StatelessWidget {
  const _MoneyToLife({
    required this.kept,
    required this.goal,
    required this.onSet,
  });
  final double kept;
  final MoneyGoal? goal;
  final void Function(MoneyGoal?) onSet;

  static const _things = [
    ('Gym month', 1500.0),
    ('Running shoes', 3000.0),
    ('Football boots', 2500.0),
    ('Swimming month', 1200.0),
    ('Second-hand guitar', 6000.0),
  ];

  @override
  Widget build(BuildContext context) {
    final rupees = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );
    final g = goal;
    return GlassCard(
      accent: toxic,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kept by clean time: ${rupees.format(kept)}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          if (g != null) ...[
            Text(
              '${g.item}: ${rupees.format(kept)} of ${rupees.format(g.price)}',
              style: const TextStyle(color: toxic),
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: (kept / g.price).clamp(0, 1).toDouble(),
              color: toxic,
              backgroundColor: panelRaised,
            ),
          ] else
            const Text(
              'Pick what this money becomes:',
              style: TextStyle(color: muted),
            ),
          const SizedBox(height: 6),
          Text(
            _things.map((t) => '${t.$1} ×${(kept / t.$2).floor()}').join(' · '),
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          const Text(
            'Rough prices — set your own goal for the real number.',
            style: TextStyle(color: muted, fontSize: 10.5),
          ),
          TextButton(
            onPressed: () async {
              final item = TextEditingController(text: g?.item);
              final price = TextEditingController(
                text: g == null ? '' : g.price.round().toString(),
              );
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  backgroundColor: panel,
                  title: const Text('What should the money become?'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: item,
                        maxLength: 60,
                        decoration: const InputDecoration(
                          labelText: 'Item (e.g. Gym 3 months)',
                        ),
                      ),
                      TextField(
                        controller: price,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Price ₹'),
                      ),
                    ],
                  ),
                  actions: [
                    if (g != null)
                      TextButton(
                        onPressed: () {
                          onSet(null);
                          Navigator.pop(d, false);
                        },
                        child: const Text('CLEAR'),
                      ),
                    FilledButton(
                      onPressed: () => Navigator.pop(d, true),
                      child: const Text('SAVE'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                final p = double.tryParse(price.text.trim());
                final next = MoneyGoal.tryFromJson({
                  'item': item.text,
                  'price': p,
                });
                if (next != null) onSet(next);
              }
            },
            child: Text(g == null ? 'SET A GOAL ITEM' : 'CHANGE GOAL'),
          ),
        ],
      ),
    );
  }
}
