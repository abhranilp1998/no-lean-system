import 'dart:async';

import 'package:flutter/material.dart';

import '../features/taper/presentation/taper_screen.dart';
import '../features/recovery/domain/use_check.dart';
import '../features/zones/domain/zone_use_check.dart';
import '../features/zones/presentation/zone_use_check_card.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/companion/presentation/urge_surf_screen.dart';
import '../features/dashboard/domain/rough_day.dart';

import '../core/services/app_feedback.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/no_lean_visuals.dart';
import '../core/widgets/animated_background.dart';
import '../features/app_lock/presentation/app_lock_banner.dart';
import '../features/code_instead/presentation/code_instead_screen.dart';
import '../features/letters/presentation/future_letters_screen.dart';
import '../features/notes/domain/note_invite.dart';
import '../features/notes/presentation/note_invite_panel.dart';
import '../features/cravings/presentation/cravings_screen.dart';
import '../features/cravings/presentation/craving_dialog.dart';
import '../features/cravings/presentation/craving_wave_screen.dart';
import '../features/zones/presentation/zones_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/dashboard/presentation/dashboard_dialogs.dart';
import '../features/reality_check/domain/actionable_notices.dart';
import '../features/reality_check/presentation/reality_check_screen.dart';
import '../features/dates/domain/high_risk_dates.dart';
import '../features/dates/presentation/high_risk_dates_screen.dart';
import '../features/dates/presentation/high_risk_plan_sheet.dart';
import '../features/emergency/presentation/emergency_screen.dart';
import '../features/progress/presentation/milestone_celebration.dart';
import '../features/progress/presentation/progress_screen.dart';
import '../features/recovery/application/recovery_provider.dart';
import '../features/recovery/domain/app_lock_session.dart';
import '../features/recovery/domain/recovery_event.dart';
import '../features/recovery/presentation/app_lock_screen.dart';
import '../features/recovery/domain/mixing_safety_net.dart';
import '../features/recovery/presentation/mixing_alert_screen.dart';
import '../features/recovery/presentation/relapse_log_sheet.dart';
import '../features/recovery/presentation/slip_review_sheet.dart';
import '../core/services/app_notice.dart';
import '../features/recovery/services/notification_service.dart';
import '../features/recovery/application/recovery_controller.dart'
    show ProtectedActionResult;
import '../features/recovery/domain/daily_check_in.dart';
import '../features/recovery/presentation/check_in_slip_details.dart';
import '../features/recovery/services/widget_action_service.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/timeline/presentation/timeline_screen.dart';
import '../features/zones/application/zone_monitor.dart';
import '../features/zones/domain/danger_zone.dart';
import '../features/zones/domain/zone_alert_copy.dart';
import '../features/zones/domain/zone_entry.dart';
import '../features/zones/domain/zone_entry_recency.dart';
import '../features/zones/presentation/zone_alert_screen.dart';
import '../features/zones/services/location_service.dart';
import '../features/zones/services/zone_test_trigger.dart';
import '../features/reflection/domain/promise_ledger.dart';
import '../features/reflection/presentation/nightly_reflection_screen.dart';
import '../features/reflection/presentation/reflection_hub_screen.dart';

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> with WidgetsBindingObserver {
  bool _handlingAction = false;
  bool _sosOpen = false;
  bool _codeOpen = false;
  bool _celebrating = false;
  bool _followUpOpen = false;
  final _pendingActions = <String>[];
  int _selectedTab = 0;
  bool _waveOpen = false;
  StreamSubscription<String>? _notificationActionSubscription;
  StreamSubscription<String>? _widgetActionSubscription;
  StreamSubscription<DangerZone>? _zoneTestSubscription;
  final _lockSession = AppLockSession();
  AppLockReason? _lastLockReason;

  /// The slip whose autopsy is showing in place after an unlock.
  String? _autopsyFor;

  /// Show the autopsy once the post-unlock slip review / mixing alert closes.
  bool _autopsyAfterFollowUp = false;
  bool _deferredRelapse = false;

  /// (A) "Yes" while locked: the prefilled time survives the unlock.
  DateTime? _deferredUseCheckAt;
  String? _deferredUseCheckNote;
  bool _deferredLetter = false;
  String? _deferredAdaptiveAction;

  /// Daily check-in "Used" tapped while the app was locked: logged after the
  /// unlock with the original tap time.
  DateTime? _deferredCheckInUsedAt;
  final _askedSlipDetails = <String>{};
  bool _slipPromptOpen = false;
  Timer? _lockTicker;
  late final ZoneMonitor _zoneMonitor = ZoneMonitor(
    location: ref.read(locationServiceProvider),
    onEnter: _onZoneEntered,
  );
  bool _appResumed = true;
  bool _zoneAlertOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notificationActionSubscription = NotificationService.instance.actionStream
        .listen(_handleNotificationAction);
    _widgetActionSubscription = WidgetActionService.instance.actionStream
        .listen(_handleWidgetAction);
    if (zoneTestTriggerEnabled()) {
      _zoneTestSubscription = ZoneTestTrigger.instance.stream.listen(
        (zone) => unawaited(_onZoneEntered(zone)),
      );
    }
    // Re-evaluate the risk-window wall while the app stays in the foreground.
    _lockTicker = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) return;
      if (_resolveLock() != _lastLockReason) setState(() {});
      // The streak crosses milestones while the app stays open, too.
      unawaited(_syncMilestones());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(recoveryProvider).markOpened().whenComplete(() {
          unawaited(_syncMilestones());
          unawaited(_importZoneInbox());
          unawaited(ref.read(recoveryProvider).refreshPendingUseCheck());
          unawaited(_importCheckIns());
          unawaited(_syncHighRiskDateReminders());
        }),
      );
      unawaited(WidgetActionService.instance.initialize());
      unawaited(
        NotificationService.instance.takeLaunchAction().then((actionId) {
          if (actionId != null) _handleNotificationAction(actionId);
        }),
      );
      _syncZoneMonitor();
    });
  }

  void _syncZoneMonitor() {
    if (!mounted) return;
    final recovery = ref.read(recoveryProvider);
    unawaited(
      _zoneMonitor.setActive(
        _appResumed && recovery.isLoaded && recovery.zoneMonitoring,
        recovery.zones,
      ),
    );
  }

  /// Background entry: the notification tap opens the full-screen SOS with
  /// the 10-minute timer, then schedules the follow-up check-ins (P0-3).
  Future<void> _openZoneAlertFromNotification() async {
    if (!mounted || _zoneAlertOpen) return;
    final recovery = ref.read(recoveryProvider);
    // Only an entry from the last 30 min counts; older ones are history.
    final entry = recentZoneEntry(recovery.events, DateTime.now());
    final zoneId = entry?.metadata['zoneId'];
    final zone = recovery.zones.where((z) => z.id == zoneId).firstOrNull;
    if (zone != null) {
      await _onZoneEntered(zone, record: false);
      return;
    }
    _zoneAlertOpen = true;
    try {
      final choice = await ZoneAlertScreen.show(
        context,
        const ZoneAlertCopy(
          title: 'DANGER ZONE',
          body:
              'You\'re near a place you marked. Turn around now, or open SOS before you decide anything.',
        ),
      );
      unawaited(
        NotificationService.instance
            .scheduleZoneFollowUps(
              enteredAt: entry?.timestamp ?? DateTime.now(),
              zoneName: 'the zone',
            )
            .catchError((Object _) => 0),
      );
      if (!mounted) return;
      if (choice == ZoneAlertChoice.sos) await _openSos();
    } finally {
      _zoneAlertOpen = false;
    }
  }

  Future<void> _onZoneEntered(DangerZone zone, {bool record = true}) async {
    if (!mounted || _zoneAlertOpen) return;
    _zoneAlertOpen = true;
    try {
      final recovery = ref.read(recoveryProvider);
      if (record) {
        unawaited(
          recovery
              .recordZoneEntry(ZoneEntry.of(zone, DateTime.now(), 'app'))
              .catchError((Object _) => false),
        );
      }
      AppFeedback.tap(strength: AppFeedbackStrength.strong);
      final choice = await ZoneAlertScreen.show(
        context,
        buildZoneAlertCopy(
          zone: zone,
          now: DateTime.now(),
          cleanSince: recovery.lastDose,
          riskWindow: recovery.riskWindow,
          plans: recovery.ifThenPlans,
        ),
      );
      unawaited(
        NotificationService.instance
            .scheduleZoneFollowUps(
              enteredAt: DateTime.now(),
              zoneName: zone.name,
            )
            .catchError((Object _) => 0),
      );
      if (!mounted) return;
      if (choice == ZoneAlertChoice.sos) {
        await _openSos();
      } else if (choice == ZoneAlertChoice.craving) {
        await showCravingDialog(context, ref);
      } else if (choice == ZoneAlertChoice.exit) {
        unawaited(recovery.queueUseCheck(UseCheckTrigger.zoneExit));
      }
    } finally {
      _zoneAlertOpen = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lockTicker?.cancel();
    unawaited(_zoneMonitor.stop());
    _notificationActionSubscription?.cancel();
    _widgetActionSubscription?.cancel();
    _zoneTestSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _lockSession.onBackgrounded(DateTime.now());
      _appResumed = false;
      _syncZoneMonitor();
    }
    if (state == AppLifecycleState.resumed) {
      _lockSession.onResumed(DateTime.now());
      _appResumed = true;
      _syncZoneMonitor();
      if (mounted) setState(() {});
      unawaited(ref.read(recoveryProvider).markOpened());
      unawaited(WidgetActionService.instance.initialize());
      unawaited(_importZoneInbox());
      unawaited(_importCheckIns());
      unawaited(_syncMilestones());
      unawaited(ref.read(recoveryProvider).refreshPendingUseCheck());
      unawaited(_syncHighRiskDateReminders());
    }
  }

  AppLockReason? _resolveLock() {
    final recovery = ref.read(recoveryProvider);
    if (!recovery.isLoaded) return null;
    return _lockSession.resolve(
      relockPending: recovery.relockPending,
      riskWindowWallArmed: recovery.riskWindowWallArmed,
      inRiskWindow: recovery.isRiskWindow,
    );
  }

  /// Daily check-in "Struggling" lands here: turns on the calm rough-day
  /// home (#34) and opens the 10-minute ride-it-out timer (#38), the same
  /// one rough-day "Ride it out" uses.
  bool _urgeOpen = false;
  void _openUrgeTools() {
    if (!mounted || _urgeOpen) return;
    _urgeOpen = true;
    unawaited(
      ref
          .read(recoveryProvider)
          .enterRoughDay(source: RoughDaySource.struggling)
          .catchError((_) {}),
    );
    UrgeSurfScreen.openRideItOut(context).whenComplete(() => _urgeOpen = false);
  }

  /// Daily check-in "Used" while the relapse lock is on (or an unwritable
  /// background answer): same one-tap slip, at the tap time, flagged for
  /// details. Falls back to the full logger if authentication is needed.
  Future<void> _logCheckInUsed(DateTime tapAt) async {
    if (!mounted) return;
    if (_resolveLock() != null) {
      _deferredCheckInUsedAt = tapAt;
      AppNotice.show(context, 'Unlock to log it. Thank you for being honest.');
      return;
    }
    ProtectedActionResult result;
    try {
      result = await ref.read(recoveryProvider).recordCheckInUsed(at: tapAt);
    } catch (_) {
      result = ProtectedActionResult.denied;
    }
    if (!mounted) return;
    if (result != ProtectedActionResult.completed) {
      await showRelapseLogSheet(
        context,
        source: 'checkin_notification',
        initialOccurredAt: tapAt,
      );
      return;
    }
    await _promptSlipDetails();
  }

  /// Imports answers left by the background handler, then asks about any
  /// placeholder slip that still needs details.
  Future<void> _importCheckIns() async {
    if (!mounted) return;
    try {
      final result = await ref.read(recoveryProvider).importCheckInInbox();
      if (!mounted) return;
      for (final at in result.askToLog) {
        await _logCheckInUsed(at);
      }
    } catch (_) {
      /* Answers stay in the inbox until the next resume. */
    }
    await _promptSlipDetails();
  }

  Future<void> _promptSlipDetails() async {
    if (!mounted || _slipPromptOpen || _resolveLock() != null) return;
    final recovery = ref.read(recoveryProvider);
    if (!recovery.isLoaded) return;
    final slip = recovery.slipsNeedingDetails
        .where((e) => !_askedSlipDetails.contains(e.id))
        .firstOrNull;
    if (slip == null) return;
    _askedSlipDetails.add(slip.id);
    _slipPromptOpen = true;
    try {
      await showSlipDetailsPrompt(context, slip);
    } finally {
      _slipPromptOpen = false;
    }
    _maybeFollowUp();
  }

  Future<void> _importZoneInbox() async {
    if (!mounted) return;
    try {
      await ref.read(recoveryProvider).importZoneInbox();
    } catch (_) {
      /* Entries stay in the inbox until the next resume. */
    }
  }

  Future<void> _syncHighRiskDateReminders() async {
    if (!mounted) return;
    try {
      await ref.read(recoveryProvider).resyncHighRiskDateReminders();
    } catch (_) {
      /* Retried on the next resume. */
    }
  }

  Future<void> _openHighRiskPlan(String key) async {
    if (!mounted) return;
    final recovery = ref.read(recoveryProvider);
    final item = recovery.highRiskOccurrenceByKey(key);
    if (item == null) {
      await HighRiskDatesScreen.open(context);
      return;
    }
    await showHighRiskPlanSheet(context, ref, item);
  }

  Future<void> _syncMilestones() async {
    if (!mounted) return;
    try {
      await ref.read(recoveryProvider).syncMilestones();
    } catch (_) {
      /* Retried on the next tick. */
    }
  }

  /// One celebration at a time, never over the app lock.
  void _maybeCelebrate() {
    if (!mounted || _celebrating || _resolveLock() != null) return;
    final recovery = ref.read(recoveryProvider);
    final days = recovery.pendingCelebration;
    if (days == null) return;
    _celebrating = true;
    recovery.consumeCelebration();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _celebrating = false;
        return;
      }
      showMilestoneCelebration(context, days: days).whenComplete(() {
        _celebrating = false;
        // A good day: gently offer to leave a note for a hard one.
        if (mounted) {
          unawaited(
            maybeShowNoteInviteSheet(
              context,
              ref,
              NoteInviteOccasion.milestone,
            ),
          );
        }
      });
    });
  }

  /// After a save: the mixing safety card first (when the log shows codeine
  /// with a benzo or alcohol in the last 24 h), then the optional 3-tap
  /// review. One card per save however many entries it held. Never over the
  /// app lock: the card quotes the user's log, so it waits for the unlock.
  void _maybeFollowUp() {
    // The check-in "What was it?" prompt goes first; the review follows it.
    if (!mounted ||
        _followUpOpen ||
        _celebrating ||
        _slipPromptOpen ||
        _resolveLock() != null) {
      return;
    }
    final recovery = ref.read(recoveryProvider);
    if (recovery.pendingMixingAlert == null &&
        recovery.pendingSlipReview == null) {
      return;
    }
    // A check-in slip waiting for "What was it?": ask that first.
    if (recovery.slipsNeedingDetails.any(
      (e) => !_askedSlipDetails.contains(e.id),
    )) {
      return;
    }
    _followUpOpen = true;
    final alert = recovery.takeMixingAlert();
    final review = recovery.takeSlipReview();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        if (alert != null) {
          final net = await ref.read(mixingSafetyNetProvider.future);
          if (!mounted) return;
          // The user can switch the safety net off in Settings.
          if (net.showsContact) await MixingAlertScreen.show(context, alert);
        }
        if (!mounted) return;
        if (review != null) await showSlipReviewSheet(context, review);
      } finally {
        _followUpOpen = false;
      }
      // The slip review / mixing alert goes first; the autopsy follows it.
      if (_autopsyAfterFollowUp && mounted && _resolveLock() == null) {
        _autopsyAfterFollowUp = false;
        _offerAutopsy();
      }
      _maybeFollowUp();
    });
  }

  void _handleUnlocked() {
    _lockSession.onUnlocked();
    setState(() {});
    _maybeCelebrate();
    final opensSheet =
        _deferredUseCheckAt != null ||
        _deferredRelapse ||
        _deferredLetter ||
        _deferredAdaptiveAction != null ||
        _deferredCheckInUsedAt != null;
    final recovery = ref.read(recoveryProvider);
    final followUp =
        _followUpOpen ||
        recovery.pendingMixingAlert != null ||
        recovery.pendingSlipReview != null;
    // After a slip log, the first screen past the next unlock is its
    // autopsy (once per slip). Never over the lock, never over a sheet the
    // unlock is about to open; then it waits for the next unlock.
    if (!opensSheet && followUp) {
      _autopsyAfterFollowUp = true;
    } else if (!opensSheet) {
      _offerAutopsy();
    }
    _maybeFollowUp();
    final checkInUsedAt = _deferredCheckInUsedAt;
    if (checkInUsedAt != null) {
      _deferredCheckInUsedAt = null;
      unawaited(_logCheckInUsed(checkInUsedAt));
    }
    final useCheckAt = _deferredUseCheckAt;
    if (useCheckAt != null) {
      _deferredUseCheckAt = null;
      _deferredRelapse = false;
      unawaited(
        showRelapseLogSheet(
          context,
          source: 'use_check',
          initialOccurredAt: useCheckAt,
          initialNote: _deferredUseCheckNote,
        ),
      );
      _deferredUseCheckNote = null;
    } else if (_deferredRelapse) {
      _deferredRelapse = false;
      _pendingActions.add('relapse');
      unawaited(_drainActions());
    }
    final adaptive = _deferredAdaptiveAction;
    if (adaptive != null) {
      _deferredAdaptiveAction = null;
      _pendingActions.add(adaptive);
      unawaited(_drainActions());
    }
    if (_deferredLetter) {
      _deferredLetter = false;
      _pendingActions.add('letter');
      unawaited(_drainActions());
    }
  }

  void _offerAutopsy() {
    final recovery = ref.read(recoveryProvider);
    if (!recovery.isLoaded) return;
    final slip = autopsyToOfferAfterUnlock(
      recovery.events,
      recovery.reflectionContent,
      recovery.reflectionSettings,
    );
    if (slip == null) return;
    setState(() => _autopsyFor = slip.id);
    unawaited(
      recovery
          .updateReflection(settings: (s) => s.markAutopsyOffered(slip.id))
          .catchError((Object _) {}),
    );
  }

  Future<void> _openSos() async {
    if (_sosOpen) return;
    _sosOpen = true;
    try {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const EmergencyScreen()),
      );
    } finally {
      _sosOpen = false;
    }
  }

  /// A coping tool like SOS: it opens over the lock screen too, and repeated
  /// taps never stack a second timer.
  void _openCodeInstead(String source) {
    if (!mounted || _codeOpen) return;
    _codeOpen = true;
    unawaited(
      CodeInsteadScreen.open(
        context,
        source: source,
      ).whenComplete(() => _codeOpen = false),
    );
  }

  void _handleWidgetAction(String action) {
    if (!mounted) return;
    if (action == 'sos') {
      if (_sosOpen) return;
      _sosOpen = true;
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const EmergencyScreen()),
      ).whenComplete(() => _sosOpen = false);
      return;
    }
    if (action == 'code') {
      _openCodeInstead('widget');
      return;
    }
    if (action == 'wave') {
      if (_waveOpen) return;
      _waveOpen = true;
      CravingWaveScreen.open(
        context,
        source: 'widget',
      ).whenComplete(() => _waveOpen = false);
      return;
    }
    if (action == 'letter') {
      if (_resolveLock() != null) {
        // The note never shows over the lock; it opens after unlocking.
        _deferredLetter = true;
        AppNotice.show(context, 'Unlock to open your note.');
        return;
      }
      FutureLettersScreen.open(context);
      return;
    }
    if (action == 'map' || action == 'locate') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ZonesScreen(autoLocate: action == 'locate'),
        ),
      );
      return;
    }
    // Repeated taps while the same sheet is open do not stack duplicate forms.
    if (_handlingAction && action != 'sos') return;
    _pendingActions.add(action);
    unawaited(_drainActions());
  }

  Future<void> _drainActions() async {
    if (_handlingAction || !mounted) return;
    _handlingAction = true;
    try {
      while (_pendingActions.isNotEmpty) {
        if (!mounted) return;
        final action = _pendingActions.removeAt(0);
        if (isAdaptiveNoticeAction(action)) {
          if (_resolveLock() != null) {
            _deferredAdaptiveAction = action;
            continue;
          }
          await _openAdaptiveNotice(action);
        } else if (action == 'sos') {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const EmergencyScreen()),
          );
        } else if (action == 'craving') {
          setState(() => _selectedTab = 1);
          await showCravingDialog(context, ref);
        } else if (action == 'relapse' || action == 'used') {
          if (_resolveLock() != null) {
            // Logging stays reachable: it opens right after unlocking.
            _deferredRelapse = true;
            AppNotice.show(
              context,
              'Unlock to open relapse logging. SOS and craving logging stay open.',
            );
            continue;
          }
          // P0-5: widget and notification "I used" is one tap, no form.
          await quickLogUsed(
            context,
            source: action == 'used' ? 'notification' : 'widget',
          );
        }
      }
    } finally {
      _handlingAction = false;
    }
  }

  Future<void> _openAdaptiveNotice(String action) async {
    final recovery = ref.read(recoveryProvider);
    if (action == adaptiveCheckInAction) {
      await showCheckInDialog(
        context,
        ref,
        coaching: recovery.adaptiveCheckInCoaching,
        onHelp: () => _handleWidgetAction('sos'),
      );
    } else if (action == adaptiveReceiptAction) {
      await RealityCheckScreen.open(context);
    } else {
      final id = action.substring(adaptiveRecheckPrefix.length);
      final craving = recovery.adaptiveRecheckFor(id);
      if (craving == null) {
        AppNotice.show(context, 'That follow-up has closed.');
      } else {
        await showCravingRecheckDialog(
          context,
          ref,
          craving,
          offerSupport: true,
        );
      }
    }
  }

  void _handleNotificationAction(String actionId) {
    if (!mounted) return;
    if (actionId.startsWith(highRiskPlanAction)) {
      unawaited(
        _openHighRiskPlan(actionId.substring(highRiskPlanAction.length)),
      );
      return;
    }
    if (actionId == 'action_sos') {
      _handleWidgetAction('sos');
    } else if (actionId == 'action_crave') {
      _handleWidgetAction('craving');
    } else if (actionId == 'action_locate') {
      _handleWidgetAction('locate');
    } else if (actionId == 'action_zone_open') {
      unawaited(_openZoneAlertFromNotification());
    } else if (actionId == 'action_code') {
      _openCodeInstead('notification');
    } else if (actionId == 'action_used') {
      _handleWidgetAction('used');
    } else if (actionId == 'action_use_yes' ||
        actionId == 'action_use_no' ||
        actionId == 'action_use_later') {
      unawaited(_answerUseCheck(actionId));
    } else if (actionId == NotificationService.useCheckOpenAction) {
      unawaited(_openUseCheckPrompt());
    } else if (actionId == checkInStrugglingAction) {
      _openUrgeTools();
    } else if (actionId == checkInUsedOpenAction) {
      unawaited(_logCheckInUsed(DateTime.now()));
    } else if (actionId == checkInOkayAction || actionId == checkInUsedAction) {
      // Normally handled in the background; this only catches a stray
      // foreground delivery.
      unawaited(_importCheckIns());
    } else if (actionId == NotificationService.reflectionOpenAction) {
      // Never over the window wall: the reflection waits for the unlock.
      if (_resolveLock() != null) {
        AppNotice.show(context, 'UNLOCK FIRST. THE QUESTIONS WILL WAIT.');
      } else {
        unawaited(ReflectionHubScreen.open(context, ref));
      }
    } else if (actionId == NotificationService.taperOpenAction) {
      unawaited(TaperScreen.open(context));
    } else if (actionId == 'action_safe') {
      unawaited(_checkIn());
    } else if (actionId == 'action_recheck') {
      final craving = ref.read(recoveryProvider).pendingCravingCheck;
      if (craving != null) {
        unawaited(showCravingRecheckDialog(context, ref, craving));
      } else {
        AppNotice.show(context, 'NO CRAVING WAITING FOR A RECHECK.');
      }
    } else if (actionId == NotificationService.logLaterOpenAction) {
      unawaited(_openLogLaterReminder());
    }
  }

  Future<void> _openLogLaterReminder() async {
    if (!mounted) return;
    if (_resolveLock() != null) {
      _deferredRelapse = true;
      AppNotice.show(context, 'Unlock to write it down. Take your time.');
      return;
    }
    await showRelapseLogSheet(context, source: 'rough_day_reminder');
  }

  /// (A) YES opens the past-relapse logger prefilled with the trigger time;
  /// NO counts as a safe check-in; LATER asks again in 30 minutes.
  /// Body tap on the "Did you use?" notification: ask in the app.
  Future<void> _openUseCheckPrompt() async {
    final recovery = ref.read(recoveryProvider);
    final check = await NotificationService.instance.peekPendingUseCheck();
    if (!mounted) return;
    if (check != null && check.trigger == UseCheckTrigger.zoneVisit) {
      // Zone visits get the warm three-answer prompt, same as the card.
      await showZoneUseCheckDialog(context, recovery, check);
      return;
    }
    final answer = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('use-check-prompt'),
        title: const Text('Did you use?'),
        content: Text(
          '${check?.trigger.body ?? ''} Either answer is OK.'.trim(),
        ),
        actions: [
          TextButton(
            key: const ValueKey('use-check-later'),
            onPressed: () => Navigator.pop(ctx, 'action_use_later'),
            child: const Text('LATER'),
          ),
          TextButton(
            key: const ValueKey('use-check-no'),
            onPressed: () => Navigator.pop(ctx, 'action_use_no'),
            child: const Text('NO'),
          ),
          TextButton(
            key: const ValueKey('use-check-yes'),
            onPressed: () => Navigator.pop(ctx, 'action_use_yes'),
            child: const Text('YES'),
          ),
        ],
      ),
    );
    if (answer != null && mounted) await _answerUseCheck(answer);
  }

  Future<void> _answerUseCheck(String actionId) async {
    final recovery = ref.read(recoveryProvider);
    final check = await recovery.takePendingUseCheck();
    if (!mounted) return;
    final now = DateTime.now();
    if (actionId == 'action_use_later') {
      if (check != null) {
        final again = await recovery.snoozeUseCheck(check);
        if (mounted) {
          AppNotice.show(
            context,
            again
                ? (check.trigger.isZoneCheck
                      ? zoneCheckSnoozedMessage
                      : 'OK. I\'LL ASK AGAIN IN 30 MIN.')
                : zoneCheckDroppedMessage,
          );
        }
      }
    } else if (actionId == 'action_use_no') {
      if (check != null && check.trigger.isZoneCheck) {
        // Counted as a zone resisted, then celebrated.
        final count = await recovery.answerUseCheckClean(check);
        AppFeedback.success();
        if (mounted) {
          AppNotice.show(
            context,
            zoneResistedMessage(count),
            type: AppNoticeType.success,
          );
        }
      } else {
        await _checkIn();
      }
    } else {
      final prefill = check == null ? now : useCheckPrefill(check, now);
      final note = check != null && check.trigger.isZoneCheck
          ? zoneCheckPrefillNote(check)
          : null;
      if (_resolveLock() != null) {
        _deferredUseCheckAt = prefill;
        _deferredUseCheckNote = note;
        AppNotice.show(
          context,
          'Unlock to log it. Thank you for being honest.',
        );
        return;
      }
      await showRelapseLogSheet(
        context,
        source: 'use_check',
        initialOccurredAt: prefill,
        initialNote: note,
      );
    }
  }

  Future<void> _checkIn() async {
    try {
      await ref
          .read(recoveryProvider)
          .appendEvent(
            RecoveryEvent.create(type: RecoveryEventType.cleanCheckIn),
          );
      if (mounted) {
        AppNotice.show(
          context,
          'Safe check-in recorded.',
          type: AppNoticeType.success,
        );
        unawaited(
          maybeShowNoteInviteSheet(
            context,
            ref,
            NoteInviteOccasion.cleanCheckIn,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        AppNotice.show(
          context,
          'Check-in could not be saved. Please try again.',
          type: AppNoticeType.error,
        );
      }
    }
  }

  static const _pages = [
    DashboardScreen(),
    CravingsScreen(),
    ProgressScreen(),
    TimelineScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final recovery = ref.watch(recoveryProvider);
    final visuals = NoLeanVisuals.of(context);
    final lockReason = _resolveLock();
    _lastLockReason = lockReason;
    ref.listen(recoveryProvider, (_, _) {
      _syncZoneMonitor();
      _maybeCelebrate();
      _maybeFollowUp();
    });

    return Scaffold(
      body: Stack(
        children: [
          AnimatedBackground(
            risk: recovery.isRiskWindow,
            scanlines: recovery.scanlines && !recovery.reduceMotion,
          ),
          SafeArea(
            child: Column(
              children: [
                if (recovery.saveMessage != null)
                  MaterialBanner(
                    content: Text(recovery.saveMessage!),
                    actions: [
                      TextButton(
                        onPressed: () => AppNotice.show(
                          context,
                          'Retry the action to save it. Your previous history is still intact.',
                        ),
                        child: const Text('INFO'),
                      ),
                    ],
                  ),
                const AppLockHealthBanner(),
                Expanded(
                  child: Stack(
                    children: [
                      // Tabs keep their state behind the wall but are removed
                      // from hit testing and semantics while locked.
                      Visibility(
                        visible: lockReason == null,
                        maintainState: true,
                        child: IndexedStack(
                          index: _selectedTab,
                          children: _pages,
                        ),
                      ),
                      if (lockReason == null && _autopsyFor != null)
                        Positioned.fill(
                          child: AutopsyScreen(
                            key: ValueKey('autopsy-after-unlock-$_autopsyFor'),
                            relapseEventId: _autopsyFor,
                            onClose: () => setState(() => _autopsyFor = null),
                          ),
                        ),
                      if (lockReason case final reason?)
                        AppLockScreen(
                          reason: reason,
                          onUnlocked: _handleUnlocked,
                          onOpenSos: () => unawaited(_openSos()),
                          onLogCraving: () => showCravingDialog(context, ref),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: lockReason != null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: cyan.withValues(
                      alpha: visuals.accentOpacity(
                        visuals.highContrast ? .5 : .16,
                      ),
                    ),
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: cyan.withValues(alpha: visuals.glowOpacity(.08)),
                    blurRadius: 18 * visuals.glowRadiusScale,
                  ),
                ],
              ),
              child: NavigationBar(
                selectedIndex: _selectedTab,
                onDestinationSelected: (value) {
                  if (value == _selectedTab) return;
                  AppFeedback.selection();
                  setState(() => _selectedTab = value);
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.timer_outlined),
                    selectedIcon: Icon(Icons.timer, color: cyan),
                    label: 'Counter',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.bolt_outlined),
                    selectedIcon: Icon(Icons.bolt, color: cyan),
                    label: 'Cravings',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.insights_outlined),
                    selectedIcon: Icon(Icons.insights, color: cyan),
                    label: 'Progress',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.history_outlined),
                    selectedIcon: Icon(Icons.history, color: cyan),
                    label: 'Timeline',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.tune_outlined),
                    selectedIcon: Icon(Icons.tune, color: cyan),
                    label: 'Settings',
                  ),
                ],
              ),
            ),
    );
  }
}
