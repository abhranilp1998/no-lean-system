import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../../core/utils/formatters.dart';
import '../../progress/domain/money_series.dart';
import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import '../../recovery/domain/risk_window.dart';
import 'reality_check_state.dart';
import 'reality_facts.dart';

/// Codeine in common syrups: 10 mg per 5 ml (Phensedyl/Corex, US
/// promethazine-codeine). See docs/reality-check-research.md.
const codeineMgPerMl = 2.0;

/// Conservative low-end sugar estimate (g per ml) from the 53.5–70.1%
/// measured in Indian cough syrups. Always shown as "if yours is a sugar
/// syrup".
const sugarGramsPerMl = 0.5;
const kcalPerGramSugar = 4.0;

/// Rule of thumb (Hall 2008): about 7,700 kcal per kg of body fat.
const kcalPerKgFat = 7700.0;

/// Low end of the labelled 4–6 hour dosing interval.
const sedatedHoursPerUse = 4;

/// The label's 24-hour maximum for 10 mg / 5 ml syrup.
const labelDailyMaxMl = 30.0;

/// Lean uses: what the lean timer counts, minus alcohol-only, benzo-only and
/// "other". Untyped legacy relapses count (they predate types).
bool isLeanUse(RecoveryEvent event) {
  if (event.type != RecoveryEventType.relapse) return false;
  final raw = event.metadata['relapseType'];
  if (raw == null) return true;
  final type = RelapseTypeLabel.fromName(raw);
  return type == RelapseType.fullLean ||
      type == RelapseType.partial ||
      type == RelapseType.leanPlusAlcohol;
}

/// Numbers from his own log that the fact templates can use. Every value is
/// derived on-device; nothing is guessed.
class RealityStats {
  RealityStats._({
    required this.leanUses,
    required this.useDays,
    required this.trackedDays,
    required this.useDays30,
    required this.totalLeanMl,
    required this.volumeDoses,
    required this.spentTotal,
    required this.spent30,
    required this.savedTotal,
    required this.realCostTotal,
    required this.costedUses,
    required this.windowUses,
    required this.lateNightUses,
    required this.benzoMixDays,
    required this.alcoholMixDays,
    required this.daysSinceFirstUse,
    required this.streakDays,
    required this.longestStreakDays,
    required this.weights,
    required this.windowLabel,
  });

  factory RealityStats.compute({
    required List<RecoveryEvent> events,
    required DateTime now,
    double dailySpend = 0,
    RiskWindow riskWindow = const RiskWindow.defaultWindow(),
    int streak = 0,
    int longestStreak = 0,
    List<WeightEntry> weights = const [],
  }) {
    final leanEvents = events.where(isLeanUse).toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final leanDays = <String>{};
    final benzoDays = <String>{};
    final alcoholDays = <String>{};
    final leanPlusAlcoholDays = <String>{};
    for (final event in events) {
      if (event.type == RecoveryEventType.daySummary &&
          event.metadata['clean'] == false &&
          event.metadata['date'] is String) {
        leanDays.add(event.metadata['date'] as String);
      }
      if (event.type != RecoveryEventType.relapse) continue;
      final key = dateKey(event.timestamp.toLocal());
      final type = RelapseTypeLabel.fromName(event.metadata['relapseType']);
      if (isLeanUse(event)) leanDays.add(key);
      if (type == RelapseType.benzo) benzoDays.add(key);
      if (type == RelapseType.alcohol) alcoholDays.add(key);
      if (type == RelapseType.leanPlusAlcohol) leanPlusAlcoholDays.add(key);
    }
    final today = DateTime(now.year, now.month, now.day);
    DateTime? first;
    for (final event in events) {
      DateTime? day;
      if (event.type == RecoveryEventType.daySummary) {
        day = DateTime.tryParse(event.metadata['date']?.toString() ?? '');
      } else {
        final local = event.timestamp.toLocal();
        day = DateTime(local.year, local.month, local.day);
      }
      if (day != null && (first == null || day.isBefore(first))) first = day;
    }
    final trackedDays = first == null
        ? 0
        : math.max(1, today.difference(first).inDays + 1);
    final since30 = today.subtract(const Duration(days: 29));
    final useDays30 = leanDays.where((key) {
      final day = DateTime.tryParse(key);
      return day != null && !day.isBefore(since30) && !day.isAfter(today);
    }).length;

    var totalMl = 0.0;
    var volumeDoses = 0;
    var realCost = 0.0;
    var costed = 0;
    var windowUses = 0;
    var lateNight = 0;
    for (final event in leanEvents) {
      final ml = event.metadata['amountMl'];
      if (ml is num && ml > 0) {
        totalMl += ml;
        volumeDoses++;
      }
      final cost = event.metadata['cost'];
      if (cost is num && cost > 0) {
        realCost += cost;
        costed++;
      }
      final local = event.timestamp.toLocal();
      if (riskWindow.contains(local)) windowUses++;
      if (local.hour >= 23 || local.hour < 4) lateNight++;
    }

    final series = cumulativeMoneySeries(
      events: events,
      dailySpend: dailySpend,
      now: now,
    );
    final spentTotal = series.isEmpty ? 0.0 : series.last.lost;
    final savedTotal = series.isEmpty ? 0.0 : series.last.saved;
    final before30 = series.where((p) => p.day.isBefore(since30)).toList();
    final spent30 = spentTotal - (before30.isEmpty ? 0.0 : before30.last.lost);

    return RealityStats._(
      leanUses: leanEvents.length,
      useDays: leanDays.length,
      trackedDays: trackedDays,
      useDays30: useDays30,
      totalLeanMl: totalMl,
      volumeDoses: volumeDoses,
      spentTotal: spentTotal,
      spent30: spent30,
      savedTotal: savedTotal,
      realCostTotal: realCost,
      costedUses: costed,
      windowUses: windowUses,
      lateNightUses: lateNight,
      benzoMixDays: leanDays.intersection(benzoDays).length,
      alcoholMixDays: leanDays
          .intersection(alcoholDays)
          .union(leanPlusAlcoholDays)
          .length,
      daysSinceFirstUse: leanEvents.isEmpty
          ? null
          : today
                .difference(
                  DateTime(
                    leanEvents.first.timestamp.toLocal().year,
                    leanEvents.first.timestamp.toLocal().month,
                    leanEvents.first.timestamp.toLocal().day,
                  ),
                )
                .inDays,
      streakDays: streak,
      longestStreakDays: longestStreak,
      weights: [...weights]..sort((a, b) => a.at.compareTo(b.at)),
      windowLabel: riskWindow.label,
    );
  }

  final int leanUses;
  final int useDays;
  final int trackedDays;
  final int useDays30;
  final double totalLeanMl;
  final int volumeDoses;
  final double spentTotal;
  final double spent30;
  final double savedTotal;
  final double realCostTotal;
  final int costedUses;
  final int windowUses;
  final int lateNightUses;
  final int benzoMixDays;
  final int alcoholMixDays;
  final int? daysSinceFirstUse;
  final int streakDays;
  final int longestStreakDays;
  final List<WeightEntry> weights;
  final String windowLabel;

  double get codeineMg => totalLeanMl * codeineMgPerMl;
  double get sugarG => totalLeanMl * sugarGramsPerMl;
  double get kcal => sugarG * kcalPerGramSugar;
  double get fatKg => kcal / kcalPerKgFat;
  int get hoursSedated => leanUses * sedatedHoursPerUse;
  double? get avgMl => volumeDoses == 0 ? null : totalLeanMl / volumeDoses;
  double? get avgCost => costedUses == 0 ? null : realCostTotal / costedUses;
  double get spentYearPace => spent30 * 365 / 30;
  int? get usePct =>
      trackedDays == 0 ? null : (useDays * 100 / trackedDays).round();
  int? get windowPct =>
      leanUses == 0 ? null : (windowUses * 100 / leanUses).round();
  double? get weightChangeKg =>
      weights.length < 2 ? null : weights.last.kg - weights.first.kg;

  static String _n(num v) => NumberFormat.decimalPattern('en_IN').format(v);
  static String _kg(double v) => '${v.toStringAsFixed(1)} kg';
  static String _days(int v) => v == 1 ? '1 day' : '${_n(v)} days';
  static String _times(int v) => v == 1 ? 'once' : '${_n(v)} times';

  /// Template tokens with a value only when the number means something.
  /// A fact whose template needs a missing token falls back to its text.
  Map<String, String> get values {
    final out = <String, String>{};
    if (totalLeanMl > 0) {
      out['totalMl'] = totalLeanMl >= 1000
          ? '${(totalLeanMl / 1000).toStringAsFixed(1)} litres'
          : '${totalLeanMl.round()} ml';
      out['codeineMg'] = codeineMg >= 1000
          ? '${(codeineMg / 1000).toStringAsFixed(1)} g'
          : '${_n(codeineMg.round())} mg';
      out['sugarG'] = sugarG >= 1000
          ? '${(sugarG / 1000).toStringAsFixed(1)} kg'
          : '${_n(sugarG.round())} g';
      out['kcal'] = '${_n(kcal.round())} kcal';
      if (fatKg >= 0.1) out['fatKg'] = _kg(fatKg);
    }
    final avg = avgMl;
    if (avg != null) {
      out['avgMl'] = '${avg.round()} ml';
      if (avg >= labelDailyMaxMl * 1.5) {
        out['labelTimes'] = '${(avg / labelDailyMaxMl).toStringAsFixed(1)}x';
      }
    }
    if (spentTotal >= 1) out['spentTotal'] = money(spentTotal);
    if (spent30 >= 1) {
      out['spent30'] = money(spent30);
      out['spentYearPace'] = money(spentYearPace);
    }
    if (savedTotal >= 1) out['savedTotal'] = money(savedTotal);
    if (avgCost != null) {
      out['avgCost'] = money(avgCost!);
      out['costedUses'] = costedUses == 1 ? '1 use' : '${_n(costedUses)} uses';
    }
    if (leanUses > 0) {
      out['leanUses'] = _n(leanUses);
      out['hoursSedated'] = '${_n(hoursSedated)} hours';
      out['daysSedated'] = hoursSedated >= 24
          ? '${(hoursSedated / 24).toStringAsFixed(1)} full days'
          : '$hoursSedated hours';
      if (windowPct != null && windowUses > 0) {
        out['windowPct'] = '$windowPct%';
        out['windowLabel'] = windowLabel;
      }
    }
    if (lateNightUses > 0) out['lateNightUses'] = _n(lateNightUses);
    if (useDays > 0 && trackedDays > 0) {
      out['useDays'] = _days(useDays);
      out['trackedDays'] = _days(trackedDays);
      out['usePct'] = '${usePct!}%';
    }
    if (benzoMixDays > 0) out['benzoMixDays'] = _times(benzoMixDays);
    if (alcoholMixDays > 0) out['alcoholMixDays'] = _times(alcoholMixDays);
    if (daysSinceFirstUse != null && daysSinceFirstUse! >= 3) {
      out['daysSinceFirstUse'] = _n(daysSinceFirstUse!);
    }
    if (longestStreakDays > 0) {
      out['longestStreak'] = _days(longestStreakDays);
      out['streak'] = _days(streakDays);
    }
    final change = weightChangeKg;
    if (change != null) {
      out['weightFirst'] = _kg(weights.first.kg);
      out['weightFirstDate'] = DateFormat(
        'd MMM yyyy',
      ).format(weights.first.at.toLocal());
      out['weightNow'] = _kg(weights.last.kg);
      out['weightChange'] = change.abs() < 0.05
          ? 'no change'
          : '${change > 0 ? 'up' : 'down'} ${_kg(change.abs())}';
    }
    return out;
  }
}

final _token = RegExp(r'\{(\w+)\}');

/// Fills [template] when every token has a value, else returns null.
String? fillTemplate(String template, Map<String, String> values) {
  for (final match in _token.allMatches(template)) {
    if (!values.containsKey(match.group(1))) return null;
  }
  return template.replaceAllMapped(_token, (m) => values[m.group(1)]!);
}

/// The fact as he sees it: personal when his data allows, generic otherwise.
String renderFact(RealityFact fact, RealityStats stats) {
  final template = fact.template;
  if (template == null) return fact.text;
  return fillTemplate(template, stats.values) ?? fact.text;
}

/// True when this fact is showing his own numbers right now.
bool isPersonal(RealityFact fact, RealityStats stats) =>
    fact.template != null && fillTemplate(fact.template!, stats.values) != null;
