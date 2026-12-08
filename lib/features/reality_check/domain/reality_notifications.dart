import '../../recovery/domain/risk_window.dart';
import 'friend_lines.dart';
import 'reality_facts.dart';

/// Notification ids 840–846: one reality-check fact per day for the next 7
/// days. Rescheduled on every app start and settings change, so the facts
/// keep rotating. Free in every open branch (checked 8 Dec 2026).
const realityNoticeFirstId = 840;
const realityNoticeDays = 7;
const realityNoticeLastId = realityNoticeFirstId + realityNoticeDays - 1;

/// Neutral title. The body never names a substance (see [RealityFact.notifyText]).
const realityNoticeTitle = 'Reality check';

class RealityNotice {
  const RealityNotice({
    required this.id,
    required this.at,
    required this.factId,
    required this.body,
  });

  final int id;
  final DateTime at;
  final String factId;
  final String body;
}

/// Facts allowed in a notification: only those with substance-free wording.
List<RealityFact> get notifiableFacts =>
    realityFacts.where((f) => f.notifyText != null).toList();

/// Minute of day inside the risk window: 40% of the way through it, the
/// stretch where the window alerts are quietest.
int realityNoticeMinute(RiskWindow window) =>
    (window.startMinutes + window.durationMinutes * 2 ~/ 5) % (24 * 60);

/// Plans the next [realityNoticeDays] notices strictly after [now]. A notice
/// that falls in quiet hours is skipped ([muted] returns true).
///
/// With [includeFriendLines], notices alternate by calendar day: even days a
/// fact, odd days an AP line (substance-free wording only). Skipped days
/// don't break the alternation, because it is keyed to the date.
List<RealityNotice> planRealityNotices({
  required DateTime now,
  required RiskWindow window,
  bool Function(DateTime at)? muted,
  bool includeFriendLines = false,
  String? friendName,
}) {
  final facts = notifiableFacts;
  final friends = friendLinesFor(FriendPlace.notification);
  if (facts.isEmpty && !(includeFriendLines && friends.isNotEmpty)) {
    return const [];
  }
  final minute = realityNoticeMinute(window);
  var day = DateTime(now.year, now.month, now.day);
  var first = DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
  if (!first.isAfter(now)) {
    day = day.add(const Duration(days: 1));
    first = DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
  }
  final out = <RealityNotice>[];
  for (var i = 0; i < realityNoticeDays; i++) {
    final at = DateTime(
      first.year,
      first.month,
      first.day + i,
      first.hour,
      first.minute,
    );
    if (muted?.call(at) ?? false) continue;
    // Day number since epoch keeps neighbouring days on different facts.
    final dayNumber = DateTime.utc(
      at.year,
      at.month,
      at.day,
    ).difference(DateTime.utc(2020)).inDays;
    if (includeFriendLines &&
        friends.isNotEmpty &&
        (dayNumber.isOdd || facts.isEmpty)) {
      final line = friends[(dayNumber ~/ 2) % friends.length];
      out.add(
        RealityNotice(
          id: realityNoticeFirstId + i,
          at: at,
          factId: line.id,
          body: '${line.text} — ${friendSignature(friendName)}',
        ),
      );
      continue;
    }
    final fact = facts[dayNumber % facts.length];
    out.add(
      RealityNotice(
        id: realityNoticeFirstId + i,
        at: at,
        factId: fact.id,
        body: fact.notifyText!,
      ),
    );
  }
  return out;
}
