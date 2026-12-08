import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../../core/utils/formatters.dart';
import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/risk_window.dart';
import 'reality_stats.dart';

const receiptLookbackDays = 30;
const _outcomeWindow = Duration(hours: 3);
const _sundayLeadMinutes = 60;

typedef ReceiptCount = ({int count, int total});

class DangerHours {
  const DangerHours(this.startHour, this.hours, this.hits, this.sample);
  final int startHour;
  final int hours;
  final int hits;
  final int sample;

  String get label =>
      '${RiskWindow.formatMinutes(startHour * 60)}–'
      '${RiskWindow.formatMinutes((startHour + hours) * 60)}';

  /// Prefer the highest count, then the shortest window. Only consider starts
  /// in an observed hour so empty padding does not move the warning earlier.
  /// Work from fixed clock buckets so midnight wraps without double counting.
  static DangerHours? fromUses(List<DateTime> uses, DateTime asOf) {
    final recent = List<int>.filled(24, 0);
    final all = List<int>.filled(24, 0);
    final cutoff = asOf.subtract(const Duration(days: receiptLookbackDays));
    var recentCount = 0;
    var allCount = 0;
    for (final use in uses) {
      if (use.isAfter(asOf)) continue;
      final hour = use.toLocal().hour;
      all[hour]++;
      allCount++;
      if (!use.isBefore(cutoff)) {
        recent[hour]++;
        recentCount++;
      }
    }
    final counts = recentCount >= 5 ? recent : all;
    final total = recentCount >= 5 ? recentCount : allCount;
    if (total == 0) return null;
    DangerHours? best;
    for (final hours in [2, 3]) {
      for (var hour = 0; hour < counts.length; hour++) {
        if (counts[hour] == 0) continue;
        final hits =
            counts[hour] +
            counts[(hour + 1) % 24] +
            (hours == 3 ? counts[(hour + 2) % 24] : 0);
        if (best == null || hits > best.hits) {
          best = DangerHours(hour, hours, hits, total);
        }
      }
    }
    return best;
  }
}

/// A single candidate for a local date. Offsets can cross midnight.
typedef AmbushDay = ({
  String date,
  int startMinute,
  int endMinute,
  int checkInSince,
  bool answered,
  String body,
});

List<AmbushDay> planAmbushDays({
  required List<RecoveryEvent> events,
  required List<DateTime> nightlyCheckIns,
  required DateTime now,
  required bool Function(DateTime) muted,
  required int configuredStartMinute,
  bool includeAnswered = false,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final uses = [
    for (final event in events)
      if (isLeanUse(event) && !event.timestamp.isAfter(now)) event.timestamp,
  ];
  if (uses.isEmpty) return const [];
  final checkIns = [
    ...nightlyCheckIns,
    for (final event in events)
      if (event.type == RecoveryEventType.cleanCheckIn ||
          isLeanUse(event) ||
          event.type == RecoveryEventType.sosStart)
        event.timestamp,
  ].where((at) => !at.isAfter(now)).toList();
  final plans = <AmbushDay>[];
  // After day 30 no currently known use remains in the moving sample. Keep
  // one more full week so Android can repeat the settled weekday plan.
  for (var offset = -1; offset <= receiptLookbackDays + 7; offset++) {
    final day = DateTime(today.year, today.month, today.day + offset);
    final hours = DangerHours.fromUses(uses, day.isAfter(now) ? day : now);
    if (hours == null) continue;
    final sunday = day.weekday == DateTime.sunday;
    final start = hours.startHour * 60 - 60;
    final end = (hours.startHour + hours.hours) * 60;
    DateTime at(int minute) =>
        DateTime(day.year, day.month, day.day, 0, minute);
    // A check-in earlier in the evening counts too. For a daytime or
    // overnight cluster, the check-in period starts at the lead-in.
    final checkInSince = math.min(start, configuredStartMinute);
    final checkInStart = at(checkInSince);
    final answered = checkIns.any(
      (t) => !t.isBefore(checkInStart) && t.isBefore(at(end)),
    );
    if (answered && !includeAnswered) continue;
    var minute = start;
    while (minute < end && muted(at(minute))) {
      minute++;
    }
    if (minute == end) continue;
    final count = hours.sample < 3
        ? 'Your usual check-in is still open.'
        : '${hours.hits} of ${hours.sample} recent logged slips fell in ${hours.label}.';
    plans.add((
      date: dateKey(day),
      startMinute: minute,
      endMinute: end,
      checkInSince: checkInSince,
      answered: answered,
      body: sunday
          ? '$count Sunday still counts. Put an answer on the record.'
          : '$count Same window. Change your next move. Check in now.',
    ));
  }
  return plans;
}

int sundayCheckInMinute(int regularMinute) =>
    math.max(0, regularMinute - _sundayLeadMinutes);

String? daySevenReceipt(
  List<RecoveryEvent> events,
  DateTime now,
  DateTime lastReset,
) {
  final days = now.difference(lastReset).inDays;
  if (days < 6 || days > 8) return null;
  final resets = [
    for (final e in events)
      if (isLeanUse(e) && !e.timestamp.isAfter(lastReset)) e.timestamp,
  ]..sort();
  final previous = <Duration>[];
  for (var i = 1; i < resets.length; i++) {
    final gap = resets[i].difference(resets[i - 1]);
    if (gap >= const Duration(days: 7)) previous.add(gap);
  }
  final quick = previous.where((gap) => gap < const Duration(days: 9)).length;
  if (quick < 2) return null;
  return '$quick of ${previous.length} past runs that reached seven days '
      'ended before day nine. You’re at day $days. Open SOS before the urge builds.';
}

ReceiptCount cravingOutcomes(List<RecoveryEvent> events, DateTime now) =>
    _outcomes(
      events,
      now,
      (e) =>
          e.type == RecoveryEventType.craving &&
          ((e.metadata['intensity'] as num?) ?? 0) >= 8,
    );

ReceiptCount sosOutcomes(List<RecoveryEvent> events, DateTime now) => _outcomes(
  events,
  now,
  (e) => e.type == RecoveryEventType.sosStart,
  coalesce: const Duration(minutes: 5),
);

ReceiptCount _outcomes(
  List<RecoveryEvent> events,
  DateTime now,
  bool Function(RecoveryEvent) matches, {
  Duration coalesce = Duration.zero,
}) {
  final times = events.where(matches).map((e) => e.timestamp).toList()..sort();
  final uses = events.where(isLeanUse).map((e) => e.timestamp).toList()..sort();
  var count = 0;
  var total = 0;
  var useIndex = 0;
  DateTime? last;
  for (final time in times) {
    final end = time.add(_outcomeWindow);
    if (end.isAfter(now)) break;
    if (last != null && time.difference(last) <= coalesce) continue;
    last = time;
    total++;
    while (useIndex < uses.length && !uses[useIndex].isAfter(time)) {
      useIndex++;
    }
    if (useIndex < uses.length && !uses[useIndex].isAfter(end)) count++;
  }
  return (count: count, total: total);
}

/// Count pledge days, so tapping the same pledge more than once cannot inflate
/// the denominator. Only a recorded occurrence after the first pledge counts.
ReceiptCount pledgeOutcomes(List<RecoveryEvent> events, DateTime now) {
  final pledged = <String, DateTime>{};
  final broken = <String>{};
  for (final e in events) {
    if (e.type != RecoveryEventType.pledge || e.timestamp.isAfter(now)) {
      continue;
    }
    final key = dateKey(e.timestamp.toLocal());
    if (pledged[key] == null || e.timestamp.isBefore(pledged[key]!)) {
      pledged[key] = e.timestamp;
    }
  }
  for (final e in events) {
    if (!isLeanUse(e) || e.timestamp.isAfter(now)) continue;
    final key = dateKey(e.timestamp.toLocal());
    final before = pledged[key];
    if (before != null && e.timestamp.isAfter(before)) broken.add(key);
  }
  return (count: broken.length, total: pledged.length);
}

String? moneyToThing(double spend, String item, double price) {
  if (spend <= 0 || price <= 0) return null;
  final amount = NumberFormat.decimalPattern('en_IN');
  final whole = (spend / price).floor();
  final comparison = whole > 0
      ? 'That covers ${whole == 1 ? 'one' : amount.format(whole)} at your price.'
      : 'That’s ${(spend / price * 100).round()}% of your price.';
  return 'You want $item (₹${amount.format(price)}). '
      'Estimated 30-day spend: ₹${amount.format(spend)}. $comparison';
}

({List<String> evidence, String verdict}) weeklyCourt(
  List<RecoveryEvent> events,
  DateTime now,
) {
  final start = DateTime(now.year, now.month, now.day - 6);
  final week = events
      .where((e) => !e.timestamp.isBefore(start) && !e.timestamp.isAfter(now))
      .toList();
  final uses = week.where(isLeanUse).toList();
  final useDays = uses.map((e) => dateKey(e.timestamp.toLocal())).toSet();
  final high = week
      .where(
        (e) =>
            e.type == RecoveryEventType.craving &&
            ((e.metadata['intensity'] as num?) ?? 0) >= 8,
      )
      .length;
  final sos = week.where((e) => e.type == RecoveryEventType.sosStart).length;
  final pledges = pledgeOutcomes(week, now);
  return (
    evidence: [
      '${uses.length} logged uses on ${useDays.length} of the last 7 days.',
      '$high high-intensity cravings logged. SOS opened $sos times.',
      if (pledges.total > 0)
        'A use followed the pledge on ${pledges.count} of ${pledges.total} pledge days.',
    ],
    verdict: uses.isNotEmpty
        ? 'Pick the hour you keep losing. Set your check-in before it. Plan a walk, a short jog if you feel well, or a visit with someone you trust.'
        : 'No uses were recorded this week. Pick one thing that worked. Decide when and where you will repeat it.',
  );
}
