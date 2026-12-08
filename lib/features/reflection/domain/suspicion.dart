import 'package:intl/intl.dart';

import '../../recovery/domain/event_derived_state.dart';
import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/risk_window.dart';
import 'reflection_models.dart';

/// "Unlogged-use suspicion": nothing physically blocks use on his phone, so
/// silence is treated as a signal, never as clean time. Every signal cites
/// the dates and counts it is built from. A suspicion never touches the
/// timer; only a real relapse log does.
enum SuspicionLevel { thin, low, medium, high }

class SuspicionSignal {
  const SuspicionSignal({
    required this.id,
    required this.weight,
    required this.line,
    this.receipts = const [],
  });

  final String id;

  /// 1 = worth a look, 2 = strong, 3 = very strong.
  final int weight;

  /// The blunt sentence, with its numbers.
  final String line;

  /// Dates and counts it was built from.
  final List<String> receipts;
}

class SuspicionReport {
  const SuspicionReport({
    required this.level,
    required this.signals,
    required this.suspectEvenings,
    required this.evaluatedEvenings,
    required this.trackedDays,
    this.thinReason,
  });

  final SuspicionLevel level;
  final List<SuspicionSignal> signals;

  /// Evenings (local midnight of the day the window opened) that look like
  /// they could hide unlogged use, newest first. Feeds the "be honest" sheet.
  final List<DateTime> suspectEvenings;
  final int evaluatedEvenings;
  final int trackedDays;
  final String? thinReason;

  int get score => signals.fold(0, (sum, s) => sum + s.weight);
}

final _day = DateFormat('d MMM');
String _d(DateTime t) => _day.format(t);
String _list(Iterable<DateTime> days, {int max = 7}) {
  final list = days.take(max).map(_d).toList();
  final extra = days.length - list.length;
  return extra > 0 ? '${list.join(', ')} +$extra more' : list.join(', ');
}

String eveningKey(DateTime day) => DateFormat('yyyy-MM-dd').format(day);

/// Things only he can do: proof he was present and talking to the app.
bool isPresenceEvent(RecoveryEvent e) => switch (e.type) {
  RecoveryEventType.pledge ||
  RecoveryEventType.cleanCheckIn ||
  RecoveryEventType.craving ||
  RecoveryEventType.cravingCheck ||
  RecoveryEventType.sosStart ||
  RecoveryEventType.sosComplete ||
  RecoveryEventType.relapse ||
  RecoveryEventType.codeSession => true,
  _ => false,
};

/// When the presence happened: a back-dated relapse still proves he spoke
/// up at `recordedAt`, and its occurredAt covers the evening it describes.
List<DateTime> presenceTimes(RecoveryEvent e) {
  final recorded = DateTime.tryParse(
    e.metadata['recordedAt']?.toString() ?? '',
  );
  return [e.timestamp.toLocal(), ?recorded?.toLocal()];
}

/// Window start and end for the evening opening on [day].
({DateTime start, DateTime end}) eveningBounds(DateTime day, RiskWindow w) {
  final start = DateTime(
    day.year,
    day.month,
    day.day,
    w.startMinutes ~/ 60,
    w.startMinutes % 60,
  );
  return (start: start, end: start.add(Duration(minutes: w.durationMinutes)));
}

SuspicionReport computeSuspicion({
  required List<RecoveryEvent> events,
  required RiskWindow window,
  required ReflectionContent content,
  required ReflectionSettings settings,
  required DateTime now,
  int lookbackEvenings = 7,
}) {
  final sorted = [...events]
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  final firstReal = sorted
      .where((e) => e.type != RecoveryEventType.daySummary)
      .firstOrNull;
  final trackingStart = firstReal?.timestamp.toLocal() ?? now;
  final trackedDays = now.difference(trackingStart).inDays;
  final presence = <DateTime>[
    for (final e in sorted.where(isPresenceEvent)) ...presenceTimes(e),
    for (final r in content.entries) r.createdAt.toLocal(),
  ]..sort();
  final claimed = {for (final c in content.claims) c.day};

  bool anyPresence(DateTime from, DateTime to) =>
      presence.any((t) => !t.isBefore(from) && !t.isAfter(to));

  final signals = <SuspicionSignal>[];
  final suspects = <DateTime>{};

  // 1. Silent evenings: the window closed with no check-in, craving, SOS,
  // slip log or reflection from the window opening until 4 h after it closed.
  final today = DateTime(now.year, now.month, now.day);
  final silent = <DateTime>[];
  final claimedSilent = <DateTime>[];
  var evaluated = 0;
  for (
    var i = 0;
    i < lookbackEvenings + 7 && evaluated < lookbackEvenings;
    i++
  ) {
    final day = DateTime(today.year, today.month, today.day - i);
    final b = eveningBounds(day, window);
    if (b.end.isAfter(now)) continue;
    if (b.start.isBefore(trackingStart)) break;
    evaluated++;
    if (anyPresence(b.start, b.end.add(const Duration(hours: 4)))) continue;
    if (claimed.contains(eveningKey(day))) {
      claimedSilent.add(day);
    } else {
      silent.add(day);
    }
  }
  final quiet = silent.length + claimedSilent.length;
  if (evaluated > 0 && quiet >= 2) {
    signals.add(
      SuspicionSignal(
        id: 'silent_evenings',
        weight: quiet * 2 >= evaluated ? 3 : 2,
        line:
            'You went silent $quiet of the last $evaluated evenings, all inside ${window.label}. Silence isn\'t clean time.',
        receipts: [
          if (silent.isNotEmpty)
            'No check-in, craving, SOS or log: ${_list(silent)}.',
          if (claimedSilent.isNotEmpty)
            'Said "clean" only afterwards, unverified: ${_list(claimedSilent)}.',
        ],
      ),
    );
  }
  suspects.addAll(silent);

  // 2. Skipped reflections since the nightly check-in was switched on.
  final enabledAt = settings.enabledAt?.toLocal();
  if (settings.reminderEnabled && enabledAt != null) {
    final nightly = {
      for (final e in content.entries.where(
        (e) => e.kind == ReflectionKind.nightly,
      ))
        eveningKey(e.createdAt.toLocal()),
    };
    final skipped = <DateTime>[];
    var nights = 0;
    for (var i = 1; i <= 7; i++) {
      final day = DateTime(today.year, today.month, today.day - i);
      if (day.isBefore(
        DateTime(enabledAt.year, enabledAt.month, enabledAt.day),
      )) {
        break;
      }
      nights++;
      if (!nightly.contains(eveningKey(day))) skipped.add(day);
    }
    if (skipped.length >= 2) {
      signals.add(
        SuspicionSignal(
          id: 'skipped_reflections',
          weight: skipped.length * 2 >= nights ? 2 : 1,
          line:
              'You skipped the nightly reflection ${skipped.length} of the last $nights nights. People skip the questions they don\'t want to answer.',
          receipts: ['Skipped: ${_list(skipped)}.'],
        ),
      );
    }
  }

  // 3. Danger-zone visits with no answer afterwards.
  final zoneCutoff = now.subtract(const Duration(days: 14));
  final unanswered = <RecoveryEvent>[];
  for (final z in sorted.where((e) => e.type == RecoveryEventType.zoneEntry)) {
    final at = z.timestamp.toLocal();
    if (at.isBefore(zoneCutoff) ||
        now.difference(at) < const Duration(hours: 6)) {
      continue;
    }
    if (!anyPresence(at, at.add(const Duration(hours: 6)))) unanswered.add(z);
  }
  if (unanswered.isNotEmpty) {
    final names = <String, int>{};
    for (final z in unanswered) {
      final n = (z.metadata['zoneName'] ?? 'a danger zone').toString();
      names[n] = (names[n] ?? 0) + 1;
    }
    signals.add(
      SuspicionSignal(
        id: 'zone_unanswered',
        weight: unanswered.length >= 2 ? 2 : 1,
        line:
            'You entered a danger zone ${unanswered.length} ${unanswered.length == 1 ? 'time' : 'times'} in 14 days and never said what happened after.',
        receipts: [
          for (final z in unanswered.reversed.take(5))
            '${z.metadata['zoneName'] ?? 'Zone'}: ${DateFormat('d MMM, HH:mm').format(z.timestamp.toLocal())}, nothing logged for 6 h.',
        ],
      ),
    );
    for (final z in unanswered) {
      final t = z.timestamp.toLocal();
      suspects.add(DateTime(t.year, t.month, t.day));
    }
  }

  // 4. Cravings logged, then silence: no recheck, no log for 12 h.
  final cravingCutoff = now.subtract(const Duration(days: 30));
  final dropped = <RecoveryEvent>[];
  for (final c in sorted.where((e) => e.type == RecoveryEventType.craving)) {
    final at = c.timestamp.toLocal();
    if (at.isBefore(cravingCutoff) ||
        now.difference(at) < const Duration(hours: 12)) {
      continue;
    }
    final after = presence.any(
      (t) =>
          t.isAfter(at.add(const Duration(minutes: 1))) &&
          !t.isAfter(at.add(const Duration(hours: 12))),
    );
    if (!after) dropped.add(c);
  }
  if (dropped.isNotEmpty) {
    signals.add(
      SuspicionSignal(
        id: 'craving_then_silence',
        weight: dropped.length >= 2 ? 2 : 1,
        line:
            '${dropped.length} ${dropped.length == 1 ? 'craving was' : 'cravings were'} logged and then nothing for 12 hours. A craving doesn\'t end in silence by itself.',
        receipts: [
          for (final c in dropped.reversed.take(5))
            '${DateFormat('d MMM, HH:mm').format(c.timestamp.toLocal())}: intensity ${c.metadata['intensity'] ?? '?'}/10, then silence.',
        ],
      ),
    );
    for (final c in dropped) {
      final t = c.timestamp.toLocal();
      suspects.add(DateTime(t.year, t.month, t.day));
    }
  }

  // 5. Logging gaps: 48 h+ with nothing from him in the last 30 days.
  final gapStart = now.subtract(const Duration(days: 30));
  final recent = [
    if (trackingStart.isAfter(gapStart)) trackingStart else gapStart,
    ...presence.where((t) => t.isAfter(gapStart)),
    now,
  ]..sort();
  final gaps = <({DateTime from, DateTime to})>[];
  for (var i = 1; i < recent.length; i++) {
    if (recent[i].difference(recent[i - 1]) >= const Duration(hours: 48)) {
      gaps.add((from: recent[i - 1], to: recent[i]));
    }
  }
  if (gaps.isNotEmpty && trackedDays >= 3) {
    final hours = gaps.fold<int>(
      0,
      (s, g) => s + g.to.difference(g.from).inHours,
    );
    signals.add(
      SuspicionSignal(
        id: 'logging_gaps',
        weight: hours >= 24 * 7 ? 2 : 1,
        line:
            '${gaps.length} ${gaps.length == 1 ? 'stretch' : 'stretches'} of 2+ days with nothing from you in the last 30 days (${(hours / 24).toStringAsFixed(1)} days total). The counter kept running anyway.',
        receipts: [
          for (final g in gaps.reversed.take(4))
            '${DateFormat('d MMM HH:mm').format(g.from)} → ${DateFormat('d MMM HH:mm').format(g.to)} (${(g.to.difference(g.from).inHours / 24).toStringAsFixed(1)} d).',
        ],
      ),
    );
  }

  // 6. A streak that looks too clean against his own history.
  final resets = sorted
      .where(
        (e) => e.type == RecoveryEventType.relapse && resetsLeanCleanTimer(e),
      )
      .map((e) => e.timestamp.toLocal())
      .toList();
  if (resets.length >= 3) {
    final runs = [
      for (var i = 1; i < resets.length; i++)
        resets[i].difference(resets[i - 1]).inHours / 24,
    ]..sort();
    final median = runs[runs.length ~/ 2];
    final current = now.difference(resets.last).inHours / 24;
    if (current >= 5 && current > 2 * median && current > 0) {
      double rate(DateTime from, DateTime to) {
        final days = to.difference(from).inHours / 24;
        if (days <= 0) return 0;
        return presence
                .where((t) => !t.isBefore(from) && t.isBefore(to))
                .length /
            days;
      }

      final before = rate(resets.first, resets.last);
      final during = rate(resets.last.add(const Duration(minutes: 1)), now);
      if (before > 0 && during <= before * 0.5) {
        final drop = ((1 - during / before) * 100).round();
        signals.add(
          SuspicionSignal(
            id: 'too_clean',
            weight: 2,
            line:
                'Your median run between slips is ${median.toStringAsFixed(1)} days. You\'re showing ${current.floor()} — with $drop% less logging than before. Either this is real, or the app stopped hearing about it.',
            receipts: [
              'Slips that reset the timer: ${resets.length}, last ${_d(resets.last)}.',
              'Logs per day: ${before.toStringAsFixed(1)} before vs ${during.toStringAsFixed(1)} now.',
            ],
          ),
        );
      }
    }
  }

  final score = signals.fold<int>(0, (s, x) => s + x.weight);
  final thin = trackedDays < 5 || evaluated < 3;
  final level = thin
      ? SuspicionLevel.thin
      : score >= 5 || silent.length >= 4
      ? SuspicionLevel.high
      : score >= 2
      ? SuspicionLevel.medium
      : SuspicionLevel.low;
  final suspectList =
      suspects.where((d) => !claimed.contains(eveningKey(d))).toList()
        ..sort((a, b) => b.compareTo(a));
  return SuspicionReport(
    level: level,
    signals: signals,
    suspectEvenings: suspectList.take(14).toList(),
    evaluatedEvenings: evaluated,
    trackedDays: trackedDays,
    thinReason: thin
        ? 'Thin data: $trackedDays ${trackedDays == 1 ? 'day' : 'days'} tracked, $evaluated ${evaluated == 1 ? 'evening' : 'evenings'} to judge. Log honestly and this gets sharper.'
        : null,
  );
}
