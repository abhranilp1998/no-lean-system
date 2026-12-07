import '../../habits/domain/habit.dart';
import '../../planning/domain/workspace.dart';
import '../../sessions/domain/focus_session.dart';

enum ActivityKind { all, habits, sessions }

class ActivityEntry {
  const ActivityEntry({
    required this.key,
    required this.date,
    required this.utcMs,
    this.checkIn,
    this.session,
  });
  final String key, date;
  final int utcMs;
  final HabitCheckIn? checkIn;
  final FocusSession? session;
}

String sessionDate(FocusSession session) => dayKey(
  DateTime.fromMillisecondsSinceEpoch(
    session.endedUtcMs ?? session.startedUtcMs,
  ).toLocal(),
);
List<ActivityEntry> activityHistory(
  IntentWorkspace workspace, {
  ActivityKind kind = ActivityKind.all,
  String? from,
  String? through,
}) {
  final entries =
      [
            if (kind != ActivityKind.sessions)
              for (final check in workspace.checkIns)
                ActivityEntry(
                  key: 'habit:${check.id}',
                  date: check.date,
                  utcMs: check.recordedUtcMs,
                  checkIn: check,
                ),
            if (kind != ActivityKind.habits)
              for (final session in workspace.sessions)
                ActivityEntry(
                  key: 'session:${session.id}',
                  date: sessionDate(session),
                  utcMs: session.endedUtcMs ?? session.startedUtcMs,
                  session: session,
                ),
          ]
          .where(
            (e) =>
                (from == null || e.date.compareTo(from) >= 0) &&
                (through == null || e.date.compareTo(through) <= 0),
          )
          .toList();
  entries.sort((a, b) {
    final date = b.date.compareTo(a.date);
    if (date != 0) return date;
    final stamp = b.utcMs.compareTo(a.utcMs);
    return stamp != 0 ? stamp : a.key.compareTo(b.key);
  });
  return entries;
}
