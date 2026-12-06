import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intent/features/context/application/context_controller.dart';
import 'package:intent/features/context/application/place_controller.dart';
import 'package:intent/features/context/domain/context_rules.dart';
import 'package:intent/features/context/domain/place_observation.dart';
import 'package:intent/features/context/services/place_gateway.dart';
import 'package:intent/features/planning/application/workspace_controller.dart';
import 'package:intent/features/planning/domain/workspace.dart';
import 'package:intent/features/sessions/application/session_controller.dart';
import 'package:intent/features/sessions/domain/focus_session.dart';

import 'support/restriction_fake.dart';
import 'support/workspace_fakes.dart';

void main() {
  late MemoryWorkspaceRepository repository;
  late WorkspaceController workspace;
  late FakeRestrictionGateway gateway;
  late SessionController sessions;
  late ContextRulesController context;
  late String goal, profile;
  const monday = LocalMoment(
    dateKey: '2026-12-07',
    previousDateKey: '2026-12-06',
    weekday: 1,
    minute: 600,
    zone: 'UTC',
  );
  setUp(() async {
    repository = MemoryWorkspaceRepository();
    workspace = WorkspaceController(repository);
    await workspace.load();
    await workspace.addIntention(
      title: 'Study',
      reason: '',
      durationMinutes: 5,
      sessionsPerWeek: 3,
    );
    goal = workspace.workspace.goals.single.id;
    profile = workspace.workspace.profiles.single.id;
    gateway = FakeRestrictionGateway()..localOverride = monday;
    sessions = SessionController(workspace, gateway);
    context = ContextRulesController(workspace, sessions);
    await sessions.setApps(profile, const [
      SelectedApp('example.app.one', 'One'),
      SelectedApp('example.app.two', 'Two'),
    ]);
  });
  tearDown(() {
    sessions.dispose();
    workspace.dispose();
  });
  ScheduleRule rule(
    String id, {
    int start = 540,
    int end = 660,
    bool enabled = true,
  }) => ScheduleRule(
    id: id,
    name: id,
    goalId: goal,
    weekdays: [1],
    startMinute: start,
    endMinute: end,
    enabled: enabled,
    apps: const [SelectedApp('example.app.one', 'One')],
  );

  test('start inclusive, end exclusive, overnight belongs to starting day', () {
    final overnight = rule('night', start: 1320, end: 120);
    expect(
      overnight.occurrence(
        const LocalMoment(
          dateKey: '2026-12-08',
          previousDateKey: '2026-12-07',
          weekday: 2,
          minute: 119,
          zone: 'UTC',
        ),
      ),
      '2026-12-07',
    );
    expect(
      overnight.occurrence(
        const LocalMoment(
          dateKey: '2026-12-08',
          previousDateKey: '2026-12-07',
          weekday: 2,
          minute: 120,
          zone: 'UTC',
        ),
      ),
      isNull,
    );
    expect(rule('day', start: 600).occurrence(monday), '2026-12-07');
    expect(rule('day', end: 600).occurrence(monday), isNull);
    expect(() => rule('bad', start: 600, end: 600), throwsFormatException);
  });
  test(
    'overlap survives pause/end and grants cannot bypass schedules',
    () async {
      await context.saveSchedule(rule('A'));
      await context.saveSchedule(rule('B'));
      await sessions.start(goal);
      expect(sessions.owners.length, 3);
      await expectLater(
        sessions.takeBreak('example.app.one', 'Work'),
        throwsStateError,
      );
      await sessions.takeBreak('example.app.two', 'Work');
      await sessions.pause();
      expect(sessions.owners.map((owner) => owner.name), ['A', 'B']);
      expect((gateway.policy!['schedules'] as List).length, 2);
      await sessions.end(cancel: true);
      expect(sessions.owners.length, 2);
      expect(gateway.armed(gateway.policy), isTrue);
    },
  );
  test(
    'skipping/removing one owner retains others and next recurrence returns',
    () async {
      await context.saveSchedule(rule('A'));
      await context.saveSchedule(rule('B'));
      await context.skipOccurrence(
        workspace.workspace.schedules.firstWhere((item) => item.id == 'A'),
      );
      expect(sessions.owners.map((owner) => owner.name), ['B']);
      gateway.localOverride = const LocalMoment(
        dateKey: '2026-12-14',
        previousDateKey: '2026-12-13',
        weekday: 1,
        minute: 600,
        zone: 'UTC',
      );
      await sessions.refresh();
      expect(sessions.owners.length, 2);
      await context.deleteSchedule('B');
      expect(sessions.owners.single.name, 'A');
    },
  );
  test(
    'future windows arm monitoring; demo cannot bypass armed rules',
    () async {
      await context.saveSchedule(rule('later', start: 1200, end: 1260));
      expect(sessions.owners, isEmpty);
      expect(gateway.armed(gateway.policy), isTrue);
      workspace.setDemo(true);
      expect(workspace.demoEnabled, isFalse);
      gateway.localOverride = const LocalMoment(
        dateKey: '2026-12-07',
        previousDateKey: '2026-12-06',
        weekday: 1,
        minute: 1200,
        zone: 'UTC',
      );
      await sessions.refresh();
      expect(sessions.owners.single.name, 'later');
    },
  );
  test(
    'save failure cannot arm a rule and denied access can save disabled',
    () async {
      repository.writeError = Exception('full');
      final oldPolicy = gateway.policy;
      await expectLater(context.saveSchedule(rule('A')), throwsException);
      expect(workspace.workspace.schedules, isEmpty);
      expect(gateway.policy, same(oldPolicy));
      repository.writeError = null;
      gateway.permissions = false;
      await expectLater(context.saveSchedule(rule('A')), throwsStateError);
      await context.saveSchedule(rule('A', enabled: false));
      expect(workspace.workspace.schedules.single.enabled, isFalse);
    },
  );
  test(
    'v2 readers retain existing IDs/history and round-trip context',
    () async {
      await sessions.start(goal);
      await sessions.end();
      final old = workspace.workspace.toJson()
        ..['version'] = 2
        ..remove('schedules')
        ..remove('places')
        ..remove('placeSuggestionsEnabled');
      final migrated = IntentWorkspace.fromJson(jsonDecode(jsonEncode(old)));
      expect(
        migrated.sessions.single.id,
        workspace.workspace.sessions.single.id,
      );
      expect(migrated.schedules, isEmpty);
      expect(migrated.placeSuggestionsEnabled, isFalse);
      await context.saveSchedule(rule('A'));
      await context.savePlace(
        SavedPlace(
          id: 'library',
          name: 'Library',
          goalId: goal,
          latitude: 22.5,
          longitude: 88.3,
          radiusMeters: 200,
        ),
      );
      final restored = IntentWorkspace.fromJson(
        jsonDecode(jsonEncode(workspace.workspace.toJson())),
      );
      expect(restored.schedules.single.id, 'A');
      expect(restored.places.single.id, 'library');
      expect(restored.sessions.single.id, migrated.sessions.single.id);
    },
  );
  test(
    'no invented presence: unknown, stale, inaccurate, boundary and reboot',
    () {
      final place = SavedPlace(
        id: 'p',
        name: 'Library',
        goalId: goal,
        latitude: 0,
        longitude: 0,
        radiusMeters: 200,
      );
      const now = ClockPoint(utcMs: 0, elapsedMs: 200000, bootId: 'a');
      PlaceObservation fix({
        double lat = 0,
        double accuracy = 10,
        int elapsed = 190000,
        String boot = 'a',
      }) => PlaceObservation(
        latitude: lat,
        longitude: 0,
        accuracyMeters: accuracy,
        elapsedMs: elapsed,
        bootId: boot,
      );
      expect(presenceAt(place, null, now), PlacePresence.unknown);
      expect(presenceAt(place, fix(), now), PlacePresence.inside);
      expect(presenceAt(place, fix(elapsed: 0), now), PlacePresence.unknown);
      expect(presenceAt(place, fix(boot: 'b'), now), PlacePresence.unknown);
      expect(
        presenceAt(place, fix(elapsed: 300000), now),
        PlacePresence.unknown,
      );
      expect(
        presenceAt(place, fix(accuracy: 1000), now),
        PlacePresence.uncertain,
      );
      expect(presenceAt(place, fix(lat: 1), now), PlacePresence.outside);
      expect(
        presenceAt(place, fix(lat: 0.0017, accuracy: 40), now),
        PlacePresence.uncertain,
      );
    },
  );
  test(
    'disabled/dismissed location never queries; late fix cannot revive it',
    () async {
      final fake = DeferredPlaceGateway();
      final controller = PlaceController(workspace, fake);
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(fake.checks, 0);
      await context.setPlacesEnabled(true);
      final pending = controller.refresh();
      await context.setPlacesEnabled(false);
      fake.result.complete(
        const PlaceObservation(
          latitude: 0,
          longitude: 0,
          accuracyMeters: 10,
          elapsedMs: 100000,
          bootId: 'boot-1',
        ),
      );
      await pending;
      expect(controller.observation, isNull);
      expect(fake.checks, 1);
      expect(fake.cancels, 1);
    },
  );
}

class DeferredPlaceGateway implements PlaceGateway, CancellablePlaceGateway {
  int cancels = 0;
  @override
  Future<void> cancel() async {
    cancels++;
  }

  int checks = 0;
  final result = Completer<PlaceObservation?>();
  @override
  Future<bool> requestAccess() async => true;
  @override
  Future<PlaceObservation?> check() {
    checks++;
    return result.future;
  }
}
