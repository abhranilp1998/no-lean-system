import 'package:flutter_test/flutter_test.dart';
import 'package:intent/demo/demo_workspace.dart';
import 'package:intent/features/planning/application/workspace_controller.dart';
import 'package:intent/features/planning/domain/workspace.dart';

import 'support/workspace_fakes.dart';

void main() {
  late MemoryWorkspaceRepository repository;
  late WorkspaceController controller;

  setUp(() {
    repository = MemoryWorkspaceRepository();
    var sequence = 0;
    controller = WorkspaceController(
      repository,
      newId: () => 'id-${sequence++}',
    );
  });
  tearDown(() => controller.dispose());

  Future<void> add(String title) => controller.addIntention(
    title: title,
    reason: 'Make room for learning.',
    durationMinutes: 25,
    sessionsPerWeek: 3,
  );

  test('first launch is empty and read-only', () async {
    await controller.load();
    expect(controller.status, WorkspaceStatus.ready);
    expect(controller.workspace.goals, isEmpty);
    expect(controller.demoEnabled, isFalse);
    expect(repository.writes, 0);
  });

  test('demo never writes or replaces personal plans', () async {
    await controller.load();
    await add('My personal plan');
    final personal = repository.saved!.toJson();
    controller.setDemo(true);
    expect(controller.workspace.goals.first.id, 'demo-goal-study');
    await expectLater(add('Cannot edit demo'), throwsStateError);
    expect(repository.writes, 1);
    expect(repository.saved!.toJson(), personal);
    controller.setDemo(false);
    expect(controller.workspace.goals.single.title, 'My personal plan');
    expect(DemoWorkspace.totalMinutes, 170);

    final restarted = WorkspaceController(repository);
    addTearDown(restarted.dispose);
    await restarted.load();
    expect(restarted.demoEnabled, isFalse);
    expect(restarted.workspace.goals.single.title, 'My personal plan');
  });

  test('concurrent saves retain both goals and their profiles', () async {
    await controller.load();
    await Future.wait([add('Read'), add('Study')]);
    expect(controller.workspace.goals.map((goal) => goal.title), [
      'Read',
      'Study',
    ]);
    expect(repository.saved!.profiles.length, 2);
    expect(controller.isSaving, isFalse);
  });

  test('failed save leaves committed state intact and permits retry', () async {
    await controller.load();
    await add('Original');
    repository.writeError = Exception('disk full');
    await expectLater(add('Unsaved'), throwsException);
    expect(controller.workspace.goals.single.title, 'Original');
    expect(repository.saved!.goals.single.title, 'Original');
    expect(controller.isSaving, isFalse);
    repository.writeError = null;
    await add('Retried');
    expect(controller.workspace.goals.map((goal) => goal.title), [
      'Original',
      'Retried',
    ]);
  });

  test('damaged and future workspaces never become editable', () async {
    for (final error in [
      const FormatException('damaged'),
      const UnsupportedWorkspaceVersion(),
    ]) {
      repository.readError = error;
      await controller.load();
      expect(
        controller.status,
        error is FormatException
            ? WorkspaceStatus.unreadable
            : WorkspaceStatus.incompatible,
      );
      await expectLater(add('Must not overwrite'), throwsStateError);
      controller.setDemo(true);
      expect(controller.demoEnabled, isFalse);
    }
    expect(repository.writes, 0);
  });

  test('invalid goals and profiles do not reach persistence', () async {
    await controller.load();
    await expectLater(add('   '), throwsFormatException);
    await expectLater(
      controller.addIntention(
        title: 'Bad duration',
        reason: '',
        durationMinutes: 0,
        sessionsPerWeek: 3,
      ),
      throwsFormatException,
    );
    expect(repository.writes, 0);
    expect(controller.workspace.goals, isEmpty);
  });
}
