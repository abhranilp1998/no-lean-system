import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/reality_check/domain/recovery_receipts.dart';
import 'package:no_lean/features/recovery/domain/event_derived_state.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';

final now = DateTime(2026, 12, 8, 17);
DateTime at(int daysBack, int hour, [int minute = 0]) =>
    DateTime(now.year, now.month, now.day - daysBack, hour, minute);
RecoveryEvent event(
  RecoveryEventType type,
  DateTime time, [
  Map<String, dynamic> metadata = const {},
]) => RecoveryEvent.create(
  type: type,
  timestamp: time.toUtc(),
  metadata: metadata,
);
RecoveryEvent use(DateTime time, [String type = 'fullLean']) =>
    event(RecoveryEventType.relapse, time, {'relapseType': type});

void main() {
  test(
    'evening uses follow local occurrence time and skip an answered check-in',
    () {
      final logs = [
        use(at(1, 19, 35)),
        use(at(2, 21, 45)),
        use(at(3, 19)),
        use(at(5, 20)),
        use(at(7, 21)),
        use(at(1, 11), 'benzo'),
        use(at(2, 11), 'alcohol'),
      ];
      List<AmbushDay> plan(List<RecoveryEvent> events) => planAmbushDays(
        events: events,
        nightlyCheckIns: [],
        now: now,
        muted: (_) => false,
        configuredStartMinute: 16 * 60,
      );
      final tonight = plan(logs).firstWhere((d) => d.date == '2026-12-08');
      expect(tonight.startMinute, 18 * 60);
      expect(tonight.endMinute, 22 * 60);
      expect(tonight.body, contains('5 of 5'));
      final answer = event(RecoveryEventType.cleanCheckIn, at(0, 16, 50));
      expect(
        plan([...logs, answer]).any((d) => d.date == tonight.date),
        isFalse,
      );
      expect(computeHighRiskHours(logs).first, anyOf(19, 21));
    },
  );

  test(
    'recent logs outrank old history and fallback changes on the next date',
    () {
      final logs = [
        at(29, 19),
        at(13, 20),
        at(10, 21),
        at(5, 20),
        at(2, 21),
        for (var i = 35; i < 48; i++) at(i, 2),
      ];
      expect(DangerHours.fromUses(logs, now)!.label, '19:00–22:00');
      expect(DangerHours.fromUses(logs, at(-2, 17))!.startHour, 2);
    },
  );

  test(
    'severe-craving counts use completed windows and committed use only',
    () {
      final logs = [
        event(RecoveryEventType.craving, at(1, 19), {
          'intensity': 9,
          'trigger': 'Other',
        }),
        event(RecoveryEventType.craving, at(2, 18), {
          'intensity': 8,
          'trigger': 'Other',
        }),
        event(RecoveryEventType.craving, at(0, 16), {
          'intensity': 10,
          'trigger': 'Other',
        }),
        use(at(1, 20)),
        use(at(2, 19), 'alcohol'),
      ];
      expect(cravingOutcomes(logs, now), (count: 1, total: 2));
    },
  );

  test('two week-one gaps support a receipt through day eight', () {
    final logs = [use(at(23, 19)), use(at(15, 19)), use(at(7, 19))];
    expect(daySevenReceipt(logs, now, at(7, 19)), contains('2 of 2'));
    expect(daySevenReceipt(logs, at(-3, 19), at(7, 19)), isNull);
  });

  test('same-day pledge failures use order and count each pledge day once', () {
    final logs = [
      event(RecoveryEventType.pledge, at(1, 16)),
      event(RecoveryEventType.pledge, at(1, 18)),
      event(RecoveryEventType.pledge, at(2, 16)),
      use(at(1, 20)),
      use(at(2, 12)),
    ];
    expect(pledgeOutcomes(logs, now), (count: 1, total: 2));
  });

  test('late logs use the occurrence time while non-lean logs preserve it', () {
    final lastUse = use(at(7, 20));
    final backfill = use(at(9, 21));
    final alcohol = use(at(0, 15), 'alcohol');
    final benzo = use(at(0, 16), 'benzo');
    expect(
      computeLastDose([lastUse, alcohol, backfill, benzo]),
      lastUse.timestamp,
    );
  });
}
