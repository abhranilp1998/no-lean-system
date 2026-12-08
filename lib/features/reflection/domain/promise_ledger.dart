import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/risk_window.dart';
import 'reflection_models.dart';

/// The promise covers tonight: due when tonight's risk window closes (or
/// the next one, if it is already past), plus 2 hours of grace.
DateTime promiseDueBy(DateTime madeAt, RiskWindow window) {
  final local = madeAt.toLocal();
  var start = DateTime(
    local.year,
    local.month,
    local.day,
    window.startMinutes ~/ 60,
    window.startMinutes % 60,
  );
  var end = start.add(Duration(minutes: window.durationMinutes));
  if (!local.isBefore(end)) {
    start = DateTime(
      local.year,
      local.month,
      local.day + 1,
      window.startMinutes ~/ 60,
      window.startMinutes % 60,
    );
    end = start.add(Duration(minutes: window.durationMinutes));
  }
  return end.add(const Duration(hours: 2));
}

/// Marks pending promises broken when a slip was logged inside the period
/// they covered. This is the only automatic verdict: a slip log is a fact.
/// "Kept" always needs his own answer.
List<ReflectionPromise> applySlipEvidence(
  List<ReflectionPromise> promises,
  List<RecoveryEvent> events,
  DateTime now,
) {
  final slips = events
      .where((e) => e.type == RecoveryEventType.relapse)
      .toList();
  return [
    for (final p in promises)
      if (p.status != PromiseStatus.pending)
        p
      else
        () {
          final slip = slips
              .where(
                (e) =>
                    e.timestamp.isAfter(p.madeAt) &&
                    !e.timestamp.isAfter(p.dueBy),
              )
              .firstOrNull;
          return slip == null
              ? p
              : p.mark(
                  PromiseStatus.broken,
                  at: now,
                  evidence: 'slipLog:${slip.id}',
                );
        }(),
  ];
}

class PromiseTally {
  const PromiseTally({
    required this.kept,
    required this.broken,
    required this.unanswered,
    required this.pending,
    required this.keptInARow,
  });

  final int kept;
  final int broken;

  /// Due but never checked. Counted against him: dodging the check is a tell.
  final int unanswered;

  /// Not due yet.
  final int pending;

  /// Most recent consecutive kept promises.
  final int keptInARow;

  int get decided => kept + broken;
}

PromiseTally tallyPromises(List<ReflectionPromise> promises, DateTime now) {
  var kept = 0, broken = 0, unanswered = 0, pending = 0;
  for (final p in promises) {
    switch (p.status) {
      case PromiseStatus.kept:
        kept++;
      case PromiseStatus.broken:
        broken++;
      case PromiseStatus.pending:
        if (p.isDue(now)) {
          unanswered++;
        } else {
          pending++;
        }
    }
  }
  var row = 0;
  final decided =
      promises.where((p) => p.status != PromiseStatus.pending).toList()
        ..sort((a, b) => b.madeAt.compareTo(a.madeAt));
  for (final p in decided) {
    if (p.status != PromiseStatus.kept) break;
    row++;
  }
  return PromiseTally(
    kept: kept,
    broken: broken,
    unanswered: unanswered,
    pending: pending,
    keptInARow: row,
  );
}

/// Promises waiting for his kept/broken answer, oldest first.
List<ReflectionPromise> promisesToCheck(
  List<ReflectionPromise> promises,
  DateTime now,
) =>
    promises.where((p) => p.isDue(now)).toList()
      ..sort((a, b) => a.madeAt.compareTo(b.madeAt));

/// The newest slip (last 7 days) with no autopsy yet: the dashboard shows
/// "autopsy owed" for it.
RecoveryEvent? latestUnexaminedSlip(
  List<RecoveryEvent> events,
  ReflectionContent content, {
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final done = {
    for (final e in content.entries)
      if (e.relapseEventId != null) e.relapseEventId!,
  };
  final slips =
      events
          .where(
            (e) =>
                e.type == RecoveryEventType.relapse &&
                at.difference(e.timestamp) <= const Duration(days: 7) &&
                !done.contains(e.id),
          )
          .toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  if (slips.isEmpty) return null;
  // One autopsy covers a batch logged together.
  final batch = slips.first.metadata['batchId'];
  if (batch != null &&
      events.any(
        (e) => e.metadata['batchId'] == batch && done.contains(e.id),
      )) {
    return null;
  }
  return slips.first;
}

/// The slip whose autopsy should open by itself right after an unlock: the
/// newest unexamined slip of the last 7 days that was never put up before.
RecoveryEvent? autopsyToOfferAfterUnlock(
  List<RecoveryEvent> events,
  ReflectionContent content,
  ReflectionSettings settings, {
  DateTime? now,
}) {
  final slip = latestUnexaminedSlip(events, content, now: now);
  if (slip == null || settings.autopsyOffered.contains(slip.id)) return null;
  return slip;
}
