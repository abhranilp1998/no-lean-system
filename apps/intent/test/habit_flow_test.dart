import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intent/app/intent_app.dart';
import 'package:intent/demo/demo_workspace.dart';
import 'package:intent/features/habits/domain/habit.dart';
import 'package:intent/features/planning/application/workspace_controller.dart';
import 'package:intent/features/restrictions/services/restriction_gateway.dart';
import 'package:intent/features/sessions/domain/focus_session.dart';

import 'support/restriction_fake.dart';
import 'support/workspace_fakes.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    MemoryWorkspaceRepository repo, {
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repo),
          restrictionGatewayProvider.overrideWithValue(
            FakeRestrictionGateway(),
          ),
        ],
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: const IntentApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final finder = find.text(text);
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        250,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  MemoryWorkspaceRepository seeded({bool records = false}) {
    final state = DemoWorkspace.create().copyWith(
      habits: [
        HabitPlan(
          id: 'h',
          versions: [
            HabitVersion(
              revision: 1,
              effectiveFrom: '2026-12-01',
              title: 'Read ten pages',
              weekdays: {1, 2, 3, 4, 5, 6, 7},
            ),
          ],
        ),
      ],
      checkIns: records
          ? [
              HabitCheckIn(
                id: 'c',
                habitId: 'h',
                planRevision: 1,
                date: '2026-12-07',
                recordedUtcMs: 1796644800000,
                zone: 'UTC',
                outcome: CheckInOutcome.done,
                note: 'Read a chapter.',
              ),
            ]
          : [],
      sessions: records
          ? [
              FocusSession(
                id: 's',
                goalId: 'demo-goal-study',
                title: 'Evening focus',
                reason: '',
                plannedMs: 300000,
                startedUtcMs: 1796644000000,
                bootId: 'boot-1',
                state: FocusState.ended,
                accumulatedMs: 120000,
                runStartedElapsedMs: 100000,
                endedUtcMs: 1796644800000,
                endReason: 'finishedEarly',
              ),
            ]
          : [],
    );
    return MemoryWorkspaceRepository()..saved = state;
  }

  testWidgets(
    'create habit, check in, correct and remove without completing a session',
    (tester) async {
      final repo = MemoryWorkspaceRepository();
      await open(tester, repo);
      await tap(tester, 'Plans');
      await tap(tester, 'Manage habits');
      await tap(tester, 'Add a habit');
      await tester.enterText(find.byType(TextField), 'Read ten pages');
      await tap(tester, 'Save habit');
      expect(repo.saved!.habits.single.versions.single.title, 'Read ten pages');
      await tap(tester, 'Habit check-ins');
      await tap(tester, 'Check in');
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Save check-in'),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tap(tester, 'Done');
      await tester.enterText(find.byType(TextField), 'Read a chapter.');
      await tap(tester, 'Save check-in');
      final id = repo.saved!.checkIns.single.id;
      expect(repo.saved!.sessions, isEmpty);
      await tap(tester, 'Edit check-in');
      await tap(tester, 'Partly');
      await tap(tester, 'Save check-in');
      expect(repo.saved!.checkIns.single.id, id);
      expect(repo.saved!.checkIns.single.outcome, CheckInOutcome.partial);
      await tap(tester, 'Edit check-in');
      await tap(tester, 'Remove check-in');
      await tap(tester, 'Remove check-in');
      expect(repo.saved!.checkIns, isEmpty);
      expect(find.text('Not logged'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('failed check-in save keeps note and outcome for retry', (
    tester,
  ) async {
    final repo = seeded()..writeError = Exception('full');
    await open(tester, repo);
    await tap(tester, 'Habit check-ins');
    await tap(tester, 'Check in');
    await tap(tester, 'Skipped');
    await tester.enterText(find.byType(TextField), 'A deliberate rest.');
    await tap(tester, 'Save check-in');
    expect(find.textContaining('Could not save this check-in'), findsOneWidget);
    expect(find.text('A deliberate rest.'), findsOneWidget);
    expect(repo.saved!.checkIns, isEmpty);
    repo.writeError = null;
    await tap(tester, 'Save check-in');
    expect(repo.saved!.checkIns.single.outcome, CheckInOutcome.skipped);
    expect(repo.saved!.checkIns.single.note, 'A deliberate rest.');
  });
  testWidgets(
    'editing and archiving preserve today and its original check-in',
    (tester) async {
      final repo = seeded(records: true);
      await open(tester, repo);
      await tap(tester, 'Plans');
      await tap(tester, 'Manage habits');
      await tap(tester, 'Edit habit');
      await tester.enterText(find.byType(TextField), 'Read twenty pages');
      await tap(tester, 'Save habit');
      expect(
        repo.saved!.habits.single.versionOn('2026-12-07')!.title,
        'Read ten pages',
      );
      expect(
        repo.saved!.habits.single.versions.last.effectiveFrom,
        '2026-12-08',
      );
      await tap(tester, 'Archive habit');
      await tap(tester, 'Archive habit');
      expect(repo.saved!.habits.single.archivedFrom, '2026-12-08');
      expect(repo.saved!.checkIns.single.planRevision, 1);
      expect(find.text('Edit habit'), findsNothing);
    },
  );
  testWidgets(
    'history filters types and recap navigates weeks with honest denominators',
    (tester) async {
      final repo = seeded(records: true);
      await open(tester, repo);
      await tap(tester, 'Progress');
      expect(find.text('View check-in'), findsOneWidget);
      expect(find.text('View / reflect'), findsOneWidget);
      await tap(tester, 'Habits');
      expect(find.text('View / reflect'), findsNothing);
      await tap(tester, 'Sessions');
      expect(find.text('View check-in'), findsNothing);
      await tap(tester, 'All activity');
      await tap(tester, 'Open weekly recap');
      expect(
        find.textContaining('1 logged / 1 planned dates so far'),
        findsOneWidget,
      );
      expect(
        find.textContaining(RegExp(r'^1 ended sessions\n')),
        findsOneWidget,
      );
      expect(
        find.textContaining('0 reflections / 1 ended sessions'),
        findsOneWidget,
      );
      await tap(tester, 'Previous week');
      expect(
        find.textContaining('0 logged / 6 planned dates so far'),
        findsOneWidget,
      );
      await tap(tester, 'Next week');
      expect(
        find.textContaining('1 logged / 1 planned dates so far'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('habit forms, history and recap fit 320px at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = seeded(records: true);
    await open(tester, repo, scale: 2);
    await tap(tester, 'Habit check-ins');
    expect(tester.takeException(), isNull);
    await tap(tester, 'Edit check-in');
    await tap(tester, 'Partly');
    await tap(tester, 'Save check-in');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'Plans');
    await tap(tester, 'Manage habits');
    await tap(tester, 'Edit habit');
    await tap(tester, 'Save habit');
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'Progress');
    expect(tester.takeException(), isNull);
    await tap(tester, 'Open weekly recap');
    await tap(tester, 'Previous week');
    await tap(tester, 'Next week');
    expect(tester.takeException(), isNull);
  });
}
