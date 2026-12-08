import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/services/backup_service.dart';
import 'package:no_lean/features/reflection/domain/reflection_models.dart';
import 'package:no_lean/features/reflection/services/reflection_vault.dart';

import '../../support/recovery_fakes.dart';

const secret = 'I lied to my friend about Sunday';

void main() {
  final now = DateTime(2026, 12, 8, 12);

  Future<(RecoveryController, MemoryRecoveryStore, FakeRelapseLock)> load({
    String? stored,
    String? pin,
    ReflectionVault? vault,
  }) async {
    final store = MemoryRecoveryStore(stored);
    final lock = FakeRelapseLock()..pin = pin;
    final c = RecoveryController(
      store: store,
      relapseLock: lock,
      now: () => now,
      reflectionVault:
          vault ??
          ReflectionVault(storage: MemoryReflectionKeyStorage(), rounds: 1000),
    );
    await c.load();
    return (c, store, lock);
  }

  Future<void> addNightly(RecoveryController c) => c.updateReflection(
    content: (x) => x.copyWith(
      entries: [
        ...x.entries,
        ReflectionEntry.create(
          kind: ReflectionKind.nightly,
          at: now,
          answers: [
            const ReflectionAnswer(
              questionId: 'the_lie',
              question: 'q',
              answer: secret,
            ),
          ],
        ),
      ],
    ),
  );

  test('state version 18, backup format 13', () {
    expect(RecoveryController.stateVersion, 19);
    expect(BackupService.currentBackupVersion, 14);
  });

  test(
    'a v17 state with no reflection loads, loses nothing, saves as v18',
    () async {
      final v17 = jsonEncode({
        'stateVersion': 17,
        'events': [
          RecoveryEvent.create(
            type: RecoveryEventType.pledge,
            timestamp: DateTime(2026, 12, 1, 9),
          ).toJson(),
        ],
        'someFutureKey': {'kept': true},
      });
      final (c, store, _) = await load(stored: v17);
      expect(c.loadStatus, RecoveryLoadStatus.ready);
      expect(
        c.events.where((e) => e.type == RecoveryEventType.pledge),
        hasLength(1),
      );
      expect(c.reflectionContent.isEmpty, isTrue);
      expect(c.reflectionSettings.tone, ReflectionTone.brutal);
      await addNightly(c);
      final saved = jsonDecode(store.value!) as Map<String, dynamic>;
      expect(saved['stateVersion'], 19);
      expect(saved['someFutureKey'], {'kept': true});
      expect(
        jsonEncode(saved['reflection']),
        contains(secret),
        reason: 'no PIN: stored plain',
      );
    },
  );

  test('a v12 backup without reflection still imports', () async {
    final service = BackupService();
    final old = service.validateBackupJson(
      jsonEncode({
        'version': 12,
        'events': [
          RecoveryEvent.create(
            type: RecoveryEventType.pledge,
            timestamp: DateTime(2026, 11, 1, 9),
          ).toJson(),
        ],
        'preferences': <String, dynamic>{},
      }),
    );
    expect(old.reflection, isNull);
    final (c, _, _) = await load();
    await c.mergeImportedEvents(old.events, importedReflection: old.reflection);
    expect(
      c.events.where((e) => e.type == RecoveryEventType.pledge),
      hasLength(1),
    );
    expect(c.reflectionContent.isEmpty, isTrue);
  });

  test('a v13 backup carries reflections into another phone', () async {
    final (a, _, _) = await load();
    await addNightly(a);
    final service = BackupService();
    final json = jsonEncode(
      service.buildBackupPayload(
        a.events,
        preferences: const {},
        reflection: a.reflection.persisted,
      ),
    );
    final preview = service.validateBackupJson(json);
    expect(preview.reflection, isNotNull);
    final (b, _, _) = await load();
    await b.mergeImportedEvents(
      preview.events,
      importedReflection: preview.reflection,
    );
    expect(b.reflectionContent.entries.single.answers.single.answer, secret);
    // Importing twice does not duplicate.
    await b.mergeImportedEvents(
      preview.events,
      importedReflection: preview.reflection,
    );
    expect(b.reflectionContent.entries, hasLength(1));
  });

  test('with a PIN the text is sealed at rest, opens again after restart, '
      'and goes plain once the PIN is removed', () async {
    final vault = ReflectionVault(
      storage: MemoryReflectionKeyStorage(),
      rounds: 1000,
    );
    final (c, store, lock) = await load(vault: vault);
    await addNightly(c);
    await c.enableRelapseLock('2468');
    lock.pin = '2468';
    expect(store.value, isNot(contains(secret)));
    final saved = jsonDecode(store.value!) as Map<String, dynamic>;
    expect((saved['reflection'] as Map).containsKey('sealed'), isTrue);
    expect((saved['reflection'] as Map).containsKey('content'), isFalse);

    final (again, _, _) = await load(
      stored: store.value,
      pin: '2468',
      vault: vault,
    );
    expect(
      again.reflectionContent.entries.single.answers.single.answer,
      secret,
    );

    await again.disableRelapseLock(pin: '2468', tryBiometrics: false);
    expect(jsonEncode(again.reflection.persisted), contains(secret));
  });

  test('a sealed backup on a new phone waits in pending and opens with the '
      'PIN', () async {
    final (a, store, lock) = await load();
    await addNightly(a);
    await a.enableRelapseLock('2468');
    lock.pin = '2468';
    // Let the background PIN wrap finish, then re-seal as export does.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await a.refreshReflectionSeal();
    final service = BackupService();
    final json = jsonEncode(
      service.buildBackupPayload(
        a.events,
        preferences: const {},
        reflection: a.reflection.persisted,
      ),
    );
    expect(json, isNot(contains(secret)));

    final (b, bStore, _) = await load(); // new phone, different key
    await b.mergeImportedEvents(
      service.validateBackupJson(json).events,
      importedReflection: service.validateBackupJson(json).reflection,
    );
    expect(b.reflectionContent.entries, isEmpty);
    expect(
      b.reflection.pending,
      hasLength(1),
      reason: 'kept byte-for-byte, never dropped',
    );
    expect(jsonDecode(bStore.value!)['reflection']['pending'], hasLength(1));

    expect(await b.unlockImportedReflections('0000'), 0);
    expect(await b.unlockImportedReflections('2468'), 1);
    expect(b.reflectionContent.entries.single.answers.single.answer, secret);
    expect(b.reflection.pending, isEmpty);
  });

  test('an unknown sealed blob in the state is kept, not lost', () async {
    final (a, store, lock) = await load();
    await addNightly(a);
    await a.enableRelapseLock('2468');
    lock.pin = '2468';
    // Same state on a phone that never had this key.
    final (b, bStore, _) = await load(stored: store.value, pin: '2468');
    expect(b.reflectionContent.entries, isEmpty);
    expect(b.reflection.pending, hasLength(1));
    await b.updateReflection(
      settings: (s) => s.copyWith(tone: ReflectionTone.firm),
    );
    expect(jsonDecode(bStore.value!)['reflection']['pending'], hasLength(1));
  });
}
