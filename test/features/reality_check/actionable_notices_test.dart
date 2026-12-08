import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/cravings/domain/urge_ride.dart';
import 'package:no_lean/features/reality_check/domain/actionable_notices.dart';
import 'package:no_lean/features/reality_check/domain/reality_notifications.dart';
import 'package:no_lean/features/reality_check/domain/recovery_receipts.dart';
import 'package:no_lean/features/recovery/domain/notification_policy.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';

final logged = DateTime(2026, 12, 9, 18);
const prefs = NotificationPrefs();

RecoveryEvent event(
  RecoveryEventType type,
  DateTime at, [
  Map<String, dynamic> metadata = const {},
]) =>
    RecoveryEvent.create(type: type, timestamp: at.toUtc(), metadata: metadata);

RecoveryEvent craving(DateTime at, int intensity) =>
    event(RecoveryEventType.craving, at, {
      'intensity': intensity,
      'trigger': 'Other',
      'note': 'Synthetic note that must stay off the lock screen.',
    });

void main() {
  test(
    'strong craving opens at 15 minutes and expires after its delivery window',
    () {
      final urge = craving(logged, 9);
      final candidate = planStrongCravingNotice([urge], logged, prefs)!;
      expect(candidate.opens, logged.add(const Duration(minutes: 15)).toUtc());
      expect(candidate.body, contains('9/10'));
      expect(candidate.body, isNot(contains('Synthetic')));
      expect(planStrongCravingNotice([urge], candidate.expires, prefs), isNull);
    },
  );

  test(
    'an older strong craving yields to a newer rating or explicit response',
    () {
      final urge = craving(logged, 9);
      final later = logged.add(const Duration(minutes: 20));
      final reply = event(RecoveryEventType.cravingCheck, later, {
        'cravingId': urge.id,
        'intensity': 4,
        'outcome': 'eased',
      });
      expect(planStrongCravingNotice([urge, reply], later, prefs), isNull);
      expect(
        planStrongCravingNotice([urge, craving(later, 4)], later, prefs),
        isNull,
      );
      expect(
        planStrongCravingNotice(
          [urge, event(RecoveryEventType.sosStart, later)],
          later,
          prefs,
        ),
        isNull,
      );
      final other = event(RecoveryEventType.relapse, later, {
        'relapseType': 'benzo',
      });
      expect(planStrongCravingNotice([urge, other], later, prefs), isNotNull);
    },
  );

  test('quiet hours suppress strong craving delivery', () {
    const quiet = NotificationPrefs(
      quietHoursEnabled: true,
      quietHours: RiskWindow(startMinutes: 18 * 60 + 10, endMinutes: 22 * 60),
    );
    expect(
      planStrongCravingNotice([craving(logged, 10)], logged, quiet),
      isNull,
    );
  });

  test('same-window fact yields even after the evening answer is saved', () {
    final days = <AmbushDay>[
      (
        date: '2026-12-09',
        startMinute: 18 * 60,
        endMinute: 22 * 60,
        checkInSince: 17 * 60,
        answered: true,
        body: 'Synthetic counts.',
      ),
    ];
    final near = RealityNotice(
      id: 840,
      at: DateTime(2026, 12, 9, 19),
      factId: 'test',
      body: 'Example.',
    );
    final far = RealityNotice(
      id: 841,
      at: DateTime(2026, 12, 10, 19),
      factId: 'test',
      body: 'Example.',
    );
    expect(withoutOverlappingReceipts([near, far], days, null), [far]);
  });

  test(
    'sparse history recommends a concrete move without asserting a pattern',
    () {
      final text = checkInCoaching(
        const DangerHours(19, 2, 1, 1),
        WhatWorkedStats([]),
      );
      expect(text, contains('honest answer'));
      expect(text, contains('short walk'));
      expect(text, isNot(contains('1 of 1')));
    },
  );
}
