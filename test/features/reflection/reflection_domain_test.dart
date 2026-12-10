import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/domain/notification_policy.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';
import 'package:no_lean/features/reflection/domain/hobbies.dart';
import 'package:no_lean/features/reflection/domain/life_insights.dart';
import 'package:no_lean/features/reflection/domain/life_models.dart';
import 'package:no_lean/features/reflection/domain/own_words.dart';
import 'package:no_lean/features/reflection/domain/promise_ledger.dart';
import 'package:no_lean/features/reflection/domain/receipts.dart';
import 'package:no_lean/features/reflection/domain/reflection_calendar.dart';
import 'package:no_lean/features/reflection/domain/reflection_models.dart';
import 'package:no_lean/features/reflection/domain/reflection_questions.dart';

import 'reflection_test_helpers.dart';

const window = RiskWindow.defaultWindow();
final now = DateTime(2026, 12, 8, 12); // Tuesday

ReflectionEntry nightly(DateTime at, Map<String, String> answers) =>
    ReflectionEntry.create(
      kind: ReflectionKind.nightly,
      at: at,
      answers: [
        for (final a in answers.entries)
          ReflectionAnswer(questionId: a.key, question: a.key, answer: a.value),
      ],
    );

void main() {
  group('models', () {
    test('content round-trips and merge unions by id', () {
      final p = ReflectionPromise.create(
        'No corner shop tonight',
        at: now,
        dueBy: now.add(const Duration(hours: 10)),
      );
      final a = ReflectionContent(
        entries: [
          nightly(now, {'the_lie': 'I said one sip is fine'}),
        ],
        promises: [p],
        friendNotes: [
          FriendNote.create('You owe me a football match', at: now),
        ],
        life: LifeState(
          moves: [MoveEntry.create(MoveKind.gym, at: now)],
          moneyGoal: const MoneyGoal(item: 'Football boots', price: 3500),
        ),
      );
      final back = ReflectionContent.fromJson(a.toJson());
      expect(back.toJson(), a.toJson());

      final kept = p.mark(
        PromiseStatus.kept,
        at: now.add(const Duration(days: 1)),
      );
      final b = ReflectionContent(promises: [kept]);
      final merged = a.merge(b);
      expect(merged.entries, hasLength(1));
      expect(
        merged.promises.single.status,
        PromiseStatus.kept,
        reason: 'a decided promise beats a pending copy',
      );
      expect(merged.friendNotes, hasLength(1));
      expect(merged.life.moneyGoal?.price, 3500);
    });

    test('garbage and missing fields fail safe', () {
      expect(ReflectionContent.fromJson(null).isEmpty, isTrue);
      expect(
        ReflectionContent.fromJson({
          'entries': 'x',
          'promises': [1, {}],
        }).isEmpty,
        isTrue,
      );
      final s = ReflectionSettings.fromJson({'reminderMinutes': 99999});
      expect(s.reminderMinutes, ReflectionSettings.defaultReminderMinutes);
      expect(s.tone, ReflectionTone.brutal, reason: 'brutal is the default');
      expect(const ReflectionSettings().reminderMinutes, 16 * 60 + 30);
    });

    test('autopsy offers are remembered once each and capped', () {
      var s = const ReflectionSettings();
      for (var i = 0; i < 50; i++) {
        s = s.markAutopsyOffered('slip$i');
      }
      expect(s.autopsyOffered, hasLength(ReflectionSettings.maxOffered));
      expect(s.autopsyOffered.last, 'slip49');
      expect(s.markAutopsyOffered('slip49').autopsyOffered.length, 40);
      expect(
        ReflectionSettings.fromJson(s.toJson()).autopsyOffered,
        s.autopsyOffered,
      );
    });

    test('questions rotate 3 per day, deterministic, brutal by default', () {
      final d1 = questionsFor(DateTime(2026, 12, 8));
      final d2 = questionsFor(DateTime(2026, 12, 9));
      expect(d1, hasLength(3));
      expect(
        questionsFor(DateTime(2026, 12, 8, 23)).map((q) => q.id),
        d1.map((q) => q.id),
      );
      expect(d1.map((q) => q.id).toSet(), isNot(d2.map((q) => q.id).toSet()));
      final allText = [
        for (final q in [...d1, ...autopsyQuestions, promiseQuestion]) ...[
          q.text(ReflectionTone.brutal),
          q.text(ReflectionTone.firm),
        ],
      ].join(' ').toLowerCase();
      expect(allText.contains('112'), isFalse);
      expect(allText.contains('helpline'), isFalse);
      expect(allText.contains('emergency'), isFalse);
    });
  });

  group('promise ledger', () {
    test('due by the end of tonight\'s window + 2h', () {
      expect(
        promiseDueBy(DateTime(2026, 12, 8, 16), window),
        DateTime(2026, 12, 8, 23),
      );
      expect(
        promiseDueBy(DateTime(2026, 12, 8, 23, 30), window),
        DateTime(2026, 12, 9, 23),
      );
    });

    test('a slip inside the promise period breaks it; tally counts dodges', () {
      final made = DateTime(2026, 12, 5, 16);
      final p1 = ReflectionPromise.create(
        'Gym instead',
        at: made,
        dueBy: DateTime(2026, 12, 5, 23),
      );
      final p2 = ReflectionPromise.create(
        'Walk home the long way',
        at: DateTime(2026, 12, 6, 16),
        dueBy: DateTime(2026, 12, 6, 23),
      );
      final p3 = ReflectionPromise.create(
        'Call him back',
        at: DateTime(2026, 12, 7, 16),
        dueBy: DateTime(2026, 12, 7, 23),
      ).mark(PromiseStatus.kept, at: DateTime(2026, 12, 8, 9));
      final pending = ReflectionPromise.create(
        'Tonight: football',
        at: now,
        dueBy: DateTime(2026, 12, 8, 23),
      );
      final s = slip(DateTime(2026, 12, 5, 19));
      final after = applySlipEvidence([p1, p2, p3, pending], [s], now);
      expect(after[0].status, PromiseStatus.broken);
      expect(after[0].evidence, 'slipLog:${s.id}');
      expect(after[1].status, PromiseStatus.pending, reason: 'no evidence');
      final t = tallyPromises(after, now);
      expect(t.kept, 1);
      expect(t.broken, 1);
      expect(t.unanswered, 1, reason: 'p2 was never checked');
      expect(t.pending, 1);
      expect(promisesToCheck(after, now).map((p) => p.id), [p2.id]);
    });

    test('latest unexamined slip skips slips with an autopsy', () {
      final a = slip(DateTime(2026, 12, 6, 19));
      final b = slip(DateTime(2026, 12, 7, 19));
      final done = ReflectionContent(
        entries: [
          ReflectionEntry.create(
            kind: ReflectionKind.autopsy,
            at: now,
            answers: const [],
            relapseEventId: b.id,
          ),
        ],
      );
      expect(
        latestUnexaminedSlip([a, b], const ReflectionContent(), now: now)?.id,
        b.id,
      );
      expect(latestUnexaminedSlip([a, b], done, now: now)?.id, a.id);
      final old = slip(DateTime(2026, 11, 20));
      expect(
        latestUnexaminedSlip([old], const ReflectionContent(), now: now),
        isNull,
      );
      final offered = const ReflectionSettings().markAutopsyOffered(a.id);
      expect(
        autopsyToOfferAfterUnlock([a, b], done, offered, now: now),
        isNull,
        reason: 'once per slip',
      );
    });
  });

  group('own words and privacy wording', () {
    final content = ReflectionContent(
      entries: [
        nightly(DateTime(2026, 12, 3, 16), {
          'the_lie': 'I told myself one bottle is a reward',
        }),
      ],
    );

    test('the sharpest line is quoted and dated', () {
      final w = sharpestLine(content)!;
      expect(w.quoted, contains('I told myself one bottle is a reward'));
      expect(w.quoted, contains('3 Dec'));
    });

    test(
      'hidden when private wording, widget privacy or the toggle is off',
      () {
        const s = ReflectionSettings();
        expect(riskAlertOwnWords(content, s, hideSensitive: false), isNotNull);
        expect(riskAlertOwnWords(content, s, hideSensitive: true), isNull);
        expect(
          riskAlertOwnWords(
            content,
            s.copyWith(ownWordsPush: false),
            hideSensitive: false,
          ),
          isNull,
        );
        expect(widgetOwnWords(content, s, widgetPrivacy: false), isNotEmpty);
        expect(widgetOwnWords(content, s, widgetPrivacy: true), isEmpty);
      },
    );

    test('the nightly reminder is neutral with private wording', () {
      final open = reflectionReminderText(
        content: content,
        settings: const ReflectionSettings(),
        prefs: const NotificationPrefs(),
        windowLabel: '17:00',
      );
      expect(open.body, contains('reward'));
      final hidden = reflectionReminderText(
        content: content,
        settings: const ReflectionSettings(),
        prefs: const NotificationPrefs(hideSensitive: true),
        windowLabel: '17:00',
      );
      expect(hidden.title, neutralNotificationText.title);
      expect(hidden.body, neutralNotificationText.body);
      expect('${hidden.title} ${hidden.body}', isNot(contains('reward')));
    });

    test('custom alerts: ids 900+, neutral text with private wording', () {
      final a = CustomAlert.create(
        title: 'Gym bag',
        message: 'Lean is not a reward. Pack the bag.',
        minutes: 17 * 60,
        days: {1, 3, 5},
      );
      final b = CustomAlert.create(
        title: 'Payday',
        message: '',
        minutes: 600,
        days: {7},
      );
      final slots = customAlertSlots([a, b], const NotificationPrefs());
      expect(slots.map((s) => s.id), [1100, 1102, 1104, 1113]);
      expect(slots.first.body, contains('Pack the bag'));
      final hidden = customAlertSlots([
        a,
        b,
      ], const NotificationPrefs(hideSensitive: true));
      for (final s in hidden) {
        expect(s.title, neutralNotificationText.title);
        expect(s.body, neutralNotificationText.body);
      }
      expect(
        () =>
            CustomAlert.create(title: ' ', message: '', minutes: 0, days: {1}),
        throwsFormatException,
      );
      expect(
        () => CustomAlert.create(title: 'x', message: '', minutes: 0, days: {}),
        throwsFormatException,
      );
    });
  });

  group('custom alert notification IDs', () {
    test('never reuse the app lock IDs or any other range', () {
      final alerts = [
        for (var i = 0; i < 12; i++)
          CustomAlert.create(
            title: 'Alert $i',
            message: '',
            minutes: 600,
            days: {1, 2, 3, 4, 5, 6, 7},
          ),
      ];
      final ids = customAlertSlots(
        alerts,
        const NotificationPrefs(),
      ).map((s) => s.id).toList();
      expect(ids.length, 84);
      expect(ids.toSet().length, 84);
      expect(ids.first, customAlertFirstId);
      expect(ids.last, customAlertLastId);
      for (final id in ids) {
        expect(appLockNotificationIds.contains(id), isFalse);
        expect(id >= planReminderFirstId && id <= planReminderLastId, isFalse);
        expect(
          id >= legacyCustomAlertFirstId && id <= legacyCustomAlertLastId,
          isFalse,
        );
      }
    });

    test('upgrade cleanup leaves the app lock alone unless it is ours', () {
      final none = legacyCustomAlertIdsToCancel(const []);
      expect(none, isNot(contains(900)));
      expect(none, isNot(contains(901)));
      expect(none, isNot(contains(902)));
      expect(none.first, 903);
      expect(none.last, 983);
      expect(none.length, 81);
      final withOld = legacyCustomAlertIdsToCancel(const [900, 902, 1100]);
      expect(withOld, containsAll([900, 902, 903, 983]));
      expect(withOld, isNot(contains(901)));
      expect(withOld, isNot(contains(1100)));
    });
  });

  group('receipts / trend', () {
    List<RecoveryEvent> base() => [
      start(DateTime(2026, 10, 1)),
      for (var d = 0; d < 60; d++)
        pledge(DateTime(2026, 10, 9).add(Duration(days: d, hours: 18))),
    ];

    Receipts run(List<RecoveryEvent> events, {DateTime? lastDose}) =>
        computeReceipts(
          ReceiptInputs(
            events: events,
            window: window,
            now: now,
            lastDose: lastDose ?? DateTime(2026, 10, 1),
            longestStreakDays: 10,
            dailySpend: 400,
          ),
        );

    test(
      'more slips than the fortnight before: NOT IMPROVING, with numbers',
      () {
        final r = run([
          ...base(),
          slip(DateTime(2026, 11, 15, 19)),
          slip(DateTime(2026, 11, 30, 19)),
          slip(DateTime(2026, 12, 2, 19)),
          slip(DateTime(2026, 12, 5, 20)),
        ], lastDose: DateTime(2026, 12, 5, 20));
        expect(r.verdict, Verdict.notImproving);
        expect(r.headline, 'YOU ARE NOT IMPROVING');
        expect(r.slipsLast14, 3);
        expect(r.slipsPrior14, 1);
        expect(r.verdictLines.first, contains('3 slips in the last 14 days'));
      },
    );

    test('fewer slips with steady logging: IMPROVING and specific credit', () {
      final r = run([
        ...base(),
        slip(DateTime(2026, 11, 12, 19)),
        slip(DateTime(2026, 11, 14, 19)),
        slip(DateTime(2026, 11, 20, 19)),
      ], lastDose: DateTime(2026, 11, 20, 19));
      expect(r.verdict, Verdict.improving);
      expect(r.sections.any((s) => s.credit), isTrue);
    });

    test('a week of data is called thin, not judged', () {
      final r = computeReceipts(
        ReceiptInputs(
          events: [
            start(DateTime(2026, 12, 5)),
            pledge(DateTime(2026, 12, 6, 18)),
          ],
          window: window,
          now: now,
          lastDose: DateTime(2026, 12, 5),
          longestStreakDays: 3,
        ),
      );
      expect(r.verdict, Verdict.thinData);
      expect(r.verdictLines.single.toLowerCase(), contains('thin data'));
    });

    test('no invented numbers: no logged cost means an estimate label', () {
      final r = run([
        ...base(),
        slip(DateTime(2026, 12, 2, 19), cost: 650),
        slip(DateTime(2026, 12, 5, 19)),
      ]);
      final money = r.sections.firstWhere((s) => s.id == 'money');
      expect(money.lines.join(' '), contains('650'));
      expect(money.lines.join(' ').toLowerCase(), contains('estimate'));
    });
  });

  group('fix your life', () {
    test('hobby picker: hard budget and evening filters, deterministic', () {
      const q = HobbyQuiz(
        social: true,
        active: true,
        outdoor: true,
        budget: HobbyBudget.free,
      );
      final picks = suggestHobbies(q);
      expect(picks, hasLength(3));
      expect(picks.every((h) => h.budget == HobbyBudget.free), isTrue);
      expect(picks.every((h) => h.evening), isTrue);
      expect(suggestHobbies(q).map((h) => h.id), picks.map((h) => h.id));
      expect(picks.every((h) => h.steps.length == 7), isTrue);
      final calm = suggestHobbies(
        const HobbyQuiz(social: false, active: false),
      );
      expect(calm.first.active, isFalse);
    });

    test('hobby challenge: 7 days, marking days', () {
      var c = HobbyChallenge.start('football', at: DateTime(2026, 12, 1, 18));
      c = c.markDay(0, true).markDay(1, true);
      expect(c.daysDone.length, 2);
      expect(c.isActive(DateTime(2026, 12, 7, 12)), isTrue);
      expect(c.isActive(DateTime(2026, 12, 9, 12)), isFalse);
    });

    test('suggestions: small blocks on workdays, bigger off days', () {
      const work = WorkSchedule(
        enabled: true,
        workdays: {1, 2, 3, 4, 5, 6},
        startMinutes: 10 * 60,
        endMinutes: 19 * 60,
      );
      final workday = suggestBlocks(
        window: window,
        work: work,
        day: DateTime(2026, 12, 8),
      );
      final offDay = suggestBlocks(
        window: window,
        work: work,
        day: DateTime(2026, 12, 13),
      ); // Sunday
      expect(workday, isNotEmpty);
      expect(offDay, isNotEmpty);
      int total(List<BlockSuggestion> l) => l.fold(0, (s, b) => s + b.minutes);
      expect(total(workday), lessThan(total(offDay)));
      expect(
        workday.any((s) => s.minutes <= 10),
        isTrue,
        reason: 'workdays get tiny blocks',
      );
      // Lunch and commute walks live inside the work day on purpose; every
      // evening block must be outside the shift.
      for (final s in workday.where((s) => s.startMinutes >= 19 * 60)) {
        final from = DateTime(
          2026,
          12,
          8,
          s.startMinutes ~/ 60,
          s.startMinutes % 60,
        );
        expect(
          work.busy(from, from.add(Duration(minutes: s.minutes))),
          isFalse,
          reason: '${s.activity} must fit around work',
        );
      }
    });

    test('a block that clashes with work is never owed or counted broken', () {
      const work = WorkSchedule(
        enabled: true,
        workdays: {1, 2, 3, 4, 5, 6},
        startMinutes: 10 * 60,
        endMinutes: 19 * 60,
      );
      final jog = PlanBlock.create(
        'Jog',
        startMinutes: 17 * 60 + 30,
        durationMinutes: 45,
        at: DateTime(2026, 12, 1),
      );
      final life = LifeState(plan: [jog], work: work);
      final placed = placePlan(life, DateTime(2026, 12, 7)); // Monday
      expect(placed.single.fits, isFalse);
      final owed = blocksToCheck(life, now);
      expect(
        owed.every((p) => p.start.weekday == DateTime.sunday),
        isTrue,
        reason: 'only the off day (Sunday) is owed',
      );
      final override = life.copyWith(
        work: work.overrideDay(DateTime(2026, 12, 7), false),
      );
      expect(
        placePlan(override, DateTime(2026, 12, 7)).single.fits,
        isTrue,
        reason: 'marking today an off day frees the evening',
      );
    });

    test('night shift: busy across midnight; payday clamps to month end', () {
      const night = WorkSchedule(
        enabled: true,
        workdays: {1, 2, 3, 4, 5},
        startMinutes: 22 * 60,
        endMinutes: 6 * 60,
        paydayOfMonth: 31,
      );
      expect(night.nightShift, isTrue);
      expect(
        night.busy(DateTime(2026, 12, 9, 2), DateTime(2026, 12, 9, 3)),
        isTrue,
      );
      expect(night.isPayday(DateTime(2026, 11, 30)), isTrue);
      expect(night.isPayday(DateTime(2026, 12, 30)), isFalse);
      expect(WorkSchedule.fromJson(night.toJson()).toJson(), night.toJson());
    });

    test('moves vs cravings says so when data is thin', () {
      final content = ReflectionContent(
        life: LifeState(moves: [MoveEntry.create(MoveKind.walk, at: now)]),
      );
      final sections = lifeReceiptSections(
        content: content,
        events: [craving(DateTime(2026, 12, 7, 18))],
        window: window,
        now: now,
        moneyKept: 0,
        tone: ReflectionTone.brutal,
      );
      final moves = sections.where((s) => s.id == 'moves');
      expect(moves.single.lines.join(' ').toLowerCase(), contains('thin'));
    });

    test('moves vs cravings compares real counts', () {
      final moveDays = [1, 2, 3, 4];
      final content = ReflectionContent(
        life: LifeState(
          moves: [
            for (final d in moveDays)
              MoveEntry.create(MoveKind.jog, at: DateTime(2026, 12, d, 7)),
          ],
        ),
      );
      final events = [
        start(DateTime(2026, 11, 20)),
        craving(DateTime(2026, 12, 1, 18)),
        for (final d in [5, 6, 7]) ...[
          craving(DateTime(2026, 12, d, 18)),
          craving(DateTime(2026, 12, d, 19)),
        ],
      ];
      final s = lifeReceiptSections(
        content: content,
        events: events,
        window: window,
        now: now,
        moneyKept: 0,
        tone: ReflectionTone.brutal,
      ).firstWhere((s) => s.id == 'moves');
      expect(s.lines.join(' '), contains('0.3'));
    });

    test('weekly goals: max 3 per week, keyed by Monday', () {
      expect(weekStartKey(DateTime(2026, 12, 10)), '2026-12-07');
      expect(LifeGoal.perWeek, 3);
    });
  });

  group('milestones', () {
    test('custom milestone progress from real data; benzo-only does not '
        'reset the lean timer', () {
      final m = CustomMilestone.create(
        'First payday clean',
        metric: MilestoneMetric.leanCleanDays,
        target: 7,
        at: DateTime(2026, 12, 1),
      );
      final events = [
        start(DateTime(2026, 12, 1)),
        slip(DateTime(2026, 12, 4), type: RelapseType.benzo),
      ];
      expect(resetsLeanCleanTimerSafe(events.last), isFalse);
      expect(
        milestoneProgress(
          m,
          content: const ReflectionContent(),
          events: events,
          lastDose: DateTime(2026, 12, 1),
          now: now,
        ),
        7,
      );
      final gym = CustomMilestone.create(
        '10 gym sessions',
        metric: MilestoneMetric.gymSessions,
        target: 10,
        at: DateTime(2026, 12, 1),
      );
      final content = ReflectionContent(
        life: LifeState(
          moves: [
            MoveEntry.create(MoveKind.gym, at: DateTime(2026, 12, 2)),
            MoveEntry.create(MoveKind.walk, at: DateTime(2026, 12, 3)),
            MoveEntry.create(MoveKind.gym, at: DateTime(2026, 11, 2)),
          ],
        ),
      );
      expect(
        milestoneProgress(
          gym,
          content: content,
          events: events,
          lastDose: DateTime(2026, 12, 1),
          now: now,
        ),
        1,
        reason: 'only gym moves since it was set',
      );
      final synced = syncMilestones(
        ReflectionContent(life: LifeState(milestones: [m])),
        events: events,
        lastDose: DateTime(2026, 12, 1),
        now: now,
      );
      expect(synced.hit.single.title, 'First payday clean');
      expect(synced.all.single.achievedAt, isNotNull);
    });
  });

  group('calendar', () {
    test('clean, slip, benzo-only, silent and future days', () {
      final events = [
        start(DateTime(2026, 12, 1, 9)),
        checkIn(DateTime(2026, 12, 1, 18)),
        slip(DateTime(2026, 12, 2, 19)),
        slip(DateTime(2026, 12, 3, 19), type: RelapseType.benzo),
        // 4 Dec: nothing at all in the evening -> silent
        checkIn(DateTime(2026, 12, 5, 18)),
        craving(DateTime(2026, 12, 6, 18)),
        checkIn(DateTime(2026, 12, 7, 19)),
      ];
      final month = buildMonth(
        year: 2026,
        month: 12,
        events: events,
        content: ReflectionContent(
          life: LifeState(
            moves: [
              MoveEntry.create(MoveKind.gym, at: DateTime(2026, 12, 5, 7)),
            ],
          ),
        ),
        window: window,
        now: now,
      );
      DayStatus st(int d) => month[d - 1].status;
      expect(month, hasLength(31));
      expect(st(1), DayStatus.clean);
      expect(st(2), DayStatus.slip);
      expect(st(3), DayStatus.benzoOnly);
      expect(st(4), DayStatus.silent);
      expect(st(5), DayStatus.clean);
      expect(month[5].cravings, 1);
      expect(month[4].moves, [MoveKind.gym]);
      expect(st(9), DayStatus.future);
    });
  });
}

bool resetsLeanCleanTimerSafe(RecoveryEvent e) =>
    e.type == RecoveryEventType.relapse &&
    e.metadata['relapseType'] != RelapseType.benzo.name;
