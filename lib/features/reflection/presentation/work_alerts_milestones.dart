import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../recovery/application/recovery_controller.dart';
import '../../recovery/application/recovery_provider.dart';
import '../domain/life_insights.dart';
import '../domain/life_models.dart';
import 'reflection_common.dart';

Future<void> _saveLife(
  BuildContext context,
  RecoveryController r,
  LifeState Function(LifeState) f, {
  String? done,
}) => saveOrWarn(
  context,
  () => r.updateReflection(content: (c) => c.copyWith(life: f(c.life))),
  done: done,
);

/// Optional work schedule so plans fit around a job (night shifts too).
class WorkScheduleScreen extends ConsumerWidget {
  const WorkScheduleScreen({this.nowOverride, super.key});
  final DateTime? nowOverride;

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const WorkScheduleScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recoveryProvider);
    final w = r.reflectionContent.life.work;
    final today = dayOnly(nowOverride ?? DateTime.now());
    final override = w.overrides[dayKeyOf(today)];
    Future<void> set(WorkSchedule next) =>
        _saveLife(context, r, (l) => l.copyWith(work: next));
    return RfPage(
      title: 'WORK SCHEDULE',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: w.enabled,
          onChanged: (v) => set(w.copyWith(enabled: v)),
          title: const Text('I work', style: TextStyle(color: Colors.white)),
          subtitle: const Text(
            'Plans then use small blocks on workdays and never count a block that clashes with work as broken.',
            style: TextStyle(color: muted),
          ),
        ),
        const RfLabel('WORKDAYS'),
        Wrap(
          spacing: 6,
          children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(weekdayShort[d - 1]),
                selected: w.workdays.contains(d),
                onSelected: (s) => set(
                  w.copyWith(
                    workdays: s
                        ? {...w.workdays, d}
                        : ({...w.workdays}..remove(d)),
                  ),
                ),
              ),
          ],
        ),
        const RfLabel('SHIFT'),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final m = await pickMinutes(context, w.startMinutes);
                  if (m != null) await set(w.copyWith(startMinutes: m));
                },
                child: Text('Starts ${hm(w.startMinutes)}'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final m = await pickMinutes(context, w.endMinutes);
                  if (m != null) await set(w.copyWith(endMinutes: m));
                },
                child: Text('Ends ${hm(w.endMinutes)}'),
              ),
            ),
          ],
        ),
        if (w.nightShift)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Night shift: ends the next morning.',
              style: TextStyle(color: cyan),
            ),
          ),
        const RfLabel('COMMUTE (EACH WAY)'),
        Wrap(
          spacing: 6,
          children: [
            for (final m in [0, 15, 30, 45, 60])
              ChoiceChip(
                label: Text(m == 0 ? 'None' : '$m min'),
                selected: w.commuteMinutes == m,
                onSelected: (_) => set(w.copyWith(commuteMinutes: m)),
              ),
          ],
        ),
        const RfLabel('PAYDAY'),
        DropdownButton<int?>(
          value: w.paydayOfMonth,
          dropdownColor: panel,
          hint: const Text('Not set'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Not set')),
            for (var d = 1; d <= 31; d++)
              DropdownMenuItem(value: d, child: Text('Day $d of the month')),
          ],
          onChanged: (v) => set(
            v == null
                ? w.copyWith(clearPayday: true)
                : w.copyWith(paydayOfMonth: v),
          ),
        ),
        const RfLabel('TODAY'),
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('As scheduled'),
              selected: override == null,
              onSelected: (_) => set(w.overrideDay(today, null)),
            ),
            ChoiceChip(
              label: const Text('Workday'),
              selected: override == true,
              onSelected: (_) => set(w.overrideDay(today, true)),
            ),
            ChoiceChip(
              label: const Text('Off day'),
              selected: override == false,
              onSelected: (_) => set(w.overrideDay(today, false)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            w.isWorkday(today)
                ? 'Today counts as a workday.'
                : 'Today counts as an off day.',
            style: const TextStyle(color: muted),
          ),
        ),
      ],
    );
  }
}

/// Alerts he writes himself. Posted with neutral wording when "hide
/// sensitive content" is on.
class CustomAlertsScreen extends ConsumerWidget {
  const CustomAlertsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const CustomAlertsScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recoveryProvider);
    final life = r.reflectionContent.life;
    final hidden = r.notificationPrefs.hideSensitive;
    return RfPage(
      title: 'MY OWN ALERTS',
      bottom: life.alerts.length >= CustomAlert.maxAlerts
          ? null
          : RfButton(
              'NEW ALERT',
              icon: Icons.add_alarm,
              color: magenta,
              onPressed: () => showAlertEditor(context, r),
            ),
      children: [
        Text(
          hidden
              ? 'Private notification wording is on: these post as "Reminder — Open the app when you have a moment." Your text shows only inside the app.'
              : 'Your words, your times. Write what you need to hear, not what sounds nice.',
          style: const TextStyle(color: muted, height: 1.4),
        ),
        const SizedBox(height: 10),
        if (life.alerts.isEmpty)
          const Text('No alerts yet.', style: TextStyle(color: Colors.white)),
        for (final a in life.alerts)
          RfCard(
            title:
                '${a.timeLabel} · ${a.days.length == 7 ? 'EVERY DAY' : (a.days.toList()..sort()).map((d) => weekdayShort[d - 1]).join(' ')}',
            accent: a.enabled ? magenta : muted,
            lines: [
              a.title,
              if (a.message.isNotEmpty) a.message,
              if (a.link == AlertLink.planBlock)
                'Linked to plan block: ${life.plan.where((b) => b.id == a.linkId).firstOrNull?.activity ?? 'removed'}',
              if (a.link == AlertLink.goal)
                'Linked to goal: ${life.goals.where((g) => g.id == a.linkId).firstOrNull?.text ?? 'removed'}',
            ],
            footer: Row(
              children: [
                Switch(
                  value: a.enabled,
                  onChanged: (v) => _saveLife(
                    context,
                    r,
                    (l) => l.copyWith(
                      alerts: [
                        for (final x in l.alerts)
                          x.id == a.id ? x.copyWith(enabled: v) : x,
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => showAlertEditor(context, r, existing: a),
                  child: const Text('EDIT'),
                ),
                TextButton(
                  onPressed: () => _saveLife(
                    context,
                    r,
                    (l) => l.copyWith(
                      alerts: [
                        for (final x in l.alerts)
                          if (x.id != a.id) x,
                      ],
                    ),
                  ),
                  child: const Text('DELETE', style: TextStyle(color: red)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

Future<void> showAlertEditor(
  BuildContext context,
  RecoveryController r, {
  CustomAlert? existing,
}) async {
  final life = r.reflectionContent.life;
  final title = TextEditingController(text: existing?.title);
  final message = TextEditingController(text: existing?.message);
  var minutes = existing?.minutes ?? r.riskWindow.startMinutes;
  var days = {...?existing?.days};
  if (days.isEmpty) days = {1, 2, 3, 4, 5, 6, 7};
  var link = existing?.link ?? AlertLink.none;
  String? linkId = existing?.linkId;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        backgroundColor: panel,
        title: Text(existing == null ? 'New alert' : 'Edit alert'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('alert-title'),
                controller: title,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              TextField(
                key: const ValueKey('alert-message'),
                controller: message,
                maxLength: 240,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Your message'),
              ),
              OutlinedButton(
                onPressed: () async {
                  final m = await pickMinutes(d, minutes);
                  if (m != null) setState(() => minutes = m);
                },
                child: Text('At ${hm(minutes)}'),
              ),
              Wrap(
                spacing: 4,
                children: [
                  for (var i = 1; i <= 7; i++)
                    FilterChip(
                      label: Text(weekdayShort[i - 1]),
                      selected: days.contains(i),
                      onSelected: (s) =>
                          setState(() => s ? days.add(i) : days.remove(i)),
                    ),
                ],
              ),
              DropdownButton<String>(
                isExpanded: true,
                dropdownColor: panel,
                value: link == AlertLink.none ? 'none' : '${link.name}:$linkId',
                items: [
                  const DropdownMenuItem(
                    value: 'none',
                    child: Text('Not linked'),
                  ),
                  for (final b in life.plan)
                    DropdownMenuItem(
                      value: 'planBlock:${b.id}',
                      child: Text(
                        'Plan: ${b.activity}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  for (final g in life.goals.where(
                    (g) => g.weekStart == weekStartKey(DateTime.now()),
                  ))
                    DropdownMenuItem(
                      value: 'goal:${g.id}',
                      child: Text(
                        'Goal: ${g.text}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (link != AlertLink.none &&
                      !life.plan.any((b) => b.id == linkId) &&
                      !life.goals.any((g) => g.id == linkId))
                    DropdownMenuItem(
                      value: '${link.name}:$linkId',
                      child: const Text('Linked item (removed)'),
                    ),
                ],
                onChanged: (v) => setState(() {
                  if (v == null || v == 'none') {
                    link = AlertLink.none;
                    linkId = null;
                  } else {
                    final i = v.indexOf(':');
                    link = AlertLink.values.byName(v.substring(0, i));
                    linkId = v.substring(i + 1);
                  }
                }),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('SAVE'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  await saveOrWarn(
    context,
    () => r.updateReflection(
      content: (c) {
        final l = c.life;
        final alerts = existing == null
            ? [
                ...l.alerts,
                CustomAlert.create(
                  title: title.text,
                  message: message.text,
                  minutes: minutes,
                  days: days,
                  link: link,
                  linkId: linkId,
                ),
              ]
            : [
                for (final x in l.alerts)
                  x.id == existing.id
                      ? (title.text.trim().isEmpty || days.isEmpty
                            ? throw const FormatException(
                                'Give the alert a title and at least one day.',
                              )
                            : x.copyWith(
                                title: title.text,
                                message: message.text,
                                minutes: minutes,
                                days: days,
                                link: link,
                                linkId: linkId,
                              ))
                      : x,
              ];
        return c.copyWith(life: l.copyWith(alerts: alerts));
      },
    ),
  );
}

/// His own milestones, alongside the clean-time ones.
class CustomMilestonesScreen extends ConsumerWidget {
  const CustomMilestonesScreen({this.nowOverride, super.key});
  final DateTime? nowOverride;

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const CustomMilestonesScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recoveryProvider);
    final now = nowOverride ?? DateTime.now();
    final content = r.reflectionContent;
    return RfPage(
      title: 'MY MILESTONES',
      bottom: content.life.milestones.length >= CustomMilestone.maxMilestones
          ? null
          : RfButton(
              'NEW MILESTONE',
              icon: Icons.flag,
              color: toxic,
              onPressed: () => _add(context, r, now),
            ),
      children: [
        const Text(
          'Clean-time milestones stay as they are. Add the ones that mean something to you.',
          style: TextStyle(color: muted),
        ),
        const SizedBox(height: 10),
        for (final m in content.life.milestones)
          () {
            final p = milestoneProgress(
              m,
              content: content,
              events: r.events,
              lastDose: r.lastDose,
              now: now,
            );
            final hit = m.achievedAt != null;
            return RfCard(
              title: hit
                  ? 'HIT · ${m.title.toUpperCase()}'
                  : m.title.toUpperCase(),
              accent: hit ? toxic : cyan,
              lines: ['${m.metric.label}: ${p.clamp(0, m.target)}/${m.target}'],
              footer: Column(
                children: [
                  LinearProgressIndicator(
                    value: (p / m.target).clamp(0, 1).toDouble(),
                    color: hit ? toxic : cyan,
                    backgroundColor: panelRaised,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _saveLife(
                        context,
                        r,
                        (l) => l.copyWith(
                          milestones: [
                            for (final x in l.milestones)
                              if (x.id != m.id) x,
                          ],
                        ),
                      ),
                      child: const Text('DELETE', style: TextStyle(color: red)),
                    ),
                  ),
                ],
              ),
            );
          }(),
      ],
    );
  }

  Future<void> _add(
    BuildContext context,
    RecoveryController r,
    DateTime now,
  ) async {
    final title = TextEditingController();
    var metric = MilestoneMetric.gymSessions;
    var target = 10;
    const presets = [
      ('First payday clean', MilestoneMetric.cleanPaydays, 1),
      ('10 gym sessions', MilestoneMetric.gymSessions, 10),
      ('A month of reflections', MilestoneMetric.reflections, 30),
      ('20 plan blocks done', MilestoneMetric.planBlocksDone, 20),
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) => AlertDialog(
          backgroundColor: panel,
          title: const Text('New milestone'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  children: [
                    for (final p in presets)
                      ActionChip(
                        label: Text(p.$1),
                        onPressed: () => setState(() {
                          title.text = p.$1;
                          metric = p.$2;
                          target = p.$3;
                        }),
                      ),
                  ],
                ),
                TextField(
                  controller: title,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                DropdownButton<MilestoneMetric>(
                  isExpanded: true,
                  dropdownColor: panel,
                  value: metric,
                  items: [
                    for (final m in MilestoneMetric.values)
                      DropdownMenuItem(
                        value: m,
                        child: Text(m.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => metric = v ?? metric),
                ),
                Row(
                  children: [
                    const Text('Target'),
                    IconButton(
                      onPressed: () =>
                          setState(() => target = (target - 1).clamp(1, 10000)),
                      icon: const Icon(Icons.remove),
                    ),
                    Text('$target'),
                    IconButton(
                      onPressed: () =>
                          setState(() => target = (target + 1).clamp(1, 10000)),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                if (metric == MilestoneMetric.cleanPaydays &&
                    !r.reflectionContent.life.work.isPayday(now) &&
                    r.reflectionContent.life.work.paydayOfMonth == null)
                  const Text(
                    'Set your payday in Work schedule for this to count.',
                    style: TextStyle(color: magenta, fontSize: 12),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('CANCEL'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('ADD'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    await _saveLife(
      context,
      r,
      (l) => l.copyWith(
        milestones: [
          ...l.milestones,
          CustomMilestone.create(
            title.text,
            metric: metric,
            target: target,
            at: now,
          ),
        ],
      ),
    );
    await r.syncCustomMilestones();
  }
}

/// Celebrates custom milestones just reached. Call after load or a change.
Future<void> celebrateCustomMilestones(
  BuildContext context,
  RecoveryController r,
) async {
  await r.syncCustomMilestones();
  final due = r.reflectionContent.life.milestones
      .where((m) => m.achievedAt != null && !m.celebrated)
      .toList();
  if (due.isEmpty || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: panel,
      title: const Text('MILESTONE HIT', style: TextStyle(color: toxic)),
      content: Text(
        due.map((m) => '${m.title} — ${m.target}/${m.target}').join('\n'),
        style: const TextStyle(fontSize: 16),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('EARNED IT'),
        ),
      ],
    ),
  );
  await r.updateReflection(
    content: (c) => c.copyWith(
      life: c.life.copyWith(
        milestones: [
          for (final m in c.life.milestones)
            due.any((x) => x.id == m.id) ? m.markCelebrated() : m,
        ],
      ),
    ),
  );
}
