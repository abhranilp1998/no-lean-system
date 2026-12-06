import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intent/app/intent_app.dart';
import 'package:intent/features/planning/application/workspace_controller.dart';
import 'package:intent/features/planning/domain/workspace.dart';

import 'support/workspace_fakes.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    MemoryWorkspaceRepository repository, {
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [workspaceRepositoryProvider.overrideWithValue(repository)],
        child: RepaintBoundary(
          key: const ValueKey('capture'),
          child: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: const IntentApp(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(name),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty first launch, four tabs and isolated demo round trip', (
    tester,
  ) async {
    final repository = MemoryWorkspaceRepository();
    await open(tester, repository);
    expect(find.text('What would you like to make room for?'), findsOneWidget);
    await tab(tester, 'Plans');
    expect(find.text('One intention is enough to begin'), findsOneWidget);
    await tab(tester, 'Progress');
    expect(find.text('A fresh start'), findsOneWidget);
    await tab(tester, 'Settings');
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(
      find.text('Sample data · Your plans are unchanged.'),
      findsOneWidget,
    );
    await tab(tester, 'Progress');
    expect(find.text('4 sample sessions'), findsOneWidget);
    await tester.tap(find.text('Exit preview'));
    await tester.pumpAndSettle();
    expect(find.text('A fresh start'), findsOneWidget);
    expect(repository.writes, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'save intention survives a new app instance without fake progress',
    (tester) async {
      final repository = MemoryWorkspaceRepository();
      await open(tester, repository);
      await tab(tester, 'Plans');
      await tester.tap(find.text('Add an intention'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Read before bed',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Make room for books.',
      );
      await tester.ensureVisible(find.text('Save intention'));
      await tester.tap(find.text('Save intention'));
      await tester.pumpAndSettle();
      expect(repository.saved!.goals.single.title, 'Read before bed');
      await tester.pumpWidget(const SizedBox.shrink());
      await open(tester, repository);
      expect(find.text('Read before bed'), findsOneWidget);
      await tab(tester, 'Progress');
      expect(find.text('A fresh start'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('save failure keeps editor input for retry', (tester) async {
    final repository = MemoryWorkspaceRepository()
      ..writeError = Exception('disk full');
    await open(tester, repository);
    await tab(tester, 'Plans');
    await tester.tap(find.text('Add an intention'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Keep this draft');
    await tester.ensureVisible(find.text('Save intention'));
    await tester.tap(find.text('Save intention'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Could not save your intention.'),
      findsOneWidget,
    );
    expect(find.text('Keep this draft'), findsOneWidget);
    expect(repository.saved, isNull);
    repository.writeError = null;
    await tester.ensureVisible(find.text('Save intention'));
    await tester.tap(find.text('Save intention'));
    await tester.pumpAndSettle();
    expect(repository.saved!.goals.single.title, 'Keep this draft');
  });

  testWidgets('unsupported workspace offers retry without writable defaults', (
    tester,
  ) async {
    final repository = MemoryWorkspaceRepository()
      ..readError = const UnsupportedWorkspaceVersion();
    await open(tester, repository);
    expect(find.text('A different workspace version'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(repository.writes, 0);
    repository.readError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('320px and 200% text supports all tabs and editor', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await open(tester, MemoryWorkspaceRepository(), textScale: 2);
    expect(tester.takeException(), isNull, reason: 'initial Today');
    for (final name in ['Plans', 'Progress', 'Settings', 'Today']) {
      await tab(tester, name);
      expect(tester.takeException(), isNull, reason: name);
    }
    await tab(tester, 'Settings');
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    for (final name in ['Today', 'Plans', 'Progress', 'Settings']) {
      await tab(tester, name);
      expect(tester.takeException(), isNull, reason: 'demo $name');
    }
    await tester.tap(find.text('Exit preview'));
    await tester.pumpAndSettle();
    await tab(tester, 'Plans');
    await tester.ensureVisible(find.text('Add an intention'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add an intention'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Save intention'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('capture demo Today and Progress for visual review', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final packageFile = File('.dart_tool/package_config.json');
      final config = jsonDecode(await packageFile.readAsString()) as Map;
      final flutter = (config['packages'] as List).cast<Map>().firstWhere(
        (package) => package['name'] == 'flutter',
      );
      final packageUri = packageFile.absolute.uri.resolve(
        flutter['rootUri'] as String,
      );
      final sdk = Directory.fromUri(packageUri).parent.parent;
      final fonts = '${sdk.path}/bin/cache/artifacts/material_fonts';
      await (FontLoader('Roboto')..addFont(
            Future.value(
              ByteData.sublistView(
                await File('$fonts/Roboto-Regular.ttf').readAsBytes(),
              ),
            ),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await open(tester, MemoryWorkspaceRepository());
    await tab(tester, 'Settings');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    for (final name in ['Today', 'Plans', 'Progress', 'Settings']) {
      await tab(tester, name);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('capture')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/review/phase-1/${name.toLowerCase()}.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }
  });
}
