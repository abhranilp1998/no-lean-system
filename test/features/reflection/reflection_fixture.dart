import 'dart:convert';

import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';
import 'package:no_lean/features/reflection/domain/life_insights.dart';
import 'package:no_lean/features/reflection/domain/life_models.dart';
import 'package:no_lean/features/reflection/domain/reflection_models.dart';
import 'package:no_lean/features/reflection/services/reflection_vault.dart';

import '../../support/recovery_fakes.dart';
import 'reflection_test_helpers.dart';

/// Tuesday 8 Dec 2026, 15:00 — before tonight's 17:00–21:00 window.
final fixtureNow = DateTime(2026, 12, 8, 15);

/// A realistic "not improving" month: real slips, silent evenings, a zone
/// visit with no answer, broken and kept promises, a plan around work.
String demoState() {
  DateTime d(int month, int day, [int h = 9, int m = 0]) =>
      DateTime(2026, month, day, h, m);
  final slips = [
    slip(d(11, 12, 19), cost: 600, tags: ['After Work']),
    slip(d(11, 20, 22), type: RelapseType.benzo),
    slip(d(11, 28, 19, 30), tags: ['Payday']),
    slip(
      d(12, 1, 20),
      type: RelapseType.leanPlusAlcohol,
      cost: 900,
      tags: ['Friends', 'After Work'],
    ),
    slip(d(12, 3, 19, 15), cost: 650, tags: ['After Work']),
    slip(d(12, 6, 21), tags: ['Alone']),
  ];
  final events = <RecoveryEvent>[
    start(d(10, 20)),
    for (var i = 0; i < 49; i++) pledge(d(10, 21).add(Duration(days: i))),
    for (final day in [10, 11, 13, 14, 15, 16, 17, 18, 19, 21, 22, 24, 25, 26])
      checkIn(d(11, day, 18, 30)),
    checkIn(d(12, 1, 18, 10)),
    checkIn(d(12, 3, 18, 5)),
    for (final day in [12, 19, 27, 30]) craving(d(11, day, 18, 40)),
    craving(d(12, 1, 18, 50), intensity: 8),
    craving(d(12, 3, 18, 20), intensity: 9),
    craving(d(12, 6, 19, 40), intensity: 9),
    ev(RecoveryEventType.zoneEntry, d(12, 5, 20, 10), {
      'zoneId': 'z1',
      'zoneName': 'Rashbehari corner',
      'source': 'geofence',
    }),
    ...slips,
  ];
  final lie = ReflectionEntry.create(
    kind: ReflectionKind.nightly,
    at: d(12, 3, 16, 40),
    sleepHours: 5,
    meals: 1,
    answers: const [
      ReflectionAnswer(
        questionId: 'the_lie',
        question: 'What lie did you tell yourself today?',
        answer: 'One bottle after work is my reward. It is not.',
      ),
      ReflectionAnswer(
        questionId: 'lose_tomorrow',
        question: 'What do you lose tomorrow if you use tonight?',
        answer: 'The morning shift and Rohan trusting me.',
      ),
    ],
  );
  final autopsy = ReflectionEntry.create(
    kind: ReflectionKind.autopsy,
    at: d(12, 4, 10),
    relapseEventId: slips[4].id,
    answers: const [
      ReflectionAnswer(
        questionId: 'what_happened',
        question: 'What happened?',
        answer: 'Left work at 7, walked past the shop, bought it.',
      ),
    ],
  );
  final broken = ReflectionPromise.create(
    'Straight home after work, no shop',
    at: d(12, 1, 16),
    dueBy: d(12, 1, 23),
  ).mark(PromiseStatus.broken, at: d(12, 2, 9));
  final kept = ReflectionPromise.create(
    'Gym at 7, phone in the locker',
    at: d(12, 2, 16),
    dueBy: d(12, 2, 23),
  ).mark(PromiseStatus.kept, at: d(12, 3, 9));
  final tonight = ReflectionPromise.create(
    'Football at 7, then home',
    at: d(12, 8, 10),
    dueBy: d(12, 8, 23),
  );
  final jog = PlanBlock(
    id: 'b-jog',
    activity: '10-min walk right after work',
    startMinutes: 19 * 60 + 30,
    durationMinutes: 10,
    createdAt: d(11, 30),
  );
  final gym = PlanBlock(
    id: 'b-gym',
    activity: 'Gym (Anytime, Gariahat)',
    startMinutes: 20 * 60,
    durationMinutes: 60,
    createdAt: d(11, 30),
  );
  final clash = PlanBlock(
    id: 'b-jog-early',
    activity: 'Jog at Lake',
    startMinutes: 17 * 60 + 15,
    durationMinutes: 45,
    createdAt: d(11, 30),
  );
  final week = weekStartKey(fixtureNow);
  final content = ReflectionContent(
    entries: [lie, autopsy],
    promises: [broken, kept, tonight],
    friendNotes: [
      FriendNote.create(
        'Bhai. Sunday football at the Maidan, 7 am. You said yes. I am holding you to it.',
        author: 'Abhranil',
        at: d(11, 30),
      ),
    ],
    life: LifeState(
      plan: [jog, gym, clash],
      checks: [
        PlanCheck(
          day: '2026-12-02',
          blockId: 'b-gym',
          activity: gym.activity,
          done: true,
          at: d(12, 3),
        ),
        PlanCheck(
          day: '2026-12-03',
          blockId: 'b-gym',
          activity: gym.activity,
          done: false,
          at: d(12, 4),
        ),
        PlanCheck(
          day: '2026-12-05',
          blockId: 'b-jog',
          activity: jog.activity,
          done: false,
          at: d(12, 6),
        ),
        PlanCheck(
          day: '2026-12-06',
          blockId: 'b-jog-early',
          activity: clash.activity,
          done: true,
          at: d(12, 7),
        ),
      ],
      moves: [
        MoveEntry.create(MoveKind.walk, at: d(12, 2, 20)),
        MoveEntry.create(MoveKind.gym, at: d(12, 2, 20, 30)),
        MoveEntry.create(MoveKind.sport, at: d(12, 6, 7)),
        MoveEntry.create(MoveKind.walk, at: d(12, 7, 13)),
      ],
      challenges: [
        HobbyChallenge.start(
          'football',
          at: d(12, 6, 7),
        ).markDay(0, true).markDay(1, true),
      ],
      goals: [
        LifeGoal.create('3 gym sessions', weekStart: week),
        LifeGoal.create('No shop on the way home', weekStart: week),
        LifeGoal.create(
          'Sleep before 1 am',
          weekStart: week,
        ).mark(GoalStatus.kept),
      ],
      moneyGoal: const MoneyGoal(item: 'Nivia football boots', price: 3500),
      work: const WorkSchedule(
        enabled: true,
        workdays: {1, 2, 3, 4, 5, 6},
        startMinutes: 10 * 60,
        endMinutes: 19 * 60,
        commuteMinutes: 30,
        paydayOfMonth: 1,
      ),
      alerts: [
        CustomAlert.create(
          title: 'Pack the gym bag',
          message: 'You promised Rohan. Bag by the door before 6.',
          minutes: 17 * 60 + 30,
          days: {1, 2, 3, 4, 5, 6},
        ),
        CustomAlert.create(
          title: 'Payday',
          message: 'Salary hits today. Boots, not bottles.',
          minutes: 10 * 60,
          days: {1},
        ),
      ],
      milestones: [
        CustomMilestone.create(
          'First payday clean',
          metric: MilestoneMetric.cleanPaydays,
          target: 1,
          at: d(11, 25),
        ),
        CustomMilestone.create(
          '10 gym sessions',
          metric: MilestoneMetric.gymSessions,
          target: 10,
          at: d(11, 25),
        ),
      ],
    ),
  );
  return jsonEncode({
    'stateVersion': RecoveryController.stateVersion,
    'events': [for (final e in events) e.toJson()],
    'dailySpend': 450,
    'reflection': {
      'v': 1,
      'settings': ReflectionSettings(enabledAt: d(11, 30)).toJson(),
      'content': content.toJson(),
    },
  });
}

Future<RecoveryController> demoController({
  DateTime? now,
  String? stored,
}) async {
  final c = RecoveryController(
    store: MemoryRecoveryStore(stored ?? demoState()),
    relapseLock: FakeRelapseLock(),
    now: () => now ?? fixtureNow,
    reflectionVault: ReflectionVault(
      storage: MemoryReflectionKeyStorage(),
      rounds: 1000,
    ),
  );
  await c.load();
  return c;
}
