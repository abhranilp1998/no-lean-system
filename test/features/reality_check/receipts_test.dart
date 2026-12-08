// Synthetic data only. Never put real backup content in tests or fixtures.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/reality_check/domain/reality_check_state.dart';
import 'package:no_lean/features/reality_check/domain/reality_notifications.dart';
import 'package:no_lean/features/reality_check/domain/receipts.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';
import 'package:no_lean/features/recovery/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/recovery_fakes.dart';

final now = DateTime(2026, 12, 8, 21);
var _n = 0;

RecoveryEvent ev(String type, DateTime at, [Map<String, dynamic>? meta]) =>
    RecoveryEvent.fromJson({
      'id': 'e${_n++}',
      'type': type,
      'timestamp': at.toIso8601String(),
      'metadata': meta ?? <String, dynamic>{},
    });

RecoveryEvent use(DateTime at, [Map<String, dynamic>? meta]) =>
    ev('relapse', at, {'relapseType': 'fullLean', ...?meta});

DateTime d(int month, int day, [int hour = 19, int minute = 30]) =>
    DateTime(2026, month, day, hour, minute);

Receipt? find(List<Receipt> all, ReceiptKind kind) =>
    all.where((r) => r.kind == kind).firstOrNull;

final substance = RegExp(
  r'\b(lean|codeine|syrups?|opioids?|benzos?|promethazine|morphine|drugs?|ndps|addict\w*|overdose|alcohol|beer)\b',
  caseSensitive: false,
);
final phone = RegExp(r'\+?\d[\d \-]{5,}\d');
final helpline = RegExp(
  r'helpline|toll.?free|tele-?manas|\b112\b|\b108\b',
  caseSensitive: false,
);

/// A heavy synthetic month that clears every threshold.
List<RecoveryEvent> heavy() {
  _n = 0;
  final out = <RecoveryEvent>[ev('recoveryStart', d(10, 1, 0, 0))];
  // Near-daily evening uses through Oct, several Sundays, a few late ones.
  for (var day = 2; day <= 31; day++) {
    if (day == 12 || day == 13 || day == 14 || day == 15) continue; // 4-day run
    out.add(
      use(d(10, day, 19, 10 + day), {
        'cost': 300.0,
        'contextTags': ['After Work'],
        'attemptedSos': false,
      }),
    );
    if (day % 3 == 0) out.add(use(d(10, day, 23, 30)));
  }
  // Extra Sunday uses (4, 11, 18, 25 Oct 2026 are Sundays).
  for (final day in [4, 11, 18, 25]) {
    out.add(use(d(10, day, 15)));
  }
  // Nov: last uses all 19:xx.
  for (final day in [2, 4, 6, 8, 10, 12]) {
    out.add(use(d(11, day, 19, 40)));
  }
  // Cravings that end in use within 3h, and SOS that worked.
  for (final day in [2, 3, 5, 6, 7]) {
    out.add(
      ev('craving', d(10, day, 18, 0), {
        'intensity': 9,
        'trigger': 'Habit',
        'note': '',
      }),
    );
  }
  for (final day in [13, 14, 15]) {
    out.add(ev('sosStart', d(10, day, 19, 0)));
  }
  // Pledges broken the same day.
  for (final day in [2, 3, 5]) {
    out.add(ev('pledge', d(10, day, 9, 0)));
  }
  // A vow, used the next day.
  out.add(
    use(d(11, 13, 20, 0), {'note': 'Never again. I am done wasting money.'}),
  );
  out.add(use(d(11, 14, 19, 50)));
  // Mixing on a Tuesday (13 Oct is a run day, so use 20 Oct).
  out.add(ev('relapse', d(10, 20, 22, 0), {'relapseType': 'benzo'}));
  out.add(ev('relapse', d(11, 14, 22, 30), {'relapseType': 'leanPlusAlcohol'}));
  // Danger zone visits that end in use.
  for (final day in [2, 3, 4]) {
    out.add(
      ev('zoneEntry', d(10, day, 18, 30), {
        'zoneId': 'z',
        'zoneName': 'Corner Shop',
      }),
    );
  }
  return out;
}

void main() {
  group('receipt engine', () {
    test('no data, no receipts', () {
      expect(computeReceipts(events: const [], now: now), isEmpty);
    });

    test('too little data stays silent (thresholds)', () {
      _n = 0;
      final r = computeReceipts(
        events: [use(d(12, 1)), use(d(12, 3, 23)), use(d(12, 5, 10))],
        now: now,
      );
      expect(find(r, ReceiptKind.hourCluster), isNull);
      expect(find(r, ReceiptKind.worstWeekday), isNull);
      expect(find(r, ReceiptKind.fastReturn), isNull);
      expect(find(r, ReceiptKind.spend), isNull);
    });

    test('every receipt type fires on a heavy synthetic history', () {
      final r = computeReceipts(
        events: heavy(),
        now: d(11, 15, 12, 0),
        spent30: 4200,
        spentTotal: 9900,
      );
      final kinds = r.map((x) => x.kind).toSet();
      for (final k in [
        ReceiptKind.hourCluster,
        ReceiptKind.sosWorks,
        ReceiptKind.fastReturn,
        ReceiptKind.cravingToUse,
        ReceiptKind.ownWords,
        ReceiptKind.worstWeekday,
        ReceiptKind.longestRun,
        ReceiptKind.brokenPledge,
        ReceiptKind.spend,
        ReceiptKind.mixing,
        ReceiptKind.silentEvenings,
        ReceiptKind.multiUseDays,
        ReceiptKind.lateNight,
        ReceiptKind.topTrigger,
        ReceiptKind.zoneToUse,
      ]) {
        expect(kinds, contains(k), reason: '$k');
      }
      // Strongest first, unique ids.
      expect(r.first.kind, ReceiptKind.hourCluster);
      expect(r.map((x) => x.id).toSet().length, r.length);
      expect(
        find(r, ReceiptKind.hourCluster)!.text,
        '15 of your last 20 uses were between 7 and 9 PM. You know the hour. So does the habit.',
      );
      expect(find(r, ReceiptKind.worstWeekday)!.text, startsWith('Sunday'));
      expect(
        find(r, ReceiptKind.ownWords)!.text,
        contains(
          'you wrote "Never again". Your next logged use was 1 day later',
        ),
      );
      expect(find(r, ReceiptKind.spend)!.text, contains('₹4,200'));
      expect(find(r, ReceiptKind.longestRun)!.text, contains('4 days'));
      expect(
        find(r, ReceiptKind.sosWorks)!.text,
        startsWith('You opened SOS 3 times. Not once did you use'),
      );
      expect(find(r, ReceiptKind.zoneToUse)!.text, contains('Corner Shop'));
    });

    test(
      'notification text: substance-free, no quotes, no places, no numbers to call',
      () {
        final r = computeReceipts(
          events: heavy(),
          now: d(11, 15, 12, 0),
          spent30: 4200,
          spentTotal: 9900,
        );
        final sendable = notifiableReceipts(r);
        expect(sendable.length, greaterThanOrEqualTo(8));
        for (final x in sendable) {
          expect(
            substance.hasMatch(x.notifyText!),
            isFalse,
            reason: x.notifyText,
          );
          expect(x.notifyText, isNot(contains('"')));
          expect(x.notifyText, isNot(contains('Corner Shop')));
          expect(x.notifyText, isNot(contains('After Work')));
        }
        expect(
          r.where(
            (x) => x.kind == ReceiptKind.ownWords && x.notifyText != null,
          ),
          isEmpty,
        );
        for (final x in r) {
          for (final t in [x.text, x.notifyText ?? '', x.afterLogText ?? '']) {
            expect(phone.hasMatch(t), isFalse, reason: t);
            expect(helpline.hasMatch(t), isFalse, reason: t);
          }
        }
      },
    );

    test('after-log wording is factual: no quotes, no taunts', () {
      final r = afterLogReceipts(
        computeReceipts(
          events: heavy(),
          now: d(11, 15, 12, 0),
          spent30: 4200,
          spentTotal: 9900,
        ),
      );
      expect(r, isNotEmpty);
      expect(r.first.kind, ReceiptKind.hourCluster);
      expect(r.map((x) => x.kind), contains(ReceiptKind.sosWorks));
      for (final x in r) {
        expect(x.afterLogText, isNot(contains('"')));
        expect(
          x.afterLogText!.toLowerCase(),
          isNot(matches(RegExp(r'threw|wins|in control|fighting|anyway'))),
        );
        expect(x.kind, isNot(ReceiptKind.ownWords));
      }
    });

    test('benzo-only logs are not uses and do not break a clean run', () {
      _n = 0;
      final events = [
        use(d(11, 1)),
        use(d(11, 2)),
        // Benzo-only in the middle of a 9-day lean-free run.
        ev('relapse', d(11, 6, 21), {'relapseType': 'benzo'}),
        ev('relapse', d(11, 8, 21), {'relapseType': 'alcohol'}),
        use(d(11, 12, 23, 10)),
      ];
      final r = computeReceipts(events: events, now: d(11, 13, 9));
      expect(find(r, ReceiptKind.longestRun)!.text, contains('9 days'));
      // Benzo on a lean-free day is not "mixing".
      expect(find(r, ReceiptKind.mixing), isNull);
    });

    test('times follow when it happened, not when it was logged', () {
      _n = 0;
      final events = [
        for (final day in [1, 3, 5, 7])
          use(d(11, day, 19, 15), {
            'recordedAt': d(11, day + 1, 9).toIso8601String(),
          }),
      ];
      final r = computeReceipts(events: events, now: d(11, 9, 9));
      expect(
        find(r, ReceiptKind.hourCluster)!.text,
        startsWith('Your last 4 uses were all between 7 and 9 PM.'),
      );
    });

    test(
      'quotes skip profanity, slurs, other people, names and app feedback',
      () {
        _n = 0;
        final events = [
          use(d(11, 1), {'note': 'never again, this shit is done'}),
          use(d(11, 2), {'note': 'fren made me, I will never do it again'}),
          use(d(11, 3), {'note': 'Never again after Ravi left'}),
          use(d(11, 4), {
            'note': 'feedback: the app should stop me, never again',
          }),
          use(d(11, 5)),
        ];
        final r = computeReceipts(events: events, now: d(11, 6, 9));
        expect(find(r, ReceiptKind.ownWords), isNull);
        expect(quotableNote('I am done wasting my evenings'), isTrue);
        expect(
          quotableNote('my legs just walked me to the usual corner'),
          isFalse,
        );
      },
    );

    test('own words: only within 7 days, newest first, at most 3', () {
      _n = 0;
      final events = [
        use(d(10, 1), {'note': 'no more after today'}),
        use(d(10, 20)), // 19 days later: too far to count
        use(d(11, 1), {'note': 'I promise this is the last time'}),
        use(d(11, 1, 22, 0)), // within an hour+? 2.5 h later
        use(d(11, 4)),
      ];
      final r = computeReceipts(
        events: events,
        now: d(11, 6, 9),
        writings: [
          (
            text: 'Enough is enough, I want my evenings back.',
            at: d(11, 3, 10),
          ),
        ],
      );
      final own = r.where((x) => x.kind == ReceiptKind.ownWords).toList();
      expect(own.map((x) => x.text), [
        contains(
          'you wrote "Enough is enough, I want my evenings back". Your next logged use was 1 day later',
        ),
        contains(
          'you wrote "I promise this is the last time". Your next logged use was 3 hours later',
        ),
      ]);
    });

    test('silent evenings count only past days with nothing in the window', () {
      _n = 0;
      final events = [
        ev('pledge', d(11, 1, 12)),
        for (var day = 2; day <= 10; day++)
          ev('craving', d(11, day, 18), {
            'intensity': 3,
            'trigger': 'Habit',
            'note': '',
          }),
      ];
      final r = computeReceipts(
        events: events,
        now: d(11, 20, 9),
        riskWindow: const RiskWindow.defaultWindow(),
      );
      // Evenings 1 Nov and 11–19 Nov were silent: 10 of 19.
      expect(
        find(r, ReceiptKind.silentEvenings)!.text,
        startsWith('Your log is blank for 10 of your last 19 risk windows.'),
      );
    });
  });

  group('receipt deck', () {
    test('old realityCheck data loads with receipts on and an empty deck', () {
      final s = RealityCheckState.fromJson({
        'homeCard': true,
        'currentId': 'danger_codeine_mg',
        'friendLines': false,
        'homeTurn': 4,
      });
      expect(s.receipts, isTrue);
      expect(s.currentReceiptId, isNull);
      expect(s.receiptSeen, isEmpty);
      expect(s.receiptCycle, 0);
      expect(s.friendLines, isFalse);
      final again = RealityCheckState.fromJson(
        jsonDecode(jsonEncode(s.copyWith(receipts: false).toJson())),
      );
      expect(again.receipts, isFalse);
      expect(
        RealityCheckState.fromJson({
          'receiptSeen': 'bad',
          'receiptCycle': -3,
        }).receiptSeen,
        isEmpty,
      );
    });

    test(
      'Home: fact, receipt, AP line; strongest receipt first, no repeats',
      () {
        var s = const RealityCheckState();
        final ids = ['hour_cluster', 'sos_works', 'spend'];
        final shown = <String>[];
        for (var i = 0; i < 9; i++) {
          s = s.nextHome(now.add(Duration(hours: i * 6)), receiptIds: ids);
          if (s.homeShowsReceipt) shown.add(s.currentReceiptId!);
          if (s.homeTurn % 3 == 0) expect(s.homeShowsFriend, isTrue);
          if (s.homeTurn % 3 == 1) {
            expect(s.homeShowsReceipt, isFalse);
            expect(s.homeShowsFriend, isFalse);
          }
        }
        expect(shown, ids);
        s = s.nextHome(now, receiptIds: ids).nextHome(now, receiptIds: ids);
        expect(s.homeShowsReceipt, isTrue);
        expect(s.receiptCycle, 1);
        expect(s.currentReceiptId, 'hour_cluster');
      },
    );

    test('no receipts or toggle off: Home is facts and AP lines as before', () {
      var a = const RealityCheckState();
      var b = const RealityCheckState(receipts: false);
      for (var i = 0; i < 6; i++) {
        a = a.nextHome(now);
        b = b.nextHome(now, receiptIds: ['spend']);
        expect(a.homeShowsReceipt, isFalse);
        expect(b.homeShowsReceipt, isFalse);
      }
      expect(a.currentId, b.currentId);
      expect(a.seen, b.seen);
    });

    test('after-log subset keeps the Home deck marks', () {
      var s = const RealityCheckState().nextReceipt([
        'hour_cluster',
        'own_words_0',
      ]);
      s = s.nextReceipt(['spend', 'sos_works']);
      expect(s.receiptSeen, ['hour_cluster', 'spend']);
      s = s.nextReceipt(['hour_cluster', 'own_words_0']);
      expect(s.currentReceiptId, 'own_words_0');
    });
  });

  group('notifications with receipts', () {
    test(
      'rotation: fact, AP line, receipt; receipt text is the notify text',
      () {
        final receipts = [
          const Receipt(
            id: 'spend',
            kind: ReceiptKind.spend,
            text: 'in app',
            notifyText: '₹900 gone in the last 30 days.',
          ),
          const Receipt(
            id: 'own_words_0',
            kind: ReceiptKind.ownWords,
            text: 'quote',
          ),
        ];
        final plan = planRealityNotices(
          now: now,
          window: const RiskWindow.defaultWindow(),
          includeFriendLines: true,
          receipts: receipts,
        );
        expect(plan, hasLength(7));
        final kinds = plan
            .map(
              (n) => n.factId == 'spend'
                  ? 'r'
                  : (n.factId.startsWith('ap_') ? 'a' : 'f'),
            )
            .toList();
        expect(kinds.where((k) => k == 'r').length, inInclusiveRange(2, 3));
        expect(kinds.where((k) => k == 'a').length, inInclusiveRange(2, 3));
        expect(plan.where((n) => n.factId == 'own_words_0'), isEmpty);
        for (final n in plan.where((n) => n.factId == 'spend')) {
          expect(n.body, '₹900 gone in the last 30 days.');
        }
        for (var i = 1; i < kinds.length; i++) {
          expect(kinds[i], isNot(kinds[i - 1]));
        }
      },
    );

    test('without receipts the plan is unchanged', () {
      final a = planRealityNotices(
        now: now,
        window: const RiskWindow.defaultWindow(),
        includeFriendLines: true,
      );
      final b = planRealityNotices(
        now: now,
        window: const RiskWindow.defaultWindow(),
        includeFriendLines: true,
        receipts: const [],
      );
      expect(a.map((n) => n.body), b.map((n) => n.body));
    });
  });

  group('controller, storage and backups', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test(
      'receipts come from live history; toggle persists; stays v18',
      () async {
        _n = 0;
        final store = MemoryRecoveryStore(
          jsonEncode({
            'stateVersion': 18,
            'dailySpend': 200.0,
            'events': [
              for (final day in [1, 2, 3, 4, 5])
                {
                  'id': 'u$day',
                  'type': 'relapse',
                  'timestamp': d(12, day, 19, 20).toIso8601String(),
                  'metadata': {'relapseType': 'fullLean'},
                },
            ],
            'realityCheck': {'currentId': 'body_gut'},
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
        expect(c.realityCheck.receipts, isTrue);
        expect(
          c.receipts.map((r) => r.id),
          containsAll(['hour_cluster', 'spend']),
        );
        await c.setRealityCheckPrefs(notify: true);
        await Future<void>.delayed(Duration.zero);
        expect(notices.last.map((n) => n.factId), contains('hour_cluster'));
        for (final n in notices.last) {
          expect(substance.hasMatch(n.body), isFalse, reason: n.body);
        }
        await c.rotateRealityFact(force: true);
        await c.rotateRealityFact(force: true);
        expect(c.homeReceipt?.id, 'hour_cluster');
        final drawn = await c.drawAfterLogFact();
        expect(drawn, isNotNull);
        expect(c.afterLogReceipt, isNotNull);
        expect(c.afterLogReceipt!.afterLogText, isNotNull);
        await c.setRealityCheckPrefs(receipts: false);
        expect(c.receipts, isEmpty);
        expect(c.homeReceipt, isNull);
        final again = make();
        await again.load();
        expect(again.realityCheck.receipts, isFalse);
        final saved = jsonDecode(store.value!) as Map<String, dynamic>;
        expect(saved['stateVersion'], 20);
        expect(saved['events'], hasLength(5));
      },
    );

    test(
      'backups carry the receipt toggle; older backups import with it on',
      () {
        final service = BackupService();
        final payload = service.buildBackupPayload(
          const [],
          preferences: const {},
          realityCheck: const RealityCheckState(receipts: false),
        );
        expect(payload['version'], 15);
        final preview = service.validateBackupJson(jsonEncode(payload));
        expect(preview.realityCheck!.receipts, isFalse);
        final older = service.validateBackupJson(
          jsonEncode({
            ...payload,
            'realityCheck': {'homeCard': true, 'weights': <Object>[]},
          }),
        );
        expect(older.realityCheck!.receipts, isTrue);
      },
    );
  });
}
