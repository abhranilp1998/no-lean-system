import '../../../core/utils/formatters.dart';
import '../../cravings/domain/urge_ride.dart';
import '../../recovery/domain/notification_policy.dart';
import '../../recovery/domain/recovery_event.dart';
import 'reality_notifications.dart';
import 'reality_stats.dart';
import 'recovery_receipts.dart';

const adaptiveCravingDelay = Duration(minutes: 15);
const adaptiveCravingDelivery = Duration(minutes: 45);
const dailyReceiptDelivery = Duration(minutes: 45);
const adaptiveCheckInAction = 'recovery_check_in';
const adaptiveReceiptAction = 'recovery_receipt';
const adaptiveRecheckPrefix = 'recovery_recheck:';

bool isAdaptiveNoticeAction(String action) =>
    action == adaptiveCheckInAction ||
    action == adaptiveReceiptAction ||
    action.startsWith(adaptiveRecheckPrefix) &&
        action.length > adaptiveRecheckPrefix.length;

/// An unresolved strong craving takes priority over nearby routine reminders.
class StrongCravingNotice {
  const StrongCravingNotice({
    required this.event,
    required this.intensity,
    required this.outcomes,
  });

  final RecoveryEvent event;
  final int intensity;
  final ReceiptCount outcomes;

  DateTime get opens => event.timestamp.add(adaptiveCravingDelay);
  DateTime get expires => opens.add(adaptiveCravingDelivery);

  String get body {
    final evidence = outcomes.total >= 3
        ? '${outcomes.count} of ${outcomes.total} past urges this strong were followed by a logged slip within 3 hours. '
        : '';
    return '$intensity/10 and no follow-up yet. ${evidence}Rate it again. Make the next move deliberate.';
  }
}

StrongCravingNotice? planStrongCravingNotice(
  List<RecoveryEvent> events,
  DateTime now,
  NotificationPrefs prefs,
) {
  RecoveryEvent? latest;
  for (final event in events) {
    if (event.type != RecoveryEventType.craving ||
        event.timestamp.isAfter(now)) {
      continue;
    }
    if (latest == null || event.timestamp.isAfter(latest.timestamp)) {
      latest = event;
    }
  }
  if (latest == null) return null;
  final craving = latest;
  final intensity = craving.metadata['intensity'];
  if (intensity is! int || intensity < 8) return null;
  final answered = events.any(
    (e) =>
        !e.timestamp.isAfter(now) &&
        ((e.type == RecoveryEventType.cravingCheck &&
                e.metadata['cravingId'] == craving.id) ||
            (e.timestamp.isAfter(craving.timestamp) &&
                (isLeanUse(e) ||
                    e.type == RecoveryEventType.sosStart ||
                    e.type == RecoveryEventType.cleanCheckIn))),
  );
  if (answered) return null;

  final notice = StrongCravingNotice(
    event: craving,
    intensity: intensity,
    outcomes: cravingOutcomes(events, now),
  );
  if (!now.isBefore(notice.expires) ||
      prefs.inQuietHours(notice.opens.toLocal()) ||
      prefs.inQuietHours(now.toLocal()) && !now.isBefore(notice.opens)) {
    return null;
  }
  return notice;
}

/// Facts and week-one copy yield to the adaptive check-in when their useful
/// windows overlap. Keep answered windows reserved for the rest of the day.
List<RealityNotice> withoutOverlappingReceipts(
  List<RealityNotice> daily,
  List<AmbushDay> evenings,
  StrongCravingNotice? urge,
) => [
  for (final notice in daily)
    if (!evenings.any((day) {
          final date = DateTime.parse(day.date);
          DateTime at(int minute) =>
              DateTime(date.year, date.month, date.day, 0, minute);
          return notice.at.isBefore(at(day.endMinute)) &&
              notice.at.add(dailyReceiptDelivery).isAfter(at(day.startMinute));
        }) &&
        (urge == null ||
            !notice.at.isBefore(urge.expires) ||
            !notice.at.add(dailyReceiptDelivery).isAfter(urge.opens)))
      notice,
];

/// Evidence and a next move for the screen reached from the check-in. Urge
/// outcomes are self-reported in the same way as the existing What Worked card.
String checkInCoaching(DangerHours? hours, WhatWorkedStats worked) {
  final top = worked.top;
  final evidence = hours != null && hours.sample >= 3
      ? '${hours.hits} of ${hours.sample} recent logged slips landed in ${hours.label}.'
      : 'Put an honest answer on the record.';
  final action = top == null || top.passed + top.eased == 0
      ? 'Pick one move now. Step away from the purchase, open SOS, or take a short walk if you’re sober and steady.'
      : '${top.activity.label} eased or passed ${top.passed + top.eased} of ${top.total} logged urges. Decide when to repeat it.';
  return '$evidence\n\n$action';
}

String localNoticeDate(DateTime time) => dateKey(time.toLocal());
