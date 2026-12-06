import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intent/demo/demo_workspace.dart';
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
  late SessionController controller;
  late String goal;
  late String profile;
  setUp(() async {
    repository = MemoryWorkspaceRepository();
    workspace = WorkspaceController(repository);
    await workspace.load();
    await workspace.addIntention(
      title: 'Read',
      reason: 'Books matter.',
      durationMinutes: 5,
      sessionsPerWeek: 3,
    );
    goal = workspace.workspace.goals.single.id;
    profile = workspace.workspace.profiles.single.id;
    gateway = FakeRestrictionGateway();
    controller = SessionController(workspace, gateway);
  });
  tearDown(() {
    controller.dispose();
    workspace.dispose();
  });
  Future<void> select() => controller.setApps(profile, const [
    SelectedApp('example.app.one', 'One'),
    SelectedApp('example.app.two', 'Two'),
  ]);

  test('v1 migration retains goals and IDs without invented sessions', () {
    final json = DemoWorkspace.create().toJson()
      ..['version'] = 1
      ..remove('sessions')
      ..remove('revision');
    for (final profile in json['profiles'] as List) {
      (profile as Map).remove('apps');
    }
    final migrated = IntentWorkspace.fromJson(json);
    expect(migrated.goals.map((goal) => goal.id), [
      'demo-goal-study',
      'demo-goal-read',
    ]);
    expect(migrated.sessions, isEmpty);
    expect(migrated.profiles.every((profile) => profile.apps.isEmpty), isTrue);
    expect(migrated.toJson()['version'], 3);
  });

  test(
    'one active session, fixed snapshot, restrictions acknowledged',
    () async {
      await select();
      await controller.start(goal);
      final session = controller.active!;
      expect(session.apps.length, 2);
      expect(controller.protectionLabel, 'Restriction service responding');
      await expectLater(controller.start(goal), throwsStateError);
      await controller.setApps(profile, const []);
      expect(controller.active!.apps.length, 2);
      expect(controller.active!.id, session.id);
    },
  );

  test(
    'pause/resume excludes pause time and restore uses monotonic clock',
    () async {
      await controller.start(goal);
      gateway.advance(60000);
      await controller.pause();
      expect(controller.active!.accumulatedMs, 60000);
      expect(gateway.policy!['enabled'], isFalse);
      gateway.advance(600000);
      await controller.resume();
      gateway.advance(30000);
      final restartedWorkspace = WorkspaceController(repository);
      await restartedWorkspace.load();
      final restarted = SessionController(restartedWorkspace, gateway);
      await restarted.refresh();
      expect(restarted.active!.elapsedAt(gatewayStatusClock(gateway)), 90000);
      restarted.dispose();
      restartedWorkspace.dispose();
    },
  );

  test('one-app break expires on exact boundary; no global grant', () async {
    await select();
    await controller.start(goal);
    await controller.takeBreak(
      'example.app.one',
      'Reply to a message',
      minutes: 1,
    );
    expect((gateway.policy!['grants'] as Map).keys, ['example.app.one']);
    expect(gateway.policy!['packages'], ['example.app.one', 'example.app.two']);
    await expectLater(
      controller.takeBreak('example.app.two', 'Other'),
      throwsStateError,
    );
    gateway.advance(60000);
    await controller.sync();
    expect(gateway.policy!['grants'], isEmpty);
    expect(
      controller.active!.breaks.single.activeAt(gatewayStatusClock(gateway)),
      isFalse,
    );
  });

  test('ending break early and pausing revoke grants', () async {
    await select();
    await controller.start(goal);
    await controller.takeBreak('example.app.one', 'Work');
    gateway.advance(1000);
    await controller.endBreak();
    expect(gateway.policy!['grants'], isEmpty);
    await controller.takeBreak('example.app.two', 'Work');
    gateway.advance(1000);
    await controller.pause();
    await controller.resume();
    expect(gateway.policy!['grants'], isEmpty);
  });

  test('failed save cannot grant a break or lose committed session', () async {
    await select();
    await controller.start(goal);
    final before = jsonEncode(repository.saved!.toJson());
    final policy = gateway.policy;
    repository.writeError = Exception('disk full');
    await expectLater(
      controller.takeBreak('example.app.one', 'Work'),
      throwsException,
    );
    expect(jsonEncode(repository.saved!.toJson()), before);
    expect(controller.active!.breaks, isEmpty);
    expect(gateway.policy, same(policy));
    repository.writeError = null;
    await controller.takeBreak('example.app.one', 'Work');
    expect(controller.active!.breaks.length, 1);
  });

  test(
    'permissions required for restrictions, timer-only remains available',
    () async {
      await select();
      gateway.permissions = false;
      await expectLater(controller.start(goal), throwsStateError);
      expect(controller.active, isNull);
      await controller.setApps(profile, const []);
      await controller.start(goal);
      expect(controller.active, isNotNull);
      expect(gateway.policy!['enabled'], isFalse);
    },
  );

  test('native failure is visible and retry keeps the saved session', () async {
    await select();
    gateway.failApply = true;
    await controller.start(goal);
    final id = controller.active!.id;
    expect(controller.protectionLabel, contains('failed'));
    gateway.failApply = false;
    await controller.sync();
    expect(controller.active!.id, id);
    expect(controller.protectionLabel, 'Restriction service responding');
    gateway.permissions = false;
    await controller.refresh();
    expect(controller.protectionLabel, contains('Access needed'));
  });

  test('timer expiry and reboot have distinct recorded outcomes', () async {
    await controller.start(goal);
    gateway.advance(300000);
    await controller.refresh();
    expect(controller.active, isNull);
    expect(workspace.workspace.sessions.single.endReason, 'timerElapsed');
    expect(gateway.policy!['enabled'], isFalse);
    await controller.start(goal);
    gateway.advance(30000);
    gateway.boot = 'boot-2';
    gateway.elapsed = 100;
    await controller.refresh();
    final interrupted = workspace.workspace.sessions.last;
    expect(interrupted.state, FocusState.interrupted);
    expect(interrupted.accumulatedMs, 0);
    expect(interrupted.endReason, 'deviceRestart');
  });

  test(
    'cancel, reflect and round-trip preserve history without fake success',
    () async {
      await controller.start(goal);
      gateway.advance(45000);
      await controller.end(cancel: true);
      final session = workspace.workspace.sessions.single;
      await controller.reflect(
        session.id,
        SessionReflection(note: 'Got interrupted.', helpfulness: 'mixed'),
      );
      final roundTrip = IntentWorkspace.fromJson(
        jsonDecode(jsonEncode(repository.saved!.toJson())),
      );
      expect(roundTrip.sessions.single.state, FocusState.cancelled);
      expect(roundTrip.sessions.single.accumulatedMs, 45000);
      expect(roundTrip.sessions.single.reflection!.note, 'Got interrupted.');
    },
  );

  test('demo and essential-app requests cannot arm restrictions', () async {
    await expectLater(
      controller.setApps(profile, const [
        SelectedApp('com.nolean.no_lean', 'NO LEAN'),
      ]),
      throwsFormatException,
    );
    workspace.setDemo(true);
    await expectLater(controller.start('demo-goal-study'), throwsStateError);
    expect(controller.active, isNull);
    expect(gateway.policy?['enabled'], isNot(true));
  });

  test('wall-clock changes do not shorten or extend the session', () async {
    await controller.start(goal);
    gateway.utc += 86400000;
    await controller.refresh();
    expect(controller.active!.remainingAt(gatewayStatusClock(gateway)), 300000);
    gateway.utc -= 172800000;
    gateway.advance(30000);
    await controller.refresh();
    expect(controller.active!.remainingAt(gatewayStatusClock(gateway)), 270000);
  });

  test(
    'failed end cannot stop native restrictions or lose active state',
    () async {
      await select();
      await controller.start(goal);
      final policy = gateway.policy;
      repository.writeError = Exception('disk full');
      await expectLater(controller.end(cancel: true), throwsException);
      expect(controller.active!.state, FocusState.running);
      expect(gateway.policy, same(policy));
      expect(gateway.policy!['enabled'], isTrue);
      repository.writeError = null;
      await controller.end(cancel: true);
      expect(controller.active, isNull);
      expect(gateway.policy!['enabled'], isFalse);
    },
  );
}

ClockPoint gatewayStatusClock(FakeRestrictionGateway gateway) => ClockPoint(
  utcMs: gateway.utc,
  elapsedMs: gateway.elapsed,
  bootId: gateway.boot,
);
