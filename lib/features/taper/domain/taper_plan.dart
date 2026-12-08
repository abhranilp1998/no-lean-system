import 'dart:math' as math;

import '../../recovery/domain/dose_units.dart';
import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/relapse_log_entry.dart';

/// How fast the self taper moves. Every pace cuts by the same amounts (see
/// [buildTaperSteps]); only the time spent on each step changes. Nothing
/// faster than [TaperPace.standard] exists (HHS 2019: 10% of the original
/// dose per week or slower). Sources: docs/taper-research.md.
enum TaperPace { slow, gentle, standard }

extension TaperPaceInfo on TaperPace {
  /// Days spent on each step before the next cut is offered.
  int get stepDays => switch (this) {
    TaperPace.slow => 28,
    TaperPace.gentle => 14,
    TaperPace.standard => 7,
  };

  String get label => switch (this) {
    TaperPace.slow => 'SLOW',
    TaperPace.gentle => 'GENTLE',
    TaperPace.standard => 'STANDARD',
  };

  String get summary => switch (this) {
    TaperPace.slow =>
      'A small cut every 4 weeks. Best if you have used for over a year.',
    TaperPace.gentle =>
      'A small cut every 2 weeks. Easier on your body. Recommended.',
    TaperPace.standard => 'A small cut every week. The fastest the app allows.',
  };

  static TaperPace fromName(Object? value) =>
      TaperPace.values.where((p) => p.name == value).firstOrNull ??
      TaperPace.gentle;
}

/// Starting doses the setup accepts (ml/day).
const minTaperStartMl = 5.0;
const maxTaperStartMl = 2000.0;

/// Extra days a Hold adds to the current step.
const taperHoldDays = 7;

/// Symptom score at or above which the app suggests holding (0–4 scale:
/// none, mild, medium, strong, very bad).
const taperStrongSymptoms = 3;

/// The smallest step you can measure at this amount: a teaspoon (5 ml) at
/// 20 ml and above, half a teaspoon (2.5 ml) below.
double taperMeasure(double ml) => ml >= 20 ? 5 : 2.5;

/// Rounds a target to something you can measure with a spoon or the cap.
double roundToMeasure(double ml) {
  if (!ml.isFinite || ml <= 0) return 0;
  final unit = taperMeasure(ml);
  final rounded = (ml / unit).round() * unit;
  return rounded < 2.5 ? 2.5 : rounded;
}

class TaperStep {
  const TaperStep({
    required this.targetMl,
    required this.days,
    this.everyOtherDay = false,
  });

  /// Daily target (ml). On an [everyOtherDay] step it is taken on alternate
  /// days only.
  final double targetMl;
  final int days;
  final bool everyOtherDay;

  String get targetLabel => everyOtherDay
      ? '${formatMl(targetMl)} every other day'
      : '${formatMl(targetMl)} a day';

  Map<String, dynamic> toJson() => {
    'targetMl': targetMl,
    'days': days,
    if (everyOtherDay) 'everyOtherDay': true,
  };

  static TaperStep? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final ml = raw['targetMl'];
    final days = raw['days'];
    if (ml is! num || days is! num || !ml.isFinite || ml <= 0 || days < 1) {
      return null;
    }
    return TaperStep(
      targetMl: ml.toDouble(),
      days: days.toInt(),
      everyOtherDay: raw['everyOtherDay'] == true,
    );
  }
}

/// The step schedule for a starting dose.
///
/// - 10% of the starting dose per step until 30% of it is left, then 10% of
///   the current dose per step (HHS 2019 "faster taper" shape; NICE NG215:
///   cuts get smaller as the dose gets lower).
/// - Targets round to a measurable amount, and every step drops by at least
///   one measure, so the plan always moves down and never up.
/// - The last step is 2.5 ml every other day, then stop (HHS: stretch the
///   gap once the smallest dose is reached).
/// - Steps below 20 ml last at least 2 weeks (CDC 2022: slow down at low
///   doses).
List<TaperStep> buildTaperSteps(double startMl, TaperPace pace) {
  if (!startMl.isFinite || startMl <= 0) return const [];
  final start = roundToMeasure(startMl.clamp(2.5, maxTaperStartMl));
  final linearCut = start * .10;
  final floor = start * .30;
  int daysFor(double ml) =>
      ml < 20 ? math.max(pace.stepDays, 14) : pace.stepDays;
  final steps = <TaperStep>[TaperStep(targetMl: start, days: daysFor(start))];
  var current = start;
  // A hard cap keeps a corrupt input from looping.
  while (current > 2.5 && steps.length < 200) {
    final cut = current > floor + 1e-9 ? linearCut : current * .10;
    var next = roundToMeasure(current - cut);
    final unit = taperMeasure(current);
    if (next > current - unit) next = current - unit;
    if (next < 2.5) next = 2.5;
    if (next >= current) break;
    current = next;
    steps.add(TaperStep(targetMl: current, days: daysFor(current)));
  }
  steps.add(
    TaperStep(
      targetMl: 2.5,
      days: math.max(pace.stepDays, 14),
      everyOtherDay: true,
    ),
  );
  return steps;
}

/// One daily check-in.
class TaperCheckIn {
  const TaperCheckIn({
    required this.day,
    required this.takenMl,
    required this.targetMl,
    required this.symptoms,
    required this.sleep,
    required this.mood,
    required this.recordedAt,
    this.loggedAsUse = false,
  });

  /// Local calendar day, `yyyy-mm-dd`. One check-in per day; a new one
  /// for the same day replaces it.
  final String day;
  final double takenMl;
  final double targetMl;

  /// 0 none · 1 mild · 2 medium · 3 strong · 4 very bad.
  final int symptoms;

  /// 0 bad · 1 okay · 2 good.
  final int sleep;

  /// 0 low · 1 okay · 2 good.
  final int mood;
  final DateTime recordedAt;

  /// True when this check-in added a use event to history.
  final bool loggedAsUse;

  bool get overTarget => takenMl > targetMl + .5;

  Map<String, dynamic> toJson() => {
    'day': day,
    'takenMl': takenMl,
    'targetMl': targetMl,
    'symptoms': symptoms,
    'sleep': sleep,
    'mood': mood,
    'recordedAt': recordedAt.toIso8601String(),
    if (loggedAsUse) 'loggedAsUse': true,
  };

  static TaperCheckIn? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final day = raw['day'];
    final taken = raw['takenMl'];
    final target = raw['targetMl'];
    final at = DateTime.tryParse(raw['recordedAt']?.toString() ?? '');
    if (day is! String || taken is! num || target is! num || at == null) {
      return null;
    }
    int score(Object? v, int max) => v is num ? v.toInt().clamp(0, max) : 0;
    return TaperCheckIn(
      day: day,
      takenMl: taken.toDouble(),
      targetMl: target.toDouble(),
      symptoms: score(raw['symptoms'], 4),
      sleep: score(raw['sleep'], 2),
      mood: score(raw['mood'], 2),
      recordedAt: at,
      loggedAsUse: raw['loggedAsUse'] == true,
    );
  }
}

/// A user-chosen restart from the dose he really takes.
class TaperReplan {
  const TaperReplan({
    required this.at,
    required this.fromTargetMl,
    required this.newStartMl,
    required this.reason,
  });

  final DateTime at;
  final double fromTargetMl;
  final double newStartMl;

  /// `overTarget`, `manual` or `pace`.
  final String reason;

  Map<String, dynamic> toJson() => {
    'at': at.toIso8601String(),
    'fromTargetMl': fromTargetMl,
    'newStartMl': newStartMl,
    'reason': reason,
  };

  static TaperReplan? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final at = DateTime.tryParse(raw['at']?.toString() ?? '');
    final from = raw['fromTargetMl'];
    final to = raw['newStartMl'];
    if (at == null || from is! num || to is! num) return null;
    return TaperReplan(
      at: at,
      fromTargetMl: from.toDouble(),
      newStartMl: to.toDouble(),
      reason: raw['reason']?.toString() ?? 'manual',
    );
  }
}

String taperDayKey(DateTime at) =>
    '${at.year.toString().padLeft(4, '0')}-'
    '${at.month.toString().padLeft(2, '0')}-'
    '${at.day.toString().padLeft(2, '0')}';

DateTime _dateOnly(DateTime at) => DateTime(at.year, at.month, at.day);

int _daysBetween(DateTime from, DateTime to) =>
    // Calendar days, safe across DST changes.
    DateTime.utc(
      to.year,
      to.month,
      to.day,
    ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

class TaperPlan {
  const TaperPlan({
    required this.id,
    required this.createdAt,
    required this.originalStartMl,
    required this.startMl,
    required this.pace,
    required this.steps,
    required this.stepIndex,
    required this.stepStartedAt,
    required this.updatedAt,
    this.holdDays = 0,
    this.holds = 0,
    this.checkIns = const [],
    this.replans = const [],
    this.finishedAt,
    this.stoppedAt,
    this.reminderOn = true,
    this.reminderMinutes = 21 * 60,
  });

  /// Builds a new plan. Throws [ArgumentError] for an unusable dose.
  factory TaperPlan.start({
    required String id,
    required double startMl,
    required TaperPace pace,
    required DateTime now,
  }) {
    if (!startMl.isFinite ||
        startMl < minTaperStartMl ||
        startMl > maxTaperStartMl) {
      throw ArgumentError('Enter a daily amount between 5 ml and 2 L.');
    }
    final steps = buildTaperSteps(startMl, pace);
    return TaperPlan(
      id: id,
      createdAt: now,
      originalStartMl: steps.first.targetMl,
      startMl: steps.first.targetMl,
      pace: pace,
      steps: steps,
      stepIndex: 0,
      stepStartedAt: now,
      updatedAt: now,
    );
  }

  final String id;
  final DateTime createdAt;

  /// The first plan's starting dose. A re-plan never starts above it.
  final double originalStartMl;

  /// Base of the current schedule (changes on re-plan).
  final double startMl;
  final TaperPace pace;
  final List<TaperStep> steps;
  final int stepIndex;
  final DateTime stepStartedAt;

  /// Extra days added to the current step by Hold.
  final int holdDays;

  /// Total Holds used on this plan.
  final int holds;
  final List<TaperCheckIn> checkIns;
  final List<TaperReplan> replans;
  final DateTime? finishedAt;
  final DateTime? stoppedAt;
  final DateTime updatedAt;
  final bool reminderOn;

  /// Daily check-in reminder time, minutes after midnight.
  final int reminderMinutes;

  bool get isActive => finishedAt == null && stoppedAt == null;
  bool get isFinished => finishedAt != null;
  bool get isLastStep => stepIndex >= steps.length - 1;

  TaperStep get currentStep => steps[stepIndex.clamp(0, steps.length - 1)];
  double get targetMl => isFinished ? 0 : currentStep.targetMl;

  int get currentStepTotalDays => currentStep.days + holdDays;

  /// Whole days on the current step so far (0 on its first day).
  int daysOnStep(DateTime now) => math.max(0, _daysBetween(stepStartedAt, now));

  int daysLeftOnStep(DateTime now) =>
      math.max(0, currentStepTotalDays - daysOnStep(now));

  /// Days until the plan's last step ends, if he never holds again.
  int daysLeft(DateTime now) {
    if (!isActive) return 0;
    var total = daysLeftOnStep(now);
    for (var i = stepIndex + 1; i < steps.length; i++) {
      total += steps[i].days;
    }
    return total;
  }

  /// Share of the way from the original start to zero (0–1).
  double get progress {
    if (isFinished) return 1;
    if (originalStartMl <= 0) return 0;
    return (1 - targetMl / originalStartMl).clamp(0.0, 1.0);
  }

  /// True when the step's days are up. The plan never moves down by itself;
  /// he chooses to.
  bool readyForNextStep(DateTime now) =>
      isActive && daysOnStep(now) >= currentStepTotalDays;

  TaperCheckIn? checkInFor(DateTime day) {
    final key = taperDayKey(day);
    return checkIns.where((c) => c.day == key).firstOrNull;
  }

  List<TaperCheckIn> get _recent =>
      (List.of(checkIns)..sort((a, b) => b.day.compareTo(a.day)));

  /// Strong symptoms on the latest check-in, or on 2 of the last 3.
  bool get suggestHold {
    final recent = _recent.take(3).toList();
    if (recent.isEmpty) return false;
    if (recent.first.symptoms >= taperStrongSymptoms) return true;
    return recent.where((c) => c.symptoms >= taperStrongSymptoms).length >= 2;
  }

  /// Over target on 3 of the last 7 check-ins: time to plan from reality.
  bool get suggestReplan =>
      _recent.take(7).where((c) => c.overTarget).length >= 3;

  /// Average of the last 3 check-ins' real amounts, or null.
  double? get recentRealMl {
    final recent = _recent.take(3).toList();
    if (recent.isEmpty) return null;
    return recent.map((c) => c.takenMl).reduce((a, b) => a + b) / recent.length;
  }

  TaperPlan copyWith({
    double? startMl,
    TaperPace? pace,
    List<TaperStep>? steps,
    int? stepIndex,
    DateTime? stepStartedAt,
    int? holdDays,
    int? holds,
    List<TaperCheckIn>? checkIns,
    List<TaperReplan>? replans,
    DateTime? finishedAt,
    DateTime? stoppedAt,
    DateTime? updatedAt,
    bool? reminderOn,
    int? reminderMinutes,
  }) => TaperPlan(
    id: id,
    createdAt: createdAt,
    originalStartMl: originalStartMl,
    startMl: startMl ?? this.startMl,
    pace: pace ?? this.pace,
    steps: steps ?? this.steps,
    stepIndex: stepIndex ?? this.stepIndex,
    stepStartedAt: stepStartedAt ?? this.stepStartedAt,
    holdDays: holdDays ?? this.holdDays,
    holds: holds ?? this.holds,
    checkIns: checkIns ?? this.checkIns,
    replans: replans ?? this.replans,
    finishedAt: finishedAt ?? this.finishedAt,
    stoppedAt: stoppedAt ?? this.stoppedAt,
    updatedAt: updatedAt ?? this.updatedAt,
    reminderOn: reminderOn ?? this.reminderOn,
    reminderMinutes: reminderMinutes ?? this.reminderMinutes,
  );

  /// Adds [taperHoldDays] to the current step. Always allowed.
  TaperPlan hold(DateTime now) => copyWith(
    holdDays: holdDays + taperHoldDays,
    holds: holds + 1,
    updatedAt: now,
  );

  /// Moves one step down. Only when he chooses to and the step's days are
  /// up; never skips a step. Past the last step the plan is finished.
  TaperPlan stepDown(DateTime now) {
    if (!readyForNextStep(now)) {
      throw StateError('This step still has days left.');
    }
    if (isLastStep) return copyWith(finishedAt: now, updatedAt: now);
    return copyWith(
      stepIndex: stepIndex + 1,
      stepStartedAt: now,
      holdDays: 0,
      updatedAt: now,
    );
  }

  /// Saves today's check-in (replacing an earlier one for the same day).
  TaperPlan recordCheckIn(TaperCheckIn checkIn) => copyWith(
    checkIns: [...checkIns.where((c) => c.day != checkIn.day), checkIn]
      ..sort((a, b) => a.day.compareTo(b.day)),
    updatedAt: checkIn.recordedAt,
  );

  /// Starts the schedule again from what he really takes now. Only ever
  /// user-chosen. Never starts above [originalStartMl]; check-ins, holds and
  /// history are kept.
  TaperPlan replan(double realMl, DateTime now, {String reason = 'manual'}) {
    if (!realMl.isFinite || realMl <= 0) {
      throw ArgumentError('Enter what you really take a day.');
    }
    final base = math.min(roundToMeasure(realMl), originalStartMl);
    final next = buildTaperSteps(base, pace);
    return copyWith(
      startMl: next.first.targetMl,
      steps: next,
      stepIndex: 0,
      stepStartedAt: now,
      holdDays: 0,
      replans: [
        ...replans,
        TaperReplan(
          at: now,
          fromTargetMl: targetMl,
          newStartMl: next.first.targetMl,
          reason: reason,
        ),
      ],
      updatedAt: now,
    );
  }

  /// Changes how long each step lasts. Targets and the current step stay
  /// the same, so a pace change never cuts the dose.
  TaperPlan changePace(TaperPace next, DateTime now) {
    if (next == pace) return this;
    final rebuilt = buildTaperSteps(startMl, next);
    if (rebuilt.length != steps.length) {
      return copyWith(pace: next, updatedAt: now);
    }
    return copyWith(pace: next, steps: rebuilt, updatedAt: now);
  }

  TaperPlan stop(DateTime now) => copyWith(stoppedAt: now, updatedAt: now);

  Map<String, dynamic> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'originalStartMl': originalStartMl,
    'startMl': startMl,
    'pace': pace.name,
    'steps': steps.map((s) => s.toJson()).toList(),
    'stepIndex': stepIndex,
    'stepStartedAt': stepStartedAt.toIso8601String(),
    'holdDays': holdDays,
    'holds': holds,
    'checkIns': checkIns.map((c) => c.toJson()).toList(),
    'replans': replans.map((r) => r.toJson()).toList(),
    'finishedAt': ?finishedAt?.toIso8601String(),
    'stoppedAt': ?stoppedAt?.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'reminderOn': reminderOn,
    'reminderMinutes': reminderMinutes,
  };

  static TaperPlan? fromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      final id = raw['id'];
      final created = DateTime.tryParse(raw['createdAt']?.toString() ?? '');
      final started = DateTime.tryParse(raw['stepStartedAt']?.toString() ?? '');
      final original = raw['originalStartMl'];
      final start = raw['startMl'];
      if (id is! String ||
          created == null ||
          started == null ||
          original is! num ||
          start is! num) {
        return null;
      }
      final steps = [
        for (final s in (raw['steps'] as List? ?? const []))
          ?TaperStep.fromJson(s),
      ];
      if (steps.isEmpty) return null;
      final index = raw['stepIndex'];
      final minutes = raw['reminderMinutes'];
      return TaperPlan(
        id: id,
        createdAt: created,
        originalStartMl: original.toDouble(),
        startMl: start.toDouble(),
        pace: TaperPaceInfo.fromName(raw['pace']),
        steps: steps,
        stepIndex: index is num ? index.toInt().clamp(0, steps.length - 1) : 0,
        stepStartedAt: started,
        holdDays: raw['holdDays'] is num
            ? (raw['holdDays'] as num).toInt().clamp(0, 3650)
            : 0,
        holds: raw['holds'] is num ? (raw['holds'] as num).toInt() : 0,
        checkIns: [
          for (final c in (raw['checkIns'] as List? ?? const []))
            ?TaperCheckIn.fromJson(c),
        ],
        replans: [
          for (final r in (raw['replans'] as List? ?? const []))
            ?TaperReplan.fromJson(r),
        ],
        finishedAt: DateTime.tryParse(raw['finishedAt']?.toString() ?? ''),
        stoppedAt: DateTime.tryParse(raw['stoppedAt']?.toString() ?? ''),
        updatedAt:
            DateTime.tryParse(raw['updatedAt']?.toString() ?? '') ?? created,
        reminderOn: raw['reminderOn'] != false,
        reminderMinutes: minutes is num
            ? minutes.toInt().clamp(0, 24 * 60 - 1)
            : 21 * 60,
      );
    } catch (_) {
      return null;
    }
  }

  /// Import merge for the same plan: check-ins and re-plans are unioned;
  /// schedule fields come from whichever copy changed last.
  TaperPlan mergedWith(TaperPlan other) {
    final newer = other.updatedAt.isAfter(updatedAt) ? other : this;
    final days = <String, TaperCheckIn>{};
    for (final c in [...checkIns, ...other.checkIns]) {
      final existing = days[c.day];
      if (existing == null || c.recordedAt.isAfter(existing.recordedAt)) {
        days[c.day] = c;
      }
    }
    final replanKeys = <String>{};
    final mergedReplans = [
      for (final r in [...replans, ...other.replans])
        if (replanKeys.add(r.at.toIso8601String())) r,
    ]..sort((a, b) => a.at.compareTo(b.at));
    return newer.copyWith(
      checkIns: days.values.toList()..sort((a, b) => a.day.compareTo(b.day)),
      replans: mergedReplans,
    );
  }
}

/// All taper data in the recovery state (state v18, backup v13).
class TaperState {
  const TaperState({this.plans = const []});

  static const maxPlans = 50;

  /// Every plan ever made, oldest first. At most one is active.
  final List<TaperPlan> plans;

  TaperPlan? get active => plans.where((p) => p.isActive).lastOrNull;

  bool get isEmpty => plans.isEmpty;

  TaperState withPlan(TaperPlan plan) {
    final others = plans.where((p) => p.id != plan.id).toList();
    // Starting a new active plan stops any other active one.
    final now = plan.updatedAt;
    final settled = [
      for (final p in others)
        if (plan.isActive && p.isActive) p.stop(now) else p,
    ];
    final all = [...settled, plan]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return TaperState(
      plans: all.length > maxPlans ? all.sublist(all.length - maxPlans) : all,
    );
  }

  Map<String, dynamic> toJson() => {
    'plans': plans.map((p) => p.toJson()).toList(),
  };

  /// Missing or malformed data loads as no taper; never throws.
  static TaperState fromJson(Object? raw) {
    if (raw is! Map) return const TaperState();
    final list = raw['plans'];
    if (list is! List) return const TaperState();
    final plans = [for (final p in list) ?TaperPlan.fromJson(p)]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return TaperState(plans: plans);
  }

  /// Merges an imported copy: plans by id, newer schedule wins, every
  /// check-in kept. If both sides have a different active plan, the one
  /// changed last stays active and the other is marked stopped.
  TaperState mergeImported(TaperState other) {
    final byId = {for (final p in plans) p.id: p};
    for (final p in other.plans) {
      final mine = byId[p.id];
      byId[p.id] = mine == null ? p : mine.mergedWith(p);
    }
    final all = byId.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final actives = all.where((p) => p.isActive).toList()
      ..sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    if (actives.length > 1) {
      final keep = actives.last.id;
      for (var i = 0; i < all.length; i++) {
        if (all[i].isActive && all[i].id != keep) {
          all[i] = all[i].copyWith(stoppedAt: actives.last.updatedAt);
        }
      }
    }
    return TaperState(
      plans: all.length > maxPlans ? all.sublist(all.length - maxPlans) : all,
    );
  }
}

/// True for logged use that counts towards the lean taper dose: lean
/// types, and untyped legacy relapses with a volume. Benzo, alcohol-only and
/// "other" are never part of the taper.
bool isLeanDose(RecoveryEvent event) {
  if (event.type != RecoveryEventType.relapse) return false;
  final type = RelapseTypeLabel.fromName(event.metadata['relapseType']);
  return type == null ||
      type == RelapseType.fullLean ||
      type == RelapseType.partial ||
      type == RelapseType.leanPlusAlcohol;
}

/// Logged lean ml on one calendar day (occurredAt, i.e. the event time).
double loggedLeanMlOn(Iterable<RecoveryEvent> events, DateTime day) {
  final key = taperDayKey(day);
  var total = 0.0;
  for (final e in events) {
    if (!isLeanDose(e) || taperDayKey(e.timestamp) != key) continue;
    final ml = DoseAmount.fromMetadata(e.metadata)?.amountMl;
    if (ml != null) total += ml;
  }
  return total;
}

/// Suggested starting dose: the average daily lean ml over logged days in
/// the last 14 days (30 if none). Null when nothing usable was logged.
({double ml, int days})? suggestedTaperStart(
  Iterable<RecoveryEvent> events,
  DateTime now,
) {
  for (final window in const [14, 30]) {
    final since = _dateOnly(now).subtract(Duration(days: window - 1));
    final byDay = <String, double>{};
    for (final e in events) {
      if (!isLeanDose(e)) continue;
      if (e.timestamp.isBefore(since) || e.timestamp.isAfter(now)) continue;
      final ml = DoseAmount.fromMetadata(e.metadata)?.amountMl;
      if (ml == null || ml <= 0) continue;
      final key = taperDayKey(e.timestamp);
      byDay[key] = (byDay[key] ?? 0) + ml;
    }
    if (byDay.isNotEmpty) {
      final avg = byDay.values.reduce((a, b) => a + b) / byDay.length;
      return (
        ml: roundToMeasure(avg.clamp(minTaperStartMl, maxTaperStartMl)),
        days: byDay.length,
      );
    }
  }
  return null;
}
