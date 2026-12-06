import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intent/app/intent_app.dart';
import 'package:intent/demo/demo_workspace.dart';
import 'package:intent/features/planning/application/workspace_controller.dart';
import 'package:intent/features/restrictions/services/restriction_gateway.dart';
import 'package:intent/features/sessions/domain/focus_session.dart';

import 'support/restriction_fake.dart';
import 'support/workspace_fakes.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    MemoryWorkspaceRepository repository,
    FakeRestrictionGateway gateway, {
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repository),
          restrictionGatewayProvider.overrideWithValue(gateway),
        ],
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: const IntentApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final matches = find.text(label);
    if (matches.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        matches,
        250,
        scrollable: find.byType(Scrollable).first,
      );
    }
    final finder = matches.last;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('select apps, start, break, pause, finish and reflect', (
    tester,
  ) async {
    final repository = MemoryWorkspaceRepository()
      ..saved = DemoWorkspace.create();
    final gateway = FakeRestrictionGateway();
    await open(tester, repository, gateway);
    await tap(tester, 'Plans');
    await tester.ensureVisible(find.text('Prepare focus session').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prepare focus session').first);
    await tester.pumpAndSettle();
    await tap(tester, 'Choose apps');
    await tap(tester, 'Distraction One');
    await tap(tester, 'Distraction Two');
    final protected = tester.widget<CheckboxListTile>(
      find.ancestor(
        of: find.text('NO LEAN'),
        matching: find.byType(CheckboxListTile),
      ),
    );
    expect(protected.onChanged, isNull);
    await tap(tester, 'Save 2 apps');
    await tap(tester, 'Start session');
    expect(repository.saved!.activeSession, isNotNull);
    expect(gateway.policy!['enabled'], isTrue);
    await tap(tester, 'Take a temporary app break');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Distraction One').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Send a work reply');
    await tap(tester, 'Allow this app temporarily');
    expect((gateway.policy!['grants'] as Map).keys, ['example.app.one']);
    await tap(tester, 'End break now');
    expect(gateway.policy!['grants'], isEmpty);
    gateway.advance(30000);
    await tap(tester, 'Pause timer and restrictions');
    expect(repository.saved!.activeSession!.state, FocusState.paused);
    expect(gateway.policy!['enabled'], isFalse);
    await tap(tester, 'Resume session');
    await tap(tester, 'Finish session');
    await tap(tester, 'Finish session');
    expect(repository.saved!.activeSession, isNull);
    await tester.ensureVisible(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Read a chapter.');
    await tap(tester, 'Save reflection');
    expect(
      repository.saved!.sessions.single.reflection!.note,
      'Read a chapter.',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('active session and reflection fit 320px at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MemoryWorkspaceRepository()
      ..saved = DemoWorkspace.create();
    await open(tester, repository, FakeRestrictionGateway(), scale: 2);
    await tap(tester, 'Plans');
    await tester.ensureVisible(find.text('Prepare focus session').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prepare focus session').first);
    await tester.pumpAndSettle();
    await tap(tester, 'Start session');
    expect(tester.takeException(), isNull);
    await tap(tester, 'Finish session');
    await tap(tester, 'Finish session');
    await tap(tester, 'Save reflection');
    expect(repository.saved!.sessions.single.reflection, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
