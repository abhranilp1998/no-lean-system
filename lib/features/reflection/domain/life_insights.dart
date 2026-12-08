import 'package:intl/intl.dart';

import '../../recovery/domain/event_derived_state.dart';
import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/risk_window.dart';
import 'hobbies.dart';
import 'life_models.dart';
import 'reflection_models.dart';

final _dm = DateFormat('d MMM');
DateTime dayOnly(DateTime t) => DateTime(t.year, t.month, t.day);
String _hm(int m) =>
    '${(m ~/ 60 % 24).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// One plan block placed on a real evening.
class PlacedBlock {
  const PlacedBlock({
    required this.block,
    required this.start,
    required this.end,
    required this.fits,
  });

  final PlanBlock block;
  final DateTime start;
  final DateTime end;

  /// False when it overlaps work on that day. Unfit blocks are never counted
  /// as broken.
  final bool fits;
}

List<PlacedBlock> placePlan(LifeState life, DateTime day) => [
  for (final b in life.plan)
    if (b.runsOn(day))
      () {
        final t = b.timesOn(day, life.work);
        final start = DateTime(
          day.year,
          day.month,
          day.day,
          t.start ~/ 60,
          t.start % 60,
        );
        final end = start.add(Duration(minutes: t.minutes));
        return PlacedBlock(
          block: b,
          start: start,
          end: end,
          fits: !life.work.busy(start, end),
        );
      }(),
];

/// A suggested block: what, when and for how long.
class BlockSuggestion {
  const BlockSuggestion(
    this.activity,
    this.startMinutes,
    this.minutes,
    this.why,
  );

  final String activity;
  final int startMinutes;
  final int minutes;
  final String why;

  String get timeLabel => '${_hm(startMinutes)}–${_hm(startMinutes + minutes)}';
}

/// Suggestions that fit around work on [day]: small blocks on workdays,
/// bigger ones on off days. Times sit inside or right before the risk window.
List<BlockSuggestion> suggestBlocks({
  required RiskWindow window,
  required WorkSchedule work,
  required DateTime day,
  Hobby? hobby,
}) {
  final shift = work.shiftOn(day);
  final ws = window.startMinutes;
  final out = <BlockSuggestion>[];
  bool free(int start, int minutes) {
    final from = DateTime(
      day.year,
      day.month,
      day.day,
      start ~/ 60,
      start % 60,
    );
    return !work.busy(from, from.add(Duration(minutes: minutes)));
  }

  if (shift == null) {
    out.add(
      BlockSuggestion(
        'Jog or brisk walk outside',
        ws,
        45,
        'Off day: open the window moving, not scrolling.',
      ),
    );
    out.add(
      BlockSuggestion(
        hobby?.name ?? 'Hobby block',
        ws + 60,
        60,
        'The longest block, right when it usually gets you.',
      ),
    );
    out.add(
      BlockSuggestion(
        'Gym or sport',
        ws + 135,
        60,
        'Burn the last of the restlessness.',
      ),
    );
    out.add(
      BlockSuggestion(
        'Walk outside, no phone',
        (ws + window.durationMinutes - 30) % 1440,
        30,
        'Close the window outside the old spot.',
      ),
    );
    return out;
  }
  final endMin = (shift.end.hour * 60 + shift.end.minute);
  final lunch =
      (work.startMinutes +
          ((shift.end.difference(shift.start).inMinutes) ~/ 2)) %
      1440;
  if (work.nightShift) {
    out.add(
      BlockSuggestion(
        '20-min walk before the shift',
        (work.startMinutes - 40) % 1440,
        20,
        'Night shift: move before you go in.',
      ),
    );
    out.add(
      BlockSuggestion(
        '20-min home workout after waking',
        (endMin + 8 * 60) % 1440,
        20,
        'Wake up into effort, not into a craving.',
      ),
    );
    return out;
  }
  out.add(
    BlockSuggestion(
      'Lunch-break walk',
      lunch,
      10,
      'Ten minutes outside in the middle of the shift.',
    ),
  );
  out.add(
    BlockSuggestion(
      'Get off one stop early / walk the last stretch',
      endMin,
      work.commuteMinutes > 0 ? work.commuteMinutes.clamp(10, 30) : 15,
      'The ride home is where the plan usually dies.',
    ),
  );
  final after = (endMin + work.commuteMinutes) % 1440;
  out.add(
    BlockSuggestion(
      '10-min walk right after work',
      after,
      10,
      'Before you sit down. Before you open the old chat.',
    ),
  );
  out.add(
    BlockSuggestion(
      '20-min home workout',
      (after + 20) % 1440,
      20,
      'Fits any workday. No travel, no excuse.',
    ),
  );
  final windowEnd = (ws + window.durationMinutes) % 1440;
  final eveningFree = ((windowEnd - after) % 1440);
  if (eveningFree >= 90 && free((after + 45) % 1440, 60)) {
    out.add(
      BlockSuggestion(
        'Evening gym',
        (after + 45) % 1440,
        60,
        'There is time for it today.',
      ),
    );
  } else if (hobby != null) {
    out.add(
      BlockSuggestion(
        '${hobby.name}: 15-min step',
        (after + 45) % 1440,
        15,
        'Short day, tiny step.',
      ),
    );
  }
  return out;
}

/// Blocks from earlier evenings that still need a done/skipped answer:
/// up to 3 days back, fitting only, not yet checked.
List<PlacedBlock> blocksToCheck(LifeState life, DateTime now) {
  final checked = {for (final c in life.checks) c.key};
  final out = <PlacedBlock>[];
  for (var i = 3; i >= 0; i--) {
    final day = DateTime(now.year, now.month, now.day - i);
    for (final p in placePlan(life, day)) {
      if (!p.fits || p.end.isAfter(now)) continue;
      final created = p.block.createdAt;
      if (created != null && p.end.isBefore(created)) continue;
      if (!checked.contains('${dayKeyOf(day)}/${p.block.id}')) out.add(p);
    }
  }
  return out;
}

class PlanTally {
  const PlanTally(this.done, this.skipped);
  final int done;
  final int skipped;
}

PlanTally tallyPlan(LifeState life, {required DateTime since}) {
  final recent = life.checks.where((c) => !c.at.isBefore(since));
  return PlanTally(
    recent.where((c) => c.done).length,
    recent.where((c) => !c.done).length,
  );
}

String weekStartKey(DateTime day) =>
    dayKeyOf(DateTime(day.year, day.month, day.day - (day.weekday - 1)));

/// Progress toward a custom milestone, from real data only.
int milestoneProgress(
  CustomMilestone m, {
  required ReflectionContent content,
  required List<RecoveryEvent> events,
  required DateTime lastDose,
  required DateTime now,
}) {
  final life = content.life;
  final since = m.createdAt;
  switch (m.metric) {
    case MilestoneMetric.leanCleanDays:
      return now.difference(lastDose).inDays;
    case MilestoneMetric.cleanPaydays:
      var n = 0;
      final resets = events
          .where(
            (e) =>
                e.type == RecoveryEventType.relapse && resetsLeanCleanTimer(e),
          )
          .map((e) => dayKeyOf(e.timestamp.toLocal()))
          .toSet();
      for (
        var d = dayOnly(since);
        !d.isAfter(dayOnly(now).subtract(const Duration(days: 1)));
        d = DateTime(d.year, d.month, d.day + 1)
      ) {
        if (life.work.isPayday(d) && !resets.contains(dayKeyOf(d))) n++;
      }
      return n;
    case MilestoneMetric.moves:
      return life.moves.where((x) => !x.at.isBefore(since)).length;
    case MilestoneMetric.gymSessions:
      return life.moves
          .where((x) => x.kind == MoveKind.gym && !x.at.isBefore(since))
          .length;
    case MilestoneMetric.reflections:
      return content.entries
          .where(
            (e) =>
                e.kind == ReflectionKind.nightly &&
                !e.createdAt.isBefore(since),
          )
          .length;
    case MilestoneMetric.planBlocksDone:
      return life.checks.where((c) => c.done && !c.at.isBefore(since)).length;
    case MilestoneMetric.promisesKept:
      return content.promises
          .where(
            (p) =>
                p.status == PromiseStatus.kept &&
                (p.checkedAt ?? p.madeAt).isAfter(since),
          )
          .length;
    case MilestoneMetric.hobbyDays:
      return life.challenges
          .where((c) => !c.startedAt.isBefore(since))
          .fold(0, (s, c) => s + c.daysDone.length);
  }
}

/// Marks newly reached milestones. Returns the updated list and the ones hit.
({List<CustomMilestone> all, List<CustomMilestone> hit}) syncMilestones(
  ReflectionContent content, {
  required List<RecoveryEvent> events,
  required DateTime lastDose,
  required DateTime now,
}) {
  final hit = <CustomMilestone>[];
  final all = [
    for (final m in content.life.milestones)
      if (m.achievedAt == null &&
          milestoneProgress(
                m,
                content: content,
                events: events,
                lastDose: lastDose,
                now: now,
              ) >=
              m.target)
        () {
          final a = m.achieve(now);
          hit.add(a);
          return a;
        }()
      else
        m,
  ];
  return (all: all, hit: hit);
}

/// Lines for "FIX YOUR LIFE" receipts. Brutal about the numbers.
List<({String id, String title, List<String> lines})> lifeReceiptSections({
  required ReflectionContent content,
  required List<RecoveryEvent> events,
  required RiskWindow window,
  required DateTime now,
  required double moneyKept,
  required ReflectionTone tone,
}) {
  final life = content.life;
  final out = <({String id, String title, List<String> lines})>[];
  final d14 = now.subtract(const Duration(days: 14));
  final d30 = now.subtract(const Duration(days: 30));
  final cravings = events
      .where(
        (e) =>
            e.type == RecoveryEventType.craving && !e.timestamp.isBefore(d30),
      )
      .toList();

  // Plan blocks.
  if (life.plan.isNotEmpty || life.checks.isNotEmpty) {
    final t = tallyPlan(life, since: d14);
    final owed = blocksToCheck(life, now).length;
    final skippedNames = <String, int>{};
    for (final c in life.checks.where((c) => !c.done && !c.at.isBefore(d14))) {
      skippedNames[c.activity] = (skippedNames[c.activity] ?? 0) + 1;
    }
    final worst = skippedNames.entries.isEmpty
        ? null
        : skippedNames.entries.reduce((a, b) => b.value > a.value ? b : a);
    out.add((
      id: 'plan',
      title: 'RISK-WINDOW PLAN',
      lines: [
        'Blocks done ${t.done}, skipped ${t.skipped} in 14 days.${t.done + t.skipped == 0 ? ' Thin data — answer the next-day check.' : ''}',
        if (worst != null && worst.value >= 2)
          tone.say(
            'You skipped "${worst.key}" ${worst.value} times. That block is fiction.',
            'You skipped "${worst.key}" ${worst.value} times. Make it smaller.',
          ),
        if (owed > 0)
          '$owed ${owed == 1 ? 'block' : 'blocks'} still unanswered.',
        if (life.work.enabled)
          'Blocks that clashed with work are not counted against you.',
      ],
    ));
  }

  // Move days vs cravings.
  if (life.moves.isNotEmpty) {
    final moveDays = {
      for (final m in life.moves.where((m) => !m.at.isBefore(d30)))
        dayKeyOf(m.at.toLocal()),
    };
    final firstMove = life.moves
        .map((m) => m.at)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final start = dayOnly(firstMove.isAfter(d30) ? firstMove : d30);
    var moveN = 0, restN = 0, moveC = 0, restC = 0;
    for (
      var d = start;
      d.isBefore(dayOnly(now));
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      final k = dayKeyOf(d);
      final c = cravings
          .where((e) => dayKeyOf(e.timestamp.toLocal()) == k)
          .length;
      if (moveDays.contains(k)) {
        moveN++;
        moveC += c;
      } else {
        restN++;
        restC += c;
      }
    }
    final lines = <String>[
      '${life.moves.where((m) => !m.at.isBefore(d30)).length} moves logged in 30 days on ${moveDays.length} days.',
    ];
    if (moveN >= 3 && restN >= 3) {
      final a = moveC / moveN, b = restC / restN;
      lines.add(
        'Cravings: ${a.toStringAsFixed(1)}/day on move days ($moveN days) vs ${b.toStringAsFixed(1)}/day without ($restN days).',
      );
      if (a < b) {
        lines.add('Moving works for you. The numbers say so, not a poster.');
      }
      if (a >= b) {
        lines.add(
          'No difference yet. Move earlier — inside the window, not after it.',
        );
      }
    } else {
      lines.add(
        'Thin data: need 3+ move days and 3+ rest days to compare cravings ($moveN and $restN so far).',
      );
    }
    out.add((id: 'moves', title: 'MOVING VS CRAVING', lines: lines));
  }

  // Basics.
  final basics = content.entries
      .where(
        (e) =>
            e.kind == ReflectionKind.nightly &&
            (e.sleepHours != null || e.meals != null),
      )
      .toList();
  if (basics.isNotEmpty) {
    int eveningCravings(DateTime day) => cravings
        .where(
          (e) =>
              dayKeyOf(e.timestamp.toLocal()) == dayKeyOf(day) &&
              window.contains(e.timestamp.toLocal()),
        )
        .length;
    final lines = <String>[];
    final poorSleep = basics
        .where((e) => e.sleepHours != null && e.sleepHours! < 6)
        .toList();
    final okSleep = basics
        .where((e) => e.sleepHours != null && e.sleepHours! >= 6)
        .toList();
    if (poorSleep.length >= 2 && okSleep.length >= 2) {
      double avg(List<ReflectionEntry> l) =>
          l.fold<int>(0, (s, e) => s + eveningCravings(e.createdAt.toLocal())) /
          l.length;
      lines.add(
        'Under 6 h sleep (${poorSleep.length} nights): ${avg(poorSleep).toStringAsFixed(1)} evening cravings. 6 h+ (${okSleep.length}): ${avg(okSleep).toStringAsFixed(1)}.',
      );
    } else {
      lines.add(
        'Sleep logged on ${basics.where((e) => e.sleepHours != null).length} nights. Thin data: need 2+ short and 2+ full nights to compare.',
      );
    }
    final skipped = basics
        .where((e) => e.meals != null && e.meals! < 2)
        .toList();
    final fed = basics.where((e) => e.meals != null && e.meals! >= 2).toList();
    if (skipped.length >= 2 && fed.length >= 2) {
      double avg(List<ReflectionEntry> l) =>
          l.fold<int>(0, (s, e) => s + eveningCravings(e.createdAt.toLocal())) /
          l.length;
      lines.add(
        'Days with under 2 meals (${skipped.length}): ${avg(skipped).toStringAsFixed(1)} evening cravings vs ${avg(fed).toStringAsFixed(1)} on fed days (${fed.length}).',
      );
    }
    out.add((id: 'basics', title: 'SLEEP AND FOOD', lines: lines));
  }

  // Weekly goals.
  if (life.goals.isNotEmpty) {
    final thisWeek = weekStartKey(now);
    final lastWeek = weekStartKey(now.subtract(const Duration(days: 7)));
    String tally(String w) {
      final g = life.goals.where((x) => x.weekStart == w);
      return 'kept ${g.where((x) => x.status == GoalStatus.kept).length}, broken ${g.where((x) => x.status == GoalStatus.broken).length}, open ${g.where((x) => x.status == GoalStatus.pending).length}';
    }

    out.add((
      id: 'goals',
      title: 'WEEKLY LIFE GOALS',
      lines: [
        'This week: ${tally(thisWeek)}.',
        'Last week: ${tally(lastWeek)}.',
        for (final g
            in life.goals
                .where((x) => x.status == GoalStatus.broken)
                .toList()
                .reversed
                .take(2))
          'Broken: "${g.text}".',
      ],
    ));
  }

  // Hobby challenges.
  if (life.challenges.isNotEmpty) {
    out.add((
      id: 'hobby',
      title: 'HOBBY TRY-OUTS',
      lines: [
        for (final c in life.challenges.reversed.take(3))
          '${hobbyById(c.hobbyId)?.name ?? c.hobbyId} from ${_dm.format(c.startedAt)}: ${c.daysDone.length}/7 steps done.',
      ],
    ));
  }

  // Money to life.
  final goal = life.moneyGoal;
  if (goal != null) {
    final pct = (moneyKept / goal.price * 100).clamp(0, 100).round();
    out.add((
      id: 'money_life',
      title: 'MONEY TO LIFE',
      lines: [
        '${goal.item}: ₹${moneyKept.round()} of ₹${goal.price.round()} kept ($pct%).',
      ],
    ));
  }

  // Work patterns.
  if (life.work.enabled) {
    final lines = <String>[];
    final afterWork = cravings.where((e) {
      final t = e.timestamp.toLocal();
      for (final off in [0, -1]) {
        final s = life.work.shiftOn(DateTime(t.year, t.month, t.day + off));
        if (s != null &&
            !t.isBefore(s.end) &&
            t.difference(s.end) <= const Duration(hours: 2)) {
          return true;
        }
      }
      return false;
    }).length;
    if (cravings.length >= 5) {
      lines.add(
        '$afterWork of ${cravings.length} cravings (30 days) hit within 2 h after a shift ended.',
      );
    } else {
      lines.add(
        'Only ${cravings.length} cravings logged in 30 days — thin data for work patterns.',
      );
    }
    final slips = events
        .where(
          (e) =>
              e.type == RecoveryEventType.relapse &&
              !e.timestamp.isBefore(d30.subtract(const Duration(days: 60))),
        )
        .toList();
    if (slips.isNotEmpty) {
      final offDay = slips
          .where((e) => !life.work.isWorkday(dayOnly(e.timestamp.toLocal())))
          .length;
      lines.add('$offDay of ${slips.length} slips (90 days) were on off days.');
      if (life.work.paydayOfMonth != null) {
        final nearPay = slips.where((e) {
          final t = dayOnly(e.timestamp.toLocal());
          return [
            0,
            1,
            2,
          ].any((d) => life.work.isPayday(t.subtract(Duration(days: d))));
        }).length;
        lines.add(
          '$nearPay of ${slips.length} slips landed on payday or the 2 days after.',
        );
      }
    }
    out.add((id: 'work', title: 'WORK PATTERNS', lines: lines));
  }
  return out;
}
