import '../../recovery/domain/risk_window.dart';
import 'friend_lines.dart';
import 'reality_facts.dart';
import 'receipts.dart';
import 'recovery_receipts.dart';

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
/// fact, odd days an AP line (substance-free wording only). With [receipts]
/// (each must have [Receipt.notifyText]), they join the rotation: fact, AP
/// line, receipt. Skipped days don't break the rotation, because it is keyed
/// to the date. Receipt text never quotes his notes or names a place.
List<RealityNotice> planRealityNotices({
  required DateTime now,
  required RiskWindow window,
  bool Function(DateTime at)? muted,
  bool includeFriendLines = false,
  String? friendName,
  bool Function(DateTime at)? daySeven,
  List<Receipt> receipts = const [],
}) {
  final facts = notifiableFacts;
  final friends = friendLinesFor(FriendPlace.notification);
  final mine = receipts.where((r) => r.notifyText != null).toList();
  if (facts.isEmpty &&
      !(includeFriendLines && friends.isNotEmpty) &&
      mine.isEmpty) {
    return const [];
  }
  // Slot order per day: fact, AP line, receipt (those available).
  final slots = <String>[
    if (facts.isNotEmpty) 'fact',
    if (includeFriendLines && friends.isNotEmpty) 'friend',
    if (mine.isNotEmpty) 'receipt',
  ];
  final minute = realityNoticeMinute(window);
  DateTime scheduledOn(DateTime day) {
    final adjusted = day.weekday == DateTime.sunday
        ? sundayCheckInMinute(minute)
        : minute;
    return DateTime(day.year, day.month, day.day, 0, adjusted);
  }

  var day = DateTime(now.year, now.month, now.day);
  if (!scheduledOn(day).isAfter(now)) {
    day = DateTime(day.year, day.month, day.day + 1);
  }
  final out = <RealityNotice>[];
  for (var i = 0; i < realityNoticeDays; i++) {
    final at = scheduledOn(DateTime(day.year, day.month, day.day + i));
    if (muted?.call(at) ?? false) continue;
    // Day number since epoch keeps neighbouring days on different facts.
    final dayNumber = DateTime.utc(
      at.year,
      at.month,
      at.day,
    ).difference(DateTime.utc(2020)).inDays;
    if (daySeven?.call(at) ?? false) {
      out.add(
        RealityNotice(
          id: realityNoticeFirstId + i,
          at: at,
          factId: 'week_one',
          body:
              'Two or more of your past runs ended shortly after day seven. Check your record before tonight.',
        ),
      );
      continue;
    }
    if (at.weekday == DateTime.sunday) {
      final hard = facts.where((fact) => fact.hard).toList();
      final sunday = hard[dayNumber % hard.length];
      out.add(
        RealityNotice(
          id: realityNoticeFirstId + i,
          at: at,
          factId: sunday.id,
          body: sunday.notifyText!,
        ),
      );
      continue;
    }
    final slot = slots[dayNumber % slots.length];
    if (slot == 'receipt') {
      final r = mine[(dayNumber ~/ slots.length) % mine.length];
      out.add(
        RealityNotice(
          id: realityNoticeFirstId + i,
          at: at,
          factId: r.id,
          body: r.notifyText!,
        ),
      );
      continue;
    }
    if (slot == 'friend') {
      final line = friends[(dayNumber ~/ slots.length) % friends.length];
      out.add(
        RealityNotice(
          id: realityNoticeFirstId + i,
          at: at,
          factId: line.id,
          body: '${line.text} ${friendSignLine(friendName)}',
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
