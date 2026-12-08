import '../../cravings/domain/urge_ride.dart';
import '../../reality_check/domain/recovery_receipts.dart';
import 'tell_classifier.dart';

/// Same on-device evidence that drives the pre-window prompt. The reply
/// never treats free text as a confirmed event or estimates clinical risk.
String assessTell({
  required TellResult result,
  required DangerHours? hours,
  required WhatWorkedStats worked,
  required DateTime now,
}) {
  final top = worked.top;
  final delta = hours == null ? null : (now.hour - hours.startHour) % 24;
  final nearWindow =
      hours != null &&
      hours.sample >= 3 &&
      (delta! < hours.hours || delta == 23);
  final evidence = nearWindow
      ? '${hours.hits} of ${hours.sample} recent logged slips were in ${hours.label}. You’re in or near that window.'
      : null;
  final helpful = top == null || top.passed + top.eased == 0
      ? null
      : '${top.activity.label} eased or passed ${top.passed + top.eased} of ${top.total} logged urges. Use that option now.';

  return switch (result.kind) {
    TellKind.urgent =>
      'Get urgent help at a hospital now. Ask your SOS contact to stay with you while help is arranged.',
    TellKind.relapse =>
      'Write down what you took and when. If you mixed substances or feel unsafe, reach your SOS contact. For slow breathing or trouble staying awake, get urgent hospital help.',
    TellKind.aboutToUse => [
      ?evidence,
      'Step away from the purchase before you do anything else.',
      helpful ?? 'Open SOS and take the next ten minutes one step at a time.',
    ].join(' '),
    TellKind.condition => [
      ?evidence,
      ...result.conditions.map(
        (condition) => switch (condition) {
          TellCondition.tired => 'Set up rest now. Put off any risky errand.',
          TellCondition.hungry =>
            'Pause for a meal or snack if you can eat safely.',
          TellCondition.tense =>
            'Change what you’re doing for ten minutes. If you’re sober and steady, step outside for a short walk.',
          TellCondition.isolated =>
            'Get around someone you trust or contact your SOS person.',
        },
      ),
    ].join(' '),
    TellKind.feedback => '',
    TellKind.other => [
      ?evidence,
      'Pick one next move. If you feel an urge or used, say which so you can record it accurately.',
    ].join(' '),
  };
}
