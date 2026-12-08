import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/domain/notification_policy.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/taper/domain/taper_plan.dart';
import 'package:no_lean/features/taper/domain/taper_reminder.dart';

RecoveryEvent use(
  String id,
  DateTime at,
  double ml, {
  String type = 'fullLean',
}) => RecoveryEvent.fromJson({
  'id': id,
  'type': 'relapse',
  'timestamp': at.toIso8601String(),
  'metadata': {'relapseType': type, 'amount': ml, 'unit': 'ml', 'amountMl': ml},
});

TaperCheckIn check(
  String day, {
  double taken = 90,
  double target = 90,
  int symptoms = 1,
}) => TaperCheckIn(
  day: day,
  takenMl: taken,
  targetMl: target,
  symptoms: symptoms,
  sleep: 1,
  mood: 1,
  recordedAt: DateTime.parse('${day}T21:00:00'),
);

void main() {
  final t0 = DateTime(2026, 12, 1, 9);

  group('rounding', () {
    test('5 ml steps at 20 ml and above, 2.5 ml below, never zero', () {
      expect(roundToMeasure(93), 95);
      expect(roundToMeasure(91), 90);
      expect(roundToMeasure(21.9), 20);
      expect(roundToMeasure(18), 17.5);
      expect(roundToMeasure(11.2), 10);
      expect(roundToMeasure(1), 2.5);
      expect(roundToMeasure(0), 0);
      expect(roundToMeasure(double.nan), 0);
    });
  });

  group('schedule', () {
    test('100 ml: 10% of the start until 30%, then smaller cuts', () {
      final steps = buildTaperSteps(100, TaperPace.standard);
      expect(steps.take(10).map((s) => s.targetMl), [
        100,
        90,
        80,
        70,
        60,
        50,
        40,
        30,
        25,
        20,
      ]);
      expect(steps.last.targetMl, 2.5);
      expect(steps.last.everyOtherDay, isTrue);
    });

    for (final start in [5.0, 12.0, 37.0, 100.0, 333.0, 2000.0]) {
      for (final pace in TaperPace.values) {
        test('$start ml ${pace.name}: always down, measurable, never fast', () {
          final steps = buildTaperSteps(start, pace);
          expect(steps.first.targetMl, roundToMeasure(start));
          for (var i = 0; i < steps.length; i++) {
            final s = steps[i];
            expect(s.targetMl % 2.5, 0, reason: 'measurable');
            expect(s.days, greaterThanOrEqualTo(pace.stepDays));
            if (s.targetMl < 20) expect(s.days, greaterThanOrEqualTo(14));
            if (i == 0 || s.everyOtherDay) continue;
            final prev = steps[i - 1].targetMl;
            expect(s.targetMl, lessThan(prev), reason: 'never goes up');
            final cut = prev - s.targetMl;
            // Never more than 10% of the start, except the smallest
            // measurable cut at low doses.
            expect(
              cut <= steps.first.targetMl * .10 + 2.5 ||
                  cut <= taperMeasure(prev),
              isTrue,
              reason: 'cut $cut from $prev',
            );
          }
          expect(steps.last.everyOtherDay, isTrue);
          expect(steps.where((s) => s.everyOtherDay), hasLength(1));
        });
      }
    }

    test('no pace is faster than one step a week', () {
      expect(
        TaperPace.values.map((p) => p.stepDays).reduce((a, b) => a < b ? a : b),
        7,
      );
      expect(
        TaperPace.gentle.stepDays,
        greaterThan(TaperPace.standard.stepDays),
      );
    });

    test('bad input gives no steps; start rejects silly doses', () {
      expect(buildTaperSteps(0, TaperPace.gentle), isEmpty);
      expect(buildTaperSteps(double.infinity, TaperPace.gentle), isEmpty);
      expect(
        () => TaperPlan.start(
          id: 'x',
          startMl: 2,
          pace: TaperPace.gentle,
          now: t0,
        ),
        throwsArgumentError,
      );
      expect(
        () => TaperPlan.start(
          id: 'x',
          startMl: 5000,
          pace: TaperPace.gentle,
          now: t0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('plan', () {
    TaperPlan plan([TaperPace pace = TaperPace.standard]) =>
        TaperPlan.start(id: 'p1', startMl: 100, pace: pace, now: t0);

    test('days left and step readiness', () {
      final p = plan();
      expect(p.targetMl, 100);
      expect(p.daysLeftOnStep(t0), 7);
      expect(p.readyForNextStep(t0.add(const Duration(days: 6))), isFalse);
      expect(p.readyForNextStep(t0.add(const Duration(days: 7))), isTrue);
      final total = p.steps.fold<int>(0, (a, s) => a + s.days);
      expect(p.daysLeft(t0), total);
    });

    test('never moves down early, never skips a step', () {
      final p = plan();
      expect(
        () => p.stepDown(t0.add(const Duration(days: 3))),
        throwsStateError,
      );
      final next = p.stepDown(t0.add(const Duration(days: 7)));
      expect(next.stepIndex, 1);
      expect(next.targetMl, 90);
      expect(next.holdDays, 0);
    });

    test('hold adds 7 days to the step and is always allowed', () {
      final held = plan().hold(t0).hold(t0);
      expect(held.holdDays, 14);
      expect(held.holds, 2);
      expect(held.daysLeftOnStep(t0), 21);
      expect(held.readyForNextStep(t0.add(const Duration(days: 7))), isFalse);
      expect(held.targetMl, 100, reason: 'hold never changes the dose');
    });

    test('last step finishes the plan', () {
      var p = plan();
      var at = t0;
      for (var i = 0; i < p.steps.length; i++) {
        at = at.add(Duration(days: p.currentStepTotalDays));
        p = p.stepDown(at);
      }
      expect(p.isFinished, isTrue);
      expect(p.isActive, isFalse);
      expect(p.targetMl, 0);
      expect(p.progress, 1);
    });

    test('strong symptoms suggest hold; mild ones do not', () {
      var p = plan().recordCheckIn(check('2026-12-01', symptoms: 1));
      expect(p.suggestHold, isFalse);
      p = p.recordCheckIn(check('2026-12-02', symptoms: 3));
      expect(p.suggestHold, isTrue);
      p = p.recordCheckIn(check('2026-12-03', symptoms: 1));
      expect(p.suggestHold, isFalse);
      p = p.recordCheckIn(check('2026-12-04', symptoms: 4));
      expect(p.suggestHold, isTrue);
    });

    test('over target never raises the plan by itself', () {
      var p = plan();
      for (var d = 1; d <= 4; d++) {
        p = p.recordCheckIn(check('2026-12-0$d', taken: 150, target: 100));
      }
      expect(p.targetMl, 100);
      expect(p.suggestReplan, isTrue);
      expect(p.recentRealMl, 150);
    });

    test('same-day check-in replaces the earlier one', () {
      final p = plan()
          .recordCheckIn(check('2026-12-01', taken: 120))
          .recordCheckIn(check('2026-12-01', taken: 95));
      expect(p.checkIns, hasLength(1));
      expect(p.checkIns.single.takenMl, 95);
    });

    test('re-plan starts from the real dose, capped at the first start', () {
      final down = plan().stepDown(t0.add(const Duration(days: 7)));
      final again = down.replan(73, t0.add(const Duration(days: 8)));
      expect(again.targetMl, 75);
      expect(again.stepIndex, 0);
      expect(again.replans.single.fromTargetMl, 90);
      expect(again.originalStartMl, 100);
      final high = down.replan(400, t0.add(const Duration(days: 8)));
      expect(high.targetMl, 100, reason: 'never above the original start');
      expect(() => down.replan(0, t0), throwsArgumentError);
    });

    test('changing pace keeps targets and the current step', () {
      final p = plan(
        TaperPace.standard,
      ).stepDown(t0.add(const Duration(days: 7)));
      final slower = p.changePace(
        TaperPace.slow,
        t0.add(const Duration(days: 8)),
      );
      expect(slower.targetMl, p.targetMl);
      expect(slower.stepIndex, 1);
      expect(slower.currentStep.days, 28);
    });

    test('JSON round-trip and junk tolerance', () {
      final p = plan()
          .hold(t0)
          .recordCheckIn(check('2026-12-01', symptoms: 2))
          .replan(80, t0);
      final back = TaperPlan.fromJson(p.toJson())!;
      expect(back.toJson(), p.toJson());
      expect(TaperPlan.fromJson({'id': 1}), isNull);
      expect(TaperState.fromJson('nope').isEmpty, isTrue);
      expect(
        TaperState.fromJson({
          'plans': [1, null, {}],
        }).isEmpty,
        isTrue,
      );
    });

    test('one active plan; merge unions check-ins, newer schedule wins', () {
      final a = plan();
      final state = const TaperState().withPlan(a);
      final b = TaperPlan.start(
        id: 'p2',
        startMl: 60,
        pace: TaperPace.gentle,
        now: t0.add(const Duration(days: 1)),
      );
      final two = state.withPlan(b);
      expect(two.plans, hasLength(2));
      expect(two.active!.id, 'p2');
      expect(two.plans.first.stoppedAt, isNotNull);

      final mine = const TaperState().withPlan(
        a.recordCheckIn(check('2026-12-01')),
      );
      final theirs = const TaperState().withPlan(
        a
            .recordCheckIn(check('2026-12-02'))
            .hold(t0.add(const Duration(days: 2))),
      );
      final merged = mine.mergeImported(theirs);
      expect(merged.plans, hasLength(1));
      expect(merged.active!.checkIns.map((c) => c.day), [
        '2026-12-01',
        '2026-12-02',
      ]);
      expect(merged.active!.holds, 1);
    });
  });

  group('starting dose from logs', () {
    test('averages lean days, ignores benzo, alcohol and old logs', () {
      final now = DateTime(2026, 12, 8, 20);
      final events = [
        use('a', DateTime(2026, 12, 7, 22), 60),
        use('b', DateTime(2026, 12, 7, 23), 40),
        use('c', DateTime(2026, 12, 5, 21), 80, type: 'partial'),
        use('d', DateTime(2026, 12, 6, 21), 500, type: 'benzo'),
        use('e', DateTime(2026, 12, 6, 21), 300, type: 'alcohol'),
        use('f', DateTime(2026, 10, 1, 21), 900),
      ];
      final s = suggestedTaperStart(events, now)!;
      expect(s.days, 2);
      expect(s.ml, 90);
      expect(loggedLeanMlOn(events, DateTime(2026, 12, 7)), 100);
      expect(loggedLeanMlOn(events, DateTime(2026, 12, 6)), 0);
    });

    test('falls back to 30 days, then null', () {
      final now = DateTime(2026, 12, 8, 20);
      expect(
        suggestedTaperStart([use('a', DateTime(2026, 11, 20), 120)], now)!.ml,
        120,
      );
      expect(suggestedTaperStart([], now), isNull);
    });
  });

  test('reminder follows private wording', () {
    final p = TaperPlan.start(
      id: 'p',
      startMl: 100,
      pace: TaperPace.gentle,
      now: t0,
    );
    final open = taperReminderText(p, const NotificationPrefs(), t0);
    expect(open.body, contains('100 ml'));
    final hidden = taperReminderText(
      p,
      const NotificationPrefs(hideSensitive: true),
      t0,
    );
    expect(hidden.title, neutralNotificationText.title);
    expect(hidden.body, neutralNotificationText.body);
    expect(
      '${hidden.title} ${hidden.body}'.toLowerCase(),
      isNot(contains('taper')),
    );
  });
}
