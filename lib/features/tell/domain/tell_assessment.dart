import '../../cravings/domain/urge_ride.dart';
import '../../reality_check/domain/recovery_receipts.dart';
import '../../recovery/domain/mixing_alert.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import 'tell_classifier.dart';

/// A next move backed by logged observations when enough history is available.
String assessTell({
  required TellResult result,
  required DangerHours? hours,
  required WhatWorkedStats worked,
  required DateTime now,
  ReceiptCount? highCravings,
}) {
  return switch (result.kind) {
    TellKind.urgent =>
      'Get emergency help now. Ask someone nearby or your SOS contact to help get you to a hospital. Stay with the person who needs help.',
    TellKind.mixedUse when result.useType == null =>
      'Did you take these together? If yes, call your SOS contact and ask them to stay with you. For slow breathing or trouble staying awake, get emergency help at a hospital now.',
    TellKind.mixedUse when (result.hoursAgo ?? 0) >= mixingRecency.inHours =>
      'Tell your SOS contact what you took and when if you’re still feeling the effects. For slow breathing or trouble staying awake, get emergency help at a hospital now.',
    TellKind.mixedUse =>
      'Call your SOS contact now and tell them what you took and when. Mixing can slow breathing. Avoid taking more and have someone stay with you. If breathing is slow or it’s hard to stay awake, get emergency help at a hospital now.',
    TellKind.relapse => [
      if (result.useType == RelapseType.benzo ||
          result.useType == RelapseType.alcohol)
        'Choose the matching type when you review the log.'
      else
        'Write down what you took and when.',
      'If you feel unsafe, call your SOS contact. For slow breathing or trouble staying awake, get emergency help at a hospital now.',
    ].join(' '),
    TellKind.aboutToUse => _urgeReply(result, hours, worked, now, highCravings),
    TellKind.condition => [
      ...result.conditions.map(
        (condition) => switch (condition) {
          TellCondition.tired =>
            'Set up rest now. Put off any errand that could lead to using.',
          TellCondition.hungry =>
            'Pause for a meal or snack if you can eat safely.',
          TellCondition.tense =>
            'Change what you’re doing for ten minutes. If you’re sober and steady, step outside for a short walk.',
          TellCondition.isolated =>
            'Call someone you trust and ask them to stay on the phone for ten minutes.',
        },
      ),
      ?_windowEvidence(hours, now),
    ].join(' '),
    TellKind.feedback => '',
    TellKind.other => [
      'What happened just now? If it’s an urge, rate it. If you took something, review a use log.',
      ?_windowEvidence(hours, now),
    ].join(' '),
  };
}

String? _windowEvidence(DangerHours? hours, DateTime now) {
  if (hours == null || hours.hits < 3 || 2 * hours.hits < hours.sample) {
    return null;
  }
  final delta = (now.hour - hours.startHour) % 24;
  if (delta >= hours.hours && delta != 23) return null;
  final timing = delta == 23 ? ' starts within an hour' : ' is open now';
  return '${hours.hits} of ${hours.sample} recent logged slips fell in '
      '${hours.label}. That window$timing.';
}

String _urgeReply(
  TellResult result,
  DangerHours? hours,
  WhatWorkedStats worked,
  DateTime now,
  ReceiptCount? highCravings,
) {
  final top = worked.ranked
      .where((rank) => rank.activity != UrgeRideActivity.other)
      .firstOrNull;
  final activity = top != null && top.passRate >= .5 ? top.activity : null;
  final repeat = switch (activity) {
    UrgeRideActivity.walk => 'If you’re sober and steady, take a short walk.',
    UrgeRideActivity.call => 'Call someone and ask them to stay on the phone.',
    UrgeRideActivity.music => 'Put on music for ten minutes.',
    UrgeRideActivity.food => 'Get a snack if you can eat safely.',
    UrgeRideActivity.shower => 'If you’re sober and steady, take a shower.',
    UrgeRideActivity.breathing => 'Start the guided breathing.',
    UrgeRideActivity.other || null => null,
  };
  final activityEvidence = activity == null
      ? null
      : '${activity.label} coincided with relief in ${top!.passed + top.eased} of ${top.total} logged rides.';
  final strongEvidence =
      result.strongUrge && highCravings != null && highCravings.total >= 3
      ? '${highCravings.count} of ${highCravings.total} past cravings rated 8 or higher were followed by a logged use within 3 hours.'
      : null;
  return [
    if (result.purchase)
      'Stop the purchase now. Put the order or money down and step away.',
    if (result.strongUrge)
      'Open SOS now and give yourself ten minutes.'
    else if (repeat == null)
      'Put ten minutes between the urge and your next decision. Open SOS to start.',
    ?repeat,
    ?strongEvidence,
    if (activityEvidence != null)
      activityEvidence
    else if (strongEvidence == null)
      ?_windowEvidence(hours, now),
  ].join(' ');
}
