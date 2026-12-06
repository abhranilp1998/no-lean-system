import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../planning/application/workspace_controller.dart';
import '../../sessions/application/session_controller.dart';
import '../domain/habit.dart';

final habitProvider = Provider(
  (ref) =>
      HabitController(ref.read(workspaceProvider), ref.read(sessionProvider)),
);

class HabitController {
  HabitController(this.workspace, this.sessions);
  final WorkspaceController workspace;
  final SessionController sessions;
  Future<void> _actions = Future.value();
  // Queue before refreshing the clock: a concurrent refresh can return early.
  // User corrections must commit in invocation order, even across that await.
  Future<void> _run(Future<void> Function() action) {
    final operation = _actions.then((_) => action());
    _actions = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return operation;
  }

  String get today => sessions.localMoment.dateKey;
  bool canCorrect(String date) =>
      date.compareTo(today) <= 0 && date.compareTo(shiftDay(today, -6)) >= 0;

  Future<void> savePlan({
    String? id,
    required String title,
    required Set<int> weekdays,
    String? goalId,
  }) => _run(() async {
    await sessions.refresh();
    final date = today;
    await workspace.update((current) {
      final old = id == null
          ? null
          : current.habits.firstWhere((h) => h.id == id);
      if (old?.archivedFrom != null) {
        throw StateError(
          'Archived habits cannot be edited. Create a new habit when ready.',
        );
      }
      // Prospective edits preserve the meaning of all existing check-ins.
      final effective = old == null ? date : shiftDay(date, 1);
      if (old != null &&
          effective.compareTo(old.versions.last.effectiveFrom) < 0) {
        throw StateError(
          'The device date is earlier than the latest plan. Check its clock before editing.',
        );
      }
      final version = HabitVersion(
        revision: (old?.versions.last.revision ?? 0) + 1,
        effectiveFrom: effective,
        title: title.trim(),
        weekdays: weekdays,
        goalId: goalId,
      );
      final plan = HabitPlan(
        id: old?.id ?? const Uuid().v4(),
        versions: [...?old?.versions, version],
      );
      return current.copyWith(
        habits: [
          for (final h in current.habits)
            if (h.id != plan.id) h,
          plan,
        ],
      );
    });
  });

  Future<void> archive(String id) => _run(() async {
    await sessions.refresh();
    final date = shiftDay(today, 1);
    await workspace.update((current) {
      final old = current.habits.firstWhere((h) => h.id == id);
      if (old.archivedFrom != null) {
        throw StateError('This habit is already archived.');
      }
      if (date.compareTo(old.versions.last.effectiveFrom) < 0) {
        throw StateError('Check the device date before archiving.');
      }
      return current.copyWith(
        habits: [
          for (final h in current.habits)
            h.id == id
                ? HabitPlan(id: h.id, versions: h.versions, archivedFrom: date)
                : h,
        ],
      );
    });
  });

  Future<void> checkIn({
    required String habitId,
    required String date,
    required CheckInOutcome outcome,
    required String note,
  }) => _run(() async {
    await sessions.refresh();
    calendarDate(date);
    if (!canCorrect(date)) {
      throw StateError(
        'Check-ins can be recorded for today and the previous six days only.',
      );
    }
    final utc = sessions.now?.utcMs ?? DateTime.now().millisecondsSinceEpoch;
    final zone = sessions.localMoment.zone;
    await workspace.update((current) {
      final habit = current.habits.firstWhere((h) => h.id == habitId);
      if (!habit.dueOn(date)) {
        throw StateError('This habit was not planned for that date.');
      }
      final previous = current.checkIns
          .where((c) => c.habitId == habitId && c.date == date)
          .firstOrNull;
      final entry = HabitCheckIn(
        id: previous?.id ?? const Uuid().v4(),
        habitId: habitId,
        planRevision: habit.versionOn(date)!.revision,
        date: date,
        recordedUtcMs: utc,
        zone: zone,
        outcome: outcome,
        note: note.trim(),
      );
      return current.copyWith(
        checkIns: [
          for (final c in current.checkIns)
            if (c.id != entry.id) c,
          entry,
        ],
      );
    });
  });

  Future<void> removeCheckIn(String id) => _run(() async {
    await sessions.refresh();
    await workspace.update((current) {
      final entry = current.checkIns.firstWhere((c) => c.id == id);
      if (!canCorrect(entry.date)) {
        throw StateError(
          'Only check-ins in the last seven dates can be removed.',
        );
      }
      return current.copyWith(
        checkIns: current.checkIns.where((c) => c.id != id).toList(),
      );
    });
  });
}
