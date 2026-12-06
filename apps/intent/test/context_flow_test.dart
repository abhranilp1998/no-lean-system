import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intent/app/intent_app.dart';
import 'package:intent/demo/demo_workspace.dart';
import 'package:intent/features/context/domain/context_rules.dart';
import 'package:intent/features/context/domain/place_observation.dart';
import 'package:intent/features/context/services/place_gateway.dart';
import 'package:intent/features/planning/application/workspace_controller.dart';
import 'package:intent/features/planning/domain/workspace.dart';
import 'package:intent/features/restrictions/services/restriction_gateway.dart';
import 'package:intent/features/sessions/application/session_controller.dart';
import 'package:intent/features/sessions/domain/focus_session.dart';

import 'support/restriction_fake.dart';
import 'support/workspace_fakes.dart';

class FakePlaces implements PlaceGateway {
  int checks = 0, requests = 0;
  @override
  Future<bool> requestAccess() async {
    requests++;
    return true;
  }

  @override
  Future<PlaceObservation?> check() async {
    checks++;
    return const PlaceObservation(
      latitude: 0,
      longitude: 0,
      accuracyMeters: 10,
      elapsedMs: 100000,
      bootId: 'boot-1',
    );
  }
}

void main() {
  Future<void> tap(WidgetTester tester, String label) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final finder = find.text(label);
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

  Future<void> open(
    WidgetTester tester,
    MemoryWorkspaceRepository repository,
    FakeRestrictionGateway gateway,
    FakePlaces places, {
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repository),
          restrictionGatewayProvider.overrideWithValue(gateway),
          placeGatewayProvider.overrideWithValue(places),
        ],
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: const IntentApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('save schedule and place; location queries require opt-in', (
    tester,
  ) async {
    final repository = MemoryWorkspaceRepository()
      ..saved = DemoWorkspace.create();
    final places = FakePlaces();
    await open(tester, repository, FakeRestrictionGateway(), places);
    await tap(tester, 'Plans');
    await tap(tester, 'Context rules');
    await tap(tester, 'Add recurring schedule');
    await tester.enterText(find.byType(TextField).first, 'Evening plan');
    await tap(tester, 'Save schedule');
    expect(repository.saved!.schedules.single.name, 'Evening plan');
    expect(repository.saved!.schedules.single.enabled, isFalse);
    await tap(tester, 'Add a place');
    await tester.enterText(find.byType(TextField).at(0), 'Library');
    await tester.enterText(find.byType(TextField).at(1), '0');
    await tester.enterText(find.byType(TextField).at(2), '0');
    await tap(tester, 'Save place');
    expect(repository.saved!.places.single.name, 'Library');
    expect(places.checks, 0);
    expect(places.requests, 0);
    await tap(tester, 'Optional place suggestions');
    expect(places.requests, 1);
    await tap(tester, 'Check nearby places');
    expect(places.checks, 1);
    expect(repository.saved!.sessions, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('coalesces schedule and place suggestions for the same goal', (
    tester,
  ) async {
    final state = DemoWorkspace.create();
    final goal = state.goals.first.id;
    final repository = MemoryWorkspaceRepository()
      ..saved = state.copyWith(
        placeSuggestionsEnabled: true,
        schedules: [
          for (final id in ['A', 'B'])
            ScheduleRule(
              id: id,
              name: id,
              goalId: goal,
              weekdays: [1],
              startMinute: 540,
              endMinute: 660,
              enabled: true,
              apps: const [SelectedApp('example.app.one', 'One')],
            ),
        ],
        places: [
          SavedPlace(
            id: 'p',
            name: 'Library',
            goalId: goal,
            latitude: 0,
            longitude: 0,
            radiusMeters: 200,
          ),
        ],
      );
    final gateway = FakeRestrictionGateway()
      ..localOverride = const LocalMoment(
        dateKey: '2026-12-07',
        previousDateKey: '2026-12-06',
        weekday: 1,
        minute: 600,
        zone: 'UTC',
      );
    final places = FakePlaces();
    await open(tester, repository, gateway, places);
    expect(find.text('Review suggested session'), findsOneWidget);
    expect(
      find.textContaining('Schedule: A\nSchedule: B\nNearby: Library'),
      findsOneWidget,
    );
    expect(repository.writes, 0);
    expect(repository.saved!.sessions, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('context editors support narrow layout at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MemoryWorkspaceRepository()
      ..saved = DemoWorkspace.create();
    await open(
      tester,
      repository,
      FakeRestrictionGateway(),
      FakePlaces(),
      scale: 2,
    );
    await tap(tester, 'Plans');
    await tap(tester, 'Context rules');
    await tap(tester, 'Add recurring schedule');
    await tester.enterText(find.byType(TextField).first, 'My plan');
    await tap(tester, 'Save schedule');
    await tap(tester, 'Add a place');
    await tester.enterText(find.byType(TextField).at(0), 'Library');
    await tester.ensureVisible(find.byType(TextField).at(1));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '0');
    await tester.ensureVisible(find.byType(TextField).at(2));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(2), '0');
    await tap(tester, 'Save place');
    expect(repository.saved!.places.single.name, 'Library');
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing a skipped schedule does not re-arm this occurrence', (
    tester,
  ) async {
    final original = DemoWorkspace.create();
    final profile = original.profiles.first;
    final repository = MemoryWorkspaceRepository()
      ..saved = original.copyWith(
        profiles: [
          FocusProfile(
            id: profile.id,
            name: profile.name,
            durationMinutes: profile.durationMinutes,
            apps: const [SelectedApp('example.app.one', 'One')],
          ),
          ...original.profiles.skip(1),
        ],
        schedules: [
          ScheduleRule(
            id: 'r',
            name: 'Skipped plan',
            goalId: original.goals.first.id,
            weekdays: [1],
            startMinute: 540,
            endMinute: 660,
            enabled: true,
            apps: const [SelectedApp('example.app.one', 'One')],
            skippedDate: '2026-12-07',
          ),
        ],
      );
    final gateway = FakeRestrictionGateway()
      ..localOverride = const LocalMoment(
        dateKey: '2026-12-07',
        previousDateKey: '2026-12-06',
        weekday: 1,
        minute: 600,
        zone: 'UTC',
      );
    await open(tester, repository, gateway, FakePlaces());
    await tap(tester, 'Plans');
    await tap(tester, 'Context rules');
    await tap(tester, 'Edit schedule');
    await tester.enterText(find.byType(TextField).first, 'Renamed plan');
    await tap(tester, 'Save schedule');
    expect(repository.saved!.schedules.single.skippedDate, '2026-12-07');
    expect(
      repository.saved!.schedules.single.occurrence(gateway.localOverride!),
      isNull,
    );
    gateway.localOverride = const LocalMoment(
      dateKey: '2026-12-14',
      previousDateKey: '2026-12-13',
      weekday: 1,
      minute: 600,
      zone: 'UTC',
    );
    await ProviderScope.containerOf(tester.element(find.byType(IntentApp)))
        .read(sessionProvider)
        .refresh();
    await tester.pumpAndSettle();
    expect(find.text('Skip this occurrence'), findsOneWidget);
    expect(find.text('Resume this occurrence'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
