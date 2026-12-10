import '../domain/if_then_plan.dart';
import '../domain/trigger_tags.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../companion/domain/companion_state.dart';
import '../../../core/services/feedback_preferences.dart';
import '../../../core/utils/formatters.dart';
import '../../dashboard/domain/dashboard_notice_style.dart';
import '../../dashboard/domain/rough_day.dart';
import '../domain/daily_check_in.dart';
import '../domain/double_tap.dart';
import '../domain/relapse_cooldown.dart';
import '../domain/craving_entry.dart';
import '../../cravings/domain/urge_ride.dart';
import '../domain/dose_units.dart';
import '../domain/quantity_upgrade.dart';
import '../domain/legacy_recovery_migration.dart';
import '../services/check_in_inbox.dart';
import '../services/recovery_state_store.dart';
import '../domain/effect_intensity.dart';
import '../domain/event_derived_state.dart';
import '../domain/recovery_event.dart';
import '../domain/relapse_log_entry.dart';
import '../domain/data_fixes_v12.dart';
import '../domain/money_saved.dart';
import '../domain/double_tap.dart' as double_tap;
import '../domain/milestones.dart';
import '../domain/use_check.dart';
import '../domain/craving_peak.dart';
import '../domain/notification_policy.dart';
import '../domain/swap_watch.dart';
import '../../recap/domain/weekly_recap_schedule.dart';
import '../domain/risk_alert_plan.dart';
import '../domain/risk_window.dart';
import '../domain/slip_review.dart';
import '../domain/mixing_alert.dart';
import '../domain/sos_session.dart';
import '../services/home_widget_service.dart';
import '../services/notification_service.dart';
import '../services/relapse_lock_service.dart';
import '../../app_lock/domain/exit_plan.dart';
import '../../app_lock/domain/locked_app.dart';
import '../../letters/domain/future_letter.dart';
import '../../notes/services/future_note_service.dart';
import '../../widgets/domain/fullscreen_widgets.dart';
import '../../widgets/services/fullscreen_widget_sync.dart';
import '../../zones/domain/danger_zone.dart';
import '../../zones/domain/zone_entry.dart';
import '../../zones/domain/zone_use_check.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../zones/services/geofence_gateway.dart';
import '../../dates/domain/bundled_dates.dart';
import '../../dates/domain/high_risk_dates.dart'
    hide upcomingHighRiskDates, dateKey, deferPastQuietHours;
import '../../dates/domain/high_risk_dates.dart'
    as high_risk_dates
    show upcomingHighRiskDates;
import '../../zones/services/zone_entry_inbox.dart';
import '../../taper/domain/taper_plan.dart';
import '../../reality_check/domain/actionable_notices.dart';
import '../../reality_check/domain/body_baseline.dart';
import '../../reality_check/domain/reality_check_state.dart';
import '../../reality_check/domain/friend_lines.dart';
import '../../reality_check/domain/reality_facts.dart';
import '../../reality_check/domain/reality_notifications.dart';
import '../../reality_check/domain/reality_stats.dart';
import '../../reality_check/domain/receipts.dart';
import '../../reality_check/domain/recovery_receipts.dart';
import '../../reflection/application/reflection_keeper.dart';
import '../../reflection/domain/life_insights.dart' as life_insights;
import '../../reflection/domain/life_models.dart';
import '../../reflection/domain/own_words.dart';
import '../../reflection/domain/reflection_models.dart';
import '../../reflection/services/reflection_vault.dart';

/// Biometric/PIN prompt text for saving relapse entries. Benzo-only saves
/// never move the lean/codeine clean timer, so the prompt must not say so.
String relapseAuthReason(List<RelapseLogEntry>? entries) {
  final safetyOnly =
      entries != null &&
      entries.isNotEmpty &&
      entries.every((entry) => !entry.effectiveType.isLean);
  return safetyOnly
      ? 'Authenticate to save this to your safety log. Your lean clean time is not reset.'
      : 'Authenticate to save these relapse events and update clean time.';
}

/// Longest "medicines for my doctor" note kept in state and backups.
const maxReportMedicinesLength = 600;

const defaultReasons = <String>[
  'I am done financing a habit that steals my evenings.',
  'I want my money, focus, and control back.',
  'I will not trade tomorrow\'s clarity for tonight\'s impulse.',
];

const defaultReminderMessages = <String>[
  'DO NOT BUY LEAN. YOU KNOW EXACTLY HOW THIS ENDS.',
  'THE RISK WINDOW IS NOT AN EXCUSE. MOVE, CALL SOMEONE, OR STAY HERE.',
  'YOU ARE NOT MISSING OUT. YOU ARE ABOUT TO PAY FOR THE SAME CYCLE.',
  'PUT THE MONEY DOWN. GET THROUGH THE NEXT TEN MINUTES.',
];

enum ProtectedActionResult {
  completed,
  authenticationRequired,
  denied,
  lockedOut,
}

extension ProtectedActionResultMessage on ProtectedActionResult {
  String get failureMessage => switch (this) {
    ProtectedActionResult.lockedOut =>
      'Too many incorrect PIN attempts. PIN entry is paused: 5 minutes, then 15, then 60 on repeat lockouts. Biometrics still work.',
    ProtectedActionResult.denied =>
      'Authentication failed. Nothing was changed.',
    ProtectedActionResult.authenticationRequired =>
      'Authentication is required to continue.',
    ProtectedActionResult.completed => '',
  };
}

enum RecoveryLoadStatus { loading, ready, error, incompatible }

class RecoverySaveException implements Exception {
  const RecoverySaveException();
  @override
  String toString() =>
      'Could not save. Your previous history is intact. Please try again.';
}

class RecoveryController extends ChangeNotifier {
  RecoveryController({
    RelapseLockGateway? relapseLock,
    RecoveryStateStore? store,
    DateTime Function()? now,
    GeofenceGateway? geofences,
    ZoneEntryInbox? zoneInbox,
    CheckInInbox? checkInInbox,
    Future<bool> Function(DateTime at)? scheduleCravingCheck,
    Future<void> Function()? cancelCravingCheck,
    Future<bool> Function(UseCheck check)? scheduleUseCheck,
    Future<void> Function()? cancelUseCheck,
    Future<void> Function(List<HighRiskNudge> nudges)?
    scheduleHighRiskDateReminders,
    Future<void> Function()? cancelHighRiskDateReminders,
    Future<bool> Function(DateTime at)? scheduleLogLater,
    Future<void> Function()? cancelLogLater,
    Future<UseCheck?> Function()? peekUseCheck,
    Future<UseCheck?> Function()? takeUseCheck,
    Future<String?> Function()? readZoneLedger,
    Future<void> Function(String value)? writeZoneLedger,
    FutureNoteService? futureNotes,
    ReflectionVault? reflectionVault,
    Future<void> Function(List<RealityNotice> notices)? scheduleRealityNotices,
  }) : _observeRealityNotices = scheduleRealityNotices,
       _legacyCravingSchedulerInjected = scheduleCravingCheck != null,
       reflection = ReflectionKeeper(
         // The app passes the secure-storage vault (recovery_provider); a
         // bare controller (tests, tools) keeps its key in memory only.
         vault:
             reflectionVault ??
             ReflectionVault(
               storage: MemoryReflectionKeyStorage(),
               rounds: 1000,
             ),
       ),
       // A substitute PIN gateway means there is no real secure storage
       // either: notes stay plain unless a service is passed in.
       _notes =
           futureNotes ??
           (relapseLock == null
               ? FutureNoteService()
               : FutureNoteService.unavailable()),
       _peekUseCheck =
           peekUseCheck ?? NotificationService.instance.peekPendingUseCheck,
       _takeUseCheck =
           takeUseCheck ??
           (() => NotificationService.instance.takePendingUseCheck()),
       _readZoneLedger = readZoneLedger ?? _readLedgerPref,
       _writeZoneLedger = writeZoneLedger ?? _writeLedgerPref,
       _scheduleUseCheck =
           scheduleUseCheck ?? NotificationService.instance.scheduleUseCheck,
       _cancelUseCheck =
           cancelUseCheck ?? NotificationService.instance.cancelUseCheck,
       _scheduleCravingCheck =
           scheduleCravingCheck ??
           ((at) => NotificationService.instance.scheduleCravingCheck(at: at)),
       _cancelCravingCheck =
           cancelCravingCheck ??
           NotificationService.instance.cancelCravingCheck,
       _scheduleLogLater =
           scheduleLogLater ??
           ((at) =>
               NotificationService.instance.scheduleLogLaterReminder(at: at)),
       _cancelLogLater =
           cancelLogLater ??
           NotificationService.instance.cancelLogLaterReminder,
       _zoneInbox = zoneInbox ?? const NoopZoneEntryInbox(),
       _checkInInbox = checkInInbox ?? const NoopCheckInInbox(),
       _relapseLock = relapseLock ?? SecureRelapseLockService.instance,
       _store = store ?? PreferencesRecoveryStateStore(),
       _now = now ?? DateTime.now,
       _geofences = geofences ?? const NoopGeofenceGateway(),
       _scheduleHighRiskDateReminders =
           scheduleHighRiskDateReminders ??
           NotificationService.instance.scheduleHighRiskDateReminders,
       _cancelHighRiskDateReminders =
           cancelHighRiskDateReminders ??
           NotificationService.instance.cancelHighRiskDateReminders;

  /// v8 adds `riskWindowLock` and `appLockPending`; v9 adds `zones`,
  /// `zoneMonitoring` and `backgroundGeofencing`; v10 adds the privacy and
  /// notification preferences (`streetTiles`, ...); v11 adds the opt-in
  /// `zoneHistory` flag and `zoneEntry` events. Older states need no
  /// transformation: missing keys take the safe defaults below.
  /// v12 adds `bottleMl`, `insightPreferences`, `cravingCheck` events and
  /// structured dose/cost/stress relapse metadata. Loading an older state
  /// converts free-text quantities that parse exactly (text is kept).
  /// v13 adds `appLockPolicy` (locking other apps) and `appUnlock` events.
  /// Older states load with the lock off.
  /// v14 adds `futureLetters` (notes to self). Older states load with none.
  /// v15 adds `stretchedWidgetView` (what a big NO LEAN widget shows).
  /// Older states load with `auto`.
  /// v16 adds `companion` (substances, triggers, reach-out texts, message
  /// history, slip notes). v13–v15 snapshots load with defaults.
  /// v17: (C) data fixes (see data_fixes_v12.dart), applied once on read.
  /// v18 adds `realityCheck` (reality-check prefs, fact rotation and the
  /// optional weight log). v2–v17 states load with defaults and lose nothing.

  final Future<void> Function(List<RealityNotice> notices)?
  _observeRealityNotices;
  final bool _legacyCravingSchedulerInjected;

  bool get _useNativeCravingNotice =>
      !_legacyCravingSchedulerInjected &&
      NotificationService.supportsAdaptiveNotices;

  /// v19 adds `reflection` (nightly reflections, autopsies, promises, friend
  /// notes, fix-your-life data; sealed while a PIN is set). v2–v18 states
  /// load with an empty reflection state; nothing else changes.
  /// v20 adds the optional evening alert preference under realityCheck.
  /// v21 adds `taper` (self-taper plans and daily check-ins). Loading never
  /// trusts the number alone: `taper` is read whenever it is present, and
  /// v2–v20 states (including beta.2's v19 and beta.4's v20) load with no
  /// taper and keep everything else.
  static const stateVersion = 21;

  /// Brutal self-reflection state (v19+).
  final ReflectionKeeper reflection;

  final Future<bool> Function(DateTime at) _scheduleCravingCheck;
  final Future<bool> Function(UseCheck check) _scheduleUseCheck;
  final Future<void> Function() _cancelUseCheck;
  final Future<UseCheck?> Function() _peekUseCheck;
  final Future<UseCheck?> Function() _takeUseCheck;
  final Future<String?> Function() _readZoneLedger;
  final Future<void> Function(String value) _writeZoneLedger;

  static const zoneLedgerPrefsKey = 'zone_use_check_ledger_v1';
  static Future<String?> _readLedgerPref() async =>
      (await SharedPreferences.getInstance()).getString(zoneLedgerPrefsKey);
  static Future<void> _writeLedgerPref(String value) async {
    await (await SharedPreferences.getInstance()).setString(
      zoneLedgerPrefsKey,
      value,
    );
  }

  final Future<bool> Function(DateTime at) _scheduleLogLater;
  final Future<void> Function() _cancelLogLater;

  /// The question is answered: a relapse was logged or SOS ended with an
  /// outcome, so the pending "Did you use?" (id 740) must not fire.
  Future<void> cancelUseCheck() async {
    pendingUseCheck = null;
    try {
      await _cancelUseCheck();
    } catch (_) {}
    _notify();
  }

  /// The single pending "Did you use?" check, mirrored from the device
  /// store so the dashboard card can show it. Null when nothing is waiting.
  UseCheck? pendingUseCheck;

  /// Re-reads the pending check (on open, resume and after answers).
  Future<void> refreshPendingUseCheck() async {
    try {
      pendingUseCheck = await _peekUseCheck();
    } catch (_) {}
    _notify();
  }

  /// The pending zone check, only once it is due and not expired. Drives the
  /// dashboard card.
  UseCheck? get dueZoneUseCheck {
    final check = pendingUseCheck;
    final now = _now();
    if (check == null || !check.trigger.isZoneCheck) return null;
    if (zoneCheckExpired(check, now) || !check.isDue(now)) return null;
    return check;
  }

  /// How many times "No, I stayed clean" was the answer after a zone visit.
  int get zonesResisted => events
      .where(
        (e) =>
            e.type == RecoveryEventType.cleanCheckIn &&
            e.metadata['zoneResisted'] == true,
      )
      .length;

  /// (A) Queues the "Did you use?" follow-up. Never blocks local history.
  Future<void> queueUseCheck(
    UseCheckTrigger trigger, {
    DateTime? at,
    String? zoneId,
    String? zoneName,
  }) async {
    // The exit button on a zone alert asks sooner, but only when the visit
    // check is not already waiting: that one carries the zone and visit time.
    if (trigger == UseCheckTrigger.zoneExit &&
        pendingUseCheck?.trigger == UseCheckTrigger.zoneVisit) {
      return;
    }
    final check = UseCheck(
      trigger: trigger,
      triggeredAt: at ?? _now(),
      zoneId: zoneId,
      zoneName: zoneName,
    );
    try {
      await _scheduleUseCheck(check);
    } catch (_) {}
    pendingUseCheck = check;
    _notify();
  }

  /// Asks "Did you use?" after a visit to a saved danger zone, unless the
  /// limits in zone_use_check.dart say not to. Works with zone history off
  /// and fully offline. Returns whether a check was queued.
  Future<bool> maybeQueueZoneUseCheck(ZoneEntry entry) async {
    try {
      final now = _now();
      final ledger = ZoneUseCheckLedger.decode(await _readZoneLedger());
      if (ledger.decide(entry, now) != ZoneUseCheckDecision.ask) return false;
      await _writeZoneLedger(ledger.withVisit(entry, now).encode());
      await queueUseCheck(
        UseCheckTrigger.zoneVisit,
        at: entry.at,
        // The place name is only kept when the user keeps zone history on.
        zoneId: zoneHistory ? entry.zoneId : null,
        zoneName: zoneHistory ? entry.zoneName : null,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Takes the pending check off the device store (answering it).
  Future<UseCheck?> takePendingUseCheck() async {
    UseCheck? check;
    try {
      check = await _takeUseCheck();
    } catch (_) {}
    pendingUseCheck = null;
    _notify();
    return check;
  }

  /// "No, I stayed clean". A zone check counts as a zone resisted; the
  /// event is a clean check-in either way. Returns the zones-resisted count.
  Future<int> answerUseCheckClean(UseCheck? check) async {
    final zone = check?.trigger.isZoneCheck == true;
    await appendEvent(
      RecoveryEvent.create(
        type: RecoveryEventType.cleanCheckIn,
        metadata: {
          if (zone) ...{
            'source': 'use_check',
            'zoneResisted': true,
            if (check!.zoneName != null) 'zoneName': check.zoneName,
            'visitAt': check.triggeredAt.toIso8601String(),
          },
        },
      ),
    );
    return zonesResisted;
  }

  /// "Not sure / later". Zone checks snooze 30 minutes up to
  /// [zoneUseCheckMaxSnoozes] times, then are dropped for good. Returns true
  /// when it will ask again.
  Future<bool> snoozeUseCheck(UseCheck check) async {
    if (check.trigger.isZoneCheck && zoneCheckExhausted(check)) {
      await cancelUseCheck();
      return false;
    }
    final next = check.snoozed(_now());
    try {
      await _scheduleUseCheck(next);
    } catch (_) {}
    pendingUseCheck = next;
    _notify();
    return true;
  }

  void _restoreRoughDay(Map<String, dynamic> map) {
    final state = RoughDayState.fromJson(map);
    roughDayStartedAt = state?.startedAt;
    roughDayUntil = state?.until;
    roughDaySource = state?.source;
  }

  void _setRoughDay({required RoughDaySource source}) {
    final now = _now();
    roughDayStartedAt = now;
    roughDayUntil = now.add(roughDayDuration);
    roughDaySource = source;
  }

  /// Opens the calm home for 24 hours. Safe to call again: the window restarts.
  Future<void> enterRoughDay({required RoughDaySource source}) =>
      _transaction(() async {
        _setRoughDay(source: source);
      });

  /// "Back to normal view": leaves early and drops any log-later nudge.
  Future<void> clearRoughDay() => _transaction(() async {
    roughDayStartedAt = null;
    roughDayUntil = null;
    roughDaySource = null;
    try {
      await _cancelLogLater();
    } catch (_) {}
  });

  /// Schedules a gentle "write it down" nudge, deferred past quiet hours.
  /// Returns the time it was scheduled for, or null if it could not be set.
  Future<DateTime?> remindToLogLater() async {
    var at = deferPastQuietHours(notificationPrefs, _now().add(logLaterDelay));
    try {
      final ok = await _scheduleLogLater(at);
      return ok ? at : null;
    } catch (_) {
      return null;
    }
  }

  final Future<void> Function() _cancelCravingCheck;

  final ZoneEntryInbox _zoneInbox;
  final CheckInInbox _checkInInbox;

  final RelapseLockGateway _relapseLock;
  final FutureNoteService _notes;
  final RecoveryStateStore _store;
  final DateTime Function() _now;
  final GeofenceGateway _geofences;
  final Future<void> Function(List<HighRiskNudge> nudges)
  _scheduleHighRiskDateReminders;
  final Future<void> Function() _cancelHighRiskDateReminders;

  /// Default on. Missing key on an older state keeps reminders enabled.
  bool highRiskDateReminders = true;

  /// 1–31, or null when payday reminders are off.
  int? paydayDay;

  List<CustomHighRiskDate> customHighRiskDates = const [];

  /// Bundled festival ids the user has turned off.
  Set<String> disabledBundledDateIds = const {};

  /// Occurrence key → simple plan note.
  Map<String, String> highRiskPlans = const {};

  /// When a worst weekday is detected, nudge 3 days before the next one.
  bool weekdayNudges = true;
  Future<void>? _loadFuture;
  Future<void> _writeQueue = Future.value();
  Map<String, dynamic> _extraState = {};
  bool _keepNoteKey = false;
  RecoveryLoadStatus loadStatus = RecoveryLoadStatus.loading;
  String? loadMessage;
  String? saveMessage;
  DateTime? lastOpenedAt;
  DateTime? welcomeBackSince;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  List<RecoveryEvent> events = [];

  /// (C) Double-tap copies hidden by the v12 fixes. Never deleted: kept in
  /// state and in backups, each marked `duplicateOf` the kept event.
  List<RecoveryEvent> hiddenDuplicates = [];
  DateTime? relapseCooldownUntil;
  String? relapseCooldownEventId;
  int cooldownMinutes = 15;

  /// Optional. Absent in older saves, which simply means "not a rough day".
  DateTime? roughDayStartedAt;
  DateTime? roughDayUntil;
  RoughDaySource? roughDaySource;

  bool get isRoughDay {
    final until = roughDayUntil;
    return until != null && _now().isBefore(until);
  }

  DateTime lastDose = DateTime.now();
  DateTime? lastPledge;
  int longestStreak = 0;
  List<CravingEntry> cravings = [];
  List<SosSession> sosSessions = [];
  Map<String, bool> cleanDays = {};

  double dailySpend = 0;

  /// Size of one "bottle" for dose logging (ml). Applies to new entries
  /// only; stored doses keep the ml they were logged with.
  double bottleMl = defaultBottleMl;

  /// Display currency for spend and money saved. Defaults to ₹.
  AppCurrency currency = AppCurrency.inr;

  /// Typical price of one bottle (the user's [bottleMl] size). Optional;
  /// when set with [usualDailyMl], [dailySpend] is derived from them.
  double? spendPerBottle;

  /// Usual amount used per day, stored in ml. Optional.
  double? usualDailyMl;

  /// When true, recorded costs on slips that did not reset the lean timer
  /// (benzo-only today) are subtracted from money saved.
  bool subtractOtherCosts = false;

  /// Optional named target the money-saved total is working toward.
  SavingsGoal? savingsGoal;

  /// Optional weekly recap notification (Sunday evening). Off by default.
  bool weeklyRecapNotify = false;

  /// Medicines the user wants their doctor to see on the report. Free text,
  /// stored only on this device and in their own backups.
  String reportMedicines = '';

  /// Insights dismissed "until the evidence changes": id -> evidenceKey.
  Map<String, String> dismissedInsights = {};
  List<String> reasons = List<String>.from(defaultReasons);
  List<String> reminderMessages = List<String>.from(defaultReminderMessages);
  RiskWindow riskWindow = const RiskWindow.defaultWindow();
  int postSosWindowMinutes = 60; // Default 1 hour
  bool scanlines = true;
  bool reduceMotion = false;
  bool highContrast = false;
  bool riskReminders = false;
  bool cravingPeakHeadsUp = true;
  bool peakHourLock = true;
  bool soundscape = false;
  bool hapticFeedback = true;
  FeedbackSoundEffect feedbackSound = FeedbackSoundEffect.neonPulse;
  bool requirePinAfterRelapse = false;

  /// Daily one-tap check-in notification. Optional keys, so no version bump:
  /// a state without them means off at 20:00.
  bool dailyCheckIn = false;
  int dailyCheckInMinutes = defaultCheckInMinutes;

  /// Auto-locks the app inside [riskWindow] when a PIN exists.
  bool riskWindowLock = true;

  /// Set when a relapse is logged; the app stays locked until authenticated.
  bool appLockPending = false;

  /// User-defined danger zones (state v9+).
  List<DangerZone> zones = [];

  /// Notes to self (state v14+). Shown only inside the app, behind the PIN.
  List<FutureLetter> futureLetters = [];

  /// The user's own "if X, then I will Y" plans. Optional: older saves and
  /// backups have none.
  List<IfThenPlan> ifThenPlans = [];

  /// True while notes are sealed on this phone (a PIN is set and the key is
  /// in secure storage). See `NoteCrypto` for the design.
  bool futureNotesEncrypted = false;

  /// Notes this phone cannot open (sealed under a PIN/key it does not hold,
  /// e.g. after a restore). They are kept, never dropped.
  Set<String> lockedNoteIds = {};
  CompanionState companion = const CompanionState();

  /// Self-taper plans and check-ins (state v18).
  TaperState taper = const TaperState();

  /// Reality-check facts: prefs, rotation, optional weights (state v18).
  RealityCheckState realityCheck = const RealityCheckState();

  /// In-app distance checks while NO LEAN is open (opt-in).
  bool zoneMonitoring = false;

  /// Online OSM street tiles on the zone map. Off = grid only, no requests.
  bool streetTiles = true;

  /// Always-on "Position status" notification while the app is open.
  /// Default on. Added without a state-version bump on purpose: a missing
  /// key reads as the default and unknown keys survive in older builds via
  /// `_extraState`, so states stay readable in both directions.
  bool positionNotification = true;

  /// Locking other apps (state v13+). Off until the user turns it on;
  /// never restored by an import.
  AppLockPolicy appLockPolicy = const AppLockPolicy();

  /// Opt-in zone visit log (name + time only). Default off for privacy.
  bool zoneHistory = false;

  /// Highest milestone reached since the UI last celebrated. Not persisted:
  /// the milestone events themselves are the record.
  int? pendingCelebration;

  /// Home widget privacy: neutral text, no counter, streak or risk state.
  bool widgetPrivacy = false;

  /// Substance swap watch (default on). Missing key keeps this default.
  bool swapWatchEnabled = true;
  DateTime? swapWatchDismissedAt;
  DateTime? swapWatchNotifiedAt;

  /// Quiet hours and lock-screen privacy for notifications.
  NotificationPrefs notificationPrefs = const NotificationPrefs();

  /// OS geofencing while the app is closed (opt-in, needs background location).
  bool backgroundGeofencing = false;
  EffectIntensity intensity = EffectIntensity.standard;
  DashboardNoticeStyle dashboardNoticeStyle = DashboardNoticeStyle.edgeRail;

  /// What a stretched NO LEAN widget shows (state v15+). Default: auto.
  StretchedWidgetView stretchedWidgetView = StretchedWidgetView.auto;
  bool isLoaded = false;

  void _recomputeDerivedState() {
    lastDose = computeLastDose(events);
    longestStreak = math.max(computeLongestStreak(events), streak);
    cleanDays = computeCleanDaysMap(events);

    cravings =
        events
            .where((e) => e.type == RecoveryEventType.craving)
            .map(
              (e) => CravingEntry(
                intensity: e.metadata['intensity'] as int? ?? 5,
                trigger: e.metadata['trigger'] as String? ?? 'Other',
                note: e.metadata['note'] as String? ?? '',
                createdAt: e.timestamp,
                stress: e.metadata['stress'] as int?,
                id: e.id,
              ),
            )
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final sosStarts = events.where((e) => e.type == RecoveryEventType.sosStart);
    final sosCompletes = events
        .where((e) => e.type == RecoveryEventType.sosComplete)
        .toList();

    final sessions = <SosSession>[];
    for (final start in sosStarts) {
      final startId = start.id;
      final complete = sosCompletes
          .where((e) => e.metadata['startId'] == startId)
          .firstOrNull;

      sessions.add(
        SosSession(
          id: start.id,
          startedAt: start.timestamp,
          completedAt: complete?.timestamp,
          debrief: complete?.metadata['debrief'] as String?,
        ),
      );
    }

    sessions.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    sosSessions = sessions;

    final pledges = events
        .where(
          (e) =>
              e.type == RecoveryEventType.pledge ||
              e.type == RecoveryEventType.cleanCheckIn,
        )
        .toList();
    if (pledges.isNotEmpty) {
      pledges.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      lastPledge = pledges.first.timestamp;
    } else {
      lastPledge = null;
    }
  }

  Future<void> load() => _loadFuture ??= _load();

  Future<void> retryLoad() async {
    if (isLoaded) return;
    _loadFuture = null;
    await load();
  }

  Future<void> _load() async {
    loadStatus = RecoveryLoadStatus.loading;
    loadMessage = null;
    _notify();
    try {
      final stored = await _store.read().timeout(const Duration(seconds: 15));
      final map = stored == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(stored) as Map);
      final version = map['stateVersion'];
      if (stored != null &&
          (version is! int || version < 2 || version > stateVersion)) {
        loadStatus = RecoveryLoadStatus.incompatible;
        loadMessage =
            'This recovery history needs a compatible app version. It has been kept unchanged.';
        _notify();
        return;
      }
      if (version is int && version <= 3 && map['pin'] is String) {
        await _migrateLegacyPin(map['pin'] as String);
        await _store.removeLegacyPin();
      }
      map.remove('pin');
      if (stored != null && version != stateVersion) {
        await _store.preserve(jsonEncode(map));
      }
      _extraState = Map.from(map);
      events = version is int && version < 6
          ? migrateLegacyRecovery(map)
          : _decodeCurrentEvents(map['events'] ?? (stored == null ? [] : null));
      if (version == 6) {
        // Repair day-level facts lost by earlier v5→v6 migrations when the
        // original backup is still present; never synthesize timed relapses.
        for (final copy in await _store.recoveryCopies()) {
          try {
            final legacy = Map<String, dynamic>.from(jsonDecode(copy) as Map);
            if (legacy['stateVersion'] is int && legacy['stateVersion'] <= 5) {
              final ids = events.map((e) => e.id).toSet();
              for (final event in migrateLegacyRecovery(legacy)) {
                if ((event.type == RecoveryEventType.daySummary ||
                        event.metadata['source'] == 'legacyLastPledge') &&
                    ids.add(event.id)) {
                  events.add(event);
                }
              }
            }
          } catch (_) {
            /* The preserved copy stays intact for manual recovery. */
          }
        }
      }
      _restoreSettings(map);
      if (stored != null && version is int && version < 12) {
        events = upgradeQuantityText(events);
      }
      hiddenDuplicates = _decodeHidden(map['hiddenDuplicates']);
      if (stored != null && version is int && version < 17) {
        final fixed = applyDataFixesV12(events, bottleMl: bottleMl);
        events = fixed.events;
        hiddenDuplicates = _mergeHidden(hiddenDuplicates, fixed.hidden);
      }
      zones = DangerZone.decodeList(map['zones']);
      futureLetters = _decodeLetters(map['futureLetters']);
      ifThenPlans = IfThenPlan.decodeList(map['ifThenPlans']);
      await _refreshLockedNotes();
      companion = CompanionState.fromJson(map['companion']);
      taper = TaperState.fromJson(map['taper']);
      realityCheck = RealityCheckState.fromJson(map['realityCheck']);
      try {
        await reflection.load(map['reflection'], seal: requirePinAfterRelapse);
      } catch (_) {
        /* Reflection is optional; the stored copy stays in _extraState. */
      }
      relapseCooldownUntil = DateTime.tryParse(
        map['relapseCooldownUntil']?.toString() ?? '',
      );
      relapseCooldownEventId = map['relapseCooldownEventId'] is String
          ? map['relapseCooldownEventId'] as String
          : null;
      _restoreRoughDay(map);
      final staleCooldownFixed = _reconcileCooldown();
      lastOpenedAt = DateTime.tryParse(map['lastOpenedAt']?.toString() ?? '');
      _ensureBaselineEvent();
      final reconciled = _sortAndRecompute();
      final previousVisit =
          lastOpenedAt ?? (events.isEmpty ? null : events.last.timestamp);
      welcomeBackSince =
          previousVisit != null &&
              DateTime.now().difference(previousVisit) >=
                  const Duration(hours: 6)
          ? previousVisit
          : null;
      // One write covers a migration, a stale-cooldown fix and a milestone
      // reconcile.
      if (version != stateVersion || staleCooldownFixed || reconciled) {
        await _store.write(jsonEncode(_snapshot()));
      }
      isLoaded = true;
      loadStatus = RecoveryLoadStatus.ready;
      _notify();
      unawaited(syncWidget());
      unawaited(_syncRiskNotifications());
      unawaited(_syncCravingPeak());
      unawaited(_syncDailyCheckIn());
      unawaited(_syncWeeklyRecap());
      unawaited(_syncReflectionNotifications());
      unawaited(_syncGeofences());
      unawaited(_syncTaperReminder());
      unawaited(_syncRealityNotices());
    } catch (_) {
      isLoaded = false;
      loadStatus = RecoveryLoadStatus.error;
      loadMessage =
          'Your recovery history could not be opened. Nothing has been reset. Retry, or export a preserved copy.';
      _notify();
    }
  }

  Future<List<String>> recoveryCopies() async {
    final current = await _store.read();
    return [?current, ...await _store.recoveryCopies()];
  }

  Future<void> markOpened() async {
    unawaited(_syncRealityNotices());
    try {
      await _transaction(() {
        if (lastOpenedAt != null &&
            DateTime.now().difference(lastOpenedAt!) >=
                const Duration(hours: 6)) {
          welcomeBackSince = lastOpenedAt;
        }
        lastOpenedAt = DateTime.now();
      });
    } on RecoverySaveException {
      /* The shell displays the non-blocking save error. */
    }
  }

  void _ensureBaselineEvent() {
    final hasCounterReset = events.any(
      (event) =>
          event.type == RecoveryEventType.recoveryStart ||
          event.type == RecoveryEventType.relapse,
    );
    if (hasCounterReset) return;

    final baseline = events.isEmpty
        ? DateTime.now()
        : events
              .map((event) => event.timestamp)
              .reduce((a, b) => a.isBefore(b) ? a : b);
    events.add(
      RecoveryEvent.create(
        type: RecoveryEventType.recoveryStart,
        timestamp: baseline,
      ),
    );
  }

  /// Sorts by occurred time, reconciles milestones and `streakLost` with
  /// any backdated, edited or imported relapse, then recomputes derived
  /// state. Returns true when the reconcile pass changed an event.
  bool _sortAndRecompute() {
    events.sort((a, b) {
      final byTime = a.timestamp.compareTo(b.timestamp);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    final reconciled = reconcileMilestones(events);
    final changed = !identical(reconciled, events);
    if (changed) events = reconciled;
    _recomputeDerivedState();
    return changed;
  }

  void _restoreSettings(Map<String, dynamic> map) {
    final spend = map['dailySpend'];
    if (spend is num && spend.isFinite && spend >= 0) {
      dailySpend = spend.toDouble();
    }
    final bottle = map['bottleMl'];
    if (bottle is num && isValidBottleMl(bottle)) {
      bottleMl = bottle.toDouble();
    }
    currency = AppCurrency.fromCode(map['currencyCode']);
    final perBottle = map['spendPerBottle'];
    spendPerBottle = perBottle is num && perBottle.isFinite && perBottle > 0
        ? perBottle.toDouble()
        : null;
    final usual = map['usualDailyMl'];
    usualDailyMl = usual is num && usual.isFinite && usual > 0
        ? usual.toDouble()
        : null;
    subtractOtherCosts = map['subtractOtherCosts'] == true;
    savingsGoal = SavingsGoal.tryParse(map['savingsGoal']);
    // Missing keys (old states and old backups) leave the current value.
    final recapNotify = map['weeklyRecapNotify'];
    if (recapNotify is bool) weeklyRecapNotify = recapNotify;
    final meds = map['reportMedicines'];
    if (meds is String) {
      reportMedicines = meds.length > maxReportMedicinesLength
          ? meds.substring(0, maxReportMedicinesLength)
          : meds;
    }
    final insightPrefs = map['insightPreferences'];
    if (insightPrefs is Map && insightPrefs['dismissed'] is Map) {
      dismissedInsights = {
        for (final entry in (insightPrefs['dismissed'] as Map).entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
      };
    }
    reasons = _decodeStrings(map['reasons'], reasons);
    reminderMessages = _decodeStrings(
      map['reminderMessages'],
      reminderMessages,
    );
    if (map['riskWindow'] is Map) {
      try {
        riskWindow = RiskWindow.fromJson(map['riskWindow']);
      } catch (_) {
        /* Optional setting. */
      }
    }
    int minutes(String key, int fallback, int min, int max) {
      final value = map[key];
      return value is num && value.isFinite
          ? value.round().clamp(min, max)
          : fallback;
    }

    postSosWindowMinutes = minutes(
      'postSosWindowMinutes',
      postSosWindowMinutes,
      15,
      360,
    );
    cooldownMinutes = minutes('cooldownMinutes', cooldownMinutes, 1, 120);
    bool flag(String key, bool fallback) =>
        map[key] is bool ? map[key] as bool : fallback;
    scanlines = flag('scanlines', scanlines);
    reduceMotion = flag('reduceMotion', reduceMotion);
    highContrast = flag('highContrast', highContrast);
    riskReminders = flag('riskReminders', riskReminders);
    cravingPeakHeadsUp = flag('cravingPeakHeadsUp', cravingPeakHeadsUp);
    peakHourLock = flag('peakHourLock', peakHourLock);
    soundscape = flag('soundscape', soundscape);
    hapticFeedback = flag('hapticFeedback', hapticFeedback);
    // A malformed protection flag must not silently disable authentication.
    requirePinAfterRelapse = map.containsKey('requirePinAfterRelapse')
        ? map['requirePinAfterRelapse'] != false
        : requirePinAfterRelapse;
    riskWindowLock = map.containsKey('riskWindowLock')
        ? map['riskWindowLock'] != false
        : riskWindowLock;
    appLockPending = map.containsKey('appLockPending')
        ? map['appLockPending'] != false
        : appLockPending;
    zoneMonitoring = flag('zoneMonitoring', zoneMonitoring);
    streetTiles = flag('streetTiles', streetTiles);
    positionNotification = flag('positionNotification', positionNotification);
    dailyCheckIn = flag('dailyCheckIn', dailyCheckIn);
    dailyCheckInMinutes = checkInMinutesFrom(
      map['dailyCheckInMinutes'],
      dailyCheckInMinutes,
    );
    if (map.containsKey('appLockPolicy')) {
      appLockPolicy = AppLockPolicy.fromJson(map['appLockPolicy']);
    }
    // Opt-in data collection: only an explicit true turns it on.
    if (map.containsKey('zoneHistory')) {
      zoneHistory = map['zoneHistory'] == true;
    }
    // Privacy flag: once present, anything but an explicit false stays private.
    if (map.containsKey('widgetPrivacy')) {
      widgetPrivacy = map['widgetPrivacy'] != false;
    }
    // Default on: only an explicit false turns the swap watch off.
    if (map.containsKey(swapWatchEnabledKey)) {
      swapWatchEnabled = map[swapWatchEnabledKey] != false;
    }
    final dismissed = DateTime.tryParse(
      map[swapWatchDismissedAtKey]?.toString() ?? '',
    );
    if (dismissed != null) swapWatchDismissedAt = dismissed;
    final notified = DateTime.tryParse(
      map[swapWatchNotifiedAtKey]?.toString() ?? '',
    );
    if (notified != null) swapWatchNotifiedAt = notified;
    if (map.containsKey('quietHoursEnabled') ||
        map.containsKey('quietHours') ||
        map.containsKey('hideSensitiveNotifications')) {
      notificationPrefs = NotificationPrefs.fromState(map);
    }
    NotificationService.instance.prefs = notificationPrefs;
    backgroundGeofencing = flag('backgroundGeofencing', backgroundGeofencing);
    feedbackSound = FeedbackSoundEffect.values.firstWhere(
      (v) => v.name == map['feedbackSound'],
      orElse: () => feedbackSound,
    );
    intensity = EffectIntensity.values.firstWhere(
      (v) => v.name == map['intensity'],
      orElse: () => intensity,
    );
    stretchedWidgetView = StretchedWidgetView.fromName(
      map['stretchedWidgetView'],
      fallback: stretchedWidgetView,
    );
    dashboardNoticeStyle = DashboardNoticeStyle.values.firstWhere(
      (value) => value.name == map['dashboardNoticeStyle'],
      orElse: () => dashboardNoticeStyle,
    );
    if (map.containsKey('highRiskDateReminders')) {
      highRiskDateReminders = map['highRiskDateReminders'] != false;
    }
    paydayDay = decodePaydayDay(map['paydayDay']);
    customHighRiskDates = decodeCustomHighRiskDates(map['customHighRiskDates']);
    disabledBundledDateIds = decodeIdSet(map['disabledBundledDateIds']);
    highRiskPlans = decodePlans(map['highRiskPlans']);
    if (map.containsKey('weekdayNudges')) {
      weekdayNudges = map['weekdayNudges'] != false;
    }
  }

  List<RecoveryEvent> _decodeCurrentEvents(Object? value) {
    if (value is! List) {
      throw const FormatException('Current state is missing its event log.');
    }
    final ids = <String>{};
    final decoded = <RecoveryEvent>[];
    for (final item in value) {
      if (item is! Map) {
        throw const FormatException(
          'Every stored recovery event must be an object.',
        );
      }
      final event = RecoveryEvent.fromJson(Map<String, dynamic>.from(item));
      if (!ids.add(event.id)) {
        throw FormatException(
          'Duplicate stored recovery event ID: ${event.id}',
        );
      }
      decoded.add(event);
    }
    return decoded;
  }

  List<String> _decodeStrings(Object? value, List<String> fallback) {
    if (value is! List) return List<String>.from(fallback);
    return value.whereType<String>().toList();
  }

  Future<void> _migrateLegacyPin(String? legacyPin) async {
    if (legacyPin == null || legacyPin.isEmpty) return;
    await _relapseLock.savePin(legacyPin);
    requirePinAfterRelapse = true;
  }

  int get streak => cleanDuration.inDays;
  Duration get cleanDuration {
    final elapsed = _now().difference(lastDose);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  MoneySavedSnapshot get moneySavedSnapshot => computeMoneySaved(
    dailySpend: dailySpend,
    bottleMl: bottleMl,
    cleanDuration: cleanDuration,
    events: events,
    lastDose: lastDose,
    currency: currency,
    spendPerBottle: spendPerBottle,
    usualDailyMl: usualDailyMl,
    subtractOtherCosts: subtractOtherCosts,
    goal: savingsGoal,
  );

  double get moneySaved => moneySavedSnapshot.moneySaved;
  bool get isRiskWindow => riskWindow.contains(_now());
  bool get isPeakHourLockActive => peakHourLock && isRiskWindow;

  /// The risk-window wall needs a credential; without a PIN nothing can lock.
  bool get riskWindowWallArmed => requirePinAfterRelapse && riskWindowLock;

  /// True after a relapse was logged with the lock enabled, until unlocked.
  bool get relockPending => requirePinAfterRelapse && appLockPending;
  RiskWindowEvidence get riskWindowEvidence =>
      computeRiskWindowEvidence(events, riskWindow);

  /// Daily risk-window alerts built only from the user's own logged data.
  List<RiskAlert> get riskAlertPlan =>
      _buildRiskAlerts(includePersonalText: true);

  List<RiskAlert> _buildRiskAlerts({required bool includePersonalText}) =>
      buildRiskAlertPlan(
        includePersonalText: includePersonalText,
        window: riskWindow,
        facts: computeRiskAlertFacts(
          events: events,
          window: riskWindow,
          cleanSince: lastDose,
        ),
        userMessages: [
          ?riskAlertOwnWords(
            reflection.content,
            reflection.settings,
            hideSensitive: notificationPrefs.hideSensitive,
          ),
          ...reminderMessages,
        ],
        // Warn earlier when logged slips start before the window opens.
        leadMinutes: adaptiveLeadMinutes(
          computeSlipPattern(events, riskWindow),
        ),
        planLine: _windowPlans.isEmpty
            ? null
            : planNotificationLine(_windowPlans.first),
      );

  List<IfThenPlan> get _windowPlans => plansForWindow(ifThenPlans);

  static List<RecoveryEvent> _decodeHidden(Object? raw) {
    if (raw is! List) return [];
    final out = <RecoveryEvent>[];
    for (final e in raw) {
      try {
        if (e is Map) {
          out.add(RecoveryEvent.fromJson(Map<String, dynamic>.from(e)));
        }
      } catch (_) {}
    }
    return out;
  }

  static List<RecoveryEvent> _mergeHidden(
    List<RecoveryEvent> current,
    Iterable<RecoveryEvent> extra,
  ) {
    final ids = current.map((e) => e.id).toSet();
    return [...current, ...extra.where((e) => ids.add(e.id))];
  }

  Map<String, dynamic> _snapshot() => {
    ..._extraState,
    'stateVersion': stateVersion,
    'lastOpenedAt': lastOpenedAt?.toIso8601String(),
    'events': events.map((e) => e.toJson()).toList(),
    'hiddenDuplicates': hiddenDuplicates.map((e) => e.toJson()).toList(),
    'relapseCooldownUntil': relapseCooldownUntil?.toIso8601String(),
    'relapseCooldownEventId': relapseCooldownEventId,
    'roughDayStartedAt': roughDayStartedAt?.toIso8601String(),
    'roughDayUntil': roughDayUntil?.toIso8601String(),
    'roughDaySource': roughDaySource?.name,
    'cooldownMinutes': cooldownMinutes,
    'dailySpend': dailySpend,
    'bottleMl': bottleMl,
    'currencyCode': currency.code,
    if (spendPerBottle != null) 'spendPerBottle': spendPerBottle,
    if (usualDailyMl != null) 'usualDailyMl': usualDailyMl,
    'subtractOtherCosts': subtractOtherCosts,
    if (savingsGoal != null) 'savingsGoal': savingsGoal!.toJson(),
    'weeklyRecapNotify': weeklyRecapNotify,
    'reportMedicines': reportMedicines,
    'insightPreferences': {'dismissed': dismissedInsights},
    'reasons': reasons,
    'reminderMessages': reminderMessages,
    'riskWindow': riskWindow.toJson(),
    'postSosWindowMinutes': postSosWindowMinutes,
    'scanlines': scanlines,
    'reduceMotion': reduceMotion,
    'highContrast': highContrast,
    'riskReminders': riskReminders,
    'cravingPeakHeadsUp': cravingPeakHeadsUp,
    'peakHourLock': peakHourLock,
    'soundscape': soundscape,
    'hapticFeedback': hapticFeedback,
    'feedbackSound': feedbackSound.name,
    'requirePinAfterRelapse': requirePinAfterRelapse,
    'riskWindowLock': riskWindowLock,
    'appLockPending': appLockPending,
    'zones': zones.map((zone) => zone.toJson()).toList(),
    'futureLetters': futureLetters.map((l) => l.toJson()).toList(),
    if (ifThenPlans.isNotEmpty)
      'ifThenPlans': ifThenPlans.map((p) => p.toJson()).toList(),
    'companion': companion.toJson(),
    'taper': taper.toJson(),
    'realityCheck': realityCheck.toJson(),
    'reflection': reflection.persisted,
    'zoneMonitoring': zoneMonitoring,
    'streetTiles': streetTiles,
    'positionNotification': positionNotification,
    'zoneHistory': zoneHistory,
    'appLockPolicy': appLockPolicy.toJson(),
    'widgetPrivacy': widgetPrivacy,
    swapWatchEnabledKey: swapWatchEnabled,
    if (swapWatchDismissedAt != null)
      swapWatchDismissedAtKey: swapWatchDismissedAt!.toIso8601String(),
    if (swapWatchNotifiedAt != null)
      swapWatchNotifiedAtKey: swapWatchNotifiedAt!.toIso8601String(),
    ...notificationPrefs.toJson(),
    'backgroundGeofencing': backgroundGeofencing,
    'intensity': intensity.name,
    'dashboardNoticeStyle': dashboardNoticeStyle.name,
    'stretchedWidgetView': stretchedWidgetView.name,
    'dailyCheckIn': dailyCheckIn,
    'dailyCheckInMinutes': dailyCheckInMinutes,
    'highRiskDateReminders': highRiskDateReminders,
    if (paydayDay != null) 'paydayDay': paydayDay,
    'customHighRiskDates': [
      for (final date in customHighRiskDates) date.toJson(),
    ],
    'disabledBundledDateIds': disabledBundledDateIds.toList(),
    'highRiskPlans': highRiskPlans,
    'weekdayNudges': weekdayNudges,
  };

  void _restoreSnapshot(Map<String, dynamic> map) {
    _extraState = Map.from(map);
    events = _decodeCurrentEvents(map['events']);
    _restoreSettings(map);
    zones = DangerZone.decodeList(map['zones']);
    futureLetters = _decodeLetters(map['futureLetters']);
    ifThenPlans = IfThenPlan.decodeList(map['ifThenPlans']);
    companion = CompanionState.fromJson(map['companion']);
    taper = TaperState.fromJson(map['taper']);
    realityCheck = RealityCheckState.fromJson(map['realityCheck']);
    reflection.restore(map['reflection']);
    relapseCooldownUntil = DateTime.tryParse(
      map['relapseCooldownUntil']?.toString() ?? '',
    );
    relapseCooldownEventId = map['relapseCooldownEventId'] is String
        ? map['relapseCooldownEventId'] as String
        : null;
    _restoreRoughDay(map);
    _reconcileCooldown();
    lastOpenedAt = DateTime.tryParse(map['lastOpenedAt']?.toString() ?? '');
    _sortAndRecompute();
  }

  Future<T> _transaction<T>(FutureOr<T> Function() change) {
    final result = _writeQueue.then((_) async {
      if (!isLoaded) {
        throw StateError(
          'Recovery history must be loaded before making changes.',
        );
      }
      final before = _snapshot();
      try {
        final value = await change();
        _sortAndRecompute();
        final next = _snapshot();
        if (jsonEncode(before) == jsonEncode(next)) return value;
        try {
          await _store.write(jsonEncode(next));
        } catch (_) {
          throw const RecoverySaveException();
        }
        saveMessage = null;
        final riskOrPeakChanged =
            before['riskReminders'] != next['riskReminders'] ||
            jsonEncode(before['riskWindow']) !=
                jsonEncode(next['riskWindow']) ||
            jsonEncode(before['reminderMessages']) !=
                jsonEncode(next['reminderMessages']) ||
            before['dailySpend'] != next['dailySpend'] ||
            before['hideSensitiveNotifications'] !=
                next['hideSensitiveNotifications'] ||
            (before['events'] as List).length !=
                (next['events'] as List).length ||
            jsonEncode(before['reflection']) != jsonEncode(next['reflection']);
        if (riskOrPeakChanged) {
          unawaited(_syncRiskNotifications());
        }
        final quietHoursChanged =
            before['quietHoursEnabled'] != next['quietHoursEnabled'] ||
            jsonEncode(before['quietHours']) != jsonEncode(next['quietHours']);
        if (riskOrPeakChanged ||
            quietHoursChanged ||
            ((_useNativeCravingNotice ||
                    realityCheck.notify ||
                    realityCheck.ambush) &&
                jsonEncode(before['events']) != jsonEncode(next['events']))) {
          unawaited(_syncRealityNotices());
        }
        if (riskOrPeakChanged ||
            before['cravingPeakHeadsUp'] != next['cravingPeakHeadsUp'] ||
            before['quietHoursEnabled'] != next['quietHoursEnabled'] ||
            jsonEncode(before['quietHours']) !=
                jsonEncode(next['quietHours'])) {
          unawaited(_syncCravingPeak());
        }
        if (before['dailyCheckIn'] != next['dailyCheckIn'] ||
            before['dailyCheckInMinutes'] != next['dailyCheckInMinutes'] ||
            before['quietHoursEnabled'] != next['quietHoursEnabled'] ||
            jsonEncode(before['quietHours']) !=
                jsonEncode(next['quietHours']) ||
            before['hideSensitiveNotifications'] !=
                next['hideSensitiveNotifications'] ||
            before['requirePinAfterRelapse'] !=
                next['requirePinAfterRelapse']) {
          unawaited(_syncDailyCheckIn());
        }
        if (before['highRiskDateReminders'] != next['highRiskDateReminders'] ||
            before['paydayDay'] != next['paydayDay'] ||
            jsonEncode(before['customHighRiskDates']) !=
                jsonEncode(next['customHighRiskDates']) ||
            jsonEncode(before['disabledBundledDateIds']) !=
                jsonEncode(next['disabledBundledDateIds']) ||
            jsonEncode(before['highRiskPlans']) !=
                jsonEncode(next['highRiskPlans']) ||
            before['weekdayNudges'] != next['weekdayNudges'] ||
            before['hideSensitiveNotifications'] !=
                next['hideSensitiveNotifications'] ||
            jsonEncode(before['quietHours']) !=
                jsonEncode(next['quietHours']) ||
            before['quietHoursEnabled'] != next['quietHoursEnabled'] ||
            (before['events'] as List).length !=
                (next['events'] as List).length) {
          unawaited(_syncHighRiskDateReminders());
        }
        if (before['weeklyRecapNotify'] != next['weeklyRecapNotify'] ||
            before['hideSensitiveNotifications'] !=
                next['hideSensitiveNotifications'] ||
            before['quietHoursEnabled'] != next['quietHoursEnabled'] ||
            jsonEncode(before['quietHours']) !=
                jsonEncode(next['quietHours'])) {
          unawaited(_syncWeeklyRecap());
        }
        if (jsonEncode(before['reflection']) !=
                jsonEncode(next['reflection']) ||
            before['hideSensitiveNotifications'] !=
                next['hideSensitiveNotifications'] ||
            jsonEncode(before['riskWindow']) !=
                jsonEncode(next['riskWindow'])) {
          unawaited(_syncReflectionNotifications());
        }
        if (jsonEncode(before['zones']) != jsonEncode(next['zones']) ||
            before['backgroundGeofencing'] != next['backgroundGeofencing']) {
          unawaited(_syncGeofences());
        }
        unawaited(syncWidget());
        _notify();
        return value;
      } catch (error) {
        _restoreSnapshot(before);
        if (error is RecoverySaveException) saveMessage = error.toString();
        _notify();
        rethrow;
      }
    });
    _writeQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<void> appendEvent(RecoveryEvent event) => _transaction(() async {
    if (event.type == RecoveryEventType.relapse ||
        event.type == RecoveryEventType.recoveryStart) {
      throw StateError('Use the protected relapse flow for timer changes.');
    }
    if (events.any((existing) => existing.id == event.id)) {
      throw StateError('Duplicate event ID.');
    }
    events.add(event);
    _sortAndRecompute();
  });

  /// Records a finished or stopped Code Instead block. Validation lives in
  /// [RecoveryEvent.validateMetadata]; the UI decides what is worth keeping.
  Future<void> recordCodeSession({
    required Map<String, Object> metadata,
    required DateTime at,
  }) => appendEvent(
    RecoveryEvent.create(
      type: RecoveryEventType.codeSession,
      timestamp: at,
      metadata: metadata,
    ),
  );

  /// Records every milestone the current streak has reached but not yet
  /// logged, each stamped at the moment it was reached (last dose + N days),
  /// and queues one celebration for the highest. Cheap when nothing is due,
  /// so the shell can call it on a timer.
  Future<int?> syncMilestones() async {
    if (!isLoaded) return null;
    if (dueMilestones(
      events: events,
      lastDose: lastDose,
      now: _now(),
    ).isEmpty) {
      return null;
    }
    final reached = await _transaction(() {
      final due = dueMilestones(
        events: events,
        lastDose: lastDose,
        now: _now(),
      );
      if (due.isEmpty) return null;
      final resetRecordedAt = _latestResetRecordedAt();
      int? celebrate;
      for (final milestone in due) {
        final backfilled = milestoneIsBackfilled(
          milestone: milestone,
          lastDose: lastDose,
          resetRecordedAt: resetRecordedAt,
        );
        if (!backfilled) celebrate = milestone.days;
        events.add(
          RecoveryEvent.create(
            type: RecoveryEventType.milestone,
            timestamp: lastDose.add(Duration(days: milestone.days)),
            metadata: {
              'days': milestone.days,
              'label': milestone.label,
              'source': 'auto',
              if (backfilled) 'backfilled': true,
            },
          ),
        );
      }
      _sortAndRecompute();
      return celebrate;
    });
    if (reached != null) {
      pendingCelebration = reached;
      _notify();
    }
    return reached;
  }

  /// Drops an expired or orphaned cooldown (plan P0-4).
  /// Returns true when the stored cooldown changed.
  bool _reconcileCooldown([DateTime? now]) {
    final before = (relapseCooldownUntil, relapseCooldownEventId);
    final state = reconcileCooldown(
      until: relapseCooldownUntil,
      eventId: relapseCooldownEventId,
      events: events,
      now: now ?? DateTime.now(),
    );
    relapseCooldownUntil = state.until;
    relapseCooldownEventId = state.eventId;
    return before != (relapseCooldownUntil, relapseCooldownEventId);
  }

  /// When the reset that started the current streak was written down. A
  /// relapse logged "3 h ago" was recorded now, not 3 h ago. The current
  /// streak starts at the latest reset by *occurred* time, whatever order
  /// the resets were saved in; old entries without `recordedAt` count as
  /// recorded when they occurred.
  DateTime? _latestResetRecordedAt() {
    RecoveryEvent? latest;
    for (final e in events) {
      if (!resetsLeanCleanTimer(e)) continue;
      if (latest == null || !e.timestamp.isBefore(latest.timestamp)) {
        latest = e;
      }
    }
    if (latest == null) return null;
    return recordedAtOf(latest) ?? latest.timestamp;
  }

  /// P0-5 one-tap "Used": logs a relapse at now. A second tap inside
  /// [doubleTapWindow] is a double-tap, not a second use, and is ignored
  /// (same rule as the v12 data fix, see double_tap.dart).
  bool _quickUseInFlight = false;

  Future<ProtectedActionResult> quickLogUsed({
    String source = 'one_tap',
    String? pin,
    bool tryBiometrics = true,
  }) async {
    final now = DateTime.now();
    final candidate = RecoveryEvent.create(
      type: RecoveryEventType.relapse,
      timestamp: now,
      metadata: {'recordedAt': now.toIso8601String(), 'quick': true},
    );
    final duplicate =
        _quickUseInFlight ||
        events.any(
          (e) =>
              e.type == RecoveryEventType.relapse &&
              e.metadata['quick'] == true &&
              isDoubleTap(e, candidate),
        );
    if (duplicate) return ProtectedActionResult.completed;
    _quickUseInFlight = true;
    try {
      return await recordRelapse(
        pin: pin,
        tryBiometrics: tryBiometrics,
        occurredAt: [now],
        source: source,
        extraMetadata: const {'quick': true},
      );
    } finally {
      _quickUseInFlight = false;
    }
  }

  void consumeCelebration() {
    if (pendingCelebration == null) return;
    pendingCelebration = null;
    _notify();
  }

  /// The controller's clock (injectable in tests), for UI that must agree
  /// with how events were timed.
  DateTime get currentTime => _now();

  /// Set by a save that left a codeine + benzo/alcohol mix in the last 24 h
  /// (by occurred time). One per save, however many entries it held. Not
  /// persisted: the log is the record and the mix is re-derived from it.
  MixingAlert? pendingMixingAlert;

  /// Set by a save the app should offer a 3-tap review for. Not persisted.
  SlipReviewRequest? pendingSlipReview;

  void _queueSlipFollowUp(Iterable<RecoveryEvent> saved) {
    final added = saved.toList();
    if (added.isEmpty) return;
    pendingMixingAlert = detectMixingAlert(
      events: events,
      now: _now(),
      involving: {for (final e in added) e.id},
    );
    pendingSlipReview = slipReviewFor(added);
    _notify();
  }

  MixingAlert? takeMixingAlert() {
    final alert = pendingMixingAlert;
    pendingMixingAlert = null;
    return alert;
  }

  SlipReviewRequest? takeSlipReview() {
    final request = pendingSlipReview;
    pendingSlipReview = null;
    return request;
  }

  /// Adds the user's review answers to the relapse events they describe.
  ///
  /// No PIN needed: it only adds optional context (place, company, triggers)
  /// to slips the user just logged, never changes a time, type or timer, and
  /// removes nothing. Returns how many events were updated.
  Future<int> recordSlipReview(Set<String> eventIds, SlipReview review) =>
      _transaction(() async {
        if (review.isEmpty) return 0;
        var updated = 0;
        for (var i = 0; i < events.length; i++) {
          final e = events[i];
          if (e.type != RecoveryEventType.relapse || !eventIds.contains(e.id)) {
            continue;
          }
          events[i] = e.copyWith(
            metadata: applySlipReview(e.metadata, review, now: _now()),
          );
          updated++;
        }
        return updated;
      });

  /// Adds the user's quick tags (where, who, mood, cash) to a craving they
  /// logged. Optional context only: no PIN, nothing removed except the tag
  /// keys themselves, no time or intensity changes. Returns false when the
  /// craving is gone.
  Future<bool> recordTriggerTags(String cravingId, TriggerTags tags) =>
      _transaction(() async {
        final i = events.indexWhere(
          (e) => e.id == cravingId && e.type == RecoveryEventType.craving,
        );
        if (i < 0) return false;
        events[i] = events[i].copyWith(
          metadata: applyTriggerTags(events[i].metadata, tags, now: _now()),
        );
        return true;
      });

  Future<IfThenPlan> addIfThenPlan({
    required String ifText,
    required String thenText,
    Set<PlanSurface> surfaces = IfThenPlan.defaultSurfaces,
    String? zoneId,
    String? mood,
  }) async {
    final plan = IfThenPlan.create(
      ifText: ifText,
      thenText: thenText,
      at: _now(),
      surfaces: surfaces,
      zoneId: zoneId,
      mood: mood,
    );
    await _transaction(() async {
      if (ifThenPlans.length >= IfThenPlan.maxPlans) {
        throw StateError('You can keep up to ${IfThenPlan.maxPlans} plans.');
      }
      ifThenPlans = [...ifThenPlans, plan];
    });
    unawaited(_syncRiskNotifications());
    return plan;
  }

  /// Merges the plans from an imported backup (its `preferences` block) by
  /// id. They are the user's own writing, so they come over whether or not
  /// the other preferences are restored. Bad items are skipped, never an
  /// error. Returns how many were added.
  Future<int> mergeImportedPlans(Map<String, dynamic>? preferences) async {
    final incoming = IfThenPlan.decodeList(preferences?['ifThenPlans']);
    if (incoming.isEmpty) return 0;
    var added = 0;
    await _transaction(() async {
      final ids = ifThenPlans.map((p) => p.id).toSet();
      final fresh = incoming.where((p) => ids.add(p.id)).toList();
      final room = IfThenPlan.maxPlans - ifThenPlans.length;
      final taken = fresh.take(room < 0 ? 0 : room).toList();
      added = taken.length;
      ifThenPlans = [...ifThenPlans, ...taken];
    });
    unawaited(_syncRiskNotifications());
    return added;
  }

  Future<void> updateIfThenPlan(IfThenPlan plan) async {
    await _transaction(() async {
      ifThenPlans = [for (final p in ifThenPlans) p.id == plan.id ? plan : p];
    });
    unawaited(_syncRiskNotifications());
  }

  Future<void> deleteIfThenPlan(String id) async {
    await _transaction(() async {
      ifThenPlans = ifThenPlans.where((p) => p.id != id).toList();
    });
    unawaited(_syncRiskNotifications());
  }

  /// Plans to bring up now: in the risk window or near the usual peak.
  List<IfThenPlan> get plansDueNow =>
      isPlanMoment(now: _now(), window: riskWindow, events: events)
      ? plansForWindow(ifThenPlans)
      : const [];

  Future<void> clearRelapseCooldown(String reason) => _transaction(() async {
    if (relapseCooldownUntil == null && relapseCooldownEventId == null) return;
    relapseCooldownUntil = null;
    var index = relapseCooldownEventId == null
        ? -1
        : events.indexWhere((event) => event.id == relapseCooldownEventId);
    if (index == -1) {
      index = events.lastIndexWhere(
        (event) => event.type == RecoveryEventType.relapse,
      );
    }
    if (index != -1) {
      final metadata = Map<String, dynamic>.from(events[index].metadata);
      metadata['debrief'] = reason.trim();
      events[index] = events[index].copyWith(
        metadata: RecoveryEvent.validateMetadata(
          RecoveryEventType.relapse,
          metadata,
        ),
      );
    }
    relapseCooldownEventId = null;
    _sortAndRecompute();
  });

  Future<ProtectedActionResult> deleteEvent({
    required String id,
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    final event = events.where((candidate) => candidate.id == id).firstOrNull;
    if (event == null || event.type == RecoveryEventType.recoveryStart) {
      return ProtectedActionResult.denied;
    }
    final authorization = await _authorizeProtectedAction(
      pin: pin,
      tryBiometrics: tryBiometrics,
      reason: 'Authenticate to permanently change recovery history.',
    );
    if (authorization != ProtectedActionResult.completed) return authorization;

    events.removeWhere(
      (candidate) =>
          candidate.id == id ||
          (event.type == RecoveryEventType.sosStart &&
              candidate.type == RecoveryEventType.sosComplete &&
              candidate.metadata['startId'] == id),
    );
    if (relapseCooldownEventId == id) {
      relapseCooldownUntil = null;
      relapseCooldownEventId = null;
    }
    _ensureBaselineEvent();
    _sortAndRecompute();
    return ProtectedActionResult.completed;
  });

  Future<ProtectedActionResult> editEventMetadata({
    required String id,
    required Map<String, dynamic> metadata,
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    final index = events.indexWhere((e) => e.id == id);
    if (index == -1 || events[index].type == RecoveryEventType.recoveryStart) {
      return ProtectedActionResult.denied;
    }
    final validated = RecoveryEvent.validateMetadata(
      events[index].type,
      metadata,
    );
    final authorization = await _authorizeProtectedAction(
      pin: pin,
      tryBiometrics: tryBiometrics,
      reason: 'Authenticate to permanently change recovery history.',
    );
    if (authorization != ProtectedActionResult.completed) return authorization;

    events[index] = events[index].copyWith(metadata: validated);
    _sortAndRecompute();
    return ProtectedActionResult.completed;
  });

  /// Edits one saved relapse in place: its facts and when it happened.
  ///
  /// The event keeps its id, batch, source and original `recordedAt`, so a
  /// day saved by a multi-day log can be corrected without touching the
  /// other days from the same save. `editedAt` records the change. Clean
  /// time, milestones and the heat map are recomputed from the new time.
  Future<ProtectedActionResult> editRelapseEntry({
    required String id,
    required RelapseLogEntry entry,
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    final index = events.indexWhere((e) => e.id == id);
    if (index == -1 || events[index].type != RecoveryEventType.relapse) {
      return ProtectedActionResult.denied;
    }
    entry.validate();
    final authorization = await _authorizeProtectedAction(
      pin: pin,
      tryBiometrics: tryBiometrics,
      reason: 'Authenticate to permanently change recovery history.',
    );
    if (authorization != ProtectedActionResult.completed) return authorization;

    final original = events[index];
    final at = entry.occurredAt;
    final others = [
      for (final e in events)
        if (e.id != id) e,
    ];
    final resetsLean = entry.effectiveType.isLean;
    final resets =
        others
            .where((e) => resetsLeanCleanTimer(e) && !e.timestamp.isAfter(at))
            .toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final lost = !resetsLean || resets.isEmpty
        ? 0
        : at.difference(resets.last.timestamp).inDays;
    final metadata = Map<String, dynamic>.from(original.metadata)
      ..removeWhere((key, _) => RelapseLogEntry.metadataKeys.contains(key))
      ..addAll(entry.toMetadata())
      ..['streakLost'] = lost
      ..['editedAt'] = DateTime.now().toIso8601String();
    events[index] = RecoveryEvent.fromJson({
      'id': original.id,
      'type': RecoveryEventType.relapse.name,
      'timestamp': at.toIso8601String(),
      'metadata': metadata,
    });
    _reconcileCooldown();
    _sortAndRecompute();
    return ProtectedActionResult.completed;
  });

  Future<ProtectedActionResult> mergeImportedEvents(
    List<RecoveryEvent> importedEvents, {
    List<DangerZone> importedZones = const [],
    List<FutureLetter> importedLetters = const [],
    List<RecoveryEvent> importedHidden = const [],
    CompanionState? importedCompanion,
    TaperState? importedTaper,
    RealityCheckState? importedRealityCheck,
    Object? importedReflection,
    Map<String, dynamic>? preferences,
    bool restorePreferences = false,
    String? pin,
    bool tryBiometrics = true,
  }) async {
    lastImportKeptRiskWindow = false;
    var keptWindow = false;
    try {
      final result = await _transaction(() async {
        final authorization = await _authorizeProtectedAction(
          reason: 'Authenticate to merge recovery history.',
          pin: pin,
          tryBiometrics: tryBiometrics,
        );
        if (authorization != ProtectedActionResult.completed) {
          return authorization;
        }
        final existingIds = {
          ...events.map((e) => e.id),
          ...hiddenDuplicates.map((e) => e.id),
        };
        for (final event in importedEvents) {
          if (existingIds.add(event.id)) events.add(event);
        }
        hiddenDuplicates = _mergeHidden(
          hiddenDuplicates,
          importedHidden.where((e) => !events.any((v) => v.id == e.id)),
        );
        final zoneIds = zones.map((zone) => zone.id).toSet();
        final newZones = importedZones
            .where((zone) => zoneIds.add(zone.id))
            .toList();
        if (zones.length + newZones.length > DangerZone.maxZones) {
          throw StateError(
            'This backup would exceed ${DangerZone.maxZones} danger zones.',
          );
        }
        zones = [...zones, ...newZones];
        final letterIds = futureLetters.map((l) => l.id).toSet();
        final newLetters = importedLetters
            .where((l) => letterIds.add(l.id))
            .toList();
        if (futureLetters.length + newLetters.length >
            FutureLetter.maxLetters) {
          throw StateError('This backup would exceed 100 notes.');
        }
        futureLetters = [...futureLetters, ...newLetters];
        if (importedCompanion != null) {
          companion = companion.mergeImported(importedCompanion);
        }
        if (importedRealityCheck != null) {
          realityCheck = realityCheck.mergeImported(importedRealityCheck);
        }
        if (importedTaper != null && !importedTaper.isEmpty) {
          taper = taper.mergeImported(importedTaper);
          unawaited(_syncTaperReminder());
        }
        if (importedReflection != null) {
          await reflection.mergeImported(
            importedReflection,
            seal: requirePinAfterRelapse,
          );
        }
        if (restorePreferences && preferences != null) {
          final previousWindow = riskWindow;
          final incoming = Map<String, dynamic>.from(preferences)
            ..remove('requirePinAfterRelapse')
            ..remove('riskWindowLock')
            ..remove('appLockPending')
            ..remove('zones')
            ..remove('zoneMonitoring')
            ..remove('streetTiles')
            ..remove('positionNotification')
            ..remove('zoneHistory')
            ..remove('appLockPolicy')
            ..remove('widgetPrivacy')
            ..remove('quietHoursEnabled')
            ..remove('quietHours')
            ..remove('hideSensitiveNotifications')
            ..remove('weeklyRecapNotify')
            ..remove('backgroundGeofencing')
            ..remove('insightPreferences')
            ..remove('pin');
          // Import already needs the PIN when one exists, but that PIN is for
          // merging history, not for shortening lock hours. If the backup
          // window would remove minutes that currently protect the wall or a
          // risk-window app schedule, keep the current hours.
          final importedWindow = incoming.containsKey('riskWindow')
              ? RiskWindow.fromJson(incoming['riskWindow'])
              : previousWindow;
          final keepWindow =
              riskWindowProtectsLocks && !importedWindow.covers(previousWindow);
          if (keepWindow) incoming.remove('riskWindow');
          keptWindow = keepWindow;
          _restoreSettings(incoming);
          if (keepWindow) {
            events.add(
              RecoveryEvent.create(
                type: RecoveryEventType.settingsChange,
                timestamp: _now(),
                metadata: {
                  'setting': 'riskWindow',
                  'from': previousWindow.label,
                  'newValue': previousWindow.label,
                  'source': 'import',
                  'kept': true,
                  'ignored': importedWindow.label,
                },
              ),
            );
          } else if (riskWindow.startMinutes != previousWindow.startMinutes ||
              riskWindow.endMinutes != previousWindow.endMinutes) {
            events.add(
              RecoveryEvent.create(
                type: RecoveryEventType.settingsChange,
                timestamp: _now(),
                metadata: {
                  'setting': 'riskWindow',
                  'from': previousWindow.label,
                  'newValue': riskWindow.label,
                  'source': 'import',
                },
              ),
            );
          }
        }
        _ensureBaselineEvent();
        _sortAndRecompute();
        return ProtectedActionResult.completed;
      });
      lastImportKeptRiskWindow =
          result == ProtectedActionResult.completed && keptWindow;
      return result;
    } catch (error) {
      lastImportKeptRiskWindow = false;
      rethrow;
    }
  }

  Map<String, dynamic> get portablePreferences => {
    if (ifThenPlans.isNotEmpty)
      'ifThenPlans': ifThenPlans.map((p) => p.toJson()).toList(),
    'dailySpend': dailySpend,
    'bottleMl': bottleMl,
    'currencyCode': currency.code,
    if (spendPerBottle != null) 'spendPerBottle': spendPerBottle,
    if (usualDailyMl != null) 'usualDailyMl': usualDailyMl,
    'subtractOtherCosts': subtractOtherCosts,
    if (savingsGoal != null) 'savingsGoal': savingsGoal!.toJson(),
    if (reportMedicines.isNotEmpty) 'reportMedicines': reportMedicines,
    'reasons': reasons,
    'reminderMessages': reminderMessages,
    'riskWindow': riskWindow.toJson(),
    'postSosWindowMinutes': postSosWindowMinutes,
    'cooldownMinutes': cooldownMinutes,
    'scanlines': scanlines,
    'reduceMotion': reduceMotion,
    'highContrast': highContrast,
    'riskReminders': riskReminders,
    'cravingPeakHeadsUp': cravingPeakHeadsUp,
    'peakHourLock': peakHourLock,
    'soundscape': soundscape,
    'hapticFeedback': hapticFeedback,
    'feedbackSound': feedbackSound.name,
    'intensity': intensity.name,
    'dashboardNoticeStyle': dashboardNoticeStyle.name,
    'stretchedWidgetView': stretchedWidgetView.name,
    swapWatchEnabledKey: swapWatchEnabled,
    if (swapWatchDismissedAt != null)
      swapWatchDismissedAtKey: swapWatchDismissedAt!.toIso8601String(),
    if (swapWatchNotifiedAt != null)
      swapWatchNotifiedAtKey: swapWatchNotifiedAt!.toIso8601String(),
    'dailyCheckIn': dailyCheckIn,
    'dailyCheckInMinutes': dailyCheckInMinutes,
    'highRiskDateReminders': highRiskDateReminders,
    if (paydayDay != null) 'paydayDay': paydayDay,
    'customHighRiskDates': [
      for (final date in customHighRiskDates) date.toJson(),
    ],
    'disabledBundledDateIds': disabledBundledDateIds.toList(),
    'highRiskPlans': highRiskPlans,
    'weekdayNudges': weekdayNudges,
  };

  Future<void> pledge() async {
    await appendEvent(RecoveryEvent.create(type: RecoveryEventType.pledge));
  }

  /// Logs a craving and schedules the 15-minute recheck prompt (unless it
  /// would land in quiet hours). Returns the new event id.
  Future<String> recordCraving(CravingEntry entry) async {
    final event = RecoveryEvent.create(
      type: RecoveryEventType.craving,
      timestamp: entry.createdAt,
      metadata: entry.toJson()..remove('id'),
    );
    // (C) A double-tap on SAVE is one craving, not two (shared rule).
    final twin = events.reversed
        .where((e) => double_tap.isDoubleTap(e, event))
        .firstOrNull;
    if (twin != null) return twin.id;
    await appendEvent(event);
    final due = event.timestamp.add(cravingCheckDelay);
    if (due.isAfter(_now())) {
      try {
        if (_useNativeCravingNotice && entry.intensity >= 8) {
          await _cancelCravingCheck();
        } else {
          await _scheduleCravingCheck(due);
        }
      } catch (_) {
        /* Notifications never block local history. */
      }
    }
    unawaited(queueUseCheck(UseCheckTrigger.craving, at: event.timestamp));
    return event.id;
  }

  static const cravingCheckDelay = Duration(minutes: 15);

  /// A recheck is offered for this long after the craving.
  static const cravingCheckExpiry = Duration(hours: 6);

  /// The newest craving that is due for a recheck: at least 15 minutes old,
  /// under 6 hours old, and not yet rechecked. Older cravings are not
  /// nagged about.
  RecoveryEvent? get pendingCravingCheck {
    final now = _now();
    final latest = events
        .where(
          (e) =>
              e.type == RecoveryEventType.craving && !e.timestamp.isAfter(now),
        )
        .lastOrNull;
    if (latest == null ||
        events.any(
          (e) =>
              e.type == RecoveryEventType.cravingCheck &&
              e.metadata['cravingId'] == latest.id,
        )) {
      return null;
    }
    final age = now.difference(latest.timestamp);
    if (age < cravingCheckDelay || age > cravingCheckExpiry) return null;
    return latest;
  }

  RecoveryEvent? adaptiveRecheckFor(String id) {
    final plan = planStrongCravingNotice(events, _now(), notificationPrefs);
    if (plan?.event.id != id || _now().isBefore(plan!.opens)) return null;
    return plan.event;
  }

  /// Records how a craving feels on recheck (0 = gone). The outcome is
  /// derived from the original intensity.
  Future<void> recordCravingCheck({
    required String cravingId,
    required int intensity,
  }) async {
    final craving = events
        .where((e) => e.id == cravingId && e.type == RecoveryEventType.craving)
        .firstOrNull;
    if (craving == null) throw StateError('Craving not found.');
    final original = craving.metadata['intensity'] as int;
    await appendEvent(
      RecoveryEvent.create(
        type: RecoveryEventType.cravingCheck,
        timestamp: _now(),
        metadata: {
          'cravingId': cravingId,
          'intensity': intensity.clamp(0, 10),
          'outcome': cravingCheckOutcome(original, intensity.clamp(0, 10)),
          'originalIntensity': original,
        },
      ),
    );
    try {
      await _cancelCravingCheck();
    } catch (_) {
      /* Optional. */
    }
  }

  /// Finished 10-minute ride-it-out: stored as a craving + recheck with
  /// optional metadata, so older backups and older apps keep working.
  /// Does not schedule the 15-minute recheck or a "did you use?" prompt.
  Future<void> recordUrgeRide({
    required DateTime startedAt,
    required UrgeRideOutcome outcome,
    required UrgeRideActivity activity,
    bool hapticPacing = false,
    int intensityBefore = 5,
    int plannedMinutes = 10,
  }) => _transaction(() async {
    final ended = _now();
    final start = startedAt.isAfter(ended) ? ended : startedAt;
    final ride = UrgeRide(
      startedAt: start,
      endedAt: ended,
      outcome: outcome,
      activity: activity,
      hapticPacing: hapticPacing,
      intensityBefore: intensityBefore,
      plannedMinutes: plannedMinutes,
      id: 'pending',
    );
    final craving = RecoveryEvent.create(
      type: RecoveryEventType.craving,
      timestamp: start,
      metadata: ride.cravingMetadata(),
    );
    final check = RecoveryEvent.create(
      type: RecoveryEventType.cravingCheck,
      timestamp: ended,
      metadata: ride.checkMetadata(craving.id),
    );
    if (events.any((e) => e.id == craving.id || e.id == check.id)) {
      throw StateError('Event ID conflict.');
    }
    events.add(craving);
    events.add(check);
    _sortAndRecompute();
  });

  List<UrgeRide> get urgeRides => UrgeRide.fromEvents(events);

  WhatWorkedStats get whatWorked => WhatWorkedStats(urgeRides);

  Future<ProtectedActionResult> recordRelapse({
    String? pin,
    bool tryBiometrics = true,
    List<DateTime>? occurredAt,
    List<RelapseLogEntry>? entries,
    String? operationId,
    String source = 'app',
    Map<String, dynamic> extraMetadata = const {},
  }) async {
    final knownRelapses = {
      for (final e in events)
        if (e.type == RecoveryEventType.relapse) e.id,
    };
    final result = await _recordRelapse(
      pin: pin,
      tryBiometrics: tryBiometrics,
      occurredAt: occurredAt,
      entries: entries,
      operationId: operationId,
      source: source,
      extraMetadata: extraMetadata,
    );
    if (result == ProtectedActionResult.completed) {
      unawaited(cancelUseCheck());
      _queueSlipFollowUp(
        events.where(
          (e) =>
              e.type == RecoveryEventType.relapse &&
              !knownRelapses.contains(e.id),
        ),
      );
    }
    return result;
  }

  Future<ProtectedActionResult> _recordRelapse({
    String? pin,
    bool tryBiometrics = true,
    List<DateTime>? occurredAt,
    List<RelapseLogEntry>? entries,
    String? operationId,
    String source = 'app',
    Map<String, dynamic> extraMetadata = const {},
  }) {
    if (occurredAt != null && entries != null) {
      throw ArgumentError('Use occurredAt or entries, not both.');
    }
    final richEntries = entries == null
        ? null
        : (List<RelapseLogEntry>.of(entries)
            ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt)));
    final times = richEntries == null
        ? (List<DateTime>.of(occurredAt ?? [DateTime.now()])..sort())
        : richEntries.map((entry) => entry.occurredAt).toList();
    final batch = operationId ?? const Uuid().v4();
    return _transaction(() async {
      if (times.isEmpty ||
          times.length > 50 ||
          times.any(
            (at) => at.isBefore(DateTime(2000)) || at.isAfter(DateTime.now()),
          )) {
        throw ArgumentError('Choose 1–50 events, dated between 2000 and now.');
      }
      for (final entry in richEntries ?? const <RelapseLogEntry>[]) {
        entry.validate();
      }
      final authorization = await _authorizeProtectedAction(
        pin: pin,
        tryBiometrics: tryBiometrics,
        reason: relapseAuthReason(richEntries),
      );
      if (authorization != ProtectedActionResult.completed) {
        return authorization;
      }
      final existing = events
          .where((e) => e.metadata['batchId'] == batch)
          .toList();
      if (existing.isNotEmpty) {
        if (existing.length != times.length ||
            List.generate(
              times.length,
              (i) => existing[i].timestamp != times[i],
            ).any((v) => v)) {
          throw StateError(
            'This save request already contains different events.',
          );
        }
        return ProtectedActionResult.completed;
      }
      RecoveryEvent? latest;
      // One save moment for the whole batch, so a multi-day catch-up reads
      // as one save of several days.
      final recordedAt = DateTime.now().toIso8601String();
      for (var index = 0; index < times.length; index++) {
        final at = times[index];
        final richEntry = richEntries?[index];
        final entryResetsLean = richEntry == null
            ? true
            : richEntry.effectiveType.isLean;
        final resets =
            events
                .where(
                  (e) => resetsLeanCleanTimer(e) && !e.timestamp.isAfter(at),
                )
                .toList()
              ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        final lost = !entryResetsLean || resets.isEmpty
            ? 0
            : at.difference(resets.last.timestamp).inDays;
        final postSos = events.any(
          (e) =>
              e.type == RecoveryEventType.sosComplete &&
              !e.timestamp.isAfter(at) &&
              at.difference(e.timestamp) <=
                  Duration(minutes: postSosWindowMinutes),
        );
        latest = RecoveryEvent.fromJson({
          'id': const Uuid().v5(
            Namespace.url.value,
            'no-lean/relapse/$batch/$index',
          ),
          'type': RecoveryEventType.relapse.name,
          'timestamp': at.toIso8601String(),
          'metadata': {
            'batchId': batch,
            'source': source,
            'recordedAt': recordedAt,
            'postSos': postSos,
            'streakLost': lost,
            ...extraMetadata,
            if (richEntry != null) ...richEntry.toMetadata(),
          },
        });
        if (events.any((e) => e.id == latest!.id)) {
          throw StateError('Event ID conflict.');
        }
        events.add(latest);
      }
      final deadline = latest!.timestamp.add(
        Duration(minutes: cooldownMinutes),
      );
      // Preserve the current debrief owner. Historical logs do not impose a
      // new cooldown, and another event does not extend an existing reset.
      _reconcileCooldown();
      if (relapseCooldownUntil == null && deadline.isAfter(DateTime.now())) {
        relapseCooldownUntil = deadline;
        relapseCooldownEventId = latest.id;
      }
      if (shouldStartRoughDayForSlip(
        occurredAt: latest.timestamp,
        now: _now(),
      )) {
        _setRoughDay(source: RoughDaySource.slip);
      }
      // Re-lock after every newly saved relapse so the next move is deliberate.
      if (requirePinAfterRelapse) appLockPending = true;
      return ProtectedActionResult.completed;
    });
  }

  Future<void> recordSosSession(SosSession session) async {
    await _recordSosSession(session);
    if (session.isCompleted) {
      _afterSosEnded(session.completedAt!, session.debrief);
    }
  }

  Future<void> _recordSosSession(SosSession session) => _transaction(() async {
    final startId = session.id ?? const Uuid().v4();
    final start = _ensureSosStart(startId, session.startedAt);

    if (session.isCompleted) {
      final completedAt = session.completedAt!;
      _upsertSosCompletion(
        startId: startId,
        completedAt: completedAt.isBefore(start.timestamp)
            ? start.timestamp
            : completedAt,
        debrief: session.debrief,
      );
    }
    _sortAndRecompute();
  });

  Future<String> startSosSession({String? id, DateTime? startedAt}) =>
      _transaction(() async {
        final startId = id ?? const Uuid().v4();
        _ensureSosStart(startId, startedAt ?? DateTime.now());
        _sortAndRecompute();
        return startId;
      });

  /// (A): SOS that ends with an outcome answers the question; one that ends
  /// with none is asked about later.
  void _afterSosEnded(DateTime completedAt, String? debrief) {
    if (debrief != null && debrief.trim().isNotEmpty) {
      unawaited(cancelUseCheck());
    } else {
      unawaited(queueUseCheck(UseCheckTrigger.sos, at: completedAt));
    }
  }

  RecoveryEvent _ensureSosStart(String startId, DateTime startedAt) {
    final existing = events.where((event) => event.id == startId).firstOrNull;
    if (existing != null) {
      if (existing.type != RecoveryEventType.sosStart) {
        throw StateError(
          'The SOS session ID is already used by another event.',
        );
      }
      return existing;
    }

    final start = RecoveryEvent.fromJson({
      'id': startId,
      'type': RecoveryEventType.sosStart.name,
      'timestamp': startedAt.toIso8601String(),
      'metadata': {},
    });
    events.add(start);
    return start;
  }

  Future<void> completeSosSession({
    required String startId,
    required DateTime completedAt,
    String? debrief,
  }) async {
    await _completeSosSession(
      startId: startId,
      completedAt: completedAt,
      debrief: debrief,
    );
    _afterSosEnded(completedAt, debrief);
  }

  Future<void> _completeSosSession({
    required String startId,
    required DateTime completedAt,
    String? debrief,
  }) => _transaction(() async {
    final start = events
        .where(
          (event) =>
              event.id == startId && event.type == RecoveryEventType.sosStart,
        )
        .firstOrNull;
    if (start == null) {
      throw StateError('Cannot complete an SOS session that was not started.');
    }
    _upsertSosCompletion(
      startId: startId,
      completedAt: completedAt.isBefore(start.timestamp)
          ? start.timestamp
          : completedAt,
      debrief: debrief,
    );
    _sortAndRecompute();
  });

  void _upsertSosCompletion({
    required String startId,
    required DateTime completedAt,
    String? debrief,
  }) {
    final index = events.indexWhere(
      (event) =>
          event.type == RecoveryEventType.sosComplete &&
          event.metadata['startId'] == startId,
    );
    final metadata = <String, dynamic>{'startId': startId, 'debrief': ?debrief};
    if (index == -1) {
      events.add(
        RecoveryEvent.fromJson({
          'id': const Uuid().v4(),
          'type': RecoveryEventType.sosComplete.name,
          'timestamp': completedAt.toIso8601String(),
          'metadata': metadata,
        }),
      );
    } else if (debrief != null) {
      events[index] = events[index].copyWith(metadata: metadata);
    }
  }

  DangerZone? zoneById(String id) =>
      zones.where((zone) => zone.id == id).firstOrNull;

  Future<DangerZone> addZone({
    required String name,
    required double latitude,
    required double longitude,
    double radiusMeters = DangerZone.defaultRadiusMeters,
  }) => _transaction(() async {
    if (zones.length >= DangerZone.maxZones) {
      throw StateError('You can keep up to ${DangerZone.maxZones} zones.');
    }
    final zone = DangerZone(
      id: const Uuid().v4(),
      name: name.trim(),
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
      createdAt: _now(),
    )..validate();
    zones = [...zones, zone];
    return zone;
  });

  /// Renaming or widening a zone is free; shrinking it weakens protection
  /// and therefore authenticates like other protective changes.
  Future<ProtectedActionResult> updateZone(
    String id, {
    String? name,
    double? radiusMeters,
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    final index = zones.indexWhere((zone) => zone.id == id);
    if (index == -1) return ProtectedActionResult.denied;
    final current = zones[index];
    if (radiusMeters != null && radiusMeters < current.radiusMeters) {
      final authorization = await _authorizeProtectedAction(
        pin: pin,
        tryBiometrics: tryBiometrics,
        reason: 'Authenticate to shrink a danger zone.',
      );
      if (authorization != ProtectedActionResult.completed) {
        return authorization;
      }
    }
    final next = current.copyWith(name: name, radiusMeters: radiusMeters);
    zones = [...zones]..[index] = next;
    return ProtectedActionResult.completed;
  });

  Future<ProtectedActionResult> deleteZone(
    String id, {
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    if (zoneById(id) == null) return ProtectedActionResult.denied;
    final authorization = await _authorizeProtectedAction(
      pin: pin,
      tryBiometrics: tryBiometrics,
      reason: 'Authenticate to delete a danger zone.',
    );
    if (authorization != ProtectedActionResult.completed) return authorization;
    zones = zones.where((zone) => zone.id != id).toList();
    return ProtectedActionResult.completed;
  });

  /// Location monitoring is a privacy choice: switching it off never needs
  /// authentication, so the user can always stop location use in one tap.
  Future<void> setZoneMonitoring(bool enabled) => _transaction(() async {
    zoneMonitoring = enabled;
  });

  Future<void> setBackgroundGeofencing(bool enabled) => _transaction(() async {
    backgroundGeofencing = enabled;
  });

  /// Opt-in zone visit log; a privacy choice, so never behind auth.
  Future<void> setZoneHistory(bool enabled) => _transaction(() async {
    zoneHistory = enabled;
  });

  int get zoneEntryCount =>
      events.where((e) => e.type == RecoveryEventType.zoneEntry).length;

  bool _isDuplicateEntry(ZoneEntry entry) => events.any(
    (e) =>
        e.type == RecoveryEventType.zoneEntry &&
        e.metadata['zoneId'] == entry.zoneId &&
        e.timestamp.difference(entry.at).abs() < zoneEntryDedupWindow,
  );

  /// Records a zone entry when zone history is on. Returns whether it was
  /// recorded (off, or a duplicate of a recent entry, records nothing).
  Future<bool> recordZoneEntry(ZoneEntry entry) async {
    final recorded = await _transaction(() async {
      if (!zoneHistory || _isDuplicateEntry(entry)) return false;
      events.add(
        RecoveryEvent.create(
          type: RecoveryEventType.zoneEntry,
          timestamp: entry.at,
          metadata: entry.metadata,
        ),
      );
      _sortAndRecompute();
      return true;
    });
    // The follow-up question does not depend on zone history being on.
    unawaited(maybeQueueZoneUseCheck(entry));
    return recorded;
  }

  /// Imports entries the background geofence left in the inbox. With zone
  /// history off they are discarded, never stored.
  Future<int> importZoneInbox() async {
    if (!isLoaded) return 0;
    final pending = await _zoneInbox.drain();
    var added = 0;
    if (pending.isNotEmpty) {
      added = await _transaction(() async {
        if (!zoneHistory) return 0;
        var count = 0;
        for (final entry in pending) {
          if (_isDuplicateEntry(entry)) continue;
          events.add(
            RecoveryEvent.create(
              type: RecoveryEventType.zoneEntry,
              timestamp: entry.at,
              metadata: entry.metadata,
            ),
          );
          count++;
        }
        if (count > 0) _sortAndRecompute();
        return count;
      });
    }
    await _zoneInbox.acknowledge();
    // Only the newest background visit is asked about: one pending check.
    if (pending.isNotEmpty) {
      final latest = pending.reduce((a, b) => b.at.isAfter(a.at) ? b : a);
      unawaited(maybeQueueZoneUseCheck(latest));
    }
    return added;
  }

  /// Deletes every recorded zone entry. Privacy control: no auth.
  Future<int> clearZoneHistory() => _transaction(() async {
    final before = events.length;
    events.removeWhere((e) => e.type == RecoveryEventType.zoneEntry);
    _sortAndRecompute();
    return before - events.length;
  });

  /// Quiet hours mute non-critical notifications only; risk-window and
  /// danger-zone alerts always come through.
  Future<void> setQuietHours({required bool enabled, RiskWindow? window}) =>
      _transaction(() async {
        final next = window ?? notificationPrefs.quietHours;
        if (next.startMinutes == next.endMinutes) {
          throw ArgumentError('Quiet hours need a start and end that differ.');
        }
        notificationPrefs = NotificationPrefs(
          quietHoursEnabled: enabled,
          quietHours: next,
          hideSensitive: notificationPrefs.hideSensitive,
        );
        NotificationService.instance.prefs = notificationPrefs;
      });

  /// Home widget privacy; never needs authentication. The widget refreshes
  /// after the commit like every other change.
  Future<void> setWidgetPrivacy(bool enabled) =>
      _transaction(() async => widgetPrivacy = enabled);

  /// Private notifications; never needs authentication. Channel names,
  /// already-scheduled risk-window alerts and a pending use-check refresh
  /// after the commit so leftover wording cannot linger.
  Future<void> setHideSensitiveNotifications(bool hide) =>
      _transaction(() async {
        notificationPrefs = NotificationPrefs(
          quietHoursEnabled: notificationPrefs.quietHoursEnabled,
          quietHours: notificationPrefs.quietHours,
          hideSensitive: hide,
        );
        NotificationService.instance.prefs = notificationPrefs;
        unawaited(NotificationService.instance.applyPrivacy());
      }).then((_) => _syncRealityNotices());

  /// Network privacy choice; never needs authentication.
  Future<void> setStreetTiles(bool enabled) => _transaction(() async {
    streetTiles = enabled;
  });

  /// Always-on position notification; never needs authentication.
  Future<void> setPositionNotification(bool enabled) =>
      _transaction(() async => positionNotification = enabled);

  /// Saves a new app-lock policy. Tightening is free; loosening it (turning
  /// it off, removing an app, a weaker schedule, a bigger budget, a new
  /// payment app) needs the relapse lock, like deleting a danger zone.
  Future<ProtectedActionResult> updateAppLockPolicy(
    AppLockPolicy next, {
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    final clean = next.sanitized();
    if (clean.isLooserThan(appLockPolicy)) {
      final authorization = await _authorizeProtectedAction(
        pin: pin,
        tryBiometrics: tryBiometrics,
        reason: 'Authenticate to loosen the app lock.',
      );
      if (authorization != ProtectedActionResult.completed) {
        return authorization;
      }
    }
    if (clean.enabled != appLockPolicy.enabled) {
      events.add(
        RecoveryEvent.create(
          type: RecoveryEventType.settingsChange,
          metadata: {'setting': 'appLock', 'newValue': '${clean.enabled}'},
        ),
      );
    }
    appLockPolicy = clean;
    return ProtectedActionResult.completed;
  });

  /// "I need this app" unlocks spent from today's budget.
  int get appUnlocksUsedToday => unlocksUsedOn(events, _now());

  int get appUnlocksLeftToday =>
      math.max(0, appLockPolicy.dailyUnlockBudget - appUnlocksUsedToday);

  /// Whether the exit plan can fall back to the PIN once the budget is used.
  bool get appUnlockPinConfigured => requirePinAfterRelapse;

  /// PIN/biometric check for the exit plan once the daily budget is spent.
  /// Same PIN and lockout rules as every other protected action.
  Future<ProtectedActionResult> authorizeAppUnlock({
    String? pin,
    bool tryBiometrics = true,
  }) => _authorizeProtectedAction(
    pin: pin,
    tryBiometrics: tryBiometrics,
    reason: 'Authenticate to open this app for 5 minutes.',
  );

  /// Logs a temporary unlock on the timeline (reason, app, zone).
  Future<void> recordAppUnlock(Map<String, Object> metadata, {DateTime? at}) =>
      appendEvent(
        RecoveryEvent.create(
          type: RecoveryEventType.appUnlock,
          timestamp: at ?? _now(),
          metadata: metadata,
        ),
      );

  Future<void> _syncGeofences() async {
    try {
      if (backgroundGeofencing && zones.isNotEmpty) {
        await _geofences.sync(zones);
      } else {
        await _geofences.clear();
      }
    } catch (_) {
      /* Geofencing is optional; local history never depends on it. */
    }
  }

  Future<void> enableRelapseLock(String pin) => _transaction(() async {
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) {
      throw ArgumentError.value(pin, 'pin', 'PIN must contain 4–8 digits.');
    }
    await _relapseLock.savePin(pin);
    requirePinAfterRelapse = true;
    // The risk-window wall is on by default whenever a PIN exists.
    riskWindowLock = true;
    await reflection.protectWithPin(pin);
    // Notes are sealed (or re-wrapped under the new PIN) while a PIN exists.
    futureLetters = await _notes.activate(pin, futureLetters);
  }).whenComplete(_afterNoteChange);

  /// Clears an app lock (risk window or post-relapse) after authentication.
  Future<ProtectedActionResult> unlockApp({
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    final authorization = await _authorizeProtectedAction(
      pin: pin,
      tryBiometrics: tryBiometrics,
      reason: 'Authenticate to unlock NO LEAN.',
    );
    if (authorization != ProtectedActionResult.completed) return authorization;
    appLockPending = false;
    return ProtectedActionResult.completed;
  });

  /// Enabling the risk-window wall is free; disabling it must authenticate.
  Future<ProtectedActionResult> setRiskWindowLock(
    bool enabled, {
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    if (enabled == riskWindowLock) return ProtectedActionResult.completed;
    if (!enabled) {
      final authorization = await _authorizeProtectedAction(
        pin: pin,
        tryBiometrics: tryBiometrics,
        reason: 'Authenticate to turn off the risk-window lock.',
      );
      if (authorization != ProtectedActionResult.completed) {
        return authorization;
      }
    }
    riskWindowLock = enabled;
    events.add(
      RecoveryEvent.create(
        type: RecoveryEventType.settingsChange,
        metadata: {'setting': 'riskWindowLock', 'newValue': '$enabled'},
      ),
    );
    return ProtectedActionResult.completed;
  });

  Future<ProtectedActionResult> disableRelapseLock({
    String? pin,
    bool tryBiometrics = true,
  }) async {
    _keepNoteKey = false;
    final result = await _transaction(() async {
      final authorization = await _authorizeProtectedAction(
        pin: pin,
        tryBiometrics: tryBiometrics,
        reason: 'Authenticate to disable the NO LEAN relapse lock.',
      );
      if (authorization != ProtectedActionResult.completed) {
        return authorization;
      }

      requirePinAfterRelapse = false;
      appLockPending = false;
      // Without a PIN there is nothing to lock notes with: bring them back to
      // plain storage first. The key is only dropped once every note is safe.
      final plain = await _notes.deactivate(futureLetters);
      futureLetters = plain.letters;
      _keepNoteKey = plain.stillEncrypted;
      await reflection.unseal();
      return ProtectedActionResult.completed;
    });
    if (result == ProtectedActionResult.completed) {
      await _relapseLock.clearPin();
      if (!_keepNoteKey) await _notes.dropKey();
      await _notes.flushOrphans(futureLetters);
      await _refreshNoteState();
      _notify();
    }
    return result;
  }

  Future<ProtectedActionResult> _authorizeProtectedAction({
    required String reason,
    String? pin,
    bool tryBiometrics = true,
  }) async {
    if (!requirePinAfterRelapse) return ProtectedActionResult.completed;
    if (pin != null) {
      return switch (await _relapseLock.verifyPin(pin)) {
        PinVerificationResult.verified => _afterPinVerified(pin),
        PinVerificationResult.denied => ProtectedActionResult.denied,
        PinVerificationResult.lockedOut => ProtectedActionResult.lockedOut,
      };
    }
    if (tryBiometrics) {
      final result = await _relapseLock.authenticateBiometrically(
        reason: reason,
      );
      if (result == BiometricAuthResult.authenticated) {
        return ProtectedActionResult.completed;
      }
    }
    return ProtectedActionResult.authenticationRequired;
  }

  /// A typed PIN lets sealed reflections carry a PIN-wrapped key, so a
  /// backup can be opened on a new phone. Never blocks the action.
  ProtectedActionResult _afterPinVerified(String pin) {
    unawaited(() async {
      try {
        if (!await reflection.hasPinWrap) {
          await reflection.vault.ensure(pin: pin);
        }
      } catch (_) {}
    }());
    return ProtectedActionResult.completed;
  }

  // ---- Brutal self-reflection (v18) ----

  ReflectionContent get reflectionContent => reflection.content;
  ReflectionSettings get reflectionSettings => reflection.settings;

  /// Changes reflection data in one saved transaction.
  Future<void> updateReflection({
    ReflectionContent Function(ReflectionContent current)? content,
    ReflectionSettings Function(ReflectionSettings current)? settings,
  }) => _transaction(() async {
    await reflection.commit(
      content: content?.call(reflection.content),
      settings: settings?.call(reflection.settings),
      seal: requirePinAfterRelapse,
    );
  });

  /// Re-seals reflections so the latest PIN-wrapped key copy is inside
  /// (call before exporting a backup).
  Future<void> refreshReflectionSeal() async {
    if (!isLoaded || !requirePinAfterRelapse) return;
    try {
      await _transaction(() => reflection.commit(seal: true));
    } catch (_) {}
  }

  /// Opens reflection behind the same PIN/biometric check as notes.
  Future<ProtectedActionResult> authorizeReflection({
    String? pin,
    bool tryBiometrics = true,
  }) => _authorizeProtectedAction(
    pin: pin,
    tryBiometrics: tryBiometrics,
    reason: 'Authenticate to open your reflections.',
  );

  /// Opens sealed reflections imported from another phone with the PIN
  /// that phone used (not checked against this phone's PIN, so a wrong try
  /// never counts toward the PIN lockout). Returns how many opened.
  Future<int> unlockImportedReflections(String pin) async {
    var opened = 0;
    await _transaction(() async {
      opened = await reflection.unlockPending(
        pin,
        seal: requirePinAfterRelapse,
      );
    });
    return opened;
  }

  /// Records newly reached custom milestones. Returns the ones just hit.
  Future<List<CustomMilestone>> syncCustomMilestones() async {
    if (!isLoaded) return const [];
    final result = life_insights.syncMilestones(
      reflection.content,
      events: events,
      lastDose: lastDose,
      now: _now(),
    );
    if (result.hit.isEmpty) return const [];
    try {
      await updateReflection(
        content: (c) =>
            c.copyWith(life: c.life.copyWith(milestones: result.all)),
      );
    } catch (_) {
      return const [];
    }
    return result.hit;
  }

  Future<void> _syncReflectionNotifications() async {
    try {
      final s = reflection.settings;
      final text = reflectionReminderText(
        content: reflection.content,
        settings: s,
        prefs: notificationPrefs,
        windowLabel: RiskWindow.formatMinutes(riskWindow.startMinutes),
      );
      await NotificationService.instance.scheduleReflection(
        nightly: s.reminderEnabled
            ? (minutes: s.reminderMinutes, title: text.title, body: text.body)
            : null,
        // textFor is applied again inside the service; neutral stays neutral.
        custom: [
          ...customAlertSlots(
            reflection.content.life.alerts,
            notificationPrefs,
          ),
          ...planBlockSlots(reflection.content.life, notificationPrefs),
        ],
      );
    } catch (_) {
      /* Notifications never block local history. */
    }
  }

  /// A malformed stored list must not block loading the whole history.
  static List<FutureLetter> _decodeLetters(Object? json) {
    try {
      return FutureLetter.decodeList(json);
    } on FormatException {
      return [];
    }
  }

  /// Picks what a stretched NO LEAN widget shows and pushes it right away.
  Future<void> setStretchedWidgetView(StretchedWidgetView value) =>
      _transaction(() async {
        stretchedWidgetView = value;
      });

  /// Tonight's note: one unlocks per evening window, rotating through all.
  FutureLetter? get tonightLetter {
    final i = tonightLetterIndex(futureLetters.length, _now(), riskWindow);
    return i < 0 ? null : futureLetters[i];
  }

  Future<void> addFutureLetter(String text) => _transaction(() async {
    if (futureLetters.length >= FutureLetter.maxLetters) {
      throw StateError('You can keep at most 100 notes.');
    }
    final note = await _notes.createText(text, _now());
    futureLetters = [...futureLetters, note];
  }).whenComplete(_afterNoteChange);

  /// Saves a recorded voice note (already capped at 60 s by the recorder).
  Future<void> addVoiceNote(Uint8List audio, Duration length) =>
      _transaction(() async {
        if (futureLetters.length >= FutureLetter.maxLetters) {
          throw StateError('You can keep at most 100 notes.');
        }
        final note = await _notes.createVoice(audio, length, _now());
        futureLetters = [...futureLetters, note];
      }).whenComplete(_afterNoteChange);

  /// The note's words, or null if it is locked, damaged or a voice note.
  Future<String?> readFutureLetterText(FutureLetter letter) =>
      _notes.readText(letter);

  /// The recording's bytes, or null if locked or missing.
  Future<Uint8List?> readFutureLetterAudio(FutureLetter letter) =>
      _notes.readAudio(letter);

  /// Opens notes this phone cannot read using the PIN they were sealed under.
  Future<NoteUnlockResult> unlockFutureNotes(String pin) async {
    late NoteUnlockResult result;
    await _transaction(() async {
      result = await _notes.unlock(futureLetters, pin);
      futureLetters = result.letters;
    }).whenComplete(_afterNoteChange);
    return result;
  }

  /// Turns note encryption on for an existing PIN (set before this feature
  /// existed) once the user has typed it. Verifies the PIN first.
  Future<ProtectedActionResult> enableNoteEncryption(String pin) async {
    if (!requirePinAfterRelapse) {
      return ProtectedActionResult.authenticationRequired;
    }
    final verdict = switch (await _relapseLock.verifyPin(pin)) {
      PinVerificationResult.verified => ProtectedActionResult.completed,
      PinVerificationResult.denied => ProtectedActionResult.denied,
      PinVerificationResult.lockedOut => ProtectedActionResult.lockedOut,
    };
    if (verdict != ProtectedActionResult.completed) return verdict;
    await _transaction(() async {
      futureLetters = await _notes.activate(pin, futureLetters);
    }).whenComplete(_afterNoteChange);
    return verdict;
  }

  /// Seals any plain notes (e.g. just imported) when encryption is on.
  Future<void> secureFutureNotes() => _transaction(() async {
    futureLetters = await _notes.syncToKey(futureLetters);
  }).whenComplete(_afterNoteChange);

  /// Notes that go into a backup (metadata). Voice file bytes are attached
  /// by [lettersForBackup] when the recording is on this phone.
  List<FutureLetter> get exportableLetters => List.of(futureLetters);

  /// All notes for a backup, with voice file bytes attached when present
  /// (still sealed if a PIN is set). Does not change saved state.
  Future<List<FutureLetter>> lettersForBackup() async {
    final out = <FutureLetter>[];
    for (final l in futureLetters) {
      if (!l.isVoice) {
        out.add(l);
        continue;
      }
      out.add(l.copyWith(backupAudio: await _notes.exportAudio(l)));
    }
    return out;
  }

  /// Writes imported voice files that are not already on this phone. Never
  /// overwrites an existing recording, even if the backup has no audio.
  Future<void> importVoiceAudio(List<FutureLetter> imported) async {
    await _notes.importAudio(imported);
    if (futureLetters.any((l) => l.backupAudio != null)) {
      futureLetters = [
        for (final l in futureLetters) l.copyWith(clearBackupAudio: true),
      ];
    }
  }

  Future<void> _afterNoteChange() async {
    await _notes.flushOrphans(futureLetters);
    await _refreshNoteState();
    _notify();
  }

  /// Whether notes are sealed on this phone. The Notes screen calls this when
  /// it opens; loading history never waits on secure storage.
  Future<void> refreshNoteState() async {
    await _refreshNoteState();
    _notify();
  }

  Future<void> _refreshLockedNotes() async {
    try {
      final locked = <String>{};
      for (final l in futureLetters) {
        if (await _notes.isLocked(l)) locked.add(l.id);
      }
      lockedNoteIds = locked;
    } catch (_) {
      lockedNoteIds = {};
    }
  }

  Future<void> _refreshNoteState() async {
    try {
      futureNotesEncrypted = await _notes.encrypting;
      final locked = <String>{};
      for (final l in futureLetters) {
        if (await _notes.isLocked(l)) locked.add(l.id);
      }
      lockedNoteIds = locked;
    } catch (_) {
      futureNotesEncrypted = false;
      lockedNoteIds = {};
    }
  }

  /// Reality check (state v20) -----------------------------------------

  /// His numbers for the fact templates, from the live history.
  RealityStats get realityStats => RealityStats.compute(
    events: events,
    now: _now(),
    dailySpend: dailySpend,
    riskWindow: riskWindow,
    streak: streak,
    longestStreak: longestStreak,
    weights: realityCheck.weights,
  );

  /// Receipts his own history supports right now, strongest first. Empty
  /// when receipts are off. Computed live; nothing is stored.
  List<Receipt> get receipts {
    if (!realityCheck.receipts) return const [];
    final stats = realityStats;
    return [..._logReceipts(stats), ...bodyReceipts];
  }

  /// Then-vs-now body receipts from his own baseline and weight log. In-app
  /// only (they carry no after-log or notification wording).
  List<Receipt> get bodyReceipts {
    if (!realityCheck.receipts) return const [];
    final uses = events.where(isLeanUse).map((e) => e.timestamp).toList()
      ..sort();
    return computeBodyReceipts(
      baseline: realityCheck.body,
      weights: realityCheck.weights,
      now: _now(),
      firstLeanUse: uses.isEmpty ? null : uses.first,
    );
  }

  List<Receipt> _logReceipts(RealityStats stats) {
    return computeReceipts(
      events: events,
      now: _now(),
      riskWindow: riskWindow,
      spent30: stats.spent30,
      spentTotal: stats.spentTotal,
      additionalActivity: [
        for (final entry in reflection.content.entries)
          if (entry.kind == ReflectionKind.nightly) entry.createdAt,
      ],
      writings: [
        for (final l in futureLetters) (text: l.text, at: l.createdAt),
        for (final entry in reflection.content.entries)
          for (final answer in entry.answers)
            (text: answer.answer, at: entry.createdAt),
      ],
    );
  }

  /// The receipt on the Home card, when it is a receipt turn and today's
  /// data still supports it.
  Receipt? get homeReceipt {
    if (!realityCheck.homeShowsReceipt) return null;
    final id = realityCheck.currentReceiptId;
    return receipts.where((r) => r.id == id).firstOrNull;
  }

  /// The receipt drawn for the after-log sheet (factual wording).
  Receipt? afterLogReceipt;

  /// Rotates the Home fact when it is stale (or [force]). Every fact is
  /// shown once before any repeats.
  Future<void> rotateRealityFact({bool force = false}) async {
    if (!isLoaded) return;
    if (!force && !realityCheck.needsRotation(_now())) return;
    try {
      await _transaction(() {
        realityCheck = realityCheck.nextHome(
          _now(),
          receiptIds: receipts.map((r) => r.id).toList(),
        );
      });
    } on RecoverySaveException {
      /* The shell shows the non-blocking save error. */
    }
  }

  /// Pick a factual safety card without moving the Home rotation.
  Future<String?> drawAfterLogFact({RelapseType? type}) async {
    if (!isLoaded || !realityCheck.afterLog) return null;
    if (type != null && !type.isLean) {
      // Benzo-only / alcohol-only: never a lean receipt, just the mixing
      // fact that applies and SOS.
      afterLogReceipt = null;
      return switch (type) {
        RelapseType.alcohol => 'danger_alcohol_mix',
        RelapseType.benzo => 'danger_benzo_mix',
        _ => 'danger_signs',
      };
    }
    // Rotate by log count so each log shows the next receipt / safety fact
    // without touching the Home deck.
    final pool = afterLogReceipts(receipts);
    afterLogReceipt = pool.isEmpty
        ? null
        : pool[realityStats.leanUses % pool.length];
    return afterLogFacts[realityStats.leanUses % afterLogFacts.length].id;
  }

  /// AP's line for the after-log sheet (null when lines are off). Rotates by
  /// log count and leaves the Home rotation alone.
  FriendLine? get afterLogFriend {
    if (!realityCheck.friendLines) return null;
    final lines = friendLinesFor(FriendPlace.afterLog);
    if (lines.isEmpty) return null;
    return lines[realityStats.leanUses % lines.length];
  }

  @visibleForTesting
  Future<void> updateRealityForTest(RealityCheckState next) =>
      _transaction(() => realityCheck = next);

  Future<void> setRealityCheckPrefs({
    bool? homeCard,
    bool? afterLog,
    bool? notify,
    bool? friendLines,
    bool? receipts,
    bool? ambush,
  }) async {
    await _transaction(() {
      realityCheck = realityCheck.copyWith(
        receipts: receipts,
        ambush: ambush,
        homeCard: homeCard,
        afterLog: afterLog,
        notify: notify,
        friendLines: friendLines,
      );
    });
    await _syncRealityNotices();
  }

  /// Optional weight log. Rejects values outside 25–300 kg.
  Future<void> addWeight(double kg, {DateTime? at}) => _transaction(() {
    realityCheck = realityCheck.withWeight(
      WeightEntry(id: const Uuid().v4(), at: at ?? _now(), kg: kg),
    );
  });

  Future<void> removeWeight(String id) => _transaction(() {
    realityCheck = realityCheck.withoutWeight(id);
  });

  /// Saves (or with null clears) his private "fit" baseline. Throws
  /// [ArgumentError] when a value is out of range.
  Future<void> setBodyBaseline(BodyBaseline? baseline) => _transaction(() {
    if (baseline != null && !baseline.isValid(_now())) {
      throw ArgumentError('Check the numbers: one is out of range.');
    }
    realityCheck = baseline == null
        ? realityCheck.copyWith(clearBody: true)
        : realityCheck.copyWith(body: baseline);
  });

  /// Next 7 days of fact notifications, or none when off. Quiet hours mute.
  List<RealityNotice> get realityNoticePlan => realityCheck.notify
      ? planRealityNotices(
          now: _now(),
          window: riskWindow,
          muted: notificationPrefs.inQuietHours,
          includeFriendLines: realityCheck.friendLines,
          daySeven: (at) => daySevenReceipt(events, at, lastDose) != null,
          receipts: notifiableReceipts(receipts),
        )
      : const [];

  Future<void> _realityNotificationSync = Future.value();

  Future<void> _syncRealityNotices() {
    return _realityNotificationSync = _realityNotificationSync.then((_) async {
      try {
        final now = _now().toLocal();
        final checkIns = [
          for (final entry in reflection.content.entries)
            if (entry.kind == ReflectionKind.nightly) entry.createdAt,
        ];
        final evenings = realityCheck.ambush && realityCheck.receipts
            ? planAmbushDays(
                events: events,
                nightlyCheckIns: checkIns,
                now: now,
                muted: notificationPrefs.inQuietHours,
                configuredStartMinute: riskWindow.startMinutes,
                includeAnswered: true,
              )
            : const <AmbushDay>[];
        final urge = _useNativeCravingNotice
            ? planStrongCravingNotice(events, now, notificationPrefs)
            : null;
        final daily = withoutOverlappingReceipts(
          realityNoticePlan,
          evenings,
          urge,
        );
        await NotificationService.instance.scheduleAdaptiveNotices(
          now: now,
          evenings: evenings,
          daily: daily,
          urge: urge,
          preferences: notificationPrefs,
        );
        await _observeRealityNotices?.call(daily);
      } catch (_) {
        /* Notifications never block local history. */
      }
    });
  }

  String get adaptiveCheckInCoaching {
    final now = _now().toLocal();
    final hours = realityCheck.receipts
        ? DangerHours.fromUses(
            events.where(isLeanUse).map((e) => e.timestamp).toList(),
            now,
          )
        : null;
    return checkInCoaching(hours, whatWorked);
  }

  String? get weekOneReceipt =>
      realityCheck.receipts ? daySevenReceipt(events, _now(), lastDose) : null;

  ReceiptCount? get highCravingReceipt =>
      realityCheck.receipts ? cravingOutcomes(events, _now()) : null;

  ReceiptCount? get sosReceipt =>
      realityCheck.receipts ? sosOutcomes(events, _now()) : null;

  String? get pledgeReceipt {
    if (!realityCheck.receipts) return null;
    final history = pledgeOutcomes(events, _now());
    if (history.total == 0) return null;
    return 'On ${history.count} of ${history.total} past pledge days, '
        'you logged a use after the pledge that same day.';
  }

  Future<void> recordEveningCheckIn() => appendEvent(
    RecoveryEvent.create(
      type: RecoveryEventType.cleanCheckIn,
      timestamp: _now(),
    ),
  );

  Future<void> updateCompanion(
    CompanionState Function(CompanionState) change,
  ) => _transaction(() async {
    companion = change(companion);
  });

  /// Starts a self taper. Lean only: benzos are never self-tapered.
  Future<TaperPlan> startTaper({
    required double startMl,
    required TaperPace pace,
  }) async {
    final plan = TaperPlan.start(
      id: const Uuid().v4(),
      startMl: startMl,
      pace: pace,
      now: _now(),
    );
    await _transaction(() => taper = taper.withPlan(plan));
    unawaited(_syncTaperReminder());
    return plan;
  }

  Future<void> _updateActiveTaper(
    TaperPlan Function(TaperPlan plan) change,
  ) async {
    await _transaction(() {
      final active = taper.active;
      if (active == null) throw StateError('No taper is running.');
      taper = taper.withPlan(change(active));
    });
    unawaited(_syncTaperReminder());
  }

  /// Stays longer on the current step. Always allowed.
  Future<void> holdTaper() => _updateActiveTaper((p) => p.hold(_now()));

  /// Moves one step down, only when he says he is ready.
  Future<void> taperStepDown() => _updateActiveTaper((p) => p.stepDown(_now()));

  /// Restarts the schedule from what he really takes (never above the
  /// original start).
  Future<void> replanTaper(double realMl, {String reason = 'manual'}) =>
      _updateActiveTaper((p) => p.replan(realMl, _now(), reason: reason));

  Future<void> changeTaperPace(TaperPace pace) =>
      _updateActiveTaper((p) => p.changePace(pace, _now()));

  Future<void> stopTaper() => _updateActiveTaper((p) => p.stop(_now()));

  Future<void> setTaperReminder({bool? on, int? minutes}) => _updateActiveTaper(
    (p) =>
        p.copyWith(reminderOn: on, reminderMinutes: minutes, updatedAt: _now()),
  );

  /// Saves today's taper check-in. When [logAsUse] is on and he took more
  /// lean today than is already in history, the difference is logged as a
  /// normal lean use (source `taper`) at [takenAt]: taper doses are use, not
  /// clean time. That uses the protected relapse flow, so the same PIN,
  /// timer and milestone rules apply. Nothing is saved unless that succeeds.
  Future<ProtectedActionResult> recordTaperCheckIn({
    required double takenMl,
    required int symptoms,
    required int sleep,
    required int mood,
    bool logAsUse = true,
    DateTime? takenAt,
    String? pin,
    bool tryBiometrics = true,
  }) async {
    final active = taper.active;
    if (active == null) throw StateError('No taper is running.');
    if (!takenMl.isFinite || takenMl < 0 || takenMl > maxDoseMl) {
      throw ArgumentError('Enter how much you took today (0 if none).');
    }
    final now = _now();
    final at = takenAt ?? now;
    final extra = takenMl - loggedLeanMlOn(events, at);
    var logged = false;
    if (logAsUse && extra > .5) {
      final result = await recordRelapse(
        pin: pin,
        tryBiometrics: tryBiometrics,
        source: 'taper',
        extraMetadata: {'taperPlanId': active.id},
        entries: [
          RelapseLogEntry(
            occurredAt: at,
            type: RelapseType.fullLean,
            note: 'Taper dose (daily check-in)',
            attemptedSos: false,
            quantity: '${formatAmount(extra)} ml',
            dose: DoseAmount.entered(extra, DoseUnit.ml, bottleMl: bottleMl),
          ),
        ],
      );
      if (result != ProtectedActionResult.completed) return result;
      logged = true;
    }
    final previous = active.checkInFor(at);
    await _updateActiveTaper(
      (p) => p.recordCheckIn(
        TaperCheckIn(
          day: taperDayKey(at),
          takenMl: takenMl,
          targetMl: p.targetMl,
          symptoms: symptoms.clamp(0, 4),
          sleep: sleep.clamp(0, 2),
          mood: mood.clamp(0, 2),
          recordedAt: now,
          loggedAsUse: logged || (previous?.loggedAsUse ?? false),
        ),
      ),
    );
    return ProtectedActionResult.completed;
  }

  Future<void> _syncTaperReminder() async {
    try {
      await NotificationService.instance.syncTaperReminder(taper.active);
    } catch (_) {
      /* Notifications never block local history. */
    }
  }

  /// Clean-hours ever reached (best streak or current): milestones below
  /// this stay earned after a slip.
  int get bestCleanHours => math.max(longestStreak * 24, cleanDuration.inHours);

  Future<void> deleteFutureLetter(String id) => _transaction(() async {
    _notes.forget(futureLetters.where((l) => l.id == id));
    futureLetters = futureLetters.where((l) => l.id != id).toList();
  }).whenComplete(_afterNoteChange);

  /// Opening notes needs the same PIN/biometric check as other protected
  /// actions whenever a PIN is set.
  Future<ProtectedActionResult> authorizeFutureLetters({
    String? pin,
    bool tryBiometrics = true,
  }) async {
    final result = await _authorizeProtectedAction(
      pin: pin,
      tryBiometrics: tryBiometrics,
      reason: 'Authenticate to open your notes.',
    );
    // A PIN set before notes were encrypted: the first time it is typed here,
    // lock the notes with it.
    if (result == ProtectedActionResult.completed &&
        pin != null &&
        requirePinAfterRelapse &&
        !futureNotesEncrypted) {
      try {
        await _transaction(() async {
          futureLetters = await _notes.activate(pin, futureLetters);
        }).whenComplete(_afterNoteChange);
      } catch (_) {
        /* Opening notes never fails because encryption could not start. */
      }
    }
    return result;
  }

  Future<void> updateReasons(List<String> value) => _transaction(() async {
    reasons = value.where((item) => item.trim().isNotEmpty).toList();
  });

  Future<void> updateReminders(List<String> value) => _transaction(() async {
    reminderMessages = value.where((item) => item.trim().isNotEmpty).toList();
  });

  Future<void> updateWeeklyRecapNotify(bool value) => _transaction(() async {
    weeklyRecapNotify = value;
  });

  Future<void> updateReportMedicines(String value) => _transaction(() async {
    final trimmed = value.trim();
    reportMedicines = trimmed.length > maxReportMedicinesLength
        ? trimmed.substring(0, maxReportMedicinesLength)
        : trimmed;
  });

  Future<void> updateDailySpend(double value) => _transaction(() async {
    dailySpend = math.max(0, value);
    // A direct daily total replaces the per-bottle breakdown.
    spendPerBottle = null;
    usualDailyMl = null;
  });

  /// Currency, typical per-bottle spend, usual daily amount (ml), and the
  /// option to subtract other-substance costs. [dailySpend] is derived when
  /// the breakdown is present, otherwise used as a direct daily total.
  Future<void> updateMoneySavedSettings({
    AppCurrency? currency,
    double? spendPerBottle,
    double? usualDailyMl,
    double? dailySpend,
    bool? subtractOtherCosts,
  }) => _transaction(() async {
    if (currency != null) this.currency = currency;
    if (subtractOtherCosts != null) {
      this.subtractOtherCosts = subtractOtherCosts;
    }
    final per =
        spendPerBottle != null && spendPerBottle.isFinite && spendPerBottle > 0
        ? spendPerBottle
        : null;
    final usual =
        usualDailyMl != null && usualDailyMl.isFinite && usualDailyMl > 0
        ? usualDailyMl
        : null;
    this.spendPerBottle = per;
    this.usualDailyMl = usual;
    final derived = typicalDailySpend(
      spendPerBottle: per,
      usualDailyMl: usual,
      bottleMl: bottleMl,
    );
    if (derived != null && derived > 0) {
      this.dailySpend = derived;
    } else if (dailySpend != null && dailySpend.isFinite && dailySpend >= 0) {
      this.dailySpend = dailySpend;
    } else {
      this.dailySpend = 0;
    }
  });

  Future<void> updateSavingsGoal(SavingsGoal? goal) => _transaction(() async {
    if (goal != null && !goal.isValid) {
      throw ArgumentError('Goal needs a short name and a target above zero.');
    }
    savingsGoal = goal;
  });

  /// Changes the bottle size for *new* dose entries. Past entries keep the
  /// ml they were stored with.
  Future<void> updateBottleMl(double value) => _transaction(() async {
    if (!isValidBottleMl(value)) {
      throw ArgumentError('Bottle size must be 10-2000 ml.');
    }
    if (value == bottleMl) return;
    final previous = bottleMl;
    bottleMl = value;
    final derived = typicalDailySpend(
      spendPerBottle: spendPerBottle,
      usualDailyMl: usualDailyMl,
      bottleMl: bottleMl,
    );
    if (derived != null && derived > 0) {
      dailySpend = derived;
    }
    events.add(
      RecoveryEvent.create(
        type: RecoveryEventType.settingsChange,
        metadata: {
          'setting': 'bottleMl',
          'from': previous,
          'newValue': value.toString(),
        },
      ),
    );
  });

  /// Hides an insight until its evidence key changes.
  Future<void> dismissInsight(String id, String evidenceKey) =>
      _transaction(() async {
        dismissedInsights = {...dismissedInsights, id: evidenceKey};
      });

  /// Brings every dismissed insight back.
  Future<void> restoreDismissedInsights() => _transaction(() async {
    dismissedInsights = {};
  });

  /// Whether the evening wall or a risk-window app-lock schedule is using
  /// these hours. A narrower imported window must not loosen that.
  bool get riskWindowProtectsLocks =>
      riskWindowWallArmed ||
      (appLockPolicy.armed &&
          appLockPolicy.schedule == AppLockSchedule.riskWindow);

  /// Set after a preference import that would have shortened lock hours.
  /// Not persisted; the UI reads it once to explain that the window was kept.
  bool lastImportKeptRiskWindow = false;

  /// Removing protected minutes always needs the PIN when one is set, even
  /// if the wall or app lock is off right now — otherwise the hours can be
  /// shortened first and the lock turned back on over a weaker window.
  /// Expanding the window cannot loosen a lock and stays free. With no PIN
  /// there is nothing to authenticate with, so the change is allowed.
  Future<ProtectedActionResult> updateRiskWindow(
    RiskWindow value, {
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    if (value.startMinutes == riskWindow.startMinutes &&
        value.endMinutes == riskWindow.endMinutes) {
      return ProtectedActionResult.completed;
    }
    if (requirePinAfterRelapse && !value.covers(riskWindow)) {
      final authorization = await _authorizeProtectedAction(
        reason: 'Authenticate to remove protected hours from the risk window.',
        pin: pin,
        tryBiometrics: tryBiometrics,
      );
      if (authorization != ProtectedActionResult.completed) {
        return authorization;
      }
    }
    final previous = riskWindow.label;
    riskWindow = value;
    events.add(
      RecoveryEvent.create(
        type: RecoveryEventType.settingsChange,
        timestamp: _now(),
        metadata: {
          'setting': 'riskWindow',
          'from': previous,
          'newValue': value.label,
        },
      ),
    );
    return ProtectedActionResult.completed;
  });

  Future<void> updatePostSosWindow(int minutes) => _transaction(() async {
    postSosWindowMinutes = minutes.clamp(15, 360).toInt();
    _recomputeDerivedState();
  });

  Future<void> updateCooldownMinutes(int minutes) => _transaction(() async {
    cooldownMinutes = minutes.clamp(1, 120).toInt();
  });

  /// The swap-watch card to show on the dashboard / weekly view, or null.
  /// Benzo-only history is counted as benzo days and never moves the lean timer.
  SwapWatchInsight? get visibleSwapWatch {
    final insight = detectSwapWatch(events: events, now: _now());
    return swapWatchIsVisible(
          insight: insight,
          enabled: swapWatchEnabled,
          dismissedAt: swapWatchDismissedAt,
          now: _now(),
        )
        ? insight
        : null;
  }

  Future<void> setSwapWatchEnabled(bool enabled) => _transaction(() async {
    if (swapWatchEnabled == enabled) return;
    swapWatchEnabled = enabled;
    if (enabled) {
      // Turning it back on should let a current insight show again.
      swapWatchDismissedAt = null;
    }
  });

  Future<void> dismissSwapWatch() => _transaction(() async {
    swapWatchDismissedAt = _now();
  });

  /// Posts at most one privacy-safe notification a week when the card is
  /// visible. Quiet hours and "hide sensitive content" are respected.
  /// Failures never block history or the in-app card.
  Future<void> offerSwapWatchNotification() async {
    final visible = visibleSwapWatch != null;
    final blocked = !notificationPrefs.allows(
      NotificationKind.swapWatch,
      _now(),
    );
    if (!shouldNotifySwapWatch(
      visible: visible,
      notifiedAt: swapWatchNotifiedAt,
      now: _now(),
      quietHoursBlocked: blocked,
    )) {
      return;
    }
    try {
      await NotificationService.instance.showSwapWatch(
        notificationPrefs.textFor(
          swapWatchNotificationTitle,
          swapWatchNotificationBody,
        ),
      );
    } catch (_) {
      return;
    }
    try {
      await _transaction(() async {
        swapWatchNotifiedAt = _now();
      });
    } on RecoverySaveException {
      /* The in-app card still shows; the next open can retry the notice. */
    }
  }

  Future<void> setSetting(String key, dynamic value) => _transaction(() async {
    bool changed = false;
    switch (key) {
      case 'scanlines':
        if (scanlines != value) {
          scanlines = value as bool;
          changed = true;
        }
        break;
      case 'reduceMotion':
        if (reduceMotion != value) {
          reduceMotion = value as bool;
          changed = true;
        }
        break;
      case 'highContrast':
        if (highContrast != value) {
          highContrast = value as bool;
          changed = true;
        }
        break;
      case 'riskReminders':
        if (riskReminders != value) {
          riskReminders = value as bool;
          changed = true;
        }
        break;
      case 'cravingPeakHeadsUp':
        if (cravingPeakHeadsUp != value) {
          cravingPeakHeadsUp = value as bool;
          changed = true;
        }
        break;
      case 'highRiskDateReminders':
        if (highRiskDateReminders != value) {
          highRiskDateReminders = value as bool;
          changed = true;
        }
        break;
      case 'peakHourLock':
        if (peakHourLock != value) {
          peakHourLock = value as bool;
          changed = true;
        }
        break;
      case 'soundscape':
        if (soundscape != value) {
          soundscape = value as bool;
          changed = true;
        }
        break;
      case 'hapticFeedback':
        if (hapticFeedback != value) {
          hapticFeedback = value as bool;
          changed = true;
        }
        break;
      case 'dailyCheckIn':
        if (dailyCheckIn != value) {
          dailyCheckIn = value as bool;
          changed = true;
        }
        break;
      case 'dailyCheckInMinutes':
        final minutes = checkInMinutesFrom(value, dailyCheckInMinutes);
        if (dailyCheckInMinutes != minutes) {
          dailyCheckInMinutes = minutes;
          changed = true;
        }
        break;
      case 'feedbackSound':
        if (feedbackSound != value) {
          feedbackSound = value as FeedbackSoundEffect;
          changed = true;
        }
        break;
      case 'intensity':
        if (intensity != value) {
          intensity = value as EffectIntensity;
          changed = true;
        }
        break;
      case 'dashboardNoticeStyle':
        if (dashboardNoticeStyle != value) {
          dashboardNoticeStyle = value as DashboardNoticeStyle;
          changed = true;
        }
        break;
    }

    if (changed) {
      events.add(
        RecoveryEvent.create(
          type: RecoveryEventType.settingsChange,
          metadata: {'setting': key, 'newValue': value.toString()},
        ),
      );
    }
  });

  Future<void> updateFeedbackPreferences({
    required bool soundEnabled,
    required bool vibrationEnabled,
    required FeedbackSoundEffect soundEffect,
  }) => _transaction(() async {
    bool changed = false;
    if (soundscape != soundEnabled) {
      soundscape = soundEnabled;
      changed = true;
    }
    if (hapticFeedback != vibrationEnabled) {
      hapticFeedback = vibrationEnabled;
      changed = true;
    }
    if (feedbackSound != soundEffect) {
      feedbackSound = soundEffect;
      changed = true;
    }

    if (changed) {
      events.add(
        RecoveryEvent.create(
          type: RecoveryEventType.settingsChange,
          metadata: {'setting': 'feedbackPreferences'},
        ),
      );
    }
  });

  /// Reschedules alerts, e.g. after the user grants exact alarms.
  Future<void> resyncRiskNotifications() async {
    await _syncRiskNotifications();
    await _syncCravingPeak();
    await _syncDailyCheckIn();
    await _syncRealityNotices();
  }

  CravingPeakInsight get cravingPeakInsight =>
      analyzeCravingPeak(events: events, riskWindow: riskWindow, now: _now());

  CravingPeakPlan? get cravingPeakPlan => cravingPeakInsight.plan;

  /// Call from app start / resume. Never from [load] — notification I/O
  /// there hung export tests on earlier features.
  Future<void> resyncHighRiskDateReminders() => _syncHighRiskDateReminders();

  Future<void> _syncHighRiskDateReminders() async {
    try {
      if (!highRiskDateReminders) {
        await _cancelHighRiskDateReminders();
        return;
      }
      final upcoming = upcomingHighRiskDates(limit: 12, horizonDays: 400);
      final nudges = planHighRiskNudges(
        upcoming: upcoming,
        prefs: notificationPrefs,
        now: _now(),
        remindersEnabled: highRiskDateReminders,
      );
      await _scheduleHighRiskDateReminders(nudges);
    } catch (_) {
      /* Notifications never block local history. */
    }
  }

  int? get worstWeekday => detectWorstWeekday(events, now: _now());

  List<UpcomingHighRisk> upcomingHighRiskDates({
    int limit = 5,
    int horizonDays = 400,
  }) {
    return high_risk_dates.upcomingHighRiskDates(
      now: _now(),
      disabledBundledIds: disabledBundledDateIds,
      customDates: customHighRiskDates,
      paydayDay: paydayDay,
      worstWeekday: weekdayNudges ? worstWeekday : null,
      plans: highRiskPlans,
      horizonDays: horizonDays,
      limit: limit,
    );
  }

  UpcomingHighRisk? highRiskOccurrenceByKey(String key) {
    if (key.isEmpty) return null;
    final found = upcomingHighRiskDates(limit: 16, horizonDays: 400);
    for (final item in found) {
      if (item.key == key) return item;
    }
    return null;
  }

  Future<void> setHighRiskDateReminders(bool value) =>
      setSetting('highRiskDateReminders', value);

  Future<void> setPaydayDay(int? day) => _transaction(() async {
    final next = day != null && day >= 1 && day <= 31 ? day : null;
    if (paydayDay == next) return;
    paydayDay = next;
  });

  Future<void> setWeekdayNudges(bool value) => _transaction(() async {
    if (weekdayNudges == value) return;
    weekdayNudges = value;
  });

  Future<void> setBundledFestivalEnabled(String id, bool enabled) =>
      _transaction(() async {
        if (!bundledFestivals.any((festival) => festival.id == id)) return;
        final next = {...disabledBundledDateIds};
        if (enabled) {
          next.remove(id);
        } else {
          next.add(id);
        }
        disabledBundledDateIds = next;
      });

  Future<void> addCustomHighRiskDate({
    required String name,
    required CustomDateKind kind,
    int? month,
    int? day,
    DateTime? once,
  }) => _transaction(() async {
    if (customHighRiskDates.length >= 50) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final id = const Uuid().v4();
    final date = CustomHighRiskDate(
      id: id,
      name: trimmed,
      kind: kind,
      month: once == null ? month : null,
      day: once == null ? day : null,
      once: once == null ? null : dateOnly(once),
    );
    if (!date.isAnnual && date.once == null) return;
    customHighRiskDates = [...customHighRiskDates, date];
  });

  Future<void> removeCustomHighRiskDate(String id) => _transaction(() async {
    final next = [
      for (final date in customHighRiskDates)
        if (date.id != id) date,
    ];
    if (next.length == customHighRiskDates.length) return;
    customHighRiskDates = next;
  });

  Future<void> setHighRiskPlan(String key, String note) => _transaction(
    () async {
      final trimmed = note.trim();
      final next = Map<String, String>.from(highRiskPlans);
      if (trimmed.isEmpty) {
        next.remove(key);
      } else {
        next[key] = trimmed.length > 400 ? trimmed.substring(0, 400) : trimmed;
      }
      highRiskPlans = next;
    },
  );

  Future<void> clearHighRiskPlan(String key) => setHighRiskPlan(key, '');

  /// Schedules or cancels the optional weekly recap notification.
  Future<void> _syncWeeklyRecap() async {
    try {
      if (weeklyRecapNotify) {
        await NotificationService.instance.scheduleWeeklyRecap(
          weeklyRecapSlot(notificationPrefs),
        );
      } else {
        await NotificationService.instance.cancelWeeklyRecap();
      }
    } catch (_) {
      /* Notifications never block local history. */
    }
  }

  Future<void> _syncRiskNotifications() async {
    try {
      if (riskReminders) {
        await NotificationService.instance.scheduleRiskWindow(
          _buildRiskAlerts(includePersonalText: false),
          riskWindow: riskWindow,
        );
      } else {
        await NotificationService.instance.cancelRiskWindow();
      }
    } catch (_) {
      /* Notifications never block local history. */
    }
  }

  Future<void> _syncCravingPeak() async {
    try {
      if (cravingPeakHeadsUp) {
        await NotificationService.instance.scheduleCravingPeak(cravingPeakPlan);
      } else {
        await NotificationService.instance.cancelCravingPeak();
      }
    } catch (_) {
      /* Notifications never block local history. */
    }
  }

  Future<void> _syncDailyCheckIn() async {
    try {
      if (dailyCheckIn) {
        await NotificationService.instance.scheduleDailyCheckIn(
          minutes: dailyCheckInMinutes,
          usedOpensApp: requirePinAfterRelapse,
        );
      } else {
        await NotificationService.instance.cancelDailyCheckIn();
      }
    } catch (_) {
      /* Notifications never block local history. */
    }
  }

  /// Turns the answers the background isolate left (Okay / Used on the daily
  /// check-in) into events at the tap time. Safe to call repeatedly: every
  /// event id comes from the entry id, so a replay adds nothing.
  ///
  /// With the relapse lock on, a background "Used" is not written (the lock
  /// exists to ask first); it is handed back in [CheckInImport.askToLog] so
  /// the app can open the relapse logger prefilled with the tap time.
  Future<CheckInImport> importCheckInInbox() async {
    if (!isLoaded) return const CheckInImport();
    final pending = await _checkInInbox.drain();
    if (pending.isEmpty) {
      await _checkInInbox.acknowledge();
      return const CheckInImport();
    }
    var okay = 0;
    var used = 0;
    final askToLog = <DateTime>[];
    for (final entry in pending) {
      switch (entry.answer) {
        case CheckInAnswer.okay:
          final saved = await _transaction(() async {
            final id = const Uuid().v5(
              Namespace.url.value,
              'no-lean/check-in/okay/${entry.id}',
            );
            if (events.any((e) => e.id == id)) return false;
            events.add(
              RecoveryEvent.fromJson({
                'id': id,
                'type': RecoveryEventType.cleanCheckIn.name,
                'timestamp': entry.at.toIso8601String(),
                'metadata': {
                  'source': 'checkin_notification',
                  'recordedAt': DateTime.now().toIso8601String(),
                },
              }),
            );
            _sortAndRecompute();
            return true;
          });
          if (saved) okay++;
        case CheckInAnswer.used:
          if (requirePinAfterRelapse) {
            askToLog.add(entry.at);
            continue;
          }
          final result = await recordCheckInUsed(
            at: entry.at,
            entryId: entry.id,
            tryBiometrics: false,
          );
          if (result == ProtectedActionResult.completed) used++;
      }
    }
    await _checkInInbox.acknowledge();
    return CheckInImport(okay: okay, used: used, askToLog: askToLog);
  }

  /// A "Used" tap on the daily check-in: a placeholder slip at the tap time,
  /// marked [needsDetailsKey] so the app asks for details on next open. With
  /// no relapse type it counts as lean (resets the lean timer) until the
  /// details say otherwise. Double taps are one use.
  Future<ProtectedActionResult> recordCheckInUsed({
    required DateTime at,
    String? entryId,
    String? pin,
    bool tryBiometrics = true,
  }) async {
    final operation = const Uuid().v5(
      Namespace.url.value,
      'no-lean/check-in/used/${entryId ?? at.toIso8601String()}',
    );
    // Two taps within a minute are one use. Compared by tap time, since a
    // background answer may be written down much later than it was tapped.
    final duplicate = events.any(
      (e) =>
          e.type == RecoveryEventType.relapse &&
          e.metadata['source'] == 'checkin_notification' &&
          e.timestamp.difference(at).abs() <= doubleTapWindow,
    );
    if (duplicate) return ProtectedActionResult.completed;
    return recordRelapse(
      pin: pin,
      tryBiometrics: tryBiometrics,
      occurredAt: [at.isAfter(DateTime.now()) ? DateTime.now() : at],
      operationId: operation,
      source: 'checkin_notification',
      extraMetadata: const {'quick': true, needsDetailsKey: true},
    );
  }

  /// Slips waiting for details, oldest first.
  List<RecoveryEvent> get slipsNeedingDetails => [
    for (final e in events)
      if (e.type == RecoveryEventType.relapse &&
          e.metadata[needsDetailsKey] == true)
        e,
  ];

  /// Finishes a placeholder slip. A null [type] keeps it as lean. Choosing
  /// benzo-only stops it resetting the lean timer (and everything derived is
  /// recalculated), so that one change asks for the relapse lock first.
  Future<ProtectedActionResult> completeSlipDetails({
    required String id,
    RelapseType? type,
    String note = '',
    String? pin,
    bool tryBiometrics = true,
  }) => _transaction(() async {
    final index = events.indexWhere((e) => e.id == id);
    if (index == -1 || events[index].type != RecoveryEventType.relapse) {
      return ProtectedActionResult.denied;
    }
    if (type != null && !type.isLean) {
      final authorization = await _authorizeProtectedAction(
        pin: pin,
        tryBiometrics: tryBiometrics,
        reason: 'Authenticate to change what this slip was.',
      );
      if (authorization != ProtectedActionResult.completed) {
        return authorization;
      }
    }
    final metadata = Map<String, dynamic>.from(events[index].metadata)
      ..remove(needsDetailsKey)
      ..['detailsCompletedAt'] = DateTime.now().toIso8601String();
    if (type != null) {
      metadata['relapseType'] = type.name;
      if (!type.isLean) metadata['streakLost'] = 0;
    }
    if (note.trim().isNotEmpty) metadata['note'] = note.trim();
    events[index] = events[index].copyWith(
      metadata: RecoveryEvent.validateMetadata(
        RecoveryEventType.relapse,
        metadata,
      ),
    );
    _sortAndRecompute();
    return ProtectedActionResult.completed;
  });

  Future<void> syncWidget() async {
    await _syncHomeWidget();
    // Garden and radar art; a no-op off Android and in tests.
    await FullscreenWidgetSync.instance.sync(
      events: events,
      zones: zones,
      noteCount: futureLetters.length,
      stretchedView: stretchedWidgetView.nativeName,
    );
  }

  Future<void> _syncHomeWidget() => HomeWidgetService.update(
    lastDose: lastDose,
    cleanTime: formatDuration(cleanDuration, compact: true),
    streak: streak,
    isRiskWindow: isRiskWindow,
    hasPledgedToday:
        lastPledge != null &&
        dateKey(lastPledge!.toLocal()) == dateKey(DateTime.now()),
    privacy: widgetPrivacy,
    riskWindow: riskWindow,
    lastPledge: lastPledge,
    moneyKept: widgetPrivacy ? null : moneySavedSnapshot.widgetKept,
    ownWords: widgetOwnWords(
      reflection.content,
      reflection.settings,
      widgetPrivacy: widgetPrivacy,
    ),
  );
}

/// What [RecoveryController.importCheckInInbox] did.
class CheckInImport {
  const CheckInImport({this.okay = 0, this.used = 0, this.askToLog = const []});

  final int okay;
  final int used;

  /// Tap times of "Used" answers that need the app's own flow (relapse lock).
  final List<DateTime> askToLog;

  bool get isEmpty => okay == 0 && used == 0 && askToLog.isEmpty;
}
