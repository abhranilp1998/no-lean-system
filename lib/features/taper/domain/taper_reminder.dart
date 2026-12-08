import '../../recovery/domain/dose_units.dart';
import '../../recovery/domain/notification_policy.dart';
import 'taper_plan.dart';

/// Text for the daily taper check-in reminder. With private wording on it
/// is the app's neutral text: no substance, dose or taper is named.
NotificationText taperReminderText(
  TaperPlan plan,
  NotificationPrefs prefs,
  DateTime at,
) {
  final step = plan.currentStep;
  final body = step.everyOtherDay
      ? 'Last step: ${formatMl(step.targetMl)} every other day. Log what you really took.'
      : 'Today\'s target: ${formatMl(step.targetMl)}. Log what you really took, even if it was more.';
  return prefs.textFor('TAPER CHECK-IN', body);
}
