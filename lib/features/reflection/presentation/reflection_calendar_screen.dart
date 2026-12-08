import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import '../domain/reflection_calendar.dart';
import 'fix_your_life_screen.dart' show moveIcon;
import 'reflection_common.dart';

Color statusColor(DayStatus s) => switch (s) {
  DayStatus.clean => toxic,
  DayStatus.slip => red,
  DayStatus.benzoOnly => purple,
  DayStatus.silent => magenta,
  DayStatus.unknown || DayStatus.future => panelRaised,
};

/// Month view: clean / slip / silent days plus everything logged that day.
class ReflectionCalendarScreen extends ConsumerStatefulWidget {
  const ReflectionCalendarScreen({this.nowOverride, super.key});
  final DateTime? nowOverride;

  static Future<void> open(BuildContext context, {DateTime? now}) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReflectionCalendarScreen(nowOverride: now),
        ),
      );

  @override
  ConsumerState<ReflectionCalendarScreen> createState() => _CalState();
}

class _CalState extends ConsumerState<ReflectionCalendarScreen> {
  late DateTime _month = calendarMonthOf(widget.nowOverride ?? DateTime.now());

  @override
  Widget build(BuildContext context) {
    final r = ref.watch(recoveryProvider);
    final now = widget.nowOverride ?? DateTime.now();
    final days = buildMonth(
      year: _month.year,
      month: _month.month,
      events: r.events,
      content: r.reflectionContent,
      window: r.riskWindow,
      now: now,
    );
    final counts = monthCounts(days);
    final lead = DateTime(_month.year, _month.month, 1).weekday - 1;
    return RfPage(
      title: 'CALENDAR',
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1),
              ),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                DateFormat('MMMM yyyy').format(_month).toUpperCase(),
                textAlign: TextAlign.center,
                style: eyebrowStyle.copyWith(color: Colors.white, fontSize: 13),
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: _month.isBefore(calendarMonthOf(now))
                  ? () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1),
                    )
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Text(
          '${counts.clean} clean · ${counts.slip} slip · ${counts.silent} silent',
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final d in weekdayShort)
              Expanded(
                child: Text(
                  d[0],
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          childAspectRatio: .78,
          children: [
            for (var i = 0; i < lead; i++) const SizedBox.shrink(),
            for (final d in days)
              _DayCell(day: d, onTap: () => _details(context, d)),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            for (final (s, l) in [
              (DayStatus.clean, 'Clean'),
              (DayStatus.slip, 'Lean slip'),
              (DayStatus.benzoOnly, 'Benzo only'),
              (DayStatus.silent, 'Silent evening'),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 10, height: 10, color: statusColor(s)),
                  const SizedBox(width: 4),
                  Text(l, style: const TextStyle(color: muted, fontSize: 11)),
                ],
              ),
            const Text(
              '● craving  ✎ reflection  ▲ move  ✓ plan  ⚑ milestone  W workday  ₹ payday',
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ],
        ),
      ],
    );
  }

  void _details(
    BuildContext context,
    CalendarDay d,
  ) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: ink,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat('EEEE d MMMM').format(d.day),
              style: displayFont(fontSize: 20, color: statusColor(d.status)),
            ),
            const SizedBox(height: 8),
            for (final line in dayDetailLines(d))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(line, style: const TextStyle(color: Colors.white)),
              ),
          ],
        ),
      ),
    ),
  );
}

List<String> dayDetailLines(CalendarDay d) => [
  switch (d.status) {
    DayStatus.clean => 'Clean.',
    DayStatus.slip => 'Slip that reset the lean timer.',
    DayStatus.benzoOnly => 'Benzo-only slip (lean timer kept).',
    DayStatus.silent =>
      d.claimedClean
          ? 'Silent evening — called clean afterwards (your word).'
          : 'Silent evening: nothing logged in the risk window. Silence isn\'t clean time.',
    DayStatus.unknown => 'Before tracking started.',
    DayStatus.future => 'Not yet.',
  },
  if (d.slips.isNotEmpty) 'Slips: ${d.slips.map((t) => t.label).join(', ')}',
  if (d.cravings > 0) 'Cravings logged: ${d.cravings}',
  if (d.reflected) 'Nightly reflection done.',
  if (d.autopsy) 'Slip autopsy written.',
  if (d.blocksDone + d.blocksSkipped > 0)
    'Plan blocks: ${d.blocksDone} done, ${d.blocksSkipped} skipped.',
  if (d.moves.isNotEmpty) 'Moves: ${d.moves.map((m) => m.label).join(', ')}',
  if (d.workday) 'Workday.',
  if (d.payday) 'Payday.',
  for (final m in d.milestones) 'Milestone: $m',
];

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.onTap});
  final CalendarDay day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = statusColor(day.status);
    final marks = [
      if (day.cravings > 0) '●',
      if (day.reflected || day.autopsy) '✎',
      if (day.moves.isNotEmpty) '▲',
      if (day.blocksDone > 0) '✓',
      if (day.milestones.isNotEmpty) '⚑',
    ].join();
    return Semantics(
      button: true,
      label:
          '${DateFormat('d MMMM').format(day.day)}: ${dayDetailLines(day).first}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          decoration: BoxDecoration(
            color: c.withValues(
              alpha:
                  day.status == DayStatus.future ||
                      day.status == DayStatus.unknown
                  ? .4
                  : .22,
            ),
            border: Border.all(
              color: c.withValues(alpha: .8),
              width: day.status == DayStatus.silent ? 1.6 : 1,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '${day.day.day}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  if (day.workday)
                    const Text(
                      'W',
                      style: TextStyle(color: muted, fontSize: 9),
                    ),
                  if (day.payday)
                    const Text(
                      '₹',
                      style: TextStyle(color: toxic, fontSize: 9),
                    ),
                ],
              ),
              const Spacer(),
              if (day.moves.isNotEmpty)
                Icon(moveIcon(day.moves.first), size: 11, color: toxic),
              Text(
                marks,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: const TextStyle(color: Colors.white70, fontSize: 9),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
