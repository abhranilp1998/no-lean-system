import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../reflection/domain/own_words.dart'
    show
        customAlertFirstId,
        customAlertLastId,
        legacyCustomAlertIdsToCancel,
        planReminderFirstId,
        planReminderLastId;
import '../domain/daily_check_in.dart';
import '../../recap/domain/weekly_recap_schedule.dart';
import '../domain/use_check.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/theme/app_theme.dart';
import '../../reality_check/domain/actionable_notices.dart';
import '../../reality_check/domain/reality_notifications.dart';
import '../../reality_check/domain/recovery_receipts.dart';
import '../../../core/utils/formatters.dart' as app_time;
import '../domain/notification_copy.dart';
import '../domain/craving_peak.dart';
import '../../dates/domain/high_risk_dates.dart';
import '../domain/notification_policy.dart';
import '../../dashboard/domain/rough_day.dart';
import '../domain/risk_alert_plan.dart';
import '../domain/risk_window.dart';
import 'daily_check_in_background.dart';
import '../../taper/domain/taper_plan.dart';
import '../../taper/domain/taper_reminder.dart';

/// Monochrome status-bar icon (`res/drawable/ic_stat_no_lean.xml`). Android
/// draws small icons from alpha only, and the name is resolved at runtime, so
/// `res/raw/keep.xml` must keep it from the release resource shrinker.
const notificationSmallIcon = 'ic_stat_no_lean';

class NotificationService {
  NotificationService._();

  static final instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _permissionRequested = false;

  /// Quiet hours and lock-screen privacy. The controller keeps this in sync;
  /// background isolates pass prefs read from the state file instead.
  NotificationPrefs prefs = const NotificationPrefs();

  final _actionStreamController = StreamController<String>.broadcast();
  Stream<String> get actionStream => _actionStreamController.stream;

  /// Simulates a tapped notification action in tests.
  @visibleForTesting
  void debugEmitAction(String actionId) =>
      _actionStreamController.add(actionId);

  Future<void> _initialize({required bool requestPermission}) async {
    if (!_initialized) {
      try {
        final zone = await const MethodChannel(
          'no_lean/timezone',
        ).invokeMethod<String>('get');
        if (zone != null) {
          tz.setLocalLocation(tz.getLocation(zone));
        }
      } catch (_) {
        // UTC is the safe fallback if a platform does not expose its IANA zone.
      }

      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings(notificationSmallIcon),
        ),
        onDidReceiveNotificationResponse: (response) {
          final action = actionFor(
            response.actionId,
            response.id,
            response.payload,
          );
          if (action != null) _actionStreamController.add(action);
        },
        // Okay / Used on the daily check-in run here without opening the app.
        onDidReceiveBackgroundNotificationResponse: dailyCheckInBackground,
      );
      _initialized = true;
    }

    if (requestPermission && !_permissionRequested) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.requestNotificationsPermission();
      _permissionRequested = true;
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Whether Android currently allows exact alarms for this app.
  Future<bool> exactAlarmsAllowed() async {
    try {
      return await _android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the system "Alarms & reminders" grant. Returns the new state.
  Future<bool> requestExactAlarms() async {
    try {
      await _android?.requestExactAlarmsPermission();
    } catch (_) {
      /* Older Android versions grant exact alarms implicitly. */
    }
    return exactAlarmsAllowed();
  }

  Future<void> scheduleRiskWindow(
    List<RiskAlert> alerts, {
    required RiskWindow riskWindow,
  }) async {
    try {
      await _initialize(requestPermission: true);
      await _cancelScheduled();
      if (alerts.isEmpty) return;

      var exactAllowed = await exactAlarmsAllowed();
      for (final alert in alerts) {
        final hour = alert.minuteOfDay ~/ 60;
        final minute = alert.minuteOfDay % 60;
        final now = tz.TZDateTime.now(tz.local);
        var scheduled = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day,
          hour,
          minute,
        );
        if (!scheduled.isAfter(now)) {
          scheduled = scheduled.add(const Duration(days: 1));
        }
        // Risk-window alerts are critical: quiet hours never mute them.
        final surface = riskWindowSurface(
          prefs: prefs,
          alert: alert,
          riskWindow: riskWindow,
        );
        final mode = await scheduleWithExactFallback(
          exactAllowed: exactAllowed,
          schedule: (mode) => _plugin.zonedSchedule(
            alert.id,
            surface.title,
            surface.body,
            scheduled,
            _details(surface),
            androidScheduleMode: mode,
            matchDateTimeComponents: DateTimeComponents.time,
          ),
        );
        exactAllowed = mode == AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {
      // Notification support must never prevent local recovery tracking.
    }
  }

  NotificationDetails _details(NotificationSurface surface) =>
      NotificationDetails(
        android: androidDetailsFor(
          surface,
          color: red,
          colorized: !surface.hideSensitive,
          enableLights: true,
          ledColor: cyan,
        ),
      );

  /// Default lock-screen visibility when private notifications are off:
  /// Android redacts the content on lock screens set to hide sensitive
  /// notifications. When private notifications are on, each post uses
  /// [NotificationVisibility.public] because the wording is already
  /// neutral, so the lock screen shows "Reminder" instead of
  /// "Contents hidden". flutter_local_notifications 19.5 cannot set a
  /// custom publicVersion.
  static const lockScreenVisibility = NotificationVisibility.private;

  /// Rewrites every channel's visible name and description to match
  /// [prefs], and refreshes a pending use-check so it does not fire with
  /// the old wording. Risk-window alerts are rescheduled by the
  /// controller when the setting changes.
  Future<void> applyPrivacy() async {
    try {
      await _initialize(requestPermission: false);
      final hide = prefs.hideSensitive;
      for (final channel in NotificationChannels.all) {
        await _android?.createNotificationChannel(
          AndroidNotificationChannel(
            channel.id,
            channel.name(hide),
            description: channel.description(hide),
            importance: importanceFor(channel.importance),
          ),
        );
      }
      final check = await peekPendingUseCheck();
      if (check != null) await scheduleUseCheck(check);
    } catch (_) {
      // Channel updates must never block the setting itself.
    }
  }

  bool _launchActionTaken = false;

  /// The action button that cold-started the app, if any. Android does not
  /// deliver it through the response callback when the process was dead
  /// (e.g. OPEN SOS on a background danger-zone alert). Returned once.
  Future<String?> takeLaunchAction() async {
    if (_launchActionTaken) return null;
    _launchActionTaken = true;
    try {
      await _initialize(requestPermission: false);
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp ?? false) {
        final r = details?.notificationResponse;
        return actionFor(r?.actionId, r?.id, r?.payload);
      }
    } catch (_) {
      // No launch details on this platform.
    }
    return null;
  }

  static const zoneAlertId = 600;

  /// Loud danger-zone notification. Requests a full-screen intent; Android
  /// only honours it where the app may use full-screen intents (and shows a
  /// heads-up notification otherwise). "I'M LEAVING" dismisses in one tap.
  Future<void> showZoneAlert({
    required String title,
    required String body,
    NotificationPrefs? prefs,
  }) async {
    // Zone alerts are critical: quiet hours never mute them.
    final policy = prefs ?? this.prefs;
    final surface = dangerZoneSurface(
      prefs: policy,
      title: 'Check your surroundings',
      body: 'Move away if you can, or open the app to check in.',
    );
    try {
      await _initialize(requestPermission: false);
      await _plugin.show(
        zoneAlertId,
        surface.title,
        surface.body,
        payload: zoneAlertPayload,
        NotificationDetails(
          android: androidDetailsFor(
            surface,
            color: red,
            colorized: !policy.hideSensitive,
            fullScreenIntent: true,
          ),
        ),
      );
    } catch (_) {
      // A missing notification must never break location handling.
    }
  }

  static const positionStatusId = 800;

  /// Always-on position indicator while the app is open (see
  /// `PositionStatusHost`). Deliberately separate from every alert:
  /// - its own low-importance channel, silent, no heads-up, no vibration;
  /// - never filtered by quiet hours or the zone de-duplication (it is not a
  ///   [NotificationKind] at all), and it never replaces [zoneAlertId];
  /// - `ongoing` so it is not cleared by "Clear all" (Android 14+ still lets
  ///   the user swipe it away; the next refresh re-posts it);
  /// - `timeoutAfter` removes it if the process dies without a lifecycle
  ///   callback (e.g. swiped from recents), since the host refreshes it at
  ///   least every 15 s while the app is open.
  /// Uses the same monochrome small icon as every other notification, which
  /// `res/raw/keep.xml` already keeps from the resource shrinker.
  Future<void> showPositionStatus({
    required String title,
    required String body,
  }) async {
    try {
      await _initialize(requestPermission: true);
      final surface = positionStatusSurface(
        prefs: prefs,
        title: 'Position status',
        body: 'Open the app for your current status.',
      );
      await _plugin.show(
        positionStatusId,
        surface.title,
        surface.body,
        NotificationDetails(
          android: androidDetailsFor(
            surface,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            silent: true,
            playSound: false,
            enableVibration: false,
            showWhen: false,
            timeoutAfter: positionStatusTimeout.inMilliseconds,
            category: AndroidNotificationCategory.status,
          ),
        ),
      );
    } catch (_) {
      // The indicator is optional; it must never break location handling.
    }
  }

  /// Safety net for an orphaned position notification; must stay well above
  /// the host's 15 s refresh interval.
  static const positionStatusTimeout = Duration(minutes: 2);

  Future<void> cancelPositionStatus() async {
    try {
      await _plugin.cancel(positionStatusId);
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  /// Daily one-tap check-in at [minutes] after midnight. Non-critical: when
  /// that clock time is inside quiet hours nothing is scheduled (it is not
  /// shifted). [usedOpensApp] is set while the relapse lock is on, so Used
  /// opens the app and the lock can ask instead of logging in the background.
  /// Returns whether it was scheduled.
  Future<bool> scheduleDailyCheckIn({
    required int minutes,
    required bool usedOpensApp,
  }) async {
    await cancelDailyCheckIn();
    try {
      await _initialize(requestPermission: true);
      final surface = dailyCheckInSurface(
        prefs: prefs,
        usedOpensApp: usedOpensApp,
      );
      final now = tz.TZDateTime.now(tz.local);
      var exact = await exactAlarmsAllowed();
      var scheduled = false;
      for (
        var weekday = DateTime.monday;
        weekday <= DateTime.sunday;
        weekday++
      ) {
        final minute = minutes;
        if (checkInInQuietHours(prefs, minute)) continue;
        final delta = (weekday - now.weekday) % 7;
        tz.TZDateTime at(int days) => tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + days,
          0,
          minute,
        );
        final next = at(delta);
        final mode = await scheduleWithExactFallback(
          exactAllowed: exact,
          schedule: (mode) => _plugin.zonedSchedule(
            dailyCheckInId + weekday - 1,
            surface.title,
            surface.body,
            next.isAfter(now) ? next : at(delta + 7),
            NotificationDetails(android: androidDetailsFor(surface)),
            androidScheduleMode: mode,
            matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          ),
        );
        exact = mode == AndroidScheduleMode.exactAllowWhileIdle;
        scheduled = true;
      }
      return scheduled;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelDailyCheckIn() async {
    try {
      for (var offset = 0; offset < 7; offset++) {
        await _plugin.cancel(dailyCheckInId + offset);
      }
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  static bool get supportsAdaptiveNotices =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool _legacyRealityNoticesCleared = false;

  Future<void> scheduleAdaptiveNotices({
    required DateTime now,
    required List<AmbushDay> evenings,
    required List<RealityNotice> daily,
    required StrongCravingNotice? urge,
    required NotificationPrefs preferences,
  }) async {
    if (!supportsAdaptiveNotices) return;
    try {
      // Cancel the scheduled receivers left by previous APKs before publishing
      // the new policy, including when all choices are currently off.
      if (!_legacyRealityNoticesCleared) {
        for (var id = realityNoticeFirstId; id <= realityNoticeLastId; id++) {
          await _plugin.cancel(id);
        }
        _legacyRealityNoticesCleared = true;
      }
      if (evenings.isNotEmpty || daily.isNotEmpty || urge != null) {
        await _initialize(requestPermission: true);
      }
      final plan = buildAdaptivePlanJson(
        now: now,
        evenings: evenings,
        daily: daily,
        urge: urge,
        preferences: preferences,
      );
      await const MethodChannel(
        'no_lean/evening_check_in',
      ).invokeMethod<void>('replace', plan);
    } catch (_) {
      // Notifications are optional and must not block saving recovery logs.
    }
  }

  /// Non-critical: tells the user a Code Instead block ended while the app
  /// was in the background. Skipped entirely when it would land in quiet
  /// hours. Returns whether it was scheduled.
  static const codeTimerId = 700;

  Future<bool> scheduleCodeTimer({
    required DateTime endsAt,
    required String task,
  }) async {
    if (!prefs.allows(NotificationKind.codeTimer, endsAt)) {
      await cancelCodeTimer();
      return false;
    }
    final surface = codeTimerSurface(prefs: prefs, task: task);
    try {
      await _initialize(requestPermission: true);
      final when = tz.TZDateTime.from(endsAt, tz.local);
      await scheduleWithExactFallback(
        exactAllowed: await exactAlarmsAllowed(),
        schedule: (mode) => _plugin.zonedSchedule(
          codeTimerId,
          surface.title,
          surface.body,
          when,
          NotificationDetails(android: androidDetailsFor(surface)),
          androidScheduleMode: mode,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelCodeTimer() async {
    try {
      await _plugin.cancel(codeTimerId);
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  static const useCheckId = 740;
  static const useCheckPrefsKey = 'use_check_pending_v1';

  /// (A) "Did you use?" with YES / NO / LATER. The trigger is kept in prefs
  /// so a tapped action (which carries no payload) can prefill the logger.
  Future<bool> scheduleUseCheck(UseCheck check, {DateTime? at}) async {
    var due = at ?? check.dueAt;
    final store = await SharedPreferences.getInstance();
    await store.setString(useCheckPrefsKey, check.encode());
    // A visit imported late can already be past due: ask in a few seconds
    // rather than scheduling into the past.
    final soonest = DateTime.now().add(const Duration(seconds: 10));
    if (due.isBefore(soonest)) due = soonest;
    // Non-critical: muted in quiet hours. The in-app card still waits.
    if (!prefs.allows(NotificationKind.cravingCheck, due)) return false;
    final surface = useCheckSurface(prefs: prefs, check: check);
    try {
      await _initialize(requestPermission: true);
      await scheduleWithExactFallback(
        exactAllowed: await exactAlarmsAllowed(),
        schedule: (mode) => _plugin.zonedSchedule(
          useCheckId,
          surface.title,
          surface.body,
          tz.TZDateTime.from(due, tz.local),
          NotificationDetails(android: androidDetailsFor(surface)),
          androidScheduleMode: mode,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// A tap on the body of the use-check notification opens the prompt.
  static const useCheckOpenAction = 'use_check_open';

  /// Tapping the zone alert itself opens the full-screen SOS (P0-3).
  static String? actionFor(
    String? actionId,
    int? notificationId, [
    String? payload,
  ]) {
    if (actionId != null && actionId.isNotEmpty) return actionId;
    if (payload == zoneAlertPayload) return 'action_zone_open';
    if (payload == reflectionPayload) return reflectionOpenAction;
    if (payload == logLaterPayload || notificationId == logLaterId) {
      return logLaterOpenAction;
    }
    if (payload != null && payload.startsWith(highRiskPayloadPrefix)) {
      return '$highRiskPlanAction${payload.substring(highRiskPayloadPrefix.length)}';
    }
    if (notificationId != null &&
        notificationId >= highRiskDateIdStart &&
        notificationId <= highRiskDateIdEnd) {
      return highRiskPlanAction;
    }
    if (notificationId == taperReminderId) return taperOpenAction;
    return notificationId == useCheckId ? useCheckOpenAction : null;
  }

  Future<void> cancelUseCheck() async {
    final store = await SharedPreferences.getInstance();
    await store.remove(useCheckPrefsKey);
    try {
      await _initialize(requestPermission: false);
      await _plugin.cancel(useCheckId);
    } catch (_) {}
  }

  /// Reads the pending check without clearing it.
  Future<UseCheck?> peekPendingUseCheck() => takePendingUseCheck(clear: false);

  Future<UseCheck?> takePendingUseCheck({bool clear = true}) async {
    final store = await SharedPreferences.getInstance();
    final check = UseCheck.decode(store.getString(useCheckPrefsKey));
    if (clear) await store.remove(useCheckPrefsKey);
    return check;
  }

  static const zoneAlertPayload = 'zone_alert';

  /// Follow-up check-ins after a zone entry (plan P0-3), 15 and 45 min on.
  static const zoneFollowUpIds = [720, 721];
  static const zoneFollowUpDelays = [
    Duration(minutes: 15),
    Duration(minutes: 45),
  ];

  /// Schedules "are you OK?" check-ins after a zone entry. Safety-relevant,
  /// so quiet hours don't mute them. Returns how many were scheduled.
  Future<int> scheduleZoneFollowUps({
    required DateTime enteredAt,
    required String zoneName,
  }) async {
    var scheduled = 0;
    for (var i = 0; i < zoneFollowUpIds.length; i++) {
      final at = enteredAt.add(zoneFollowUpDelays[i]);
      final surface = zoneFollowUpSurface(prefs: prefs, index: i);
      try {
        await _initialize(requestPermission: true);
        await scheduleWithExactFallback(
          exactAllowed: await exactAlarmsAllowed(),
          schedule: (mode) => _plugin.zonedSchedule(
            zoneFollowUpIds[i],
            surface.title,
            surface.body,
            tz.TZDateTime.from(at, tz.local),
            NotificationDetails(android: androidDetailsFor(surface)),
            androidScheduleMode: mode,
          ),
        );
        scheduled++;
      } catch (_) {}
    }
    return scheduled;
  }

  static const taperReminderId = 760;
  static const taperOpenAction = 'action_taper';

  /// Daily taper check-in reminder at the plan's chosen time; cancelled
  /// when no taper is running or the reminder is off. Wording follows the
  /// private-notification setting; quiet hours mute it.
  Future<void> syncTaperReminder(TaperPlan? plan) async {
    try {
      await _plugin.cancel(taperReminderId);
    } catch (_) {}
    if (plan == null || !plan.isActive || !plan.reminderOn) return;
    final now = DateTime.now();
    var at = DateTime(
      now.year,
      now.month,
      now.day,
      plan.reminderMinutes ~/ 60,
      plan.reminderMinutes % 60,
    );
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    if (!prefs.allows(NotificationKind.taperCheckIn, at)) return;
    final text = taperReminderText(plan, prefs, at);
    try {
      await _initialize(requestPermission: true);
      await scheduleWithExactFallback(
        exactAllowed: await exactAlarmsAllowed(),
        schedule: (mode) => _plugin.zonedSchedule(
          taperReminderId,
          text.title,
          text.body,
          tz.TZDateTime.from(at, tz.local),
          NotificationDetails(
            android: AndroidNotificationDetails(
              'taper_checkin_v1',
              'NO LEAN daily check-in',
              channelDescription: 'Daily reminder to log today\'s check-in',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              visibility: lockScreenVisibility,
              category: AndroidNotificationCategory.reminder,
              ticker: neutralNotificationText.title,
              actions: [
                AndroidNotificationAction(
                  taperOpenAction,
                  prefs.label('CHECK IN', 'OPEN'),
                  showsUserInterface: true,
                  cancelNotification: true,
                ),
              ],
            ),
          ),
          androidScheduleMode: mode,
          matchDateTimeComponents: DateTimeComponents.time,
        ),
      );
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  static const cravingCheckId = 710;
  // 750 is the rough-day log-later nudge (#34).
  static const swapWatchId =
      790; // 750 = log-later (#34), 760–775 = high-risk dates (#41)

  /// Delay before the craving recheck prompt.
  static const cravingCheckDelay = Duration(minutes: 15);

  /// Non-critical: asks "how is the craving now?" 15 minutes after a craving
  /// was logged. Skipped when it would land in quiet hours. Returns whether
  /// it was scheduled.
  Future<bool> scheduleCravingCheck({required DateTime at}) async {
    if (!prefs.allows(NotificationKind.cravingCheck, at)) {
      await cancelCravingCheck();
      return false;
    }
    final surface = cravingCheckSurface(prefs: prefs);
    try {
      await _initialize(requestPermission: true);
      await scheduleWithExactFallback(
        exactAllowed: await exactAlarmsAllowed(),
        schedule: (mode) => _plugin.zonedSchedule(
          cravingCheckId,
          surface.title,
          surface.body,
          tz.TZDateTime.from(at, tz.local),
          NotificationDetails(android: androidDetailsFor(surface)),
          androidScheduleMode: mode,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelCravingCheck() async {
    try {
      await _plugin.cancel(cravingCheckId);
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  static const weeklyRecapId = 780;

  /// Optional weekly recap, repeating on [slot]'s weekday and time. Text is
  /// number-free and substance-free; private notifications make it the
  /// standard neutral reminder. Returns whether it was scheduled.
  Future<bool> scheduleWeeklyRecap(WeeklyRecapSlot slot) async {
    final at = nextWeeklyOccurrence(DateTime.now(), slot);
    if (!prefs.allows(NotificationKind.weeklyRecap, at)) {
      await cancelWeeklyRecap();
      return false;
    }
    final text = prefs.textFor(
      weeklyRecapNotificationTitle,
      weeklyRecapNotificationBody,
    );
    try {
      await _initialize(requestPermission: true);
      await scheduleWithExactFallback(
        exactAllowed: await exactAlarmsAllowed(),
        schedule: (mode) => _plugin.zonedSchedule(
          weeklyRecapId,
          text.title,
          text.body,
          tz.TZDateTime.from(at, tz.local),
          NotificationDetails(
            android: AndroidNotificationDetails(
              'weekly_recap_v1',
              'NO LEAN weekly recap',
              channelDescription: 'A weekly look back, once a week',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              visibility: lockScreenVisibility,
              category: AndroidNotificationCategory.reminder,
              ticker: neutralNotificationText.title,
            ),
          ),
          androidScheduleMode: mode,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelWeeklyRecap() async {
    try {
      await _plugin.cancel(weeklyRecapId);
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  static const logLaterId = 750;
  static const logLaterPayload = 'log_later';
  static const logLaterOpenAction = 'action_log_later';

  /// Non-critical nudge to open the relapse logger. Deferred by the caller
  /// when [at] would land in quiet hours. Returns whether it was scheduled.
  Future<bool> scheduleLogLaterReminder({required DateTime at}) async {
    if (!prefs.allows(NotificationKind.logReminder, at)) {
      await cancelLogLaterReminder();
      return false;
    }
    final text = prefs.textFor(
      logLaterNotificationTitle,
      logLaterNotificationBody,
    );
    try {
      await _initialize(requestPermission: true);
      await scheduleWithExactFallback(
        exactAllowed: await exactAlarmsAllowed(),
        schedule: (mode) => _plugin.zonedSchedule(
          logLaterId,
          text.title,
          text.body,
          tz.TZDateTime.from(at, tz.local),
          NotificationDetails(
            android: AndroidNotificationDetails(
              'log_later_v1',
              'NO LEAN log later',
              channelDescription:
                  'A gentle nudge to write something down when you are ready',
              importance: Importance.defaultImportance,
              priority: Priority.defaultPriority,
              visibility: lockScreenVisibility,
              category: AndroidNotificationCategory.reminder,
              ticker: neutralNotificationText.title,
              actions: [
                AndroidNotificationAction(
                  logLaterOpenAction,
                  prefs.label('WRITE IT DOWN', 'OPEN'),
                  showsUserInterface: true,
                  cancelNotification: true,
                ),
              ],
            ),
          ),
          androidScheduleMode: mode,
          payload: logLaterPayload,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancelLogLaterReminder() async {
    try {
      await _plugin.cancel(logLaterId);
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  /// In-app swap-watch heads-up. Non-critical (quiet hours mute it). The
  /// caller must already have run [NotificationPrefs.textFor] so hide-
  /// sensitive wording stays neutral.
  Future<void> showSwapWatch(NotificationText text) async {
    if (!prefs.allows(NotificationKind.swapWatch, DateTime.now())) return;
    try {
      await _initialize(requestPermission: true);
      await _plugin.show(
        swapWatchId,
        text.title,
        text.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'swap_watch_v1',
            'NO LEAN check-ins',
            channelDescription:
                'A quiet heads-up when something in the last two weeks is worth a look',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            visibility: lockScreenVisibility,
            category: AndroidNotificationCategory.reminder,
            ticker: neutralNotificationText.title,
            styleInformation: BigTextStyleInformation(
              text.body,
              contentTitle: text.title,
            ),
          ),
        ),
      );
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  Future<void> cancelRiskWindow() async {
    try {
      // Cancellation does not require permission and Android can service it
      // without initializing the notification callback pipeline first.
      await _cancelScheduled();
    } catch (_) {
      // Notifications are optional on tests and unsupported platforms.
    }
  }

  /// Daily or weekday-repeat heads-up 30 minutes before the user's peak.
  /// Cancels any previous schedule first. A null [plan], a disabled fire
  /// time that falls in quiet hours, or a scheduling error leaves nothing
  /// pending (max one heads-up a day).
  Future<void> scheduleCravingPeak(CravingPeakPlan? plan) async {
    try {
      await cancelCravingPeak();
      if (plan == null) return;
      final sample = DateTime(
        2026,
        1,
        5,
        plan.headsUpMinutes ~/ 60,
        plan.headsUpMinutes % 60,
      );
      if (!prefs.allows(NotificationKind.cravingPeak, sample)) return;
      await _initialize(requestPermission: true);
      final text = cravingPeakSurface(
        prefs: prefs,
        title: plan.copy.title,
        body: plan.copy.body,
      );
      final details = NotificationDetails(
        android: androidDetailsFor(
          text,
          color: red,
          colorized: !text.hideSensitive,
        ),
      );
      var exactAllowed = await exactAlarmsAllowed();
      final slots = plan.isDaily
          ? const <(int?, int)>[(null, cravingPeakFirstId)]
          : [for (final day in plan.weekdays) (day, cravingPeakFirstId + day)];
      for (final slot in slots) {
        final scheduled = _nextClock(plan.headsUpMinutes, weekday: slot.$1);
        final mode = await scheduleWithExactFallback(
          exactAllowed: exactAllowed,
          schedule: (mode) => _plugin.zonedSchedule(
            slot.$2,
            text.title,
            text.body,
            scheduled,
            details,
            androidScheduleMode: mode,
            matchDateTimeComponents: slot.$1 == null
                ? DateTimeComponents.time
                : DateTimeComponents.dayOfWeekAndTime,
          ),
        );
        exactAllowed = mode == AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {
      // Notification support must never prevent local recovery tracking.
    }
  }

  Future<void> cancelCravingPeak() async {
    try {
      for (var id = cravingPeakFirstId; id <= cravingPeakLastId; id++) {
        await _plugin.cancel(id);
      }
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  tz.TZDateTime _nextClock(int minuteOfDay, {int? weekday}) {
    final hour = minuteOfDay ~/ 60;
    final minute = minuteOfDay % 60;
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (weekday == null) {
      if (!scheduled.isAfter(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      return scheduled;
    }
    while (scheduled.weekday != weekday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  /// Nightly reflection reminder (795; 760–775 are high-risk dates). The
  /// user's own alerts use [customAlertFirstId]–[customAlertLastId] (1100–1183).
  static const reflectionReminderId = 795;
  static const reflectionPayload = 'reflection_open';
  static const reflectionOpenAction = 'action_reflect';

  /// Schedules the nightly reflection reminder and custom alerts. Every
  /// text goes through [NotificationPrefs.textFor], so "hide sensitive
  /// content" posts neutral wording. Non-critical: alerts that fall in quiet
  /// hours are skipped.
  Future<void> scheduleReflection({
    required ({int minutes, String title, String body})? nightly,
    required List<
      ({int id, int weekday, int minutes, String title, String body})
    >
    custom,
  }) async {
    try {
      await cancelReflection();
      if (nightly == null && custom.isEmpty) return;
      await _initialize(requestPermission: true);
      var exactAllowed = await exactAlarmsAllowed();
      final now = tz.TZDateTime.now(tz.local);
      tz.TZDateTime next(int minutes, [int? weekday]) {
        var t = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day,
          minutes ~/ 60,
          minutes % 60,
        );
        if (weekday != null) {
          while (t.weekday != weekday) {
            t = t.add(const Duration(days: 1));
          }
          if (!t.isAfter(now)) t = t.add(const Duration(days: 7));
        } else if (!t.isAfter(now)) {
          t = t.add(const Duration(days: 1));
        }
        return t;
      }

      Future<void> post(
        int id,
        tz.TZDateTime at,
        String title,
        String body,
        DateTimeComponents match,
      ) async {
        final minuteOfDay = at.hour * 60 + at.minute;
        final probe = DateTime(
          at.year,
          at.month,
          at.day,
          minuteOfDay ~/ 60,
          minuteOfDay % 60,
        );
        if (!prefs.allows(NotificationKind.reflection, probe)) return;
        final text = prefs.textFor(title, body);
        final mode = await scheduleWithExactFallback(
          exactAllowed: exactAllowed,
          schedule: (mode) => _plugin.zonedSchedule(
            id,
            text.title,
            text.body,
            at,
            NotificationDetails(
              android: AndroidNotificationDetails(
                'reflection_v1',
                'NO LEAN reflection and your alerts',
                channelDescription:
                    'Nightly reflection and reminders you wrote yourself',
                importance: Importance.high,
                priority: Priority.high,
                visibility: lockScreenVisibility,
                category: AndroidNotificationCategory.reminder,
                ticker: neutralNotificationText.title,
                styleInformation: BigTextStyleInformation(
                  text.body,
                  contentTitle: text.title,
                ),
                actions: [
                  AndroidNotificationAction(
                    reflectionOpenAction,
                    prefs.label('ANSWER NOW', 'ANSWER'),
                    showsUserInterface: true,
                    cancelNotification: true,
                  ),
                ],
              ),
            ),
            androidScheduleMode: mode,
            matchDateTimeComponents: match,
            payload: reflectionPayload,
          ),
        );
        exactAllowed = mode == AndroidScheduleMode.exactAllowWhileIdle;
      }

      if (nightly != null) {
        await post(
          reflectionReminderId,
          next(nightly.minutes),
          nightly.title,
          nightly.body,
          DateTimeComponents.time,
        );
      }
      for (final c in custom) {
        final custom = c.id >= customAlertFirstId && c.id <= customAlertLastId;
        final plan = c.id >= planReminderFirstId && c.id <= planReminderLastId;
        if (!custom && !plan) continue;
        await post(
          c.id,
          next(c.minutes, c.weekday),
          'Scheduled check-in',
          'Open the app to see your plan.',
          DateTimeComponents.dayOfWeekAndTime,
        );
      }
    } catch (_) {
      // Notifications never block local history.
    }
  }

  Future<void> cancelReflection() async {
    try {
      await _plugin.cancel(reflectionReminderId);
      for (var id = customAlertFirstId; id <= customAlertLastId; id++) {
        await _plugin.cancel(id);
      }
      for (var id = planReminderFirstId; id <= planReminderLastId; id++) {
        await _plugin.cancel(id);
      }
      await _cancelLegacyCustomAlerts();
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  /// Clears weekly custom alerts that older builds scheduled at 900–983.
  /// 903–983 were only ever ours. 900–902 are shared with the app lock, so
  /// those are cancelled only when the plugin still holds a pending schedule
  /// for them, which leaves the app lock's own notifications alone.
  Future<void> _cancelLegacyCustomAlerts() async {
    for (final id in legacyCustomAlertIdsToCancel(
      (await _plugin.pendingNotificationRequests()).map((r) => r.id),
    )) {
      await _plugin.cancel(id);
    }
  }

  Future<void> _cancelScheduled() async {
    for (var id = riskAlertFirstId; id <= riskAlertLastId; id++) {
      await _plugin.cancel(id);
    }
  }

  Future<void> cancelHighRiskDateReminders() async {
    try {
      await _initialize(requestPermission: false);
      for (var id = highRiskDateIdStart; id <= highRiskDateIdEnd; id++) {
        await _plugin.cancel(id);
      }
    } catch (_) {
      // Optional on tests and unsupported platforms.
    }
  }

  /// Posts the 3-day-ahead plan nudges. Quiet hours and private wording
  /// are already applied on each [HighRiskNudge].
  Future<void> scheduleHighRiskDateReminders(List<HighRiskNudge> nudges) async {
    await cancelHighRiskDateReminders();
    if (nudges.isEmpty) return;
    try {
      await _initialize(requestPermission: true);
      final exactAllowed = await exactAlarmsAllowed();
      for (final nudge in nudges) {
        if (nudge.id < highRiskDateIdStart || nudge.id > highRiskDateIdEnd) {
          continue;
        }
        if (!prefs.allows(NotificationKind.highRiskDate, nudge.fireAt)) {
          continue;
        }
        final text = prefs.textFor(
          'Plan ahead',
          'Open the app to review your upcoming plan.',
        );
        await scheduleWithExactFallback(
          exactAllowed: exactAllowed,
          schedule: (mode) => _plugin.zonedSchedule(
            nudge.id,
            text.title,
            text.body,
            tz.TZDateTime.from(nudge.fireAt, tz.local),
            NotificationDetails(
              android: AndroidNotificationDetails(
                'high_risk_dates_v1',
                'Upcoming date reminders',
                channelDescription:
                    'Reminds you a few days before a date you want to plan for',
                importance: Importance.defaultImportance,
                priority: Priority.defaultPriority,
                visibility: lockScreenVisibility,
                category: AndroidNotificationCategory.reminder,
                ticker: neutralNotificationText.title,
              ),
            ),
            androidScheduleMode: mode,
            payload: '$highRiskPayloadPrefix${nudge.key}',
          ),
        );
      }
    } catch (_) {
      // Notifications never block local history.
    }
  }
}

/// Maps our pure importance values onto the plugin's.
Importance importanceFor(NotificationChannelImportance value) =>
    switch (value) {
      NotificationChannelImportance.min => Importance.min,
      NotificationChannelImportance.low => Importance.low,
      NotificationChannelImportance.defaultImportance =>
        Importance.defaultImportance,
      NotificationChannelImportance.high => Importance.high,
      NotificationChannelImportance.max => Importance.max,
    };

Priority priorityFor(NotificationChannelImportance value) => switch (value) {
  NotificationChannelImportance.min => Priority.min,
  NotificationChannelImportance.low => Priority.low,
  NotificationChannelImportance.defaultImportance => Priority.defaultPriority,
  NotificationChannelImportance.high => Priority.high,
  NotificationChannelImportance.max => Priority.max,
};

/// Lock screens show the (already-neutral) wording when privacy is on;
/// otherwise they stay private so a hide-sensitive lock screen redacts them.
NotificationVisibility visibilityFor(bool hideSensitive) => hideSensitive
    ? NotificationVisibility.public
    : NotificationVisibility.private;

/// Builds the Android payload for any [NotificationSurface]. Tests can inspect
/// the surface itself; this is the one place channel/ticker/visibility land.
AndroidNotificationDetails androidDetailsFor(
  NotificationSurface surface, {
  Color? color,
  bool colorized = false,
  bool enableLights = false,
  Color? ledColor,
  bool enableVibration = true,
  bool playSound = true,
  bool fullScreenIntent = false,
  bool ongoing = false,
  bool autoCancel = true,
  bool onlyAlertOnce = false,
  bool silent = false,
  bool showWhen = true,
  int? timeoutAfter,
  AndroidNotificationCategory? category,
}) => AndroidNotificationDetails(
  surface.channel.id,
  surface.channelName,
  channelDescription: surface.channelDescription,
  importance: importanceFor(surface.channel.importance),
  priority: priorityFor(surface.channel.importance),
  color: color,
  colorized: colorized,
  enableLights: enableLights,
  ledColor: ledColor,
  enableVibration: enableVibration,
  playSound: playSound,
  fullScreenIntent: fullScreenIntent,
  ongoing: ongoing,
  autoCancel: autoCancel,
  onlyAlertOnce: onlyAlertOnce,
  silent: silent,
  showWhen: showWhen,
  timeoutAfter: timeoutAfter,
  visibility: visibilityFor(surface.hideSensitive),
  category: category ?? AndroidNotificationCategory.reminder,
  ticker: surface.ticker,
  subText: surface.subText,
  styleInformation: BigTextStyleInformation(
    surface.body,
    contentTitle: surface.title,
  ),
  actions: [
    for (final action in surface.actions)
      AndroidNotificationAction(
        action.id,
        action.label,
        showsUserInterface: action.showsUserInterface,
        cancelNotification: action.cancelNotification,
      ),
  ],
);

/// Schedules with exact alarms when Android allows them and falls back to
/// inexact delivery when they are unavailable or revoked mid-schedule.
/// Returns the mode that was actually used.
Future<AndroidScheduleMode> scheduleWithExactFallback({
  required bool exactAllowed,
  required Future<void> Function(AndroidScheduleMode mode) schedule,
}) async {
  if (exactAllowed) {
    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      return AndroidScheduleMode.exactAllowWhileIdle;
    } on PlatformException catch (error) {
      if (error.code != 'exact_alarms_not_permitted') rethrow;
    }
  }
  await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
  return AndroidScheduleMode.inexactAllowWhileIdle;
}

/// The JSON handed to the native alarm. Private mode carries only the neutral
/// body, so nothing sensitive crosses the channel.
@visibleForTesting
String buildAdaptivePlanJson({
  required DateTime now,
  required List<AmbushDay> evenings,
  required List<RealityNotice> daily,
  required StrongCravingNotice? urge,
  required NotificationPrefs preferences,
}) {
  final last = DateTime(now.year, now.month, now.day + receiptLookbackDays + 7);
  final private = preferences.hideSensitive;
  return jsonEncode({
    'version': 2,
    'lastDate': app_time.dateKey(last),
    'private': private,
    if (preferences.quietHoursEnabled) 'quiet': preferences.quietHours.toJson(),
    'days': [
      for (final day in evenings)
        if (!day.answered)
          {
            'date': day.date,
            'start': day.startMinute,
            'end': day.endMinute,
            'since': day.checkInSince,
            'body': private ? neutralNotificationText.body : day.body,
          },
    ],
    'daily': [
      for (final notice in daily)
        {
          'date': localNoticeDate(notice.at),
          'start': notice.at.hour * 60 + notice.at.minute,
          'body': private ? neutralNotificationText.body : notice.body,
        },
    ],
    if (urge != null)
      'urge': {
        'key': urge.event.id,
        'start': urge.opens.millisecondsSinceEpoch,
        'end': urge.expires.millisecondsSinceEpoch,
        'since': urge.event.timestamp.millisecondsSinceEpoch,
        'body': private ? neutralNotificationText.body : urge.body,
      },
  });
}
