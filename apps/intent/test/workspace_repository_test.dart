import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intent/demo/demo_workspace.dart';
import 'package:intent/features/planning/data/workspace_repository.dart';
import 'package:intent/features/planning/domain/workspace.dart';

void main() {
  late Directory support;
  late FileWorkspaceRepository repository;

  setUp(() async {
    support = await Directory.systemTemp.createTemp('intent-workspace-test-');
    repository = FileWorkspaceRepository(supportDirectory: () async => support);
  });
  tearDown(() async => support.delete(recursive: true));

  test('absent workspace does not create any files', () async {
    expect(await repository.read(), isNull);
    expect(await support.list().toList(), isEmpty);
  });

  test(
    'round trip and previous commit preserve sibling recovery data',
    () async {
      final legacy = File('${support.path}/recovery/current.json');
      await legacy.parent.create();
      const original = '{"version":18,"sentinel":"DO NOT TOUCH"}';
      await legacy.writeAsString(original);
      await repository.write(IntentWorkspace());
      final firstBytes = await File('${support.path}/intent/workspace.json')
          .readAsBytes();
      final next = DemoWorkspace.create();
      // Fixture serialization is exercised directly here, never by demo mode.
      await repository.write(next);
      expect((await repository.read())!.toJson(), next.toJson());
      expect(
        await File('${support.path}/intent/previous.json').readAsBytes(),
        firstBytes,
      );
      expect(await legacy.readAsString(), original);
      expect(
        (await support.list(recursive: true).toList()).where(
          (file) => file.path.endsWith('.tmp'),
        ),
        isEmpty,
      );
    },
  );

  test('corruption is preserved despite an available previous file', () async {
    await repository.write(IntentWorkspace());
    await repository.write(IntentWorkspace());
    final current = File('${support.path}/intent/workspace.json');
    await current.writeAsString('damaged');
    await expectLater(repository.read(), throwsFormatException);
    expect(await current.readAsString(), 'damaged');
  });

  test(
    'future, foreign and broken references are rejected unchanged',
    () async {
      final variants = [
        {...IntentWorkspace().toJson(), 'version': 999},
        {...IntentWorkspace().toJson(), 'product': 'no_lean'},
        {...DemoWorkspace.create().toJson(), 'profiles': []},
      ];
      for (final json in variants) {
        final current = File('${support.path}/intent/workspace.json');
        await current.parent.create(recursive: true);
        final original = jsonEncode(json);
        await current.writeAsString(original);
        await expectLater(repository.read(), throwsA(isA<Exception>()));
        expect(await current.readAsString(), original);
      }
    },
  );

  test(
    'failed write does not replace the current committed workspace',
    () async {
      await repository.write(IntentWorkspace());
      final current = File('${support.path}/intent/workspace.json');
      final original = await current.readAsString();
      // A directory in the previous-file slot forces the backup rename to fail.
      await Directory('${support.path}/intent/previous.json').create();
      await expectLater(
        repository.write(DemoWorkspace.create()),
        throwsA(isA<FileSystemException>()),
      );
      expect(await current.readAsString(), original);
    },
  );
}
