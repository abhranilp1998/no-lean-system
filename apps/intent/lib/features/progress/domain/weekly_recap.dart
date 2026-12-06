import '../../habits/domain/habit.dart';
import '../../planning/domain/workspace.dart';
import '../../sessions/domain/focus_session.dart';
import 'activity.dart';

String weekStart(String date) => shiftDay(date, 1 - calendarDate(date).weekday);

class HabitWeek {
  HabitWeek(this.habit, this.planned, this.done, this.partial, this.skipped);
  final HabitPlan habit;
  final int planned, done, partial, skipped;
  int get logged => done + partial + skipped;
  int get notLogged => planned - logged;
}

class WeeklyRecap {
  WeeklyRecap({
    required IntentWorkspace workspace,
    required this.start,
    required this.today,
  }) {
    if (weekStart(start) != start || start.compareTo(weekStart(today)) > 0) {
      throw const FormatException('Invalid recap week.');
    }
    final end = shiftDay(start, 6);
    final through = end.compareTo(today) > 0 ? today : end;
    for (final habit in workspace.habits) {
      var planned = 0;
      for (
        var date = start;
        date.compareTo(through) <= 0;
        date = shiftDay(date, 1)
      ) {
        if (habit.dueOn(date)) planned++;
      }
      final records = workspace.checkIns
          .where(
            (c) =>
                c.habitId == habit.id &&
                c.date.compareTo(start) >= 0 &&
                c.date.compareTo(through) <= 0,
          )
          .toList();
      if (planned > 0) {
        habits.add(
          HabitWeek(
            habit,
            planned,
            records.where((c) => c.outcome == CheckInOutcome.done).length,
            records.where((c) => c.outcome == CheckInOutcome.partial).length,
            records.where((c) => c.outcome == CheckInOutcome.skipped).length,
          ),
        );
      }
    }
    sessions.addAll(
      workspace.sessions.where(
        (s) =>
            !s.isActive &&
            sessionDate(s).compareTo(start) >= 0 &&
            sessionDate(s).compareTo(through) <= 0,
      ),
    );
  }
  final String start, today;
  String get end => shiftDay(start, 6);
  final habits = <HabitWeek>[];
  final sessions = <FocusSession>[];
  int get planned => habits.fold(0, (sum, h) => sum + h.planned);
  int get logged => habits.fold(0, (sum, h) => sum + h.logged);
  int get notLogged => planned - logged;
  int get sessionMs => sessions.fold(0, (sum, s) => sum + s.accumulatedMs);
  int outcomeCount(FocusState state) =>
      sessions.where((s) => s.state == state).length;
  int get reflectionCount => sessions.where((s) => s.reflection != null).length;
  int helpfulnessCount(String value) =>
      sessions.where((s) => s.reflection?.helpfulness == value).length;
}
