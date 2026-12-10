// Synthetic data only. Never put real backup content in tests or fixtures.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/reality_check/domain/body_baseline.dart';
import 'package:no_lean/features/reality_check/domain/reality_check_state.dart';
import 'package:no_lean/features/reality_check/domain/reality_facts.dart';
import 'package:no_lean/features/reality_check/domain/reality_notifications.dart';
import 'package:no_lean/features/reality_check/domain/receipts.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/recovery_fakes.dart';

final now = DateTime(2026, 12, 8, 21);

const newBodyFacts = [
  'body_soda_can',
  'body_antihistamine',
  'body_low_t_fat',
  'body_sleep_fat',
  'body_asian_bmi',
  'body_waist_90',
  'body_gain_maths',
  'body_inactive',
];

final phone = RegExp(r'\+?\d[\d \-]{5,}\d');
final helpline = RegExp(
  r'helpline|toll.?free|tele-?manas|\b112\b|\b108\b',
  caseSensitive: false,
);

BodyBaseline base({
  double fitKg = 72,
  int? year = 2023,
  int? month = 12,
  double? height = 175,
  double? fitWaist = 80,
  double? waistNow = 94,
  DateTime? updatedAt,
}) => BodyBaseline(
  fitKg: fitKg,
  fitYear: year,
  fitMonth: month,
  heightCm: height,
  fitWaistCm: fitWaist,
  waistNowCm: waistNow,
  updatedAt: updatedAt ?? DateTime(2026, 12, 1),
);

WeightEntry w(String id, DateTime at, double kg) =>
    WeightEntry(id: id, at: at, kg: kg);

Map<String, Receipt> byId(List<Receipt> r) => {for (final x in r) x.id: x};

void main() {
  group('body facts', () {
    test('new weight facts exist, are sourced and never notifications', () {
      for (final id in [...newBodyFacts, 'back_muscle_memory']) {
        final f = realityFactsById[id];
        expect(f, isNotNull, reason: id);
        expect(f!.sources, isNotEmpty, reason: id);
        for (final s in f.sources) {
          expect(s.url, startsWith('https://'), reason: id);
        }
        expect(f.notifyText, isNull, reason: id);
        expect(f.hard, isFalse, reason: id);
        expect(phone.hasMatch(f.text), isFalse, reason: id);
        expect(helpline.hasMatch(f.text), isFalse, reason: id);
        expect(afterLogFacts.map((a) => a.id), isNot(contains(id)));
      }
      for (final id in newBodyFacts) {
        expect(realityFactsById[id]!.category, RealityCategory.body);
      }
      expect(
        realityFactsById['back_muscle_memory']!.category,
        RealityCategory.comeback,
      );
    });

    test('fact ids stay unique', () {
      expect(realityFactsById.length, realityFacts.length);
    });
  });

  group('body receipts maths', () {
    test('then vs now, percent, per month, kcal, waist, BMI', () {
      final r = byId(
        computeBodyReceipts(
          baseline: base(),
          weights: [
            w('a', DateTime(2026, 11, 1), 86),
            w('b', DateTime(2026, 12, 8), 88),
          ],
          now: now,
        ),
      );
      expect(r.keys, BodyReceiptIds.all);
      expect(
        r['body_then_now']!.text,
        contains('In Dec 2023 you weighed 72 kg'),
      );
      expect(r['body_then_now']!.text, contains('you logged 88 kg'));
      expect(r['body_then_now']!.text, contains('16 kg heavier'));
      // 16 / 72 = 22.2%
      expect(r['body_percent']!.text, contains('22% more body'));
      // Dec 2023 -> 8 Dec 2026 = 36 whole months; 16 / 36 = 0.44
      expect(r['body_per_month']!.text, contains('36 months'));
      expect(r['body_per_month']!.text, contains('0.4 kg a month'));
      // 16 x 7,700 = 1,23,200 (Indian grouping)
      expect(r['body_kcal']!.text, contains('1,23,200 kcal'));
      expect(r['body_waist']!.text, contains('from 80 cm to 94 cm'));
      expect(r['body_waist']!.text, contains('90 cm'));
      // 88 / 1.75^2 = 28.7; 72 / 1.75^2 = 23.5
      expect(r['body_bmi']!.text, contains('28.7'));
      expect(r['body_bmi']!.text, contains('27.5'));
      expect(r['body_bmi']!.text, contains('23.5'));
      for (final x in r.values) {
        expect(x.kind, ReceiptKind.body);
        expect(x.notifyText, isNull, reason: x.id);
        expect(x.afterLogText, isNull, reason: x.id);
      }
    });

    test('nothing without a baseline or a logged weight; no guesses', () {
      expect(
        computeBodyReceipts(
          baseline: null,
          weights: [w('a', now, 90)],
          now: now,
        ),
        isEmpty,
      );
      // Baseline but no weight, no waist, no height: nothing.
      expect(
        computeBodyReceipts(
          baseline: base(height: null, fitWaist: null, waistNow: null),
          weights: const [],
          now: now,
        ),
        isEmpty,
      );
      // Under 1 kg up: no gain receipts.
      expect(
        computeBodyReceipts(
          baseline: base(height: null, fitWaist: null, waistNow: null),
          weights: [w('a', now, 72.6)],
          now: now,
        ),
        isEmpty,
      );
      // A weight logged in the future is ignored.
      expect(
        computeBodyReceipts(
          baseline: base(height: null, fitWaist: null, waistNow: null),
          weights: [w('a', now.add(const Duration(days: 3)), 90)],
          now: now,
        ),
        isEmpty,
      );
    });

    test('no fit month: rate runs from the first logged use, said so', () {
      final r = byId(
        computeBodyReceipts(
          baseline: base(year: 2023, month: null, height: null),
          weights: [w('a', now, 80)],
          now: now,
          firstLeanUse: DateTime(2026, 6, 8, 20),
        ),
      );
      expect(r['body_then_now']!.text, startsWith('When you were fit'));
      expect(
        r['body_per_month']!.text,
        contains('first logged use was 8 Jun 2026'),
      );
      expect(r['body_per_month']!.text, contains('6 months'));
      expect(r['body_per_month']!.text, contains('1.3 kg a month'));
      // No fit month and no use logged: no rate at all.
      final none = byId(
        computeBodyReceipts(
          baseline: base(year: null, month: null, height: null),
          weights: [w('a', now, 80)],
          now: now,
        ),
      );
      expect(none.containsKey('body_per_month'), isFalse);
      expect(none.containsKey('body_then_now'), isTrue);
    });

    test('waist and BMI need their own numbers and their own lines', () {
      final r = byId(
        computeBodyReceipts(
          baseline: base(fitWaist: null, waistNow: 86, height: 180),
          weights: [w('a', now, 74)],
          now: now,
        ),
      );
      // 86 cm, no earlier waist, under 90: no waist receipt.
      expect(r.containsKey('body_waist'), isFalse);
      // 74 / 1.8^2 = 22.8, under 23: no BMI receipt.
      expect(r.containsKey('body_bmi'), isFalse);
      expect(r.containsKey('body_then_now'), isTrue);
    });

    test('invalid baselines are ignored', () {
      expect(base(fitKg: 10).isValid(now), isFalse);
      expect(base(height: 400).isValid(now), isFalse);
      expect(base(year: 2027, month: 1).isValid(now), isFalse);
      expect(base(year: 2026, month: 12).isValid(now), isTrue);
      expect(
        computeBodyReceipts(
          baseline: base(fitKg: 10),
          weights: [w('a', now, 90)],
          now: now,
        ),
        isEmpty,
      );
    });
  });

  group('state, migration and merge', () {
    test('round-trips under realityCheck.body; old data has none', () {
      final s = RealityCheckState(body: base());
      final back = RealityCheckState.fromJson(
        jsonDecode(jsonEncode(s.toJson())),
      );
      expect(back.body!.fitKg, 72);
      expect(back.body!.fitDate, DateTime(2023, 12));
      expect(back.body!.waistNowCm, 94);
      expect(const RealityCheckState().toJson().containsKey('body'), isFalse);
      final old = RealityCheckState.fromJson({
        'homeCard': true,
        'weights': [
          {'id': 'x', 'at': '2026-11-01T10:00:00.000', 'kg': 80},
        ],
      });
      expect(old.body, isNull);
      expect(old.weights, hasLength(1));
    });

    test('fromJson is tolerant: junk drops, never throws', () {
      expect(RealityCheckState.fromJson({'body': 'junk'}).body, isNull);
      expect(
        RealityCheckState.fromJson({
          'body': {'fitKg': 'x'},
        }).body,
        isNull,
      );
      final partial = RealityCheckState.fromJson({
        'body': {
          'fitKg': 70,
          'fitMonth': 5, // month without a year is dropped
          'heightCm': 999,
          'waistNowCm': 92,
          'extraFromTheFuture': true,
        },
      }).body!;
      expect(partial.fitKg, 70);
      expect(partial.fitMonth, isNull);
      expect(partial.heightCm, isNull);
      expect(partial.waistNowCm, 92);
    });

    test('import: takes the backup baseline when none here, or newer', () {
      final mine = RealityCheckState(
        body: base(fitKg: 70, updatedAt: DateTime(2026, 12, 5)),
      );
      final older = RealityCheckState(
        body: base(fitKg: 60, updatedAt: DateTime(2026, 11, 1)),
      );
      final newer = RealityCheckState(
        body: base(fitKg: 75, updatedAt: DateTime(2026, 12, 7)),
      );
      expect(mine.mergeImported(older).body!.fitKg, 70);
      expect(mine.mergeImported(newer).body!.fitKg, 75);
      expect(mine.mergeImported(const RealityCheckState()).body!.fitKg, 70);
      expect(const RealityCheckState().mergeImported(older).body!.fitKg, 60);
    });
  });

  group('backups', () {
    test('format 16 carries the baseline; older formats import without', () {
      final service = BackupService();
      final payload = service.buildBackupPayload(
        const [],
        preferences: const {},
        realityCheck: RealityCheckState(
          body: base(),
          weights: [w('a', DateTime(2026, 12, 1), 88)],
        ),
      );
      expect(payload['version'], 16);
      final preview = service.validateBackupJson(jsonEncode(payload));
      expect(preview.realityCheck!.body!.fitKg, 72);
      expect(preview.realityCheck!.weights, hasLength(1));
      for (final v in [13, 14, 15, 16]) {
        final old = service.validateBackupJson(
          jsonEncode({
            ...payload,
            'version': v,
            'realityCheck': {
              'homeCard': true,
              'weights': [
                {'id': 'z', 'at': '2026-10-01T09:00:00.000', 'kg': 81},
              ],
            },
          }),
        );
        expect(old.realityCheck!.body, isNull, reason: 'format $v');
        expect(old.realityCheck!.weights, hasLength(1), reason: 'format $v');
      }
    });
  });

  group('controller', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'body receipts on Home and in the list; never after a log or in a notification',
      () async {
        final store = MemoryRecoveryStore(
          jsonEncode({
            'stateVersion': 21,
            'dailySpend': 200.0,
            'events': [
              for (final day in [1, 2, 3, 4, 5])
                {
                  'id': 'u$day',
                  'type': 'relapse',
                  'timestamp': DateTime(
                    2026,
                    12,
                    day,
                    19,
                    20,
                  ).toIso8601String(),
                  'metadata': {'relapseType': 'fullLean'},
                },
            ],
            'realityCheck': {
              'weights': [
                {'id': 'w1', 'at': '2026-12-06T09:00:00.000', 'kg': 88},
              ],
            },
          }),
        );
        final notices = <List<RealityNotice>>[];
        RecoveryController make() => RecoveryController(
          store: store,
          relapseLock: FakeRelapseLock(),
          now: () => now,
          scheduleRealityNotices: (n) async => notices.add(n),
        );
        final c = make();
        await c.load();
        expect(c.bodyReceipts, isEmpty);
        await c.setBodyBaseline(
          base(height: null, fitWaist: null, waistNow: null),
        );
        expect(
          c.receipts.map((r) => r.id),
          containsAll(['body_then_now', 'body_percent', 'body_kcal']),
        );
        // After-log never shows a body receipt.
        await c.drawAfterLogFact();
        expect(c.afterLogReceipt?.kind, isNot(ReceiptKind.body));
        // Notifications never carry a body receipt or a weight.
        await c.setRealityCheckPrefs(notify: true);
        await Future<void>.delayed(Duration.zero);
        for (final n in notices.last) {
          expect(BodyReceiptIds.all, isNot(contains(n.factId)));
          expect(n.body, isNot(contains('kg')));
        }
        // Home deals body receipts in the receipt deck.
        final seen = <String>{};
        for (var i = 0; i < 60; i++) {
          await c.rotateRealityFact(force: true);
          final r = c.homeReceipt;
          if (r != null) seen.add(r.id);
        }
        expect(seen, contains('body_then_now'));
        // Persists, same state version, reloads.
        final again = make();
        await again.load();
        expect(again.realityCheck.body!.fitKg, 72);
        final saved = jsonDecode(store.value!) as Map<String, dynamic>;
        expect(saved['stateVersion'], RecoveryController.stateVersion);
        expect(saved['events'], hasLength(5));
        // Bad values are refused; clearing removes it.
        await expectLater(
          again.setBodyBaseline(base(fitKg: 5)),
          throwsArgumentError,
        );
        await again.setBodyBaseline(null);
        expect(again.realityCheck.body, isNull);
        expect(again.bodyReceipts, isEmpty);
      },
    );
  });
}
