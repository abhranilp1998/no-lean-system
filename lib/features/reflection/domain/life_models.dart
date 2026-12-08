import 'package:uuid/uuid.dart';

import 'work_models.dart';

export 'work_models.dart';

/// "Fix your life": the action side of reflection. A replacement plan for
/// the risk window, hobby try-outs, a move log, weekly life goals and a
/// money-to-life goal. Lives inside [ReflectionContent] (`life`), so it is
/// sealed with the rest while a PIN is set. Every field is optional on read.

String _s(Object? v, int max) {
  if (v is! String) return '';
  final t = v.trim();
  return t.length > max ? t.substring(0, max) : t;
}

DateTime? _t(Object? v) => DateTime.tryParse(v?.toString() ?? '');
List<Map> _maps(Object? v, int max) =>
    v is List ? v.whereType<Map>().take(max).toList() : const [];
final _dayRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');

enum MoveKind {
  walk('Walk', 'directions_walk'),
  jog('Jog', 'directions_run'),
  gym('Gym', 'fitness_center'),
  outside('Went outside', 'park'),
  sport('Sport', 'sports_soccer'),
  cycle('Cycle', 'directions_bike'),
  swim('Swim', 'pool');

  const MoveKind(this.label, this.iconName);
  final String label;
  final String iconName;

  static MoveKind? fromName(Object? v) =>
      MoveKind.values.where((k) => k.name == v).firstOrNull;
}

/// One block of the risk-window replacement plan, repeated every evening.
class PlanBlock {
  const PlanBlock({
    required this.id,
    required this.activity,
    required this.startMinutes,
    required this.durationMinutes,
    this.createdAt,
    this.days = allDays,
    this.offDayStartMinutes,
    this.offDayDurationMinutes,
    this.remind = false,
  });

  factory PlanBlock.create(
    String activity, {
    required int startMinutes,
    int durationMinutes = 45,
    DateTime? at,
    Set<int> days = allDays,
    int? offDayStartMinutes,
    int? offDayDurationMinutes,
    bool remind = false,
  }) {
    final a = _s(activity, 60);
    if (a.isEmpty) throw const FormatException('Name the block.');
    final d = {
      for (final x in days)
        if (x >= 1 && x <= 7) x,
    };
    if (d.isEmpty) throw const FormatException('Pick at least one day.');
    return PlanBlock(
      id: const Uuid().v4(),
      createdAt: at ?? DateTime.now(),
      activity: a,
      startMinutes: startMinutes % 1440,
      durationMinutes: durationMinutes.clamp(minMinutes, maxMinutes),
      days: d,
      offDayStartMinutes: offDayStartMinutes == null
          ? null
          : offDayStartMinutes % 1440,
      offDayDurationMinutes: offDayDurationMinutes?.clamp(
        minMinutes,
        maxMinutes,
      ),
      remind: remind,
    );
  }

  static const maxBlocks = 8;
  static const minMinutes = 5;
  static const maxMinutes = 240;
  static const allDays = {1, 2, 3, 4, 5, 6, 7};

  final String id;
  final String activity;

  /// Workday time (or every day when there is no work schedule).
  final int startMinutes;
  final int durationMinutes;

  /// Evenings before this are never owed a check.
  final DateTime? createdAt;

  /// DateTime.weekday values it runs on. Older data: every day.
  final Set<int> days;

  /// Separate day-off time, used only when work hours are set and the day is
  /// an off day. Null: same time every day.
  final int? offDayStartMinutes;
  final int? offDayDurationMinutes;

  /// Post a reminder at the block's start (private wording respected).
  final bool remind;

  bool get hasOffDayTime => offDayStartMinutes != null;

  bool runsOn(DateTime day) => days.contains(day.weekday);

  /// Start and length on [day], given his work schedule.
  ({int start, int minutes}) timesOn(DateTime day, WorkSchedule work) =>
      timesFor(offDay: work.enabled && !work.isWorkday(day));

  ({int start, int minutes}) timesFor({required bool offDay}) =>
      offDay && offDayStartMinutes != null
      ? (
          start: offDayStartMinutes!,
          minutes: offDayDurationMinutes ?? durationMinutes,
        )
      : (start: startMinutes, minutes: durationMinutes);

  PlanBlock copyWith({
    String? activity,
    int? startMinutes,
    int? durationMinutes,
    Set<int>? days,
    int? offDayStartMinutes,
    int? offDayDurationMinutes,
    bool clearOffDay = false,
    bool? remind,
  }) => PlanBlock(
    id: id,
    createdAt: createdAt,
    activity: activity == null ? this.activity : _s(activity, 60),
    startMinutes: (startMinutes ?? this.startMinutes) % 1440,
    durationMinutes: (durationMinutes ?? this.durationMinutes).clamp(
      minMinutes,
      maxMinutes,
    ),
    days: days ?? this.days,
    offDayStartMinutes: clearOffDay
        ? null
        : (offDayStartMinutes ?? this.offDayStartMinutes),
    offDayDurationMinutes: clearOffDay
        ? null
        : (offDayDurationMinutes ?? this.offDayDurationMinutes),
    remind: remind ?? this.remind,
  );

  static String clock(int m) =>
      '${(m ~/ 60 % 24).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  static String rangeLabel(int start, int minutes) =>
      '${clock(start)}–${clock(start + minutes)}';

  String get timeLabel => rangeLabel(startMinutes, durationMinutes);

  String timeLabelOn(DateTime day, WorkSchedule work) {
    final t = timesOn(day, work);
    return rangeLabel(t.start, t.minutes);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'activity': activity,
    'start': startMinutes,
    'minutes': durationMinutes,
    'createdAt': ?createdAt?.toIso8601String(),
    if (days.length != 7) 'days': (days.toList()..sort()),
    'offStart': ?offDayStartMinutes,
    'offMinutes': ?offDayDurationMinutes,
    if (remind) 'remind': true,
  };

  static PlanBlock? tryFromJson(Map raw) {
    final id = _s(raw['id'], 80);
    final activity = _s(raw['activity'], 60);
    final start = raw['start'];
    final minutes = raw['minutes'];
    if (id.isEmpty || activity.isEmpty || start is! int || minutes is! int) {
      return null;
    }
    if (start < 0 || start >= 1440 || minutes < 1 || minutes > 600) return null;
    final rawDays = raw['days'];
    final days = rawDays is List
        ? {
            for (final d in rawDays)
              if (d is int && d >= 1 && d <= 7) d,
          }
        : allDays;
    final offStart = raw['offStart'];
    final offMinutes = raw['offMinutes'];
    return PlanBlock(
      id: id,
      activity: activity,
      startMinutes: start,
      durationMinutes: minutes,
      createdAt: _t(raw['createdAt']),
      days: days.isEmpty ? allDays : days,
      offDayStartMinutes: offStart is int && offStart >= 0 && offStart < 1440
          ? offStart
          : null,
      offDayDurationMinutes:
          offMinutes is int && offMinutes >= 1 && offMinutes <= 600
          ? offMinutes
          : null,
      remind: raw['remind'] == true,
    );
  }
}

/// Next-day verdict on one block of one evening.
class PlanCheck {
  const PlanCheck({
    required this.day,
    required this.blockId,
    required this.activity,
    required this.done,
    required this.at,
  });

  final String day;
  final String blockId;

  /// Copied so the receipt survives the block being edited or removed.
  final String activity;
  final bool done;
  final DateTime at;

  String get key => '$day/$blockId';

  Map<String, dynamic> toJson() => {
    'day': day,
    'block': blockId,
    'activity': activity,
    'done': done,
    'at': at.toIso8601String(),
  };

  static PlanCheck? tryFromJson(Map raw) {
    final day = _s(raw['day'], 10);
    final block = _s(raw['block'], 80);
    final at = _t(raw['at']);
    if (!_dayRe.hasMatch(day) ||
        block.isEmpty ||
        at == null ||
        raw['done'] is! bool) {
      return null;
    }
    return PlanCheck(
      day: day,
      blockId: block,
      activity: _s(raw['activity'], 60),
      done: raw['done'] as bool,
      at: at,
    );
  }
}

class MoveEntry {
  const MoveEntry({required this.id, required this.kind, required this.at});

  factory MoveEntry.create(MoveKind kind, {required DateTime at}) =>
      MoveEntry(id: const Uuid().v4(), kind: kind, at: at);

  final String id;
  final MoveKind kind;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'at': at.toIso8601String(),
  };

  static MoveEntry? tryFromJson(Map raw) {
    final id = _s(raw['id'], 80);
    final kind = MoveKind.fromName(raw['kind']);
    final at = _t(raw['at']);
    if (id.isEmpty || kind == null || at == null) return null;
    return MoveEntry(id: id, kind: kind, at: at);
  }
}

/// A 7-day "try it" challenge for a picked hobby.
class HobbyChallenge {
  const HobbyChallenge({
    required this.id,
    required this.hobbyId,
    required this.startedAt,
    this.daysDone = const {},
    this.endedAt,
  });

  factory HobbyChallenge.start(String hobbyId, {required DateTime at}) =>
      HobbyChallenge(
        id: const Uuid().v4(),
        hobbyId: _s(hobbyId, 40),
        startedAt: at,
      );

  static const days = 7;

  final String id;
  final String hobbyId;
  final DateTime startedAt;

  /// Day indexes 0–6 whose tiny step he marked done.
  final Set<int> daysDone;
  final DateTime? endedAt;

  /// 0-based day of the challenge at [now] (may exceed 6 when finished).
  int dayIndex(DateTime now) {
    final s = DateTime(startedAt.year, startedAt.month, startedAt.day);
    final n = DateTime(now.year, now.month, now.day);
    return n.difference(s).inDays;
  }

  bool isActive(DateTime now) => endedAt == null && dayIndex(now) < days;

  HobbyChallenge markDay(int day, bool done) => HobbyChallenge(
    id: id,
    hobbyId: hobbyId,
    startedAt: startedAt,
    daysDone: done ? {...daysDone, day} : ({...daysDone}..remove(day)),
    endedAt: endedAt,
  );

  HobbyChallenge end(DateTime at) => HobbyChallenge(
    id: id,
    hobbyId: hobbyId,
    startedAt: startedAt,
    daysDone: daysDone,
    endedAt: at,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'hobby': hobbyId,
    'startedAt': startedAt.toIso8601String(),
    'done': (daysDone.toList()..sort()),
    'endedAt': ?endedAt?.toIso8601String(),
  };

  static HobbyChallenge? tryFromJson(Map raw) {
    final id = _s(raw['id'], 80);
    final hobby = _s(raw['hobby'], 40);
    final at = _t(raw['startedAt']);
    if (id.isEmpty || hobby.isEmpty || at == null) return null;
    final done = raw['done'] is List
        ? {
            for (final d in (raw['done'] as List).whereType<int>())
              if (d >= 0 && d < days) d,
          }
        : <int>{};
    return HobbyChallenge(
      id: id,
      hobbyId: hobby,
      startedAt: at,
      daysDone: done,
      endedAt: _t(raw['endedAt']),
    );
  }
}

enum GoalStatus { pending, kept, broken }

/// One of three small goals for a week.
class LifeGoal {
  const LifeGoal({
    required this.id,
    required this.text,
    required this.weekStart,
    this.status = GoalStatus.pending,
  });

  factory LifeGoal.create(String text, {required String weekStart}) {
    final t = text.trim();
    if (t.isEmpty) throw const FormatException('A goal cannot be empty.');
    return LifeGoal(
      id: const Uuid().v4(),
      text: _s(t, 160),
      weekStart: weekStart,
    );
  }

  static const perWeek = 3;

  final String id;
  final String text;

  /// `yyyy-MM-dd` of the Monday the week starts on.
  final String weekStart;
  final GoalStatus status;

  LifeGoal mark(GoalStatus s) =>
      LifeGoal(id: id, text: text, weekStart: weekStart, status: s);

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'week': weekStart,
    'status': status.name,
  };

  static LifeGoal? tryFromJson(Map raw) {
    final id = _s(raw['id'], 80);
    final text = _s(raw['text'], 160);
    final week = _s(raw['week'], 10);
    if (id.isEmpty || text.isEmpty || !_dayRe.hasMatch(week)) return null;
    return LifeGoal(
      id: id,
      text: text,
      weekStart: week,
      status: GoalStatus.values.firstWhere(
        (s) => s.name == raw['status'],
        orElse: () => GoalStatus.pending,
      ),
    );
  }
}

/// What the kept money should become.
class MoneyGoal {
  const MoneyGoal({required this.item, required this.price});

  final String item;
  final double price;

  Map<String, dynamic> toJson() => {'item': item, 'price': price};

  static MoneyGoal? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final item = _s(raw['item'], 60);
    final price = raw['price'];
    if (item.isEmpty ||
        price is! num ||
        !price.isFinite ||
        price <= 0 ||
        price > 10000000) {
      return null;
    }
    return MoneyGoal(item: item, price: price.toDouble());
  }
}

class LifeState {
  const LifeState({
    this.plan = const [],
    this.checks = const [],
    this.moves = const [],
    this.challenges = const [],
    this.goals = const [],
    this.moneyGoal,
    this.work = const WorkSchedule(),
    this.alerts = const [],
    this.milestones = const [],
  });

  static const maxChecks = 2000;
  static const maxMoves = 3000;
  static const maxChallenges = 100;
  static const maxGoals = 600;

  final List<PlanBlock> plan;
  final List<PlanCheck> checks;
  final List<MoveEntry> moves;
  final List<HobbyChallenge> challenges;
  final List<LifeGoal> goals;
  final MoneyGoal? moneyGoal;
  final WorkSchedule work;
  final List<CustomAlert> alerts;
  final List<CustomMilestone> milestones;

  bool get isEmpty =>
      plan.isEmpty &&
      checks.isEmpty &&
      moves.isEmpty &&
      challenges.isEmpty &&
      goals.isEmpty &&
      moneyGoal == null &&
      !work.enabled &&
      work.overrides.isEmpty &&
      alerts.isEmpty &&
      milestones.isEmpty;

  LifeState copyWith({
    List<PlanBlock>? plan,
    List<PlanCheck>? checks,
    List<MoveEntry>? moves,
    List<HobbyChallenge>? challenges,
    List<LifeGoal>? goals,
    MoneyGoal? moneyGoal,
    bool clearMoneyGoal = false,
    WorkSchedule? work,
    List<CustomAlert>? alerts,
    List<CustomMilestone>? milestones,
  }) => LifeState(
    plan: plan ?? this.plan,
    checks: checks ?? this.checks,
    moves: moves ?? this.moves,
    challenges: challenges ?? this.challenges,
    goals: goals ?? this.goals,
    moneyGoal: clearMoneyGoal ? null : (moneyGoal ?? this.moneyGoal),
    work: work ?? this.work,
    alerts: alerts ?? this.alerts,
    milestones: milestones ?? this.milestones,
  );

  Map<String, dynamic> toJson() => {
    'plan': [for (final b in plan) b.toJson()],
    'checks': [for (final c in checks) c.toJson()],
    'moves': [for (final m in moves) m.toJson()],
    'challenges': [for (final c in challenges) c.toJson()],
    'goals': [for (final g in goals) g.toJson()],
    if (moneyGoal != null) 'moneyGoal': moneyGoal!.toJson(),
    if (work.enabled || work.overrides.isNotEmpty || work.paydayOfMonth != null)
      'work': work.toJson(),
    if (alerts.isNotEmpty) 'alerts': [for (final a in alerts) a.toJson()],
    if (milestones.isNotEmpty)
      'milestones': [for (final m in milestones) m.toJson()],
  };

  factory LifeState.fromJson(Object? raw) {
    if (raw is! Map) return const LifeState();
    List<T> list<T>(
      String key,
      int max,
      T? Function(Map) f,
      String Function(T) id,
    ) {
      final seen = <String>{};
      return [
        for (final m in _maps(raw[key], max))
          if (f(m) case final T v when seen.add(id(v))) v,
      ];
    }

    return LifeState(
      plan: list(
        'plan',
        PlanBlock.maxBlocks,
        PlanBlock.tryFromJson,
        (b) => b.id,
      ),
      checks: list('checks', maxChecks, PlanCheck.tryFromJson, (c) => c.key),
      moves: list('moves', maxMoves, MoveEntry.tryFromJson, (m) => m.id),
      challenges: list(
        'challenges',
        maxChallenges,
        HobbyChallenge.tryFromJson,
        (c) => c.id,
      ),
      goals: list('goals', maxGoals, LifeGoal.tryFromJson, (g) => g.id),
      moneyGoal: MoneyGoal.tryFromJson(raw['moneyGoal']),
      work: WorkSchedule.fromJson(raw['work']),
      alerts: list(
        'alerts',
        CustomAlert.maxAlerts,
        CustomAlert.tryFromJson,
        (a) => a.id,
      ),
      milestones: list(
        'milestones',
        CustomMilestone.maxMilestones,
        CustomMilestone.tryFromJson,
        (m) => m.id,
      ),
    );
  }

  /// Union by ID; local wins on a clash, except a decided import beats a
  /// pending local goal. The local plan wins when both have one.
  LifeState merge(LifeState other) {
    List<T> union<T>(
      List<T> a,
      List<T> b,
      String Function(T) id, [
      T Function(T mine, T theirs)? pick,
    ]) {
      final m = {for (final x in a) id(x): x};
      for (final y in b) {
        final e = m[id(y)];
        m[id(y)] = e == null ? y : (pick?.call(e, y) ?? e);
      }
      return m.values.toList();
    }

    return LifeState(
      plan: plan.isNotEmpty ? plan : other.plan,
      checks: union(
        checks,
        other.checks,
        (c) => c.key,
      ).take(maxChecks).toList(),
      moves: (union(
        moves,
        other.moves,
        (m) => m.id,
      )..sort((a, b) => a.at.compareTo(b.at))).take(maxMoves).toList(),
      challenges: union(
        challenges,
        other.challenges,
        (c) => c.id,
        (a, b) => a.daysDone.length >= b.daysDone.length ? a : b,
      ).take(maxChallenges).toList(),
      goals: union(
        goals,
        other.goals,
        (g) => g.id,
        (a, b) =>
            a.status == GoalStatus.pending && b.status != GoalStatus.pending
            ? b
            : a,
      ).take(maxGoals).toList(),
      moneyGoal: moneyGoal ?? other.moneyGoal,
      work: work.enabled || work.overrides.isNotEmpty ? work : other.work,
      alerts: union(
        alerts,
        other.alerts,
        (a) => a.id,
      ).take(CustomAlert.maxAlerts).toList(),
      milestones: union(
        milestones,
        other.milestones,
        (m) => m.id,
        (a, b) => a.achievedAt == null && b.achievedAt != null ? b : a,
      ).take(CustomMilestone.maxMilestones).toList(),
    );
  }
}
