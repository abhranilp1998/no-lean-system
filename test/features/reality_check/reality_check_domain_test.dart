import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/reality_check/domain/reality_check_state.dart';
import 'package:no_lean/features/reality_check/domain/reality_facts.dart';
import 'package:no_lean/features/reality_check/domain/reality_notifications.dart';
import 'package:no_lean/features/reality_check/domain/reality_stats.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';
import 'package:no_lean/features/recovery/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/recovery_fakes.dart';

final now = DateTime(2026, 12, 8, 21);

Map<String, dynamic> relapse(
  String id,
  DateTime at,
  Map<String, dynamic> meta,
) => {
  'id': id,
  'type': 'relapse',
  'timestamp': at.toIso8601String(),
  'metadata': meta,
};

List<RecoveryEvent> events(List<Map<String, dynamic>> raw) =>
    raw.map(RecoveryEvent.fromJson).toList();

void main() {
  group('fact library', () {
    test('ids are unique and every fact has a source', () {
      expect(realityFactsById.length, realityFacts.length);
      for (final f in realityFacts) {
        expect(f.sources, isNotEmpty, reason: f.id);
        expect(f.text.trim(), isNotEmpty, reason: f.id);
      }
      expect(realityFacts.length, greaterThanOrEqualTo(40));
      for (final c in RealityCategory.values) {
        expect(realityFacts.where((f) => f.category == c), isNotEmpty);
      }
    });

    test('no phone-like numbers or helplines anywhere', () {
      final phone = RegExp(r'\+?\d[\d \-]{5,}\d');
      final helpline = RegExp(
        r'helpline|toll.?free|call 1\d\d|tele-?manas|\b112\b|\b108\b|\b100\b(?! ml)',
        caseSensitive: false,
      );
      for (final f in realityFacts) {
        for (final t in [f.text, f.template ?? '', f.notifyText ?? '']) {
          expect(phone.hasMatch(t), isFalse, reason: '${f.id}: $t');
          expect(helpline.hasMatch(t), isFalse, reason: '${f.id}: $t');
        }
      }
    });

    test('notification wording never names a substance', () {
      final banned = RegExp(
        r'\b(lean|codeine|syrups?|opioids?|benzos?|promethazine|morphine|drugs?|ndps|addict\w*|overdose|alcohol)\b',
        caseSensitive: false,
      );
      expect(notifiableFacts.length, greaterThanOrEqualTo(7));
      for (final f in notifiableFacts) {
        expect(banned.hasMatch(f.notifyText!), isFalse, reason: f.id);
        expect(f.notifyText, isNot(contains('{')));
      }
      expect(banned.hasMatch(realityNoticeTitle), isFalse);
    });

    test('no emojis in any fact text', () {
      final emoji = RegExp(
        r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
        unicode: true,
      );
      for (final f in realityFacts) {
        expect(emoji.hasMatch(f.text + (f.template ?? '')), isFalse);
      }
    });
  });

  group('rotation', () {
    test('every fact once before any repeat, no back-to-back repeat', () {
      var s = const RealityCheckState();
      final shown = <String>[];
      for (var i = 0; i < realityFacts.length; i++) {
        s = s.next(now.add(Duration(hours: i)));
        shown.add(s.currentId!);
      }
      expect(shown.toSet().length, realityFacts.length);
      final last = s.currentId;
      s = s.next(now.add(const Duration(days: 30)));
      expect(s.cycle, 1);
      expect(s.currentId, isNot(last));
      expect(s.seen, [s.currentId]);
    });

    test('hard facts come first after a log, still without repeats', () {
      var s = const RealityCheckState();
      final hardIds = realityFacts.where((f) => f.hard).map((f) => f.id);
      final picks = <String>{};
      for (var i = 0; i < hardIds.length; i++) {
        s = s.next(now, preferHard: true);
        picks.add(s.currentId!);
      }
      expect(picks, hardIds.toSet());
    });

    test('Home rotates after 6 hours only', () {
      final s = const RealityCheckState().next(now);
      expect(s.needsRotation(now.add(const Duration(hours: 5))), isFalse);
      expect(s.needsRotation(now.add(const Duration(hours: 6))), isTrue);
      expect(const RealityCheckState().needsRotation(now), isTrue);
    });

    test('unknown or retired ids in seen are ignored', () {
      final s = RealityCheckState.fromJson({
        'seen': ['gone_fact', 42],
        'currentId': 'gone_fact',
        'cycle': -3,
      });
      expect(s.current, isNull);
      expect(s.cycle, 0);
      expect(s.next(now).current, isNotNull);
    });
  });

  group('personal maths', () {
    final raw = [
      {
        'id': 'start',
        'type': 'recoveryStart',
        'timestamp': DateTime(2026, 11, 9).toIso8601String(),
        'metadata': <String, dynamic>{},
      },
      relapse('a', DateTime(2026, 11, 20, 18), {
        'relapseType': 'fullLean',
        'amount': 100.0,
        'unit': 'ml',
        'amountMl': 100.0,
        'cost': 300.0,
      }),
      relapse('b', DateTime(2026, 11, 25, 23, 30), {
        'relapseType': 'fullLean',
        'amount': 60.0,
        'unit': 'ml',
        'amountMl': 60.0,
      }),
      relapse('c', DateTime(2026, 11, 25, 22), {
        'relapseType': 'benzo',
        'amount': 1.0,
        'unit': 'tablet',
      }),
      relapse('d', DateTime(2026, 12, 1, 19), {
        'relapseType': 'leanPlusAlcohol',
      }),
    ];

    test('ml, codeine, sugar, kcal, fat, hours, window, mixing', () {
      final s = RealityStats.compute(
        events: events(raw),
        now: now,
        dailySpend: 200,
        riskWindow: const RiskWindow.defaultWindow(),
        streak: 6,
        longestStreak: 9,
      );
      expect(s.leanUses, 3); // benzo-only is not a lean use
      expect(s.totalLeanMl, 160);
      expect(s.codeineMg, 320);
      expect(s.sugarG, 80);
      expect(s.kcal, 320);
      expect(s.fatKg, closeTo(320 / 7700, 1e-9));
      expect(s.hoursSedated, 12);
      expect(s.avgMl, 80);
      expect(s.windowUses, 2); // 18:00 and 19:00, not 23:30
      expect(s.lateNightUses, 1);
      expect(s.benzoMixDays, 1);
      expect(s.alcoholMixDays, 1);
      expect(s.useDays, 3);
      expect(s.trackedDays, 30);
      expect(s.usePct, 10);
      // Real ₹300 on day a, ₹200 estimate on the other two use days.
      expect(s.spentTotal, 700);
      final v = s.values;
      expect(v['codeineMg'], '320 mg');
      expect(v['labelTimes'], '2.7x');
      expect(v['spentTotal'], '₹700');
      expect(v['windowPct'], '67%');
      expect(v['longestStreak'], '9 days');
      expect(v['benzoMixDays'], 'once');
    });

    test('templates fall back to the generic text without data', () {
      final empty = RealityStats.compute(events: const [], now: now);
      for (final f in realityFacts) {
        expect(renderFact(f, empty), f.text, reason: f.id);
        expect(renderFact(f, empty), isNot(contains('{')));
      }
      final fact = realityFactsById['danger_codeine_mg']!;
      final full = RealityStats.compute(events: events(raw), now: now);
      expect(renderFact(fact, full), contains('320 mg of codeine'));
      expect(isPersonal(fact, full), isTrue);
    });

    test('weight change uses first and latest entries', () {
      final s = RealityStats.compute(
        events: const [],
        now: now,
        weights: [
          WeightEntry(id: '2', at: DateTime(2026, 12, 1), kg: 74.5),
          WeightEntry(id: '1', at: DateTime(2026, 11, 1), kg: 72),
        ],
      );
      expect(s.values['weightChange'], 'up 2.5 kg');
      expect(s.values['weightFirst'], '72.0 kg');
      expect(
        () => const RealityCheckState().withWeight(
          WeightEntry(id: 'x', at: now, kg: 900),
        ),
        throwsArgumentError,
      );
    });
  });

  group('notifications', () {
    test(
      '7 daily notices inside the window, ids 840–846, quiet hours skip',
      () {
        const window = RiskWindow.defaultWindow();
        final plan = planRealityNotices(now: now, window: window);
        expect(plan, hasLength(7));
        expect(plan.map((n) => n.id), List.generate(7, (i) => 840 + i));
        for (final n in plan) {
          expect(window.contains(n.at), isTrue);
          expect(n.at.isAfter(now), isTrue);
        }
        expect(plan.first.at, DateTime(2026, 12, 9, 18, 36));
        expect(plan.map((n) => n.factId).toSet().length, greaterThan(1));
        final muted = planRealityNotices(
          now: now,
          window: window,
          muted: (at) => at.day.isEven,
        );
        expect(muted.every((n) => n.at.day.isOdd), isTrue);
      },
    );
  });

  group('schema v18 / backup v13', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'a v17 state loads with defaults, loses nothing, saves as v18',
      () async {
        final v17 = {
          'stateVersion': 17,
          'dailySpend': 250.0,
          'events': [
            relapse('a', DateTime(2026, 11, 20, 18), {'relapseType': 'benzo'}),
          ],
          'futureUnknownKey': {'keep': true},
        };
        final store = MemoryRecoveryStore(jsonEncode(v17));
        final c = RecoveryController(
          store: store,
          relapseLock: FakeRelapseLock(),
          now: () => now,
          scheduleRealityNotices: (_) async {},
        );
        await c.load();
        expect(c.realityCheck.homeCard, isTrue);
        expect(c.realityCheck.notify, isFalse);
        expect(c.realityCheck.weights, isEmpty);
        expect(c.dailySpend, 250);
        expect(c.events.where((e) => e.id == 'a'), hasLength(1));
        final saved = jsonDecode(store.value!) as Map<String, dynamic>;
        expect(saved['stateVersion'], 21);
        expect(saved['futureUnknownKey'], {'keep': true});
        expect(saved['realityCheck'], isA<Map>());
      },
    );

    test('weights and prefs persist and reload', () async {
      final store = MemoryRecoveryStore(
        jsonEncode({'stateVersion': 17, 'events': []}),
      );
      final notices = <int>[];
      final c = RecoveryController(
        store: store,
        relapseLock: FakeRelapseLock(),
        now: () => now,
        scheduleRealityNotices: (n) async => notices.add(n.length),
      );
      await c.load();
      await c.addWeight(80.4);
      await c.setRealityCheckPrefs(notify: true, homeCard: false);
      await Future<void>.delayed(Duration.zero);
      expect(notices.last, 7);
      await c.rotateRealityFact();
      final reload = RecoveryController(
        store: store,
        relapseLock: FakeRelapseLock(),
        now: () => now,
        scheduleRealityNotices: (_) async {},
      );
      await reload.load();
      expect(reload.realityCheck.weights.single.kg, 80.4);
      expect(reload.realityCheck.notify, isTrue);
      expect(reload.realityCheck.homeCard, isFalse);
      expect(reload.realityCheck.currentId, c.realityCheck.currentId);
    });

    test('backup v13 round-trips weights; v12 backups still import', () {
      final service = BackupService();
      final rc = const RealityCheckState().withWeight(
        WeightEntry(id: 'w1', at: DateTime(2026, 12, 1), kg: 70),
      );
      final payload = service.buildBackupPayload(
        const [],
        preferences: const {},
        realityCheck: rc,
      );
      expect(payload['version'], 16);
      final preview = service.validateBackupJson(jsonEncode(payload));
      expect(preview.realityCheck!.weights.single.id, 'w1');
      final old = service.validateBackupJson(
        jsonEncode({'version': 12, 'events': <Object>[]}),
      );
      expect(old.realityCheck, isNull);
      final merged = const RealityCheckState()
          .withWeight(WeightEntry(id: 'w0', at: DateTime(2026, 11, 1), kg: 71))
          .mergeImported(preview.realityCheck!)
          .mergeImported(preview.realityCheck!);
      expect(merged.weights.map((w) => w.id), ['w0', 'w1']);
    });
  });
}
