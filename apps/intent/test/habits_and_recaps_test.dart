import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intent/demo/demo_workspace.dart';
import 'package:intent/features/habits/application/habit_controller.dart';
import 'package:intent/features/habits/domain/habit.dart';
import 'package:intent/features/planning/application/workspace_controller.dart';
import 'package:intent/features/planning/data/workspace_repository.dart';
import 'package:intent/features/planning/domain/workspace.dart';
import 'package:intent/features/progress/domain/activity.dart';
import 'package:intent/features/progress/domain/weekly_recap.dart';
import 'package:intent/features/sessions/application/session_controller.dart';
import 'package:intent/features/sessions/domain/focus_session.dart';

import 'support/restriction_fake.dart';
import 'support/workspace_fakes.dart';

HabitPlan habit({
  String id = 'h',
  String start = '2026-12-01',
  List<int> days = const [1, 2, 3, 4, 5, 6, 7],
}) => HabitPlan(
  id: id,
  versions: [
    HabitVersion(
      revision: 1,
      effectiveFrom: start,
      title: 'Read ten pages',
      weekdays: days,
    ),
  ],
);
HabitCheckIn check(
  String id,
  String date,
  CheckInOutcome outcome, {
  String habitId = 'h',
  int revision = 1,
}) => HabitCheckIn(
  id: id,
  habitId: habitId,
  planRevision: revision,
  date: date,
  recordedUtcMs: DateTime.parse('${date}T12:00:00Z').millisecondsSinceEpoch,
  zone: 'UTC',
  outcome: outcome,
  note: '',
);
FocusSession session(
  String id,
  String date,
  FocusState state, {
  String? helpfulness,
}) => FocusSession(
  id: id,
  goalId: 'demo-goal-study',
  title: 'Focus',
  reason: '',
  plannedMs: 300000,
  startedUtcMs: DateTime.parse('${date}T11:00:00Z').millisecondsSinceEpoch,
  bootId: 'boot-1',
  state: state,
  accumulatedMs: 120000,
  runStartedElapsedMs: 100000,
  endedUtcMs: state == FocusState.running
      ? null
      : DateTime.parse('${date}T12:00:00Z').millisecondsSinceEpoch,
  endReason: state == FocusState.running
      ? null
      : state == FocusState.ended
      ? 'finishedEarly'
      : state == FocusState.cancelled
      ? 'cancelled'
      : 'deviceRestart',
  reflection: helpfulness == null
      ? null
      : SessionReflection(note: '', helpfulness: helpfulness),
);

void main() {
  late MemoryWorkspaceRepository repo;
  late WorkspaceController workspace;
  late FakeRestrictionGateway gateway;
  late SessionController sessions;
  late HabitController controller;
  setUp(() async {
    repo = MemoryWorkspaceRepository();
    workspace = WorkspaceController(repo);
    await workspace.load();
    gateway = FakeRestrictionGateway();
    sessions = SessionController(workspace, gateway);
    controller = HabitController(workspace, sessions);
    await sessions.refresh();
  });
  tearDown(() {
    sessions.dispose();
    workspace.dispose();
  });

  test('calendar dates reject impossible values; weeks survive year/DST boundaries', () {
    expect(() => calendarDate('2026-02-30'), throwsFormatException);
    expect(() => calendarDate('2026-2-02'), throwsFormatException);
    expect(shiftDay('2024-02-28', 1), '2024-02-29');
    expect(shiftDay('2026-03-08', 1), '2026-03-09');
    expect(weekStart('2026-01-01'), '2025-12-29');
  });
  test('check-in correction is unique, serialized, persists after reload, and can be removed', () async {
    await controller.savePlan(title: 'Read', weekdays: {1, 2, 3, 4, 5, 6, 7});
    final id = workspace.workspace.habits.single.id;
    await Future.wait([
      controller.checkIn(
        habitId: id,
        date: controller.today,
        outcome: CheckInOutcome.done,
        note: 'First',
      ),
      controller.checkIn(
        habitId: id,
        date: controller.today,
        outcome: CheckInOutcome.partial,
        note: 'Corrected',
      ),
    ]);
    expect(workspace.workspace.checkIns.length, 1);
    expect(workspace.workspace.checkIns.single.note, 'Corrected');
    final restored = WorkspaceController(repo);
    await restored.load();
    expect(restored.workspace.checkIns.single.outcome, CheckInOutcome.partial);
    restored.dispose();
    await controller.removeCheckIn(workspace.workspace.checkIns.single.id);
    expect(workspace.workspace.checkIns, isEmpty);
    expect(workspace.workspace.habits.length, 1);
  });
  test('future, too-old and unplanned dates cannot become check-ins', () async {
    await controller.savePlan(title: 'Tuesday only', weekdays: {2});
    final id = workspace.workspace.habits.single.id;
    for (final date in [
      controller.today,
      shiftDay(controller.today, 1),
      shiftDay(controller.today, -7),
    ]) {
      await expectLater(
        controller.checkIn(
          habitId: id,
          date: date,
          outcome: CheckInOutcome.done,
          note: '',
        ),
        throwsStateError,
      );
    }
    expect(workspace.workspace.checkIns, isEmpty);
  });
  test('prospective edits and archive leave historical versions and records intact', () async {
    await controller.savePlan(
      title: 'Original',
      weekdays: {1, 2, 3, 4, 5, 6, 7},
    );
    final id = workspace.workspace.habits.single.id;
    await controller.checkIn(
      habitId: id,
      date: controller.today,
      outcome: CheckInOutcome.done,
      note: 'Original record',
    );
    await controller.savePlan(id: id, title: 'Tomorrow', weekdays: {2});
    final plan = workspace.workspace.habits.single;
    expect(plan.versionOn(controller.today)!.title, 'Original');
    expect(plan.versionOn(shiftDay(controller.today, 1))!.title, 'Tomorrow');
    await controller.archive(id);
    expect(workspace.workspace.habits.single.dueOn(controller.today), isTrue);
    expect(
      workspace.workspace.habits.single.dueOn(shiftDay(controller.today, 1)),
      isFalse,
    );
    expect(workspace.workspace.checkIns.single.planRevision, 1);
    await expectLater(
      controller.savePlan(id: id, title: 'Again', weekdays: {1}),
      throwsStateError,
    );
  });
  test(
    'failed writes retain old outcomes and drafts can retry; demo cannot write',
    () async {
      await controller.savePlan(title: 'Read', weekdays: {1, 2, 3, 4, 5, 6, 7});
      final id = workspace.workspace.habits.single.id;
      repo.writeError = Exception('full');
      await expectLater(
        controller.checkIn(
          habitId: id,
          date: controller.today,
          outcome: CheckInOutcome.done,
          note: '',
        ),
        throwsException,
      );
      expect(workspace.workspace.checkIns, isEmpty);
      repo.writeError = null;
      await controller.checkIn(
        habitId: id,
        date: controller.today,
        outcome: CheckInOutcome.done,
        note: 'Retry',
      );
      workspace.setDemo(true);
      await expectLater(
        controller.savePlan(title: 'No', weekdays: {1}),
        throwsStateError,
      );
      workspace.setDemo(false);
      expect(workspace.workspace.checkIns.single.note, 'Retry');
    },
  );
  test('recap counts planned elapsed dates, explicit outcomes and unknowns separately', () {
    final state = IntentWorkspace(
      habits: [habit()],
      checkIns: [
        check('a', '2026-12-07', CheckInOutcome.done),
        check('b', '2026-12-08', CheckInOutcome.skipped),
      ],
    );
    final recap = WeeklyRecap(
      workspace: state,
      start: '2026-12-07',
      today: '2026-12-09',
    );
    expect(recap.planned, 3);
    expect(recap.logged, 2);
    expect(recap.notLogged, 1);
    expect(recap.habits.single.done, 1);
    expect(recap.habits.single.partial, 0);
    expect(recap.habits.single.skipped, 1);
    expect(
      () => WeeklyRecap(
        workspace: state,
        start: '2026-12-14',
        today: '2026-12-09',
      ),
      throwsFormatException,
    );
  });
  test(
    'midweek version and archive changes do not rewrite earlier denominators',
    () {
      final plan = HabitPlan(
        id: 'h',
        versions: [
          HabitVersion(
            revision: 1,
            effectiveFrom: '2026-12-07',
            title: 'Original',
            weekdays: {1, 2},
          ),
          HabitVersion(
            revision: 2,
            effectiveFrom: '2026-12-09',
            title: 'New',
            weekdays: {3, 4, 5},
          ),
        ],
        archivedFrom: '2026-12-11',
      );
      final recap = WeeklyRecap(
        workspace: IntentWorkspace(
          habits: [plan],
          checkIns: [check('a', '2026-12-07', CheckInOutcome.partial)],
        ),
        start: '2026-12-07',
        today: '2026-12-13',
      );
      expect(recap.planned, 4);
      expect(recap.logged, 1);
      expect(recap.notLogged, 3);
      expect(plan.versionOn('2026-12-07')!.title, 'Original');
    },
  );
  test(
    'ended session totals and reflection sample sizes exclude active sessions',
    () {
      final state = DemoWorkspace.create().copyWith(
        sessions: [
          session('a', '2026-12-07', FocusState.ended, helpfulness: 'helpful'),
          session('b', '2026-12-08', FocusState.cancelled),
          session(
            'c',
            '2026-12-09',
            FocusState.interrupted,
            helpfulness: 'unsure',
          ),
          session('d', '2026-12-09', FocusState.running),
        ],
      );
      final recap = WeeklyRecap(
        workspace: state,
        start: '2026-12-07',
        today: '2026-12-09',
      );
      expect(recap.sessions.length, 3);
      expect(recap.sessionMs, 360000);
      expect(recap.outcomeCount(FocusState.ended), 1);
      expect(recap.outcomeCount(FocusState.cancelled), 1);
      expect(recap.outcomeCount(FocusState.interrupted), 1);
      expect(recap.reflectionCount, 2);
      expect(recap.helpfulnessCount('helpful'), 1);
      expect(recap.helpfulnessCount('unsure'), 1);
    },
  );
  test('history keeps intended date after backfill, filters types/dates and breaks ties deterministically', () {
    final state = DemoWorkspace.create().copyWith(
      habits: [habit()],
      checkIns: [
        check('b', '2026-12-07', CheckInOutcome.done),
        check('a', '2026-12-08', CheckInOutcome.partial),
      ],
      sessions: [session('s', '2026-12-08', FocusState.ended)],
    );
    expect(activityHistory(state).map((e) => e.key), [
      'habit:a',
      'session:s',
      'habit:b',
    ]);
    expect(activityHistory(state, kind: ActivityKind.habits).length, 2);
    expect(
      activityHistory(state, kind: ActivityKind.sessions, from: '2026-12-09'),
      isEmpty,
    );
    expect(
      activityHistory(state, through: '2026-12-07').single.checkIn!.date,
      '2026-12-07',
    );
  });
  test('workspace rejects duplicate dates, bad version/goal references and invalid outcomes', () {
    final record = check('a', '2026-12-07', CheckInOutcome.done);
    expect(
      () => IntentWorkspace(
        habits: [habit()],
        checkIns: [record, check('b', '2026-12-07', CheckInOutcome.partial)],
      ),
      throwsFormatException,
    );
    expect(
      () => IntentWorkspace(
        habits: [habit()],
        checkIns: [
          check('b', '2026-12-07', CheckInOutcome.partial, revision: 2),
        ],
      ),
      throwsFormatException,
    );
    expect(() => IntentWorkspace(checkIns: [record]), throwsFormatException);
    expect(
      () => HabitCheckIn.fromJson({...record.toJson(), 'outcome': 'success'}),
      throwsFormatException,
    );
    expect(
      () => IntentWorkspace(
        habits: [
          HabitPlan(
            id: 'bad',
            versions: [
              HabitVersion(
                revision: 1,
                effectiveFrom: '2026-12-07',
                title: 'Bad',
                weekdays: {1},
                goalId: 'missing',
              ),
            ],
          ),
        ],
      ),
      throwsFormatException,
    );
  });
  test('v3 read is non-mutating; v4 saves preserve all v3 bytes and sibling recovery data', () async {
    final dir = await Directory.systemTemp.createTemp('intent-phase4-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/intent/workspace.json');
    await file.parent.create();
    final data = DemoWorkspace.create().toJson()
      ..['version'] = 3
      ..remove('habits')
      ..remove('checkIns');
    final original = jsonEncode(data);
    await file.writeAsString(original);
    final sibling = File('${dir.path}/recovery/current.json');
    await sibling.parent.create();
    await sibling.writeAsString('DO NOT TOUCH');
    final repository = FileWorkspaceRepository(
      supportDirectory: () async => dir,
    );
    final old = (await repository.read())!;
    expect(old.habits, isEmpty);
    expect(old.checkIns, isEmpty);
    expect(await file.readAsString(), original);
    await repository.write(
      old.copyWith(
        habits: [habit()],
        checkIns: [check('a', '2026-12-07', CheckInOutcome.done)],
      ),
    );
    await repository.write((await repository.read())!.copyWith(revision: 2));
    final source =
        (await file.parent
                .list()
                .where((f) => f.path.contains('legacy-v3-'))
                .toList())
            .single;
    expect(await File(source.path).readAsString(), original);
    expect(await sibling.readAsString(), 'DO NOT TOUCH');
    expect(
      (await repository.read())!.checkIns.single.outcome,
      CheckInOutcome.done,
    );
  });
}
