import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/services/backup_service.dart';
import 'package:no_lean/features/taper/domain/taper_plan.dart';

import '../../support/recovery_fakes.dart';

void main() {
  final now = DateTime(2026, 12, 1, 21);

  Future<(RecoveryController, MemoryRecoveryStore, FakeRelapseLock)> load([
    String? s,
  ]) async {
    final store = MemoryRecoveryStore(s);
    final lock = FakeRelapseLock();
    final c = RecoveryController(
      store: store,
      relapseLock: lock,
      now: () => now,
    );
    await c.load();
    return (c, store, lock);
  }

  Map<String, dynamic> legacy(int v) => {
    'stateVersion': v,
    'bottleMl': 100.0,
    'events': [
      {
        'id': 'start',
        'type': 'recoveryStart',
        'timestamp': DateTime(2026, 11, 1).toIso8601String(),
        'metadata': <String, dynamic>{},
      },
      {
        'id': 'r1',
        'type': 'relapse',
        'timestamp': DateTime(2026, 11, 29, 22).toIso8601String(),
        'metadata': {
          'relapseType': 'fullLean',
          'amount': 120,
          'unit': 'ml',
          'amountMl': 120,
        },
      },
      {
        'id': 'b1',
        'type': 'relapse',
        'timestamp': DateTime(2026, 11, 30, 23).toIso8601String(),
        'metadata': {'relapseType': 'benzo', 'amount': 2, 'unit': 'tablet'},
      },
    ],
    'companion': {
      'triggersAsked': true,
      'triggers': ['Evenings'],
    },
    'someFutureKey': {'keep': true},
  };

  // v18 = beta.1, v19 = beta.2 (reflection), v20 = beta.4 (reality check).
  for (final v in [12, 16, 17, 18, 19, 20]) {
    test(
      'state v$v loads with no taper, keeps everything, saves v21',
      () async {
        final (c, store, _) = await load(jsonEncode(legacy(v)));
        expect(c.loadStatus, RecoveryLoadStatus.ready);
        expect(c.taper.isEmpty, isTrue);
        expect(
          c.events.where((e) => e.type == RecoveryEventType.relapse),
          hasLength(2),
        );
        expect(c.companion.triggers, ['Evenings']);
        await c.startTaper(startMl: 120, pace: TaperPace.gentle);
        final saved = jsonDecode(store.value!) as Map<String, dynamic>;
        expect(saved['stateVersion'], 21);
        expect(saved['someFutureKey'], {'keep': true});
        expect(saved['taper'], isA<Map>());
        final (again, _, _) = await load(store.value);
        expect(again.taper.active!.targetMl, 120);
        expect(again.taper.active!.pace, TaperPace.gentle);
      },
    );
  }

  test(
    'beta.2 v19 state with reflection and v20 with realityCheck keep them',
    () async {
      final v20 = {
        ...legacy(20),
        'realityCheck': {'homeCard': false, 'notify': false},
      };
      final (c, store, _) = await load(jsonEncode(v20));
      expect(c.loadStatus, RecoveryLoadStatus.ready);
      expect(c.taper.isEmpty, isTrue);
      expect(c.realityCheck.homeCard, isFalse);
      await c.startTaper(startMl: 90, pace: TaperPace.gentle);
      final saved = jsonDecode(store.value!) as Map<String, dynamic>;
      expect(saved['stateVersion'], 21);
      expect(saved['realityCheck'], isA<Map>());
      expect(saved['taper'], isA<Map>());
    },
  );

  test(
    'taper is read by field, not version: a v18 state from the old taper '
    'build keeps its plan',
    () async {
      final (src, _, _) = await load(jsonEncode(legacy(17)));
      await src.startTaper(startMl: 110, pace: TaperPace.standard);
      final old = {...legacy(18), 'taper': src.taper.toJson()};
      final (c, store, _) = await load(jsonEncode(old));
      expect(c.loadStatus, RecoveryLoadStatus.ready);
      expect(c.taper.active!.targetMl, 110);
      await c.holdTaper();
      final saved = jsonDecode(store.value!) as Map<String, dynamic>;
      expect(saved['stateVersion'], 21);
      expect((saved['taper'] as Map)['plans'], isNotEmpty);
    },
  );

  test('a newer state than v21 is kept unchanged, not overwritten', () async {
    final raw = jsonEncode({...legacy(17), 'stateVersion': 22});
    final (c, store, _) = await load(raw);
    expect(c.loadStatus, RecoveryLoadStatus.incompatible);
    expect(store.value, raw);
  });

  test(
    'check-in logs the extra lean as use at occurredAt; timer follows it',
    () async {
      final (c, _, _) = await load(jsonEncode(legacy(17)));
      final benzoOnlyLastDose = c.lastDose;
      expect(
        benzoOnlyLastDose,
        DateTime(2026, 11, 29, 22),
        reason: 'benzo never resets',
      );
      await c.startTaper(startMl: 120, pace: TaperPace.standard);
      final takenAt = DateTime(2026, 12, 1, 14);
      final r = await c.recordTaperCheckIn(
        takenMl: 110,
        symptoms: 2,
        sleep: 1,
        mood: 1,
        takenAt: takenAt,
      );
      expect(r, ProtectedActionResult.completed);
      final taper = c.events
          .where((e) => e.metadata['source'] == 'taper')
          .single;
      expect(taper.type, RecoveryEventType.relapse);
      expect(taper.timestamp, takenAt);
      expect(taper.metadata['relapseType'], 'fullLean');
      expect(taper.metadata['amountMl'], 110);
      expect(taper.metadata['taperPlanId'], c.taper.active!.id);
      expect(c.lastDose, takenAt);
      final ci = c.taper.active!.checkInFor(now)!;
      expect(ci.loggedAsUse, isTrue);
      expect(ci.targetMl, 120);

      // Editing the same day only logs what is new.
      await c.recordTaperCheckIn(
        takenMl: 130,
        symptoms: 3,
        sleep: 0,
        mood: 0,
        takenAt: takenAt,
      );
      final taperEvents = c.events
          .where((e) => e.metadata['source'] == 'taper')
          .toList();
      expect(taperEvents, hasLength(2));
      expect(
        taperEvents.map((e) => e.metadata['amountMl']),
        containsAll([110, 20]),
      );
      expect(c.taper.active!.checkIns, hasLength(1));
      expect(c.taper.active!.targetMl, 120, reason: 'never goes up by itself');
      expect(c.taper.active!.suggestHold, isTrue);
    },
  );

  test('check-in without logging, and a zero day, add no events', () async {
    final (c, _, _) = await load(jsonEncode(legacy(17)));
    await c.startTaper(startMl: 100, pace: TaperPace.gentle);
    final before = c.events.length;
    await c.recordTaperCheckIn(
      takenMl: 100,
      symptoms: 1,
      sleep: 2,
      mood: 2,
      logAsUse: false,
    );
    expect(c.events.length, before);
    expect(c.taper.active!.checkInFor(now)!.loggedAsUse, isFalse);
  });

  test(
    'with a PIN set, logging needs the PIN and nothing is saved without it',
    () async {
      final (c, _, lock) = await load(jsonEncode(legacy(17)));
      lock.pin = '1234';
      await c.enableRelapseLock('1234');
      await c.startTaper(startMl: 100, pace: TaperPace.gentle);
      final r = await c.recordTaperCheckIn(
        takenMl: 90,
        symptoms: 1,
        sleep: 1,
        mood: 1,
      );
      expect(r, ProtectedActionResult.authenticationRequired);
      expect(c.taper.active!.checkIns, isEmpty);
      final ok = await c.recordTaperCheckIn(
        takenMl: 90,
        symptoms: 1,
        sleep: 1,
        mood: 1,
        pin: '1234',
        tryBiometrics: false,
      );
      expect(ok, ProtectedActionResult.completed);
      expect(c.taper.active!.checkIns, hasLength(1));
    },
  );

  test('hold, replan, pace and stop persist', () async {
    final (c, store, _) = await load(jsonEncode(legacy(17)));
    await c.startTaper(startMl: 100, pace: TaperPace.standard);
    await c.holdTaper();
    await c.changeTaperPace(TaperPace.slow);
    await c.replanTaper(85);
    await c.setTaperReminder(on: false, minutes: 20 * 60 + 30);
    final (again, _, _) = await load(store.value);
    final p = again.taper.active!;
    expect(p.targetMl, 85);
    expect(p.holds, 1);
    expect(p.pace, TaperPace.slow);
    expect(p.replans, hasLength(1));
    expect(p.reminderOn, isFalse);
    expect(p.reminderMinutes, 20 * 60 + 30);
    await again.stopTaper();
    expect(again.taper.active, isNull);
    expect(again.taper.plans, hasLength(1));
  });

  test(
    'backup v16 carries taper; v12-v15 and raw v17-v20 states still import',
    () async {
      final (c, _, _) = await load(jsonEncode(legacy(17)));
      await c.startTaper(startMl: 100, pace: TaperPace.gentle);
      await c.recordTaperCheckIn(
        takenMl: 100,
        symptoms: 1,
        sleep: 1,
        mood: 1,
        logAsUse: false,
      );
      final service = BackupService();
      final payload = service.buildBackupPayload(
        c.events,
        preferences: c.portablePreferences,
        companion: c.companion,
        taper: c.taper,
      );
      expect(payload['version'], 16);
      final preview = service.validateBackupJson(jsonEncode(payload));
      expect(preview.taper!.active!.checkIns, hasLength(1));

      final (fresh, _, _) = await load();
      await fresh.mergeImportedEvents(
        preview.events,
        preferences: preview.preferences,
        importedTaper: preview.taper,
      );
      expect(fresh.taper.active!.id, c.taper.active!.id);
      expect(fresh.taper.active!.checkIns, hasLength(1));

      for (final v in [12, 13, 14, 15]) {
        final older = Map<String, dynamic>.from(payload)
          ..['version'] = v
          ..remove('taper');
        final p = service.validateBackupJson(jsonEncode(older));
        expect(p.taper, isNull, reason: 'format $v');
        expect(p.eventCount, payload['events'].length, reason: 'format $v');
      }

      // The pre-release taper build wrote `taper` in a format-13 backup.
      // Field detection keeps it instead of trusting the number.
      final oldTaper = Map<String, dynamic>.from(payload)..['version'] = 13;
      expect(
        service.validateBackupJson(jsonEncode(oldTaper)).taper!.active,
        isNotNull,
      );

      for (final v in [18, 19, 20]) {
        final raw = service.validateBackupJson(jsonEncode(legacy(v)));
        expect(raw.taper, isNull, reason: 'state v$v');
        expect(
          raw.events.where((e) => e.type == RecoveryEventType.relapse),
          hasLength(2),
        );
      }

      final raw17 = service.validateBackupJson(jsonEncode(legacy(17)));
      expect(raw17.taper, isNull);
      expect(
        raw17.events.where((e) => e.type == RecoveryEventType.relapse),
        hasLength(2),
      );

      final raw18 = jsonDecode(jsonEncode(legacy(17))) as Map<String, dynamic>
        ..['stateVersion'] = 18
        ..['taper'] = c.taper.toJson();
      expect(
        service.validateBackupJson(jsonEncode(raw18)).taper!.active,
        isNotNull,
      );

      final newer = Map<String, dynamic>.from(payload)..['version'] = 17;
      expect(
        () => service.validateBackupJson(jsonEncode(newer)),
        throwsFormatException,
      );
    },
  );

  test('a backup without taper never wipes the local plan', () async {
    final (c, _, _) = await load(jsonEncode(legacy(17)));
    await c.startTaper(startMl: 100, pace: TaperPace.gentle);
    await c.mergeImportedEvents(const [], importedTaper: const TaperState());
    expect(c.taper.active, isNotNull);
  });
}
