import '../../../core/utils/formatters.dart';
import 'recovery_event.dart';
import 'relapse_log_entry.dart';
import 'risk_window.dart';

/// Whether this event resets the lean/codeine clean timer and milestones.
///
/// Non-lean entries stay in the log for safety checks but do not move
/// [computeLastDose] or mark a day unclean. Mixed saves that also contain
/// lean/codeine still reset, because those land as separate lean events.
bool resetsLeanCleanTimer(RecoveryEvent event) {
  if (event.type == RecoveryEventType.recoveryStart) return true;
  if (event.type != RecoveryEventType.relapse) return false;
  final type = RelapseTypeLabel.fromName(event.metadata['relapseType']);
  return type?.isLean ?? true;
}

/// Finds the most recent counter-reset timestamp. A recovery-start event is a
/// neutral baseline and a lean/codeine relapse is a subsequent reset.
DateTime computeLastDose(List<RecoveryEvent> events) {
  final relapses = events
      .where(
        (event) =>
            event.type == RecoveryEventType.relapse &&
            resetsLeanCleanTimer(event),
      )
      .toList();
  relapses.addAll(
    events.where(
      (event) =>
          event.type == RecoveryEventType.recoveryStart &&
          event.metadata['source'] == 'legacyLastDose',
    ),
  );
  if (relapses.isNotEmpty) {
    relapses.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return relapses.first.timestamp;
  }

  final baselines = events
      .where((event) => event.type == RecoveryEventType.recoveryStart)
      .toList();
  if (baselines.isNotEmpty) {
    baselines.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return baselines.first.timestamp;
  }
  if (events.isEmpty) return DateTime.now();
  return events
      .map((event) => event.timestamp)
      .reduce((a, b) => a.isBefore(b) ? a : b);
}

/// Builds the clean days map.
/// A day is clean (`true`) if there's a pledge/cleanCheckIn event for that date key AND no relapse event for that date.
/// A day is unclean (`false`) if there's a relapse event for that date.
Map<String, bool> computeCleanDaysMap(List<RecoveryEvent> events) {
  final map = <String, bool>{};

  for (final event in events) {
    final key = event.type == RecoveryEventType.daySummary
        ? event.metadata['date'] as String
        : dateKey(event.timestamp.toLocal());
    if (event.type == RecoveryEventType.daySummary) {
      if (map[key] != false) map[key] = event.metadata['clean'] as bool;
    }
    if (event.type == RecoveryEventType.relapse &&
        resetsLeanCleanTimer(event)) {
      map[key] = false;
    } else if (event.type == RecoveryEventType.pledge ||
        event.type == RecoveryEventType.cleanCheckIn) {
      if (map[key] != false) {
        map[key] = true;
      }
    }
  }

  return map;
}

/// Counts consecutive clean days backwards from today.
/// A day counts as clean if it has a pledge/cleanCheckIn and no relapse.
int computeCurrentStreak(List<RecoveryEvent> events) {
  final cleanMap = computeCleanDaysMap(events);
  int streak = 0;
  DateTime current = DateTime.now();

  while (true) {
    final key = dateKey(current);
    if (cleanMap[key] == true) {
      streak++;
      current = current.subtract(const Duration(days: 1));
    } else {
      break;
    }
  }

  return streak;
}

/// Finds the longest consecutive run of clean days across all time.
/// Milestones marked corrected (a backdated relapse showed they were never
/// reached, see `reconcileMilestones`) do not count.
int computeLongestStreak(List<RecoveryEvent> events) {
  final cleanMap = computeCleanDaysMap(events);
  final historicalBest = events
      .where(
        (event) =>
            (event.type == RecoveryEventType.milestone &&
                event.metadata['corrected'] != true) ||
            (event.type == RecoveryEventType.relapse &&
                resetsLeanCleanTimer(event)),
      )
      .map(
        (event) => event.type == RecoveryEventType.milestone
            ? event.metadata['days']
            : event.metadata['streakLost'],
      )
      .whereType<num>()
      .fold<int>(0, (best, days) => days.round() > best ? days.round() : best);
  if (cleanMap.isEmpty || events.isEmpty) return historicalBest;

  final days = cleanMap.keys.toList()..sort();
  int longest = 0;
  int currentStreak = 0;
  DateTime? previous;
  for (final key in days) {
    final day = DateTime.parse('${key}T00:00:00Z');
    if (cleanMap[key] == true) {
      currentStreak = previous != null && day.difference(previous).inDays == 1
          ? currentStreak + 1
          : 1;
      if (currentStreak > longest) longest = currentStreak;
    } else {
      currentStreak = 0;
    }
    previous = day;
  }

  return longest > historicalBest ? longest : historicalBest;
}

/// Counts completed SOS sessions that were NOT followed by a relapse within [windowMinutes].
/// Returns a record with `held` (sessions that didn't lead to relapse) and `total` (all completed SOS sessions).
({int held, int total}) computePostSosHoldRate(
  List<RecoveryEvent> events,
  int windowMinutes,
) {
  final sosCompleteEvents = events
      .where((e) => e.type == RecoveryEventType.sosComplete)
      .toList();
  final relapseEvents = events
      .where((e) => e.type == RecoveryEventType.relapse)
      .toList();

  int held = 0;
  int total = sosCompleteEvents.length;

  for (final sos in sosCompleteEvents) {
    final limit = sos.timestamp.add(Duration(minutes: windowMinutes));
    final hasRelapse = relapseEvents.any(
      (r) => r.timestamp.isAfter(sos.timestamp) && r.timestamp.isBefore(limit),
    );

    if (!hasRelapse) {
      held++;
    }
  }

  return (held: held, total: total);
}

/// Returns the hours of day (0-23) sorted by frequency of craving and relapse events.
/// Useful for scheduling adaptive reminders.
List<int> computeHighRiskHours(List<RecoveryEvent> events) {
  final hourCounts = <int, int>{};

  for (final event in events) {
    if (event.type == RecoveryEventType.craving ||
        (event.type == RecoveryEventType.relapse &&
            resetsLeanCleanTimer(event))) {
      final hour = event.timestamp.toLocal().hour;
      hourCounts[hour] = (hourCounts[hour] ?? 0) + 1;
    }
  }

  final sortedEntries = hourCounts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  return sortedEntries.map((e) => e.key).toList();
}

class RiskWindowEvidence {
  const RiskWindowEvidence({
    required this.signalCount,
    this.peakHour,
    this.dominantTrigger,
    this.dominantTriggerCount = 0,
  });

  final int signalCount;
  final int? peakHour;
  final String? dominantTrigger;
  final int dominantTriggerCount;
}

/// Summarizes only observed craving/relapse signals inside the configured
/// local-time window. This is shared by peak-hour UI and notifications so both
/// make the same evidence-backed claim.
RiskWindowEvidence computeRiskWindowEvidence(
  List<RecoveryEvent> events,
  RiskWindow window,
) {
  final signals = events.where((event) {
    if (event.type != RecoveryEventType.craving &&
        event.type != RecoveryEventType.relapse) {
      return false;
    }
    return window.contains(event.timestamp.toLocal());
  }).toList();
  if (signals.isEmpty) return const RiskWindowEvidence(signalCount: 0);

  final hours = <int, int>{};
  final triggers = <String, int>{};
  for (final signal in signals) {
    final hour = signal.timestamp.toLocal().hour;
    hours[hour] = (hours[hour] ?? 0) + 1;

    final trigger = signal.metadata['trigger'];
    if (trigger is String && trigger.trim().isNotEmpty) {
      final normalized = trigger.trim();
      triggers[normalized] = (triggers[normalized] ?? 0) + 1;
    }
    final contextTags = signal.metadata['contextTags'];
    if (contextTags is List) {
      for (final tag in contextTags.whereType<String>()) {
        final normalized = tag.trim();
        if (normalized.isNotEmpty) {
          triggers[normalized] = (triggers[normalized] ?? 0) + 1;
        }
      }
    }
  }

  final rankedHours = hours.entries.toList()
    ..sort((left, right) {
      final byCount = right.value.compareTo(left.value);
      return byCount != 0 ? byCount : left.key.compareTo(right.key);
    });
  final rankedTriggers = triggers.entries.toList()
    ..sort((left, right) {
      final byCount = right.value.compareTo(left.value);
      return byCount != 0 ? byCount : left.key.compareTo(right.key);
    });

  return RiskWindowEvidence(
    signalCount: signals.length,
    peakHour: rankedHours.first.key,
    dominantTrigger: rankedTriggers.firstOrNull?.key,
    dominantTriggerCount: rankedTriggers.firstOrNull?.value ?? 0,
  );
}
