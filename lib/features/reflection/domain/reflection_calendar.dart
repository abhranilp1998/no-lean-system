import '../../../core/utils/formatters.dart';
import '../../recovery/domain/event_derived_state.dart';
import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import '../../recovery/domain/risk_window.dart';
import 'life_insights.dart';
import 'life_models.dart';
import 'reflection_models.dart';
import 'suspicion.dart';

/// What one calendar day holds. Clean/slip comes from the same
/// [computeCleanDaysMap] the progress heat map uses.
enum DayStatus { unknown, clean, slip, benzoOnly, silent, future }

class CalendarDay {
  const CalendarDay({
    required this.day,
    required this.status,
    this.slips = const [],
    this.cravings = 0,
    this.reflected = false,
    this.autopsy = false,
    this.blocksDone = 0,
    this.blocksSkipped = 0,
    this.moves = const [],
    this.workday = false,
    this.payday = false,
    this.milestones = const [],
    this.claimedClean = false,
  });

  final DateTime day;
  final DayStatus status;
  final List<RelapseType> slips;
  final int cravings;
  final bool reflected;
  final bool autopsy;
  final int blocksDone;
  final int blocksSkipped;
  final List<MoveKind> moves;
  final bool workday;
  final bool payday;

  /// Clean-time milestone labels and custom milestone titles hit this day.
  final List<String> milestones;

  /// Silent evening he called clean afterwards (unverified).
  final bool claimedClean;
}

List<CalendarDay> buildMonth({
  required int year,
  required int month,
  required List<RecoveryEvent> events,
  required ReflectionContent content,
  required RiskWindow window,
  required DateTime now,
}) {
  final cleanMap = computeCleanDaysMap(events);
  final first = DateTime(year, month, 1);
  final days = DateTime(year, month + 1, 0).day;
  final byDay = <String, List<RecoveryEvent>>{};
  for (final e in events) {
    byDay.putIfAbsent(dateKey(e.timestamp.toLocal()), () => []).add(e);
  }
  final presence = <DateTime>[
    for (final e in events.where(isPresenceEvent)) ...presenceTimes(e),
    for (final r in content.entries) r.createdAt.toLocal(),
  ];
  final sorted =
      events.where((e) => e.type != RecoveryEventType.daySummary).toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  final trackingStart = sorted.isEmpty ? now : sorted.first.timestamp.toLocal();
  final claims = {for (final c in content.claims) c.day};
  final life = content.life;
  final out = <CalendarDay>[];
  for (var i = 0; i < days; i++) {
    final day = DateTime(first.year, first.month, i + 1);
    final key = dateKey(day);
    final evs = byDay[key] ?? const [];
    final slipEvents = evs
        .where((e) => e.type == RecoveryEventType.relapse)
        .toList();
    final types = [
      for (final e in slipEvents)
        RelapseTypeLabel.fromName(e.metadata['relapseType']) ??
            RelapseType.fullLean,
    ];
    final b = eveningBounds(day, window);
    DayStatus status;
    if (day.isAfter(now)) {
      status = DayStatus.future;
    } else if (slipEvents.any(resetsLeanCleanTimer) || cleanMap[key] == false) {
      status = DayStatus.slip;
    } else if (slipEvents.isNotEmpty) {
      status = DayStatus.benzoOnly;
    } else if (!b.end.isAfter(now) &&
        !b.start.isBefore(trackingStart) &&
        !presence.any(
          (t) =>
              !t.isBefore(b.start) &&
              !t.isAfter(b.end.add(const Duration(hours: 4))),
        )) {
      status = DayStatus.silent;
    } else if (cleanMap[key] == true ||
        !day.isBefore(
          DateTime(trackingStart.year, trackingStart.month, trackingStart.day),
        )) {
      status = DayStatus.clean;
    } else {
      status = DayStatus.unknown;
    }
    final dayEntries = content.entries.where(
      (e) => dateKey(e.createdAt.toLocal()) == key,
    );
    final checks = life.checks.where((c) => c.day == key);
    out.add(
      CalendarDay(
        day: day,
        status: status,
        slips: types,
        cravings: evs.where((e) => e.type == RecoveryEventType.craving).length,
        reflected: dayEntries.any((e) => e.kind == ReflectionKind.nightly),
        autopsy: dayEntries.any((e) => e.kind == ReflectionKind.autopsy),
        blocksDone: checks.where((c) => c.done).length,
        blocksSkipped: checks.where((c) => !c.done).length,
        moves: [
          for (final m in life.moves)
            if (dateKey(m.at.toLocal()) == key) m.kind,
        ],
        workday: life.work.isWorkday(day),
        payday: life.work.isPayday(day),
        milestones: [
          for (final e in evs.where(
            (e) => e.type == RecoveryEventType.milestone,
          ))
            (e.metadata['label'] ?? '${e.metadata['days']} days').toString(),
          for (final m in life.milestones)
            if (m.achievedAt != null && dateKey(m.achievedAt!.toLocal()) == key)
              m.title,
        ],
        claimedClean:
            status == DayStatus.silent && claims.contains(dayKeyOf(day)),
      ),
    );
  }
  return out;
}

/// Days of the month, for headline counts in the calendar.
({int clean, int slip, int silent}) monthCounts(List<CalendarDay> days) => (
  clean: days
      .where(
        (d) => d.status == DayStatus.clean || d.status == DayStatus.benzoOnly,
      )
      .length,
  slip: days.where((d) => d.status == DayStatus.slip).length,
  silent: days
      .where((d) => d.status == DayStatus.silent && !d.claimedClean)
      .length,
);

DateTime calendarMonthOf(DateTime t) => dayOnly(DateTime(t.year, t.month, 1));
