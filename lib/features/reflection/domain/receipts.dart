import 'package:intl/intl.dart';

import '../../companion/domain/companion_state.dart';
import '../../letters/domain/future_letter.dart';
import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import '../../recovery/domain/risk_window.dart';
import 'life_insights.dart';
import 'promise_ledger.dart';
import 'reflection_models.dart';
import 'suspicion.dart';

/// Receipts: his own numbers thrown back at him. Built only from what the app
/// already holds. Every line carries its numbers and dates; when the data is
/// thin a section says so instead of guessing.
enum Verdict { thinData, notImproving, flat, improving }

class ReceiptSection {
  const ReceiptSection({
    required this.id,
    required this.title,
    required this.lines,
    this.credit = false,
  });

  final String id;
  final String title;
  final List<String> lines;

  /// True for "credit where it's earned" sections.
  final bool credit;
}

class Receipts {
  const Receipts({
    required this.verdict,
    required this.headline,
    required this.verdictLines,
    required this.sections,
    required this.suspicion,
    required this.slipsLast14,
    required this.slipsPrior14,
  });

  final Verdict verdict;
  final String headline;
  final List<String> verdictLines;
  final List<ReceiptSection> sections;
  final SuspicionReport suspicion;
  final int slipsLast14;
  final int slipsPrior14;
}

class ReceiptInputs {
  const ReceiptInputs({
    required this.events,
    required this.window,
    required this.now,
    required this.lastDose,
    required this.longestStreakDays,
    this.dailySpend = 0,
    this.moneyKept = 0,
    this.companion = const CompanionState(),
    this.letters = const [],
    this.content = const ReflectionContent(),
    this.settings = const ReflectionSettings(),
  });

  final List<RecoveryEvent> events;
  final RiskWindow window;
  final DateTime now;
  final DateTime lastDose;
  final int longestStreakDays;
  final double dailySpend;

  /// Money kept by clean time (the dashboard's MONEY SAVED).
  final double moneyKept;
  final CompanionState companion;
  final List<FutureLetter> letters;
  final ReflectionContent content;
  final ReflectionSettings settings;
}

final _dm = DateFormat('d MMM');
final _rupees = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);
String _q(String s, [int max = 140]) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length > max ? '${t.substring(0, max - 1)}…' : t;
}

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

RelapseType _type(RecoveryEvent e) =>
    RelapseTypeLabel.fromName(e.metadata['relapseType']) ??
    RelapseType.fullLean;

Receipts computeReceipts(ReceiptInputs i) {
  final tone = i.settings.tone;
  final now = i.now;
  final slips =
      i.events.where((e) => e.type == RecoveryEventType.relapse).toList()
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  bool within(RecoveryEvent e, DateTime from, DateTime to) =>
      !e.timestamp.isBefore(from) && e.timestamp.isBefore(to);
  final d14 = now.subtract(const Duration(days: 14));
  final d28 = now.subtract(const Duration(days: 28));
  final d30 = now.subtract(const Duration(days: 30));
  final last14 = slips.where((e) => within(e, d14, now)).length;
  final prior14 = slips.where((e) => within(e, d28, d14)).length;
  final suspicion = computeSuspicion(
    events: i.events,
    window: i.window,
    content: i.content,
    settings: i.settings,
    now: now,
  );
  final cleanDays = now.difference(i.lastDose).inDays;
  final sections = <ReceiptSection>[];

  // Verdict.
  final verdictLines = <String>[];
  Verdict verdict;
  if (suspicion.trackedDays < 7 && slips.isEmpty) {
    verdict = Verdict.thinData;
    verdictLines.add(
      'Thin data: ${_plural(suspicion.trackedDays, 'day')} tracked, no slips logged. Nothing to judge yet — which also means nothing to brag about.',
    );
  } else if ((last14 >= prior14 && last14 > 0) ||
      suspicion.level == SuspicionLevel.high) {
    verdict = Verdict.notImproving;
    verdictLines.add(
      '$last14 ${last14 == 1 ? 'slip' : 'slips'} in the last 14 days (${_dm.format(d14)}–${_dm.format(now)}) vs $prior14 in the 14 before.',
    );
    if (suspicion.level == SuspicionLevel.high) {
      verdictLines.add(
        'And the silence says the real number is probably higher.',
      );
    }
  } else if (last14 < prior14) {
    verdict = suspicion.level == SuspicionLevel.medium
        ? Verdict.flat
        : Verdict.improving;
    verdictLines.add(
      '$last14 ${last14 == 1 ? 'slip' : 'slips'} in the last 14 days vs $prior14 in the 14 before. That is a real drop.',
    );
    if (verdict == Verdict.flat) {
      verdictLines.add(
        'But you also went quiet. Fewer logged slips only counts if you\'re logging.',
      );
    }
  } else {
    verdict = suspicion.level.index >= SuspicionLevel.medium.index
        ? Verdict.flat
        : Verdict.improving;
    verdictLines.add(
      'No slips logged in 28 days. Clean ${_plural(cleanDays, 'day')} on the counter.',
    );
    if (verdict == Verdict.flat) {
      verdictLines.add(
        'The silence makes that hard to believe. Read the suspicion receipts below.',
      );
    }
  }
  final headline = switch (verdict) {
    Verdict.thinData => tone.say(
      'NOT ENOUGH DATA TO LIE TO',
      'NOT ENOUGH DATA YET',
    ),
    Verdict.notImproving => tone.say(
      'YOU ARE NOT IMPROVING',
      'NOT IMPROVING YET',
    ),
    Verdict.flat => tone.say(
      'FLAT. THE NUMBERS DON\'T BACK YOU.',
      'NOT CLEARLY BETTER',
    ),
    Verdict.improving => tone.say('IMPROVING. EARNED, NOT GIVEN.', 'IMPROVING'),
  };

  // Money burned.
  final recent = slips.where((e) => !e.timestamp.isBefore(d30)).toList();
  final costByType = <RelapseType, double>{};
  final countByType = <RelapseType, int>{};
  var uncosted = 0;
  for (final e in recent) {
    final t = _type(e);
    countByType[t] = (countByType[t] ?? 0) + 1;
    final cost = e.metadata['cost'];
    if (cost is num && cost > 0) {
      costByType[t] = (costByType[t] ?? 0) + cost.toDouble();
    } else {
      uncosted++;
    }
  }
  final money = <String>[];
  if (recent.isEmpty) {
    money.add(
      'No slips logged in the last 30 days, so no money burned on record.',
    );
  } else {
    final total = costByType.values.fold<double>(0, (a, b) => a + b);
    for (final entry in costByType.entries) {
      money.add(
        '${_rupees.format(entry.value)} on ${entry.key.label} (30 days).',
      );
    }
    if (total > 0) {
      money.add('Logged total: ${_rupees.format(total)} in 30 days.');
    }
    if (uncosted > 0) {
      money.add(
        i.dailySpend > 0
            ? '${_plural(uncosted, 'slip')} with no ₹ logged. At your own ${_rupees.format(i.dailySpend)}/day that\'s about ${_rupees.format(uncosted * i.dailySpend)} more (estimate).'
            : '${_plural(uncosted, 'slip')} with no ₹ logged. You can\'t fix a number you refuse to look at.',
      );
    }
  }
  sections.add(
    ReceiptSection(
      id: 'money',
      title: tone.say('MONEY BURNED', 'MONEY SPENT'),
      lines: money,
    ),
  );

  // Slips and days lost.
  DateTime monthStart(DateTime t, int back) =>
      DateTime(t.year, t.month - back, 1);
  final thisMonth = slips
      .where(
        (e) =>
            within(e, monthStart(now, 0), now.add(const Duration(seconds: 1))),
      )
      .length;
  final lastMonth = slips
      .where((e) => within(e, monthStart(now, 1), monthStart(now, 0)))
      .length;
  final lost = recent.fold<int>(
    0,
    (s, e) => s + ((e.metadata['streakLost'] as num?)?.toInt() ?? 0),
  );
  final mixed = recent
      .where((e) => _type(e) == RelapseType.leanPlusAlcohol)
      .length;
  final slipLines = <String>[
    '${DateFormat('MMMM').format(now)}: ${_plural(thisMonth, 'slip')}. ${DateFormat('MMMM').format(monthStart(now, 1))}: $lastMonth.',
    if (lost > 0)
      '${_plural(lost, 'clean day')} thrown away by slips in the last 30 days.',
    if (countByType.isNotEmpty)
      'By type (30 days): ${countByType.entries.map((e) => '${e.key.label} ×${e.value}').join(', ')}.',
    if (mixed > 0)
      tone.say(
        '$mixed mixed ${mixed == 1 ? 'slip' : 'slips'} (lean + alcohol). That\'s the combination that stops breathing.',
        '$mixed mixed ${mixed == 1 ? 'slip' : 'slips'} (lean + alcohol) — the riskiest combination.',
      ),
    if (slips.isNotEmpty)
      'Last slip: ${DateFormat('d MMM, HH:mm').format(slips.last.timestamp.toLocal())}.',
  ];
  sections.add(ReceiptSection(id: 'slips', title: 'SLIPS', lines: slipLines));

  // When it happens.
  final when = <String>[];
  if (slips.length >= 3) {
    final hours = <int, int>{};
    for (final e in slips) {
      final h = e.timestamp.toLocal().hour;
      hours[h] = (hours[h] ?? 0) + 1;
    }
    final top = hours.entries.reduce((a, b) => b.value > a.value ? b : a);
    final inWindow = slips
        .where((e) => i.window.contains(e.timestamp.toLocal()))
        .length;
    when.add(
      '${top.value} of ${slips.length} slips hit at ${top.key.toString().padLeft(2, '0')}:00–${top.key.toString().padLeft(2, '0')}:59.',
    );
    when.add(
      '$inWindow of ${slips.length} landed inside your ${i.window.label} window.',
    );
  } else {
    when.add(
      'Only ${_plural(slips.length, 'slip')} logged — too few to call an hour. Thin data.',
    );
  }
  final cravings = i.events
      .where((e) => e.type == RecoveryEventType.craving)
      .toList();
  if (cravings.length >= 3) {
    final hours = <int, int>{};
    for (final e in cravings) {
      final h = e.timestamp.toLocal().hour;
      hours[h] = (hours[h] ?? 0) + 1;
    }
    final top = hours.entries.reduce((a, b) => b.value > a.value ? b : a);
    when.add(
      'Cravings peak at ${top.key.toString().padLeft(2, '0')}:00 (${top.value} of ${cravings.length} logged).',
    );
  }
  sections.add(
    ReceiptSection(id: 'when', title: 'WHEN IT GETS YOU', lines: when),
  );

  // Triggers, profile and substances.
  final triggerCounts = <String, int>{};
  for (final e in slips) {
    final tags = e.metadata['contextTags'];
    if (tags is List) {
      for (final t in tags.whereType<String>()) {
        triggerCounts[t] = (triggerCounts[t] ?? 0) + 1;
      }
    }
  }
  for (final e in cravings) {
    final t = e.metadata['trigger'];
    if (t is String && t.isNotEmpty && t != 'Other') {
      triggerCounts[t] = (triggerCounts[t] ?? 0) + 1;
    }
  }
  final topTriggers =
      (triggerCounts.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value)))
          .take(3);
  final profile = <String>[
    if (topTriggers.isNotEmpty)
      'Top triggers in your logs: ${topTriggers.map((e) => '${e.key} ×${e.value}').join(', ')}.',
    if (i.companion.triggers.isNotEmpty)
      'You told the app your triggers are: ${i.companion.triggers.join(', ')}. You already know. Knowing isn\'t the problem.',
    if (i.companion.substances.isNotEmpty)
      'You said you use: ${i.companion.substances.map((s) => s.label).join(', ')}.',
    if (i.companion.heavyAlcohol)
      'You said you drink heavily. With codeine, that is the combination that kills.',
  ];
  if (profile.isEmpty) {
    profile.add(
      'No triggers logged or set yet. Thin data — tag the next craving.',
    );
  }
  sections.add(
    ReceiptSection(id: 'triggers', title: 'WHAT SETS YOU OFF', lines: profile),
  );

  // Zones.
  final zoneVisits = i.events
      .where(
        (e) =>
            e.type == RecoveryEventType.zoneEntry && !e.timestamp.isBefore(d30),
      )
      .toList();
  if (zoneVisits.isNotEmpty) {
    final names = <String, int>{};
    for (final z in zoneVisits) {
      final n = (z.metadata['zoneName'] ?? 'Zone').toString();
      names[n] = (names[n] ?? 0) + 1;
    }
    final top = names.entries.reduce((a, b) => b.value > a.value ? b : a);
    final afterZone = recent
        .where(
          (s) => zoneVisits.any(
            (z) =>
                !s.timestamp.isBefore(z.timestamp) &&
                s.timestamp.difference(z.timestamp) <= const Duration(hours: 3),
          ),
        )
        .length;
    sections.add(
      ReceiptSection(
        id: 'zones',
        title: 'DANGER ZONES',
        lines: [
          '${_plural(zoneVisits.length, 'danger-zone visit')} in 30 days. Most: ${top.key} (×${top.value}).',
          if (afterZone > 0)
            '$afterZone of ${recent.length} slips came within 3 h of entering a zone. You walked into it.',
        ],
      ),
    );
  }

  // Plans he wrote and then broke.
  final plans =
      i.companion.slips.where((s) => s.ifThen.trim().isNotEmpty).toList()
        ..sort((a, b) => b.at.compareTo(a.at));
  final planLines = <String>[];
  for (final p in plans.take(3)) {
    final after = slips.where((e) => e.timestamp.isAfter(p.at)).toList();
    planLines.add(
      after.isEmpty
          ? 'On ${_dm.format(p.at)} you planned: "${_q(p.ifThen, 100)}". No slip since. Keep it.'
          : 'On ${_dm.format(p.at)} you planned: "${_q(p.ifThen, 100)}". ${_plural(after.length, 'slip')} since, last ${_dm.format(after.last.timestamp.toLocal())}.',
    );
  }
  if (i.letters.isNotEmpty) {
    final newest = ([
      ...i.letters,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt))).first;
    final after = slips
        .where((e) => e.timestamp.isAfter(newest.createdAt))
        .length;
    planLines.add(
      'You wrote ${_plural(i.letters.length, 'note')} to your future self. Newest, ${_dm.format(newest.createdAt)}: "${_q(newest.text, 90)}"${after > 0 ? ' — $after ${after == 1 ? 'slip' : 'slips'} came after it.' : '.'}',
    );
  }
  if (planLines.isNotEmpty) {
    sections.add(
      ReceiptSection(id: 'plans', title: 'PLANS YOU WROTE', lines: planLines),
    );
  }

  // Promise ledger.
  final tally = tallyPromises(i.content.promises, now);
  if (i.content.promises.isNotEmpty) {
    final broken =
        i.content.promises
            .where((p) => p.status == PromiseStatus.broken)
            .toList()
          ..sort((a, b) => b.madeAt.compareTo(a.madeAt));
    sections.add(
      ReceiptSection(
        id: 'promises',
        title: 'PROMISE LEDGER',
        lines: [
          'Kept ${tally.kept}. Broken ${tally.broken}.${tally.unanswered > 0 ? ' Never checked: ${tally.unanswered} — dodging the question counts.' : ''}',
          for (final p in broken.take(3))
            'Broken, ${_dm.format(p.madeAt)}: "${_q(p.text, 100)}"',
        ],
      ),
    );
  }

  // His own words.
  final words = <String>[];
  final answers = [
    for (final e in i.content.entries)
      for (final a in e.answers)
        if (a.questionId != 'promise' && a.answer.trim().length >= 8)
          (at: e.createdAt, a: a, kind: e.kind),
  ]..sort((a, b) => b.at.compareTo(a.at));
  final seenQ = <String>{};
  for (final x in answers) {
    if (!seenQ.add(x.a.questionId)) continue;
    words.add(
      x.kind == ReflectionKind.autopsy && x.a.questionId == 'the_lie'
          ? 'On ${_dm.format(x.at.toLocal())}, after a slip, the lie was: "${_q(x.a.answer)}"'
          : 'On ${_dm.format(x.at.toLocal())} you wrote: "${_q(x.a.answer)}"',
    );
    if (words.length >= 4) break;
  }
  if (words.isNotEmpty) {
    sections.add(
      ReceiptSection(id: 'own_words', title: 'IN YOUR OWN WORDS', lines: words),
    );
  }

  // Fix-your-life receipts.
  for (final x in lifeReceiptSections(
    content: i.content,
    events: i.events,
    window: i.window,
    now: now,
    moneyKept: i.moneyKept,
    tone: tone,
  )) {
    sections.add(ReceiptSection(id: x.id, title: x.title, lines: x.lines));
  }

  // Credit where it's earned: only real, specific wins.
  final plan = tallyPlan(i.content.life, since: d14);
  final reached = i.content.life.milestones
      .where((m) => m.achievedAt != null && m.achievedAt!.isAfter(d30))
      .toList();
  final checks = i.events.where(
    (e) =>
        e.type == RecoveryEventType.cravingCheck && !e.timestamp.isBefore(d30),
  );
  final ridden = checks
      .where(
        (e) =>
            e.metadata['outcome'] == 'gone' || e.metadata['outcome'] == 'eased',
      )
      .length;
  final sos = i.events
      .where(
        (e) =>
            e.type == RecoveryEventType.sosComplete &&
            !e.timestamp.isBefore(d30),
      )
      .length;
  final credit = <String>[
    if (verdict == Verdict.improving && last14 < prior14)
      'Slips down from $prior14 to $last14 across two fortnights.',
    if (cleanDays >= 3 &&
        cleanDays >= i.longestStreakDays &&
        i.longestStreakDays > 0 &&
        suspicion.level.index < SuspicionLevel.medium.index)
      '$cleanDays clean days — your longest run on record.',
    if (ridden > 0)
      '${_plural(ridden, 'craving')} rechecked as gone or eased in 30 days. You rode them out.',
    if (sos > 0)
      '${_plural(sos, 'SOS session')} finished in 30 days instead of using.',
    if (tally.keptInARow >= 2) '${tally.keptInARow} promises kept in a row.',
    if (plan.done >= 3 && plan.done > plan.skipped)
      '${plan.done} plan blocks done in 14 days, more than you skipped.',
    for (final m in reached.take(3))
      'Milestone hit: ${m.title} (${_dm.format(m.achievedAt!.toLocal())}).',
  ];
  if (credit.isNotEmpty) {
    sections.add(
      ReceiptSection(
        id: 'credit',
        title: 'CREDIT, EARNED',
        lines: credit,
        credit: true,
      ),
    );
  }

  return Receipts(
    verdict: verdict,
    headline: headline,
    verdictLines: verdictLines,
    sections: sections,
    suspicion: suspicion,
    slipsLast14: last14,
    slipsPrior14: prior14,
  );
}
