import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';
import 'package:no_lean/features/recovery/services/backup_service.dart';
import 'package:no_lean/features/reflection/domain/reflection_models.dart';

import '../../support/recovery_fakes.dart';

/// 1.8.0-beta.2: beta.1 shipped state v18 / backup 13 (#43/#44), so the
/// reflection data moved to state v19 / backup 14. Every older format must
/// still load or import without losing anything.
void main() {
  final now = DateTime(2026, 12, 8, 12);
  List<Map<String, dynamic>> history() => [
    RecoveryEvent.create(
      type: RecoveryEventType.recoveryStart,
      timestamp: DateTime(2026, 11, 1, 9),
    ).toJson(),
    RecoveryEvent.create(
      type: RecoveryEventType.pledge,
      timestamp: DateTime(2026, 11, 2, 9),
    ).toJson(),
    RecoveryEvent.create(
      type: RecoveryEventType.relapse,
      timestamp: DateTime(2026, 11, 20, 20),
      metadata: {'relapseType': RelapseType.benzo.name},
    ).toJson(),
  ];

  test('schema versions come after beta.1', () {
    expect(RecoveryController.stateVersion, 19);
    expect(BackupService.currentBackupVersion, 14);
  });

  for (var v = 2; v <= 18; v++) {
    test('state v$v loads, keeps every event and is saved as v19', () async {
      final store = MemoryRecoveryStore(
        jsonEncode({'stateVersion': v, 'events': history()}),
      );
      final c = RecoveryController(
        store: store,
        relapseLock: FakeRelapseLock(),
        now: () => now,
      );
      await c.load();
      expect(c.loadStatus, RecoveryLoadStatus.ready);
      if (v >= 6) {
        // (v2–v5 use the legacy day-level shape, migrated by its own tests.)
        expect(
          c.events.where((e) => e.type != RecoveryEventType.daySummary).length,
          3,
        );
        // Benzo-only never resets the lean timer, in any format.
        expect(c.lastDose, DateTime(2026, 11, 1, 9));
      }
      expect(c.reflectionContent.isEmpty, isTrue);
      await c.updateReflection(
        settings: (s) => s.copyWith(tone: ReflectionTone.firm),
      );
      final saved = jsonDecode(store.value!) as Map<String, dynamic>;
      expect(saved['stateVersion'], 19);
      expect((saved['events'] as List).length, c.events.length);
    });
  }

  for (var v = 1; v <= 14; v++) {
    test('backup format $v imports without loss', () async {
      final service = BackupService();
      final preview = service.validateBackupJson(
        jsonEncode({
          'version': v,
          'events': history(),
          'preferences': <String, dynamic>{},
          if (v >= 14)
            'reflection': {
              'v': 1,
              'content': {
                'friendNotes': [
                  {
                    'id': 'n1',
                    'text': 'Sunday football. You promised.',
                    'updatedAt': '2026-11-30T10:00:00.000',
                  },
                ],
              },
            },
        }),
      );
      expect(preview.events.length, 3);
      final c = RecoveryController(
        store: MemoryRecoveryStore(),
        relapseLock: FakeRelapseLock(),
        now: () => now,
      );
      await c.load();
      await c.mergeImportedEvents(
        preview.events,
        importedReflection: preview.reflection,
      );
      for (final e in preview.events) {
        expect(c.events.any((x) => x.id == e.id), isTrue);
      }
      if (v >= 14) {
        expect(
          c.reflectionContent.friendNotes.single.text,
          'Sunday football. You promised.',
        );
      }
    });
  }

  test('a newer backup than this build is refused, not half-read', () {
    expect(
      () => BackupService().validateBackupJson(
        jsonEncode({'version': 15, 'events': <Object>[], 'preferences': {}}),
      ),
      throwsFormatException,
    );
  });
}
