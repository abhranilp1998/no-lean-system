/// =====================================================================
/// RECEIPTS: his own record, thrown back at him.
///
/// Every receipt is computed live on the phone from the app's own history
/// (events, notes to self, daily spend). Nothing is bundled with the app and
/// nothing leaves the phone. A receipt is emitted only when his data clears
/// its minimum threshold, so every sentence is literally true.
///
/// Rules:
///   - Facts about him, not insults. No name-calling.
///   - [Receipt.notifyText] must never name a substance, never quote his
///     notes and never name a place or tag. Private mode still swaps the
///     posted text for the neutral reminder.
///   - "Use" means a lean use (see [isLeanUse]); benzo-only, alcohol-only
///     and "other" logs never count as one, and never break a clean run.
///   - Times follow when it happened (the event time), not when it was
///     logged.
///   - No phone numbers, no helplines.
/// =====================================================================
library;

import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../../core/utils/formatters.dart';
import '../../recovery/domain/recovery_event.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import '../../recovery/domain/risk_window.dart';
import 'reality_stats.dart';

/// Strongest first. The order is the order the deck deals them in.
enum ReceiptKind {
  hourCluster,
  sosWorks,
  fastReturn,
  cravingToUse,
  ownWords,
  worstWeekday,
  longestRun,
  brokenPledge,
  spend,
  mixing,
  silentEvenings,
  multiUseDays,
  lateNight,
  topTrigger,
  zoneToUse,

  /// Then vs now from his own body baseline (body_baseline.dart). In-app
  /// only: never after a log, never in a notification.
  body,
}

class Receipt {
  const Receipt({
    required this.id,
    required this.kind,
    required this.text,
    this.notifyText,
    this.afterLogText,
  });

  /// Stable per kind (own-words receipts: `own_words_0`..`own_words_2`), so
  /// the no-repeat rotation survives the numbers changing.
  final String id;
  final ReceiptKind kind;

  /// In-app wording. May quote his own notes.
  final String text;

  /// Notification wording: substance-free, no quotes, no places. Null when
  /// this receipt must never be sent as a notification.
  final String? notifyText;

  /// Plain, factual wording for right after he logs a use: no taunts, no
  /// quotes. Null when this receipt is not shown after a log.
  final String? afterLogText;
}

/// Something he wrote, with when he wrote it (notes to self).
typedef DatedWriting = ({String text, DateTime at});

/// Minimum data before each receipt may speak.
class ReceiptThresholds {
  static const clusterAllMin = 4; // last N all in one 2-hour band
  static const clusterSampleMin = 6; // or k of the last n (n >= 6)
  static const clusterShareMin = 0.4;
  static const fastReturnGapsMin = 4;
  static const cravingsMin = 4;
  static const cravingUsesMin = 3;
  static const sosMin = 3;
  static const weekdayUsesMin = 10;
  static const weekdayCountMin = 4;
  static const weekdayLift = 1.4;
  static const runMinDays = 2;
  static const pledgeDaysMin = 3;
  static const brokenPledgesMin = 2;
  static const silentEveningsMin = 5;
  static const multiUseDaysMin = 3;
  static const lateNightMin = 5;
  static const lateNightShare = 0.15;
  static const tagMin = 4;
  static const zoneUsesMin = 2;
  static const ownWordsMaxDays = 7;
  static const ownWordsMax = 3;
}

const _quoteMax = 70;
const _cravingToUse = Duration(hours: 3);
const _sosToUse = Duration(hours: 3);
const _zoneToUse = Duration(hours: 2);

/// Words that mark a resolution or a regret he later went back on.
final _vow = RegExp(
  r"\b(never|no more|last time|quit|stop (it|this|buying|using|now|spending)|(have|need|got|must|going) to stop|i'?ll stop|won'?t|will not|don'?t want|done with|i'?m done|i am done|promise|swear|enough|out of hand|losing money|wasting|not again|getting worse)\b",
  caseSensitive: false,
);

/// Notes that are never quoted back: profanity, slurs and abuse (English,
/// Hindi and Bengali transliteration), links.
final _unquotable = RegExp(
  r'(fuck|shit|bitch|nigg|cunt|asshole|bastard|slut|whore|retard|\bfag|\bdick|chut|madarch|bhench|behench|\bbc\b|\bmc\b|gaand|gandu|randi|harami|bokachoda|khanki|\bsala\b|\bsaala\b|http|www\.)',
  caseSensitive: false,
);

/// App feedback and logging chatter are not "his words" about using.
final _feedback = RegExp(
  r'\b(app|feedback|overlay|notification|bug|developer|widget|logging|logged|log|getdate|relapse data)\b',
  caseSensitive: false,
);

/// Notes about other people are not quoted (keeps friends' names out).
final _otherPeople = RegExp(
  r'\b(fren|friends?|bro|he|she|they|him|her|them)\b',
  caseSensitive: false,
);

/// A capitalised word after the first one, other than "I": likely a name
/// or a place, so the note is not quoted.
final _properNoun = RegExp(r"(?<=\s)(?!I\b|I'|OK\b)[A-Z][a-z]+");

/// Whether a note is safe and meaningful to quote back to him in the app.
bool quotableNote(String raw) {
  final t = raw.trim();
  return t.length >= 12 &&
      _vow.hasMatch(t) &&
      !_unquotable.hasMatch(t) &&
      !_feedback.hasMatch(t) &&
      !_otherPeople.hasMatch(t) &&
      !_properNoun.hasMatch(t);
}

/// Event types that count as "he showed up" in the risk window.
const _activity = {
  RecoveryEventType.pledge,
  RecoveryEventType.craving,
  RecoveryEventType.sosStart,
  RecoveryEventType.sosComplete,
  RecoveryEventType.relapse,
  RecoveryEventType.cleanCheckIn,
  RecoveryEventType.codeSession,
  RecoveryEventType.zoneEntry,
  RecoveryEventType.cravingCheck,
  RecoveryEventType.appUnlock,
};

String _hour(int h) {
  final n = h % 24;
  final twelve = n % 12 == 0 ? 12 : n % 12;
  return '$twelve ${n < 12 ? 'AM' : 'PM'}';
}

/// "between 7 and 9 PM", "between 11 PM and 1 AM".
String _band(int start, int hours) {
  final a = _hour(start);
  final b = _hour(start + hours);
  if (a.split(' ').last == b.split(' ').last) {
    return 'between ${a.split(' ').first} and $b';
  }
  return 'between $a and $b';
}

String _times(int n) => n == 1 ? 'once' : (n == 2 ? 'twice' : '$n times');

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

String _partOfDay(DateTime t) {
  final h = t.hour;
  if (h >= 22 || h < 4) return 'late at night';
  if (h >= 17) return 'in the evening';
  if (h >= 12) return 'in the afternoon';
  return 'in the morning';
}

String _after(Duration d) {
  final hours = d.inMinutes / 60;
  final h = math.max(1, hours.round());
  if (h < 24) return '${_plural(h, 'hour')} later';
  final days = (hours / 24).round();
  return '${_plural(days, 'day')} later';
}

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

/// Shortens a note to the sentence that holds the vow, at a word boundary.
String quoteOf(String raw) {
  final flat = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  final sentences = flat.split(RegExp(r'(?<=[.!?])\s+'));
  var s = sentences.firstWhere(_vow.hasMatch, orElse: () => flat).trim();
  s = s.replaceAll(RegExp(r'[.!?]+$'), '');
  if (s.length <= _quoteMax) return s;
  final cut = s.substring(0, _quoteMax);
  final space = cut.lastIndexOf(' ');
  return '${(space > 30 ? cut.substring(0, space) : cut).trim()}…';
}

/// Computes every receipt his data supports, strongest first.
List<Receipt> computeReceipts({
  required List<RecoveryEvent> events,
  required DateTime now,
  RiskWindow riskWindow = const RiskWindow.defaultWindow(),
  double spent30 = 0,
  double spentTotal = 0,
  List<DatedWriting> writings = const [],
  List<DateTime> additionalActivity = const [],
}) {
  final sorted = [...events]
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  final past = sorted
      .where((e) => !e.timestamp.toLocal().isAfter(now))
      .toList();
  final uses = past.where(isLeanUse).toList();
  final useTimes = uses.map((e) => e.timestamp.toLocal()).toList();
  final out = <Receipt>[];

  // Lean days: timed uses plus legacy date-only "not clean" summaries.
  final useDays = <DateTime>{for (final t in useTimes) _day(t)};
  for (final e in past) {
    if (e.type == RecoveryEventType.daySummary &&
        e.metadata['clean'] == false) {
      final d = DateTime.tryParse(e.metadata['date']?.toString() ?? '');
      if (d != null) useDays.add(_day(d));
    }
  }
  final days = useDays.toList()..sort();

  bool usedWithin(DateTime from, Duration window) =>
      useTimes.any((t) => !t.isBefore(from) && t.difference(from) <= window);

  // 1. Hour cluster ------------------------------------------------------
  if (useTimes.length >= ReceiptThresholds.clusterAllMin) {
    // Longest tail of recent uses that all sit in one 2-hour band.
    int? allStart;
    var allCount = 0;
    var allOverall = 0;
    // Bands start on an hour he actually used in, so 19:xx reads
    // "between 7 and 9 PM", not "between 6 and 8 PM".
    for (var h = 0; h < 24; h++) {
      if (!useTimes.reversed
          .take(ReceiptThresholds.clusterAllMin)
          .any((t) => t.hour == h)) {
        continue;
      }
      var k = 0;
      for (final t in useTimes.reversed) {
        final rel = (t.hour - h) % 24;
        if (rel < 2) {
          k++;
        } else {
          break;
        }
      }
      final inBand = useTimes.where((t) => (t.hour - h) % 24 < 2).length;
      // Ties: the band that also holds most of his uses overall.
      if (k > allCount || (k == allCount && k > 0 && inBand > allOverall)) {
        allCount = k;
        allStart = h;
        allOverall = inBand;
      }
    }
    final sample = useTimes.length > 20
        ? useTimes.sublist(useTimes.length - 20)
        : useTimes;
    var bestStart = 0;
    var best = 0;
    for (var h = 0; h < 24; h++) {
      if (!sample.any((t) => t.hour == h)) continue;
      final k = sample.where((t) => (t.hour - h) % 24 < 2).length;
      if (k > best) {
        best = k;
        bestStart = h;
      }
    }
    final overall = useTimes
        .where((t) => (t.hour - (allStart ?? bestStart)) % 24 < 2)
        .length;
    if (allCount >= ReceiptThresholds.clusterAllMin && allStart != null) {
      final band = _band(allStart, 2);
      final minutes =
          useTimes
              .skip(useTimes.length - allCount)
              .map((t) => (t.hour * 60 + t.minute - allStart! * 60) % 1440)
              .toList()
            ..sort();
      final firstAt = RiskWindow.formatMinutes(allStart * 60 + minutes.first);
      final lastAt = RiskWindow.formatMinutes(allStart * 60 + minutes.last);
      final exact = firstAt == lastAt ? firstAt : '$firstAt–$lastAt';
      final tail = overall > allCount && useTimes.length > allCount
          ? ' $overall of all ${useTimes.length} fall in that window.'
          : '';
      out.add(
        Receipt(
          id: 'hour_cluster',
          kind: ReceiptKind.hourCluster,
          text:
              'Your last $allCount uses were all $band.$tail Exact times: $exact. Tonight is no different.',
          notifyText:
              'Your last $allCount logged slips fell at $exact. Check in before that window.',
          afterLogText: 'Your last $allCount uses were all $band.',
        ),
      );
    } else if (sample.length >= ReceiptThresholds.clusterSampleMin &&
        best >= ReceiptThresholds.clusterAllMin &&
        best / sample.length >= ReceiptThresholds.clusterShareMin) {
      final band = _band(bestStart, 2);
      out.add(
        Receipt(
          id: 'hour_cluster',
          kind: ReceiptKind.hourCluster,
          text:
              '$best of your last ${sample.length} uses were $band. You know the hour. So does the habit.',
          notifyText:
              '$best of your last ${sample.length} slips were $band. You know the hour.',
          afterLogText: '$best of your last ${sample.length} uses were $band.',
        ),
      );
    }
  }

  // 2. Back within 2 days -----------------------------------------------
  if (days.length - 1 >= ReceiptThresholds.fastReturnGapsMin) {
    var fast = 0;
    for (var i = 1; i < days.length; i++) {
      if (days[i].difference(days[i - 1]).inDays <= 2) fast++;
    }
    final gaps = days.length - 1;
    if (fast * 2 >= gaps && fast >= ReceiptThresholds.fastReturnGapsMin) {
      out.add(
        Receipt(
          id: 'fast_return',
          kind: ReceiptKind.fastReturn,
          text:
              'After a use, you were back at it within 2 days $fast times out of $gaps. "Just once" has never been once.',
          notifyText:
              'After a slip, you went back within 2 days $fast times out of $gaps.',
          afterLogText:
              'After a use, you used again within 2 days $fast times out of $gaps.',
        ),
      );
    }
  }

  // 3. Craving logged, then used anyway ----------------------------------
  final cravings = past
      .where((e) => e.type == RecoveryEventType.craving)
      .map((e) => e.timestamp.toLocal())
      .toList();
  if (cravings.length >= ReceiptThresholds.cravingsMin) {
    final lost = cravings.where((t) => usedWithin(t, _cravingToUse)).length;
    if (lost >= ReceiptThresholds.cravingUsesMin &&
        lost * 3 >= cravings.length) {
      out.add(
        Receipt(
          id: 'craving_to_use',
          kind: ReceiptKind.cravingToUse,
          text:
              'You logged ${cravings.length} cravings. $lost times you used within 3 hours anyway. Logging it is not fighting it.',
          notifyText:
              'You logged ${cravings.length} cravings. $lost times you gave in within 3 hours.',
        ),
      );
    }
  }

  // 4. SOS works; skipping it doesn't ------------------------------------
  final sos = <DateTime>[];
  for (final e in past.where((e) => e.type == RecoveryEventType.sosStart)) {
    final t = e.timestamp.toLocal();
    if (t.add(_sosToUse).isAfter(now)) continue;
    if (sos.isEmpty || t.difference(sos.last) > const Duration(minutes: 5)) {
      sos.add(t);
    }
  }
  if (sos.length >= ReceiptThresholds.sosMin) {
    final after = sos.where((t) => usedWithin(t, _sosToUse)).length;
    final skipped = past
        .where(
          (e) =>
              isLeanUse(e) &&
              e.metadata['attemptedSos'] == false &&
              e.metadata['postSos'] != true,
        )
        .length;
    if (after * 5 <= sos.length) {
      final head = after == 0
          ? 'You opened SOS ${sos.length} times. Not once did you use in the 3 hours after.'
          : 'You opened SOS ${sos.length} times. Only $after of those ended in a use within 3 hours.';
      final tail = skipped >= 3
          ? ' $skipped of your uses came without even trying it.'
          : '';
      out.add(
        Receipt(
          id: 'sos_works',
          kind: ReceiptKind.sosWorks,
          text: '$head$tail It works when you press it.',
          afterLogText: after == 0
              ? 'You opened SOS ${sos.length} times. Not once did you use in the 3 hours after. Open it next time before, not after.'
              : 'You opened SOS ${sos.length} times. Only $after of those ended in a use within 3 hours.',
          notifyText: after == 0
              ? 'Every time you pressed SOS (${sos.length} times), you had no recorded slip in the next 3 hours. Press it.'
              : 'SOS: ${sos.length} times pressed, only $after slips after. Press it.',
        ),
      );
    }
  }

  // 5. His own words, then a use ----------------------------------------
  final said = <DatedWriting>[
    for (final e in past)
      if ((e.type == RecoveryEventType.relapse ||
              e.type == RecoveryEventType.craving) &&
          e.metadata['note'] is String &&
          quotableNote(e.metadata['note'] as String))
        (text: e.metadata['note'] as String, at: e.timestamp.toLocal()),
    for (final w in writings)
      if (quotableNote(w.text) && !w.at.isAfter(now)) w,
  ]..sort((a, b) => b.at.compareTo(a.at));
  final ownWords = <Receipt>[];
  final quoted = <String>{};
  for (final w in said) {
    if (ownWords.length >= ReceiptThresholds.ownWordsMax) break;
    final next = useTimes
        .where((t) => t.difference(w.at) > const Duration(hours: 1))
        .firstOrNull;
    if (next == null) continue;
    final gap = next.difference(w.at);
    if (gap.inDays > ReceiptThresholds.ownWordsMaxDays) continue;
    final quote = quoteOf(w.text);
    if (quote.length < 8 || !quoted.add(quote.toLowerCase())) continue;
    ownWords.add(
      Receipt(
        id: 'own_words_${ownWords.length}',
        kind: ReceiptKind.ownWords,
        text:
            'On ${DateFormat('d MMM, HH:mm').format(w.at.toLocal())} you wrote "$quote". Your next logged use was ${_after(gap)} (${DateFormat('d MMM, HH:mm').format(next)}). Decide what changes before the next repeat.',
      ),
    );
  }
  out.addAll(ownWords);

  // 6. Worst weekday -----------------------------------------------------
  if (useTimes.length >= ReceiptThresholds.weekdayUsesMin) {
    final counts = List<int>.filled(8, 0);
    for (final t in useTimes) {
      counts[t.weekday]++;
    }
    final ranked = [for (var d = 1; d <= 7; d++) d]
      ..sort((a, b) => counts[b].compareTo(counts[a]));
    final top = ranked.first;
    final avg = useTimes.length / 7;
    if (counts[top] >= ReceiptThresholds.weekdayCountMin &&
        counts[top] > counts[ranked[1]] &&
        counts[top] >= avg * ReceiptThresholds.weekdayLift) {
      final name = DateFormat('EEEE').format(DateTime(2024, 1, top));
      out.add(
        Receipt(
          id: 'worst_weekday',
          kind: ReceiptKind.worstWeekday,
          text:
              '$name is your worst day: ${counts[top]} uses, more than any other day. Plan this $name now, not at 7 PM.',
          notifyText:
              '$name is your worst day: ${counts[top]} slips. Plan this $name now.',
        ),
      );
    }
  }

  // 7. Longest clean run, and how it ended -------------------------------
  if (days.length >= 2) {
    var longest = 0;
    final ends = <DateTime>[];
    for (var i = 1; i < days.length; i++) {
      final run = days[i].difference(days[i - 1]).inDays - 1;
      if (run < ReceiptThresholds.runMinDays) continue;
      final broke = useTimes.where((t) => _day(t) == days[i]).firstOrNull;
      if (broke == null) continue;
      if (run > longest) {
        longest = run;
        ends
          ..clear()
          ..add(broke);
      } else if (run == longest) {
        ends.add(broke);
      }
    }
    final current = days.isEmpty ? 0 : _day(now).difference(days.last).inDays;
    if (longest >= ReceiptThresholds.runMinDays && current <= longest) {
      final last = ends.last;
      final when =
          '${DateFormat('EEEE').format(last)} ${_partOfDay(last)} (${DateFormat('d MMM, h:mm a').format(last)})';
      final text = ends.length > 1
          ? 'Your longest clean run is $longest days. You got there ${_times(ends.length)} and threw it away every time. Last time: a $when.'
          : 'Your longest clean run is $longest days. It ended on a $when.';
      out.add(
        Receipt(
          id: 'longest_run',
          kind: ReceiptKind.longestRun,
          text: text,
          afterLogText: 'Your record is $longest clean days.',
          notifyText:
              'Your record is $longest clean days. It ended on a ${DateFormat('EEEE').format(last)} ${_partOfDay(last)}. Beat it.',
        ),
      );
    }
  }

  // 8. Pledges broken the same day ---------------------------------------
  final pledgeDays = <DateTime, DateTime>{};
  for (final e in past.where((e) => e.type == RecoveryEventType.pledge)) {
    final t = e.timestamp.toLocal();
    pledgeDays.putIfAbsent(_day(t), () => t);
  }
  if (pledgeDays.length >= ReceiptThresholds.pledgeDaysMin) {
    final broken = pledgeDays.entries
        .where(
          (p) => useTimes.any((t) => _day(t) == p.key && !t.isBefore(p.value)),
        )
        .length;
    if (broken >= ReceiptThresholds.brokenPledgesMin) {
      out.add(
        Receipt(
          id: 'broken_pledge',
          kind: ReceiptKind.brokenPledge,
          text:
              'You pledged on ${pledgeDays.length} days not to buy. On $broken of them you used the same day.',
          notifyText:
              'You promised on ${pledgeDays.length} days. On $broken of them you did it anyway.',
        ),
      );
    }
  }

  // 9. Money -------------------------------------------------------------
  if (spent30 >= 1) {
    final total = spentTotal > spent30 + 0.5
        ? ' ${money(spentTotal)} since you started logging.'
        : '';
    out.add(
      Receipt(
        id: 'spend',
        kind: ReceiptKind.spend,
        text: '${money(spent30)} gone in the last 30 days.$total',
        notifyText: '${money(spent30)} gone in the last 30 days.$total',
        afterLogText: '${money(spent30)} spent in the last 30 days.$total',
      ),
    );
  }

  // 10. Mixing -----------------------------------------------------------
  final leanKeys = {for (final d in days) dateKey(d)};
  final mixDays = <DateTime>{};
  for (final e in past.where((e) => e.type == RecoveryEventType.relapse)) {
    final type = RelapseTypeLabel.fromName(e.metadata['relapseType']);
    final d = _day(e.timestamp.toLocal());
    if (type == RelapseType.leanPlusAlcohol) mixDays.add(d);
    if ((type == RelapseType.benzo || type == RelapseType.alcohol) &&
        leanKeys.contains(dateKey(d))) {
      mixDays.add(d);
    }
  }
  if (mixDays.isNotEmpty) {
    final list = mixDays.toList()..sort();
    final names = list.map((d) => DateFormat('EEE').format(d)).toList();
    final shown = names.length > 5
        ? '${names.sublist(names.length - 5).join(', ')} most recently'
        : names.join(', ');
    out.add(
      Receipt(
        id: 'mixing',
        kind: ReceiptKind.mixing,
        text:
            'You mixed on ${_plural(list.length, 'day')} ($shown). Codeine plus a benzo or alcohol is the combination that stops breathing.',
        afterLogText:
            'You mixed on ${_plural(list.length, 'day')}. If you feel very drowsy or your breathing slows, call your SOS contact or go to a hospital.',
        notifyText:
            'You doubled up on ${_plural(list.length, 'day')}. That combination is the one that stops breathing.',
      ),
    );
  }

  // 11. Silent risk evenings (last 30 days) ------------------------------
  if (past.isNotEmpty) {
    final first = _day(past.first.timestamp.toLocal());
    final active = <String>{};
    final activityTimes = [
      for (final e in past)
        if (_activity.contains(e.type)) e.timestamp,
      ...additionalActivity.where((at) => !at.isAfter(now)),
    ];
    for (final at in activityTimes) {
      final t = at.toLocal();
      if (!riskWindow.contains(t)) continue;
      // An overnight window belongs to the evening it started.
      final key =
          riskWindow.spansMidnight &&
              t.hour * 60 + t.minute < riskWindow.startMinutes
          ? dateKey(_day(t).subtract(const Duration(days: 1)))
          : dateKey(_day(t));
      active.add(key);
    }
    var silent = 0;
    var evenings = 0;
    for (var i = 1; i <= 30; i++) {
      final d = DateTime(now.year, now.month, now.day - i);
      final end = DateTime(
        d.year,
        d.month,
        d.day + (riskWindow.spansMidnight ? 1 : 0),
        0,
        riskWindow.endMinutes,
      );
      if (end.isAfter(now)) continue;
      if (d.isBefore(first)) break;
      evenings++;
      if (!active.contains(dateKey(d))) silent++;
    }
    if (silent >= ReceiptThresholds.silentEveningsMin) {
      out.add(
        Receipt(
          id: 'silent_evenings',
          kind: ReceiptKind.silentEvenings,
          text:
              'You went quiet on $silent of your last $evenings risk windows. No check-in, no craving logged, nothing. Silence is where it wins.',
          notifyText:
              '$silent of your last $evenings risk windows have no record. Check in tonight.',
        ),
      );
    }
  }

  // 12. Same-day repeats -------------------------------------------------
  final perDay = <DateTime, int>{};
  for (final t in useTimes) {
    perDay.update(_day(t), (n) => n + 1, ifAbsent: () => 1);
  }
  final multi = perDay.values.where((n) => n > 1).length;
  if (multi >= ReceiptThresholds.multiUseDaysMin) {
    final most = perDay.values.reduce(math.max);
    out.add(
      Receipt(
        id: 'multi_use_days',
        kind: ReceiptKind.multiUseDays,
        text:
            'On $multi days one wasn\'t enough: you went back the same day (up to $most times). That is not "in control".',
        notifyText:
            'On $multi days you went back for more the same day. One is never one.',
      ),
    );
  }

  // 13. Late night ------------------------------------------------------
  final late = useTimes.where((t) => t.hour >= 23 || t.hour < 4).length;
  if (late >= ReceiptThresholds.lateNightMin &&
      late >= useTimes.length * ReceiptThresholds.lateNightShare) {
    out.add(
      Receipt(
        id: 'late_night',
        kind: ReceiptKind.lateNight,
        text:
            '$late of your ${useTimes.length} uses were after 11 PM. When the evening is over, the habit starts its second shift.',
        notifyText:
            '$late of your slips were after 11 PM. Go to bed before the second shift.',
      ),
    );
  }

  // 14. His own tags ----------------------------------------------------
  final tags = <String, int>{};
  for (final e in past) {
    if (isLeanUse(e)) {
      for (final t in (e.metadata['contextTags'] as List?) ?? const []) {
        if (t is String && t.trim().isNotEmpty) {
          tags.update(t.trim(), (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
  }
  if (tags.isNotEmpty) {
    final ranked = tags.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (ranked.first.value >= ReceiptThresholds.tagMin) {
      final second = ranked.length > 1 && ranked[1].value >= 2
          ? ', then "${ranked[1].key}" (${ranked[1].value})'
          : '';
      out.add(
        Receipt(
          id: 'top_trigger',
          kind: ReceiptKind.topTrigger,
          text:
              'Your own tags on your uses: "${ranked.first.key}" ${ranked.first.value} times$second. You already know when it\'s coming.',
        ),
      );
    }
  }

  // 15. Danger zone, then a use -----------------------------------------
  final byZone = <String, (int, int)>{};
  for (final e in past.where((e) => e.type == RecoveryEventType.zoneEntry)) {
    final name = (e.metadata['zoneName'] as String?)?.trim() ?? '';
    if (name.isEmpty) continue;
    final hit = usedWithin(e.timestamp.toLocal(), _zoneToUse) ? 1 : 0;
    final prev = byZone[name] ?? (0, 0);
    byZone[name] = (prev.$1 + 1, prev.$2 + hit);
  }
  if (byZone.isNotEmpty) {
    final worst = byZone.entries.reduce(
      (a, b) => b.value.$2 > a.value.$2 ? b : a,
    );
    if (worst.value.$2 >= ReceiptThresholds.zoneUsesMin) {
      out.add(
        Receipt(
          id: 'zone_to_use',
          kind: ReceiptKind.zoneToUse,
          text:
              'You walked into ${worst.key} ${_times(worst.value.$1)}. ${worst.value.$2} of those ended in a use within 2 hours. Stop going there.',
        ),
      );
    }
  }

  // Strongest first (enum order); ties keep their computed order.
  final order = {for (var i = 0; i < out.length; i++) out[i]: i};
  out.sort((a, b) {
    final k = a.kind.index.compareTo(b.kind.index);
    return k != 0 ? k : order[a]!.compareTo(order[b]!);
  });
  return out;
}

/// Receipts allowed right after a logged use (factual wording only).
List<Receipt> afterLogReceipts(List<Receipt> all) =>
    all.where((r) => r.afterLogText != null).toList();

/// Receipts allowed in a notification.
List<Receipt> notifiableReceipts(List<Receipt> all) =>
    all.where((r) => r.notifyText != null).toList();
