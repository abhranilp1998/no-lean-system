import '../../plans/presentation/plan_card.dart';
import '../../app_lock/presentation/app_lock_banner.dart';
import '../../companion/presentation/companion_hub_screen.dart';
import '../../settings/presentation/settings_dialogs.dart';
import '../../code_instead/presentation/code_instead_screen.dart';
import '../../../core/layout/tab_layout.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../recovery/presentation/relapse_log_sheet.dart';
import '../../tell/presentation/tell_me_anything_card.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/action_tile.dart';
import '../../../core/widgets/brand_header.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/glow_button.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/stat_card.dart';
import '../../recovery/domain/event_derived_state.dart';
import '../../../core/widgets/status_pill.dart';
import '../../cravings/presentation/craving_dialog.dart';
import '../../cravings/presentation/what_worked_card.dart';
import '../../emergency/presentation/emergency_screen.dart';
import '../../emergency/presentation/hold_to_text_sos.dart';
import '../../recovery/application/recovery_provider.dart';
import 'dashboard_dialogs.dart';
import '../../withdrawal/presentation/withdrawal_guide_screen.dart';
import '../../recovery/presentation/relapse_cooldown_screen.dart';
import '../../taper/presentation/taper_progress_card.dart';
import 'widgets/animated_counter.dart';
import '../../reflection/presentation/reflection_dashboard_card.dart';
import 'widgets/dashboard_notice_center.dart';
import '../../progress/presentation/widgets/swap_watch_card.dart';
import '../../dates/presentation/high_risk_dates_card.dart';
import 'widgets/risk_window_banner.dart';
import '../../reality_check/presentation/reality_check_widgets.dart';
import '../../zones/presentation/zone_use_check_card.dart';
import '../domain/rough_day.dart';
import 'rough_day_home.dart';
import '../../progress/presentation/widgets/money_saved_card.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recovery = ref.watch(recoveryProvider);
    if (recovery.isRoughDay) {
      return const RoughDayHome(key: ValueKey('rough-day-home'));
    }
    return RefreshIndicator(
      color: cyan,
      backgroundColor: panel,
      onRefresh: () async => ref.read(recoveryProvider).syncWidget(),
      child: TabListView(
        children: [
          const BrandHeader(),
          const SizedBox(height: 14),
          const ShieldStatusPill(),
          const SizedBox(height: 18),
          if (recovery.isRiskWindow)
            RiskWindowBanner(
              windowLabel: recovery.riskWindow.label,
              lockArmed: recovery.peakHourLock,
            ),
          if (recovery.isRiskWindow) const SizedBox(height: 14),
          const TellEntryButton(),
          const SizedBox(height: 14),
          const PlanNowCard(),
          Text('THE COUNTER', style: eyebrowStyle.copyWith(color: cyan)),
          const SizedBox(height: 6),
          Text(
            'No debate. No purchase.',
            style: displayFont(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -.8,
            ),
          ),
          const SizedBox(height: 18),
          GlassCard(
            accent: recovery.isRiskWindow ? red : cyan,
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    StatusPill(
                      label: recovery.isRiskWindow
                          ? 'RISK WINDOW'
                          : 'SYSTEM STABLE',
                      color: recovery.isRiskWindow ? red : toxic,
                    ),
                    const SizedBox(width: 10),
                    // Narrow phones and large text scales: shrink, never
                    // overflow the card.
                    Flexible(
                      child: Text(
                        'LIVE SINCE ${DateFormat('MMM d • HH:mm').format(recovery.lastDose.toLocal())}',
                        style: microStyle,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                AnimatedCounter(
                  duration: recovery.cleanDuration,
                  reduceMotion: recovery.reduceMotion,
                ),
                const SizedBox(height: 25),
                Text(
                  'CLEAN TIME',
                  style: eyebrowStyle.copyWith(
                    color: muted,
                    letterSpacing: 2.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          DashboardNoticeCenter(
            style: recovery.dashboardNoticeStyle,
            showWelcomeBack: recovery.welcomeBackSince != null,
            showResetSupport: recovery.relapseCooldownUntil != null,
            onLogMissedRelapses: () => showRelapseDialog(context, ref),
            onOpenResetSupport: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RelapseCooldownScreen()),
            ),
            onLogMoreEvents: () => showRelapseDialog(context, ref),
          ),
          if (recovery.welcomeBackSince != null ||
              recovery.relapseCooldownUntil != null)
            const SizedBox(height: 14),
          if (recovery.visibleSwapWatch != null) ...[
            SwapWatchCard(
              insight: recovery.visibleSwapWatch!,
              onDismiss: () => ref.read(recoveryProvider).dismissSwapWatch(),
            ),
            const SizedBox(height: 14),
          ],
          const WeekOneReceiptCard(),
          const CravingRecheckCard(),
          const ZoneUseCheckCard(),
          const WhatWorkedCard(),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('dashboard-used-now'),
                  onPressed: () => quickLogUsed(context, source: 'home'),
                  icon: const Icon(Icons.touch_app_outlined),
                  label: const Text('I USED · 1 TAP'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('dashboard-log-past'),
                  onPressed: () => showRelapseDialog(context, ref),
                  icon: const Icon(Icons.history),
                  label: const Text('LOG A PAST ONE'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GlowButton(
            label: 'I WILL NOT BUY LEAN TODAY',
            icon: Icons.lock_outline,
            color: magenta,
            onTap: () => showPledgeDialog(context, ref),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: StatCard(
                  label: 'CURRENT STREAK',
                  value: '${recovery.streak}D',
                  detail: 'Keep the line clean',
                  color: cyan,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: recovery.dailySpend > 0
                    ? StatCard(
                        label: 'MONEY SAVED',
                        value: recovery.currency.format(recovery.moneySaved),
                        detail: recovery.moneySavedSnapshot.homeDetail,
                        color: toxic,
                      )
                    // 0 is "not set", not "saved nothing": ask for it.
                    : InkWell(
                        key: const ValueKey('dashboard-set-spend'),
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => showSpendDialog(context, ref),
                        child: StatCard(
                          label: 'MONEY SAVED',
                          value: 'SET ${recovery.currency.symbol}'.trim(),
                          detail: 'How much did a usual day cost?',
                          color: toxic,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: StatCard(
                  label: 'LONGEST STREAK',
                  value: '${recovery.longestStreak}D',
                  detail: 'Beat your record',
                  color: purple,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatCard(
                  label: 'LOGGED CRAVINGS',
                  value: '${recovery.cravings.length}',
                  detail: 'Awareness is data',
                  color: magenta,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const HighRiskDatesCard(),
          const SizedBox(height: 8),
          MoneySavedCard(
            snapshot: recovery.moneySavedSnapshot,
            onSetSpend: () => showSpendDialog(context, ref),
            onSetGoal: () => showSavingsGoalDialog(context, ref),
          ),
          const SizedBox(height: 22),
          const RealityCheckCard(),
          Text(
            'ADAPTIVE INSIGHT',
            style: eyebrowStyle.copyWith(color: magenta),
          ),
          const SizedBox(height: 10),
          _RiskSuggestionCard(events: recovery.events),
          const SizedBox(height: 22),
          Text('FAST INTERRUPTS', style: eyebrowStyle.copyWith(color: muted)),
          const SizedBox(height: 10),
          ActionTile(
            key: const ValueKey('dashboard-im-struggling'),
            icon: Icons.favorite,
            title: roughDayImStrugglingTitle,
            subtitle: roughDayImStrugglingSubtitle,
            color: magenta,
            onTap: () =>
                recovery.enterRoughDay(source: RoughDaySource.struggling),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ActionTile(
                  icon: Icons.sos,
                  title: 'SOS MODE',
                  subtitle: 'Tap to open · hold to text',
                  color: red,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const EmergencyScreen()),
                  ),
                  onHoldStart: SosHoldBinding(context, ref).start,
                  onHold: SosHoldBinding(context, ref).open,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ActionTile(
                  icon: Icons.bolt,
                  title: 'LOG CRAVING',
                  subtitle: 'Name the trigger',
                  color: cyan,
                  onTap: () => showCravingDialog(context, ref),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ActionTile(
            icon: Icons.code,
            title: 'CODE INSTEAD',
            subtitle: 'A small task beats a big spiral',
            color: purple,
            onTap: () => CodeInsteadScreen.open(context, source: 'dashboard'),
          ),
          const SizedBox(height: 10),
          ActionTile(
            icon: Icons.healing,
            title: 'WITHDRAWAL GUIDE',
            subtitle: 'Where you are now + symptom check-in',
            color: cyan,
            onTap: () => WithdrawalGuideScreen.open(context),
          ),
          const SizedBox(height: 10),
          const TaperProgressCard(),
          const SizedBox(height: 10),
          ActionTile(
            icon: Icons.handshake_outlined,
            title: 'COMPANION',
            subtitle: 'Messages, milestones, letters, slip plan',
            color: toxic,
            onTap: () => CompanionHubScreen.open(context),
          ),
          const SizedBox(height: 10),
          const ReflectionDashboardTile(),
          const SizedBox(height: 22),
          SectionHeader(
            title: 'TODAY\'S CHECK-IN',
            action: 'OPEN',
            onTap: () => showCheckInDialog(context, ref),
          ),
          const SizedBox(height: 10),
          GlassCard(
            accent:
                recovery.lastPledge != null &&
                    DateUtils.isSameDay(recovery.lastPledge, DateTime.now())
                ? toxic
                : magenta,
            child: Row(
              children: [
                Icon(
                  recovery.lastPledge != null &&
                          DateUtils.isSameDay(
                            recovery.lastPledge,
                            DateTime.now(),
                          )
                      ? Icons.verified
                      : Icons.pending_actions,
                  color:
                      recovery.lastPledge != null &&
                          DateUtils.isSameDay(
                            recovery.lastPledge,
                            DateTime.now(),
                          )
                      ? toxic
                      : magenta,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    recovery.lastPledge != null &&
                            DateUtils.isSameDay(
                              recovery.lastPledge,
                              DateTime.now(),
                            )
                        ? 'Pledge locked for today. You made the decision before the urge.'
                        : 'Morning pledge is still open. Make the decision while it is yours.',
                    style: const TextStyle(fontSize: 12.5, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RiskSuggestionCard extends StatelessWidget {
  const _RiskSuggestionCard({required this.events});

  final List<dynamic> events;

  @override
  Widget build(BuildContext context) {
    // We cast to List<RecoveryEvent> because the import is available.
    // wait, RecoveryEvent is from domain
    final highRisk = computeHighRiskHours(
      events as dynamic,
    ); // Type hack to avoid another import if needed, but we imported event_derived_state.dart

    if (highRisk.isEmpty) {
      return const GlassCard(
        accent: magenta,
        child: Text(
          'Log more cravings to unlock personalized risk window suggestions.',
          style: TextStyle(color: muted, fontSize: 12, height: 1.4),
        ),
      );
    }

    final topHours = highRisk
        .take(2)
        .map((h) => '${h.toString().padLeft(2, '0')}:00')
        .join(' & ');
    return GlassCard(
      accent: magenta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.psychology, color: magenta, size: 18),
              const SizedBox(width: 8),
              Text(
                'HIGH RISK DETECTED',
                style: microStyle.copyWith(color: magenta),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Based on your logs, you are most vulnerable around $topHours. Consider updating your risk window in Settings.',
            style: const TextStyle(fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }
}
