import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/app_notice.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/glow_button.dart';
import '../../../core/widgets/status_pill.dart';
import '../../recovery/application/recovery_controller.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/domain/dose_units.dart';
import '../../recovery/presentation/relapse_auth_dialog.dart';
import '../domain/taper_guide.dart';
import '../domain/taper_plan.dart';
import 'taper_guide_screen.dart';
import 'taper_widgets.dart';

/// Self taper: setup when no plan is running, otherwise today's plan.
class TaperScreen extends ConsumerWidget {
  const TaperScreen({super.key, this.nowOverride});

  /// For tests and screenshots.
  final DateTime? nowOverride;

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const TaperScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recovery = ref.watch(recoveryProvider);
    final now = nowOverride ?? DateTime.now();
    final plan = recovery.taper.active;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Self taper'),
        actions: [
          IconButton(
            key: const ValueKey('taper-open-guide'),
            tooltip: 'Safety and what to expect',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => TaperGuideScreen.open(context),
          ),
        ],
      ),
      body: plan == null
          ? TaperSetupView(now: now)
          : TaperPlanView(plan: plan, now: now),
    );
  }
}

class TaperSetupView extends ConsumerStatefulWidget {
  const TaperSetupView({required this.now, super.key});
  final DateTime now;

  @override
  ConsumerState<TaperSetupView> createState() => _SetupState();
}

class _SetupState extends ConsumerState<TaperSetupView> {
  late final TextEditingController _dose;
  TaperPace _pace = TaperPace.gentle;
  ({double ml, int days})? _suggested;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final recovery = ref.read(recoveryProvider);
    _suggested = suggestedTaperStart(recovery.events, widget.now);
    _dose = TextEditingController(
      text: _suggested == null ? '' : formatAmount(_suggested!.ml),
    );
  }

  @override
  void dispose() {
    _dose.dispose();
    super.dispose();
  }

  double? get _ml {
    final v = parseAmount(_dose.text);
    if (v == null || v < minTaperStartMl || v > maxTaperStartMl) return null;
    return v;
  }

  Future<void> _start() async {
    final ml = _ml;
    if (ml == null || _busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(recoveryProvider).startTaper(startMl: ml, pace: _pace);
    } catch (e) {
      if (mounted) {
        AppNotice.show(
          context,
          e is ArgumentError ? '${e.message}' : 'Could not save. Try again.',
          type: AppNoticeType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ml = _ml;
    final steps = ml == null ? const <TaperStep>[] : buildTaperSteps(ml, _pace);
    final totalDays = steps.fold<int>(0, (a, s) => a + s.days);
    return ListView(
      key: const ValueKey('taper-setup'),
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
      children: [
        taperEyebrow('CUT DOWN, STEP BY STEP', cyan),
        const SizedBox(height: 6),
        Text(
          'Small cuts. Your pace. No cold turkey.',
          style: displayFont(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Lean only. Each step lowers your daily amount a little, then you '
          'stay there until your body settles. You can hold any time.',
          style: TextStyle(color: muted, fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 16),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              taperEyebrow('HOW MUCH A DAY NOW', cyan),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('taper-start-ml'),
                controller: _dose,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: const InputDecoration(
                  suffixText: 'ml a day',
                  hintText: 'e.g. 100',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 6),
              Text(
                _suggested == null
                    ? 'Nothing logged with an amount lately. Enter your honest '
                          'daily amount in ml (a bottle is ${formatMl(ref.read(recoveryProvider).bottleMl)}).'
                    : 'From your logs: average of ${_suggested!.days} '
                          'day${_suggested!.days == 1 ? '' : 's'} you used in the last weeks. '
                          'Change it if the real number is different.',
                style: const TextStyle(color: muted, fontSize: 12, height: 1.4),
              ),
              if (_dose.text.isNotEmpty && ml == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Enter an amount between 5 ml and 2,000 ml.',
                    style: TextStyle(color: red, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        taperEyebrow('PICK A PACE', magenta),
        const SizedBox(height: 8),
        for (final pace in TaperPace.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _PaceOption(
              pace: pace,
              selected: _pace == pace,
              onTap: () => setState(() => _pace = pace),
            ),
          ),
        if (steps.isNotEmpty) ...[
          const SizedBox(height: 4),
          GlassCard(
            key: const ValueKey('taper-preview'),
            accent: toxic,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                taperEyebrow('YOUR PLAN', toxic),
                const SizedBox(height: 8),
                Text(
                  '${steps.length} steps · about ${_weeks(totalDays)}',
                  style: displayFont(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  [
                    for (final s in steps.take(4)) formatMl(s.targetMl),
                    if (steps.length > 4) '…',
                    '0',
                  ].join('  →  '),
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Holds add time. The plan never speeds up and never '
                  'moves down without you.',
                  style: TextStyle(color: muted, fontSize: 12, height: 1.4),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        GlowButton(
          key: const ValueKey('taper-start'),
          label: _busy ? 'SAVING…' : 'START MY TAPER',
          color: toxic,
          icon: Icons.trending_down,
          onTap: ml == null ? () {} : _start,
        ),
        const SizedBox(height: 18),
        const TaperSafetyCard(compact: true),
        const SizedBox(height: 12),
        const TaperBenzoNote(),
        const SizedBox(height: 12),
        const Text(
          taperDisclaimer,
          style: TextStyle(color: muted, fontSize: 11.5, height: 1.4),
        ),
      ],
    );
  }
}

String _weeks(int days) {
  if (days < 14) return '$days days';
  final weeks = (days / 7).round();
  if (weeks < 9) return '$weeks weeks';
  return '${(days / 30.4).round()} months';
}

class _PaceOption extends StatelessWidget {
  const _PaceOption({
    required this.pace,
    required this.selected,
    required this.onTap,
  });

  final TaperPace pace;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? magenta : muted;
    return InkWell(
      key: ValueKey('taper-pace-${pace.name}'),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: GlassCard(
        accent: color,
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: color,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        pace.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : null,
                        ),
                      ),
                      if (pace == TaperPace.gentle) ...[
                        const SizedBox(width: 8),
                        const StatusPill(label: 'DEFAULT', color: toxic),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    pace.summary,
                    style: const TextStyle(
                      color: muted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TaperPlanView extends ConsumerWidget {
  const TaperPlanView({required this.plan, required this.now, super.key});

  final TaperPlan plan;
  final DateTime now;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String done,
  ) async {
    try {
      await action();
      if (context.mounted) AppNotice.show(context, done);
    } catch (e) {
      if (context.mounted) {
        AppNotice.show(
          context,
          e is ArgumentError
              ? '${e.message}'
              : 'Could not save. Your plan is unchanged.',
          type: AppNoticeType.error,
        );
      }
    }
  }

  Future<void> _stepDown(BuildContext context, WidgetRef ref) async {
    if (plan.suggestHold) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Your body is still loud'),
          content: const Text(
            'Your last check-ins show strong symptoms. Holding a week usually '
            'makes the next cut easier. Cut anyway?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('HOLD INSTEAD'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('CUT ANYWAY'),
            ),
          ],
        ),
      );
      if (!context.mounted || go == null) return;
      if (!go) {
        return _run(
          context,
          ref.read(recoveryProvider).holdTaper,
          'HOLDING // 7 MORE DAYS ON THIS STEP.',
        );
      }
    }
    if (!context.mounted) return;
    await _run(
      context,
      ref.read(recoveryProvider).taperStepDown,
      plan.isLastStep
          ? 'DONE // YOU FINISHED THE TAPER.'
          : 'NEXT STEP STARTED.',
    );
  }

  Future<void> _replan(BuildContext context, WidgetRef ref) async {
    final c = TextEditingController(
      text: formatAmount(roundToMeasure(plan.recentRealMl ?? plan.targetMl)),
    );
    final ml = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Re-plan from where you really are'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'No shame. The plan restarts from what you really take now. '
              'It can\'t start above your first amount '
              'and it won\'t go up on its own.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('taper-replan-ml'),
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(suffixText: 'ml a day'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, parseAmount(c.text)),
            child: const Text('RE-PLAN'),
          ),
        ],
      ),
    );
    if (ml == null || !context.mounted) return;
    await _run(
      context,
      () => ref
          .read(recoveryProvider)
          .replanTaper(
            ml,
            reason: plan.suggestReplan ? 'overTarget' : 'manual',
          ),
      'NEW PLAN // STARTS AT ${formatMl(roundToMeasure(ml.clamp(0, plan.originalStartMl).toDouble())).toUpperCase()}.',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = plan.currentStep;
    final today = plan.checkInFor(now);
    final ready = plan.readyForNextStep(now);
    final leftOnStep = plan.daysLeftOnStep(now);
    return ListView(
      key: const ValueKey('taper-plan'),
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
      children: [
        GlassCard(
          accent: cyan,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  taperEyebrow('TODAY\'S TARGET', cyan),
                  StatusPill(
                    label: 'STEP ${plan.stepIndex + 1} OF ${plan.steps.length}',
                    color: magenta,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                formatMl(step.targetMl),
                key: const ValueKey('taper-target'),
                style: displayFont(
                  fontSize: 44,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                ),
              ),
              Text(
                step.everyOtherDay
                    ? 'Every other day. Nothing on the days between.'
                    : 'Spread through the day, measured.',
                style: const TextStyle(color: muted, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: plan.progress,
                  minHeight: 8,
                  color: toxic,
                  backgroundColor: panelRaised,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${(plan.progress * 100).round()}% of the way from '
                '${formatMl(plan.originalStartMl)} to zero',
                style: microStyle,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _Stat(
                    label: 'ON THIS STEP',
                    value: ready ? 'READY' : '$leftOnStep d left',
                    color: ready ? toxic : cyan,
                  ),
                  _Stat(
                    label: 'WHOLE PLAN',
                    value: '${plan.daysLeft(now)} d left',
                    color: purple,
                  ),
                  _Stat(label: 'HOLDS', value: '${plan.holds}', color: magenta),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (plan.suggestHold)
          _Banner(
            key: const ValueKey('taper-hold-suggestion'),
            color: magenta,
            icon: Icons.pause_circle_outline,
            title: 'HOLD THIS STEP',
            text: '$taperHoldWhy Tap HOLD for 7 more days here.',
          ),
        if (plan.suggestReplan)
          _Banner(
            key: const ValueKey('taper-replan-suggestion'),
            color: cyan,
            icon: Icons.restart_alt,
            title: 'OVER TARGET A FEW TIMES',
            text: taperOverTargetNote,
            action: 'RE-PLAN',
            onAction: () => _replan(context, ref),
          ),
        GlassCard(
          accent: today == null ? magenta : toxic,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              taperEyebrow('DAILY CHECK-IN', today == null ? magenta : toxic),
              const SizedBox(height: 8),
              Text(
                today == null
                    ? 'Not done today. Log what you really took, even if it '
                          'was more. Honest numbers keep the plan safe.'
                    : 'Took ${formatMl(today.takenMl)} (target '
                          '${formatMl(today.targetMl)}) · symptoms '
                          '${taperSymptomWords[today.symptoms].toLowerCase()} · '
                          'sleep ${taperSleepWords[today.sleep].toLowerCase()} · '
                          'mood ${taperMoodWords[today.mood].toLowerCase()}',
                style: const TextStyle(fontSize: 13, height: 1.4),
              ),
              if (today != null && today.overTarget) ...[
                const SizedBox(height: 6),
                const Text(
                  'Over target today. No reset, no shame. Tomorrow is the '
                  'same target. Never go back to your old amount.',
                  style: TextStyle(color: muted, fontSize: 12, height: 1.4),
                ),
              ],
              const SizedBox(height: 10),
              GlowButton(
                key: const ValueKey('taper-checkin'),
                label: today == null ? 'CHECK IN NOW' : 'EDIT TODAY',
                color: today == null ? magenta : toxic,
                icon: Icons.fact_check_outlined,
                onTap: () => showTaperCheckIn(context, ref, plan, now),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('taper-hold'),
                icon: const Icon(Icons.pause, size: 18),
                label: const Text('HOLD +7 DAYS'),
                onPressed: () => _run(
                  context,
                  ref.read(recoveryProvider).holdTaper,
                  'HOLDING // 7 MORE DAYS ON THIS STEP.',
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('taper-next'),
                icon: const Icon(Icons.trending_down, size: 18),
                label: Text(plan.isLastStep ? 'I\'M DONE' : 'NEXT STEP'),
                onPressed: ready ? () => _stepDown(context, ref) : null,
              ),
            ),
          ],
        ),
        if (!ready)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Next step opens in $leftOnStep day${leftOnStep == 1 ? '' : 's'}. '
              'The plan never moves down by itself.',
              style: microStyle,
            ),
          ),
        const SizedBox(height: 16),
        const TaperSafetyCard(compact: true),
        const SizedBox(height: 12),
        const TaperBenzoNote(),
        const SizedBox(height: 16),
        taperEyebrow('THE STEPS', muted),
        const SizedBox(height: 8),
        GlassCard(
          key: const ValueKey('taper-steps'),
          accent: purple,
          child: Column(
            children: [
              for (var i = 0; i < plan.steps.length; i++)
                _StepRow(
                  index: i,
                  step: plan.steps[i],
                  current: i == plan.stepIndex,
                  done: i < plan.stepIndex,
                  extraDays: i == plan.stepIndex ? plan.holdDays : 0,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        taperEyebrow('SETTINGS', muted),
        const SizedBox(height: 8),
        GlassCard(
          accent: muted,
          child: Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Pace'),
                subtitle: Text(plan.pace.summary),
                trailing: DropdownButton<TaperPace>(
                  key: const ValueKey('taper-pace-menu'),
                  value: plan.pace,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final p in TaperPace.values)
                      DropdownMenuItem(value: p, child: Text(p.label)),
                  ],
                  onChanged: (p) {
                    if (p == null) return;
                    _run(
                      context,
                      () => ref.read(recoveryProvider).changeTaperPace(p),
                      'PACE // ${p.label}. TARGETS UNCHANGED.',
                    );
                  },
                ),
              ),
              SwitchListTile(
                key: const ValueKey('taper-reminder'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Daily check-in reminder'),
                subtitle: Text(
                  '${_clock(plan.reminderMinutes)} · private wording '
                  'follows your notification setting',
                ),
                value: plan.reminderOn,
                onChanged: (v) => _run(
                  context,
                  () => ref.read(recoveryProvider).setTaperReminder(on: v),
                  v ? 'REMINDER ON.' : 'REMINDER OFF.',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reminder time'),
                trailing: Text(_clock(plan.reminderMinutes)),
                onTap: () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: plan.reminderMinutes ~/ 60,
                      minute: plan.reminderMinutes % 60,
                    ),
                  );
                  if (t == null || !context.mounted) return;
                  await _run(
                    context,
                    () => ref
                        .read(recoveryProvider)
                        .setTaperReminder(minutes: t.hour * 60 + t.minute),
                    'REMINDER // ${_clock(t.hour * 60 + t.minute)}.',
                  );
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Re-plan from my real amount'),
                trailing: const Icon(Icons.restart_alt),
                onTap: () => _replan(context, ref),
              ),
              ListTile(
                key: const ValueKey('taper-stop'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Stop this plan'),
                subtitle: const Text('History and check-ins are kept.'),
                trailing: const Icon(Icons.stop_circle_outlined),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Stop the taper?'),
                      content: const Text(
                        'Your check-ins stay in history. Don\'t go back to '
                        'your old amount: your body handles less now.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('KEEP GOING'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('STOP PLAN'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted) {
                    await _run(
                      context,
                      ref.read(recoveryProvider).stopTaper,
                      'PLAN STOPPED // CHECK-INS KEPT.',
                    );
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          taperDisclaimer,
          style: TextStyle(color: muted, fontSize: 11.5, height: 1.4),
        ),
      ],
    );
  }
}

String _clock(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: microStyle),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ],
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.color,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
    this.onAction,
    super.key,
  });
  final Color color;
  final IconData icon;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: GlassCard(
      accent: color,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                taperEyebrow(title, color),
                const SizedBox(height: 4),
                Text(text, style: const TextStyle(fontSize: 12.5, height: 1.4)),
                if (action != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: onAction,
                      child: Text(action!),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.step,
    required this.current,
    required this.done,
    required this.extraDays,
  });
  final int index;
  final TaperStep step;
  final bool current;
  final bool done;
  final int extraDays;

  @override
  Widget build(BuildContext context) {
    final color = current ? cyan : (done ? toxic : muted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            done
                ? Icons.check_circle
                : current
                ? Icons.arrow_right
                : Icons.circle_outlined,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 28,
            child: Text(
              '${index + 1}',
              style: microStyle.copyWith(color: color),
            ),
          ),
          Expanded(
            child: Text(
              step.targetLabel,
              style: TextStyle(
                color: current ? Colors.white : null,
                fontWeight: current ? FontWeight.w700 : FontWeight.w400,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            '${step.days + extraDays} d',
            style: microStyle.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// Daily check-in sheet. Logging the dose as use goes through the normal
/// protected relapse flow (PIN if one is set).
Future<void> showTaperCheckIn(
  BuildContext context,
  WidgetRef ref,
  TaperPlan plan,
  DateTime now,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: panel,
  builder: (_) => TaperCheckInSheet(plan: plan, now: now),
);

class TaperCheckInSheet extends ConsumerStatefulWidget {
  const TaperCheckInSheet({required this.plan, required this.now, super.key});
  final TaperPlan plan;
  final DateTime now;

  @override
  ConsumerState<TaperCheckInSheet> createState() => _CheckInState();
}

class _CheckInState extends ConsumerState<TaperCheckInSheet> {
  late final TextEditingController _taken;
  int? _symptoms;
  int? _sleep;
  int? _mood;
  bool _logAsUse = true;
  bool _busy = false;
  late double _alreadyLogged;

  @override
  void initState() {
    super.initState();
    final recovery = ref.read(recoveryProvider);
    _alreadyLogged = loggedLeanMlOn(recovery.events, widget.now);
    final existing = widget.plan.checkInFor(widget.now);
    _taken = TextEditingController(
      text: formatAmount(
        existing?.takenMl ??
            (_alreadyLogged > 0 ? _alreadyLogged : widget.plan.targetMl),
      ),
    );
    _symptoms = existing?.symptoms;
    _sleep = existing?.sleep;
    _mood = existing?.mood;
  }

  @override
  void dispose() {
    _taken.dispose();
    super.dispose();
  }

  double? get _ml {
    final t = _taken.text.trim();
    if (t == '0') return 0;
    return parseAmount(t);
  }

  Future<void> _save() async {
    final ml = _ml;
    if (ml == null || _symptoms == null || _sleep == null || _mood == null) {
      return;
    }
    setState(() => _busy = true);
    final recovery = ref.read(recoveryProvider);
    try {
      var result = await recovery.recordTaperCheckIn(
        takenMl: ml,
        symptoms: _symptoms!,
        sleep: _sleep!,
        mood: _mood!,
        logAsUse: _logAsUse,
      );
      if (result == ProtectedActionResult.authenticationRequired && mounted) {
        final pin = await showRelapsePinDialog(
          context,
          actionLabel: 'SAVE CHECK-IN',
        );
        if (pin == null) return;
        result = await recovery.recordTaperCheckIn(
          takenMl: ml,
          symptoms: _symptoms!,
          sleep: _sleep!,
          mood: _mood!,
          logAsUse: _logAsUse,
          pin: pin,
          tryBiometrics: false,
        );
      }
      if (!mounted) return;
      if (result != ProtectedActionResult.completed) {
        AppNotice.show(
          context,
          result.failureMessage,
          type: AppNoticeType.error,
        );
        return;
      }
      Navigator.of(context).pop();
      AppNotice.show(
        context,
        ml > widget.plan.targetMl + .5
            ? 'SAVED // OVER TARGET IS DATA, NOT A VERDICT.'
            : 'SAVED // ON PLAN. THAT\'S THE WORK.',
        type: AppNoticeType.success,
      );
    } catch (e) {
      if (mounted) {
        AppNotice.show(
          context,
          e is ArgumentError ? '${e.message}' : 'Could not save. Try again.',
          type: AppNoticeType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ml = _ml;
    final extra = ml == null ? 0 : ml - _alreadyLogged;
    final complete =
        ml != null && _symptoms != null && _sleep != null && _mood != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        18,
        18,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          key: const ValueKey('taper-checkin-sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            taperEyebrow('TODAY\'S CHECK-IN', magenta),
            const SizedBox(height: 4),
            Text(
              'Target ${widget.plan.currentStep.targetLabel}',
              style: displayFont(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('taper-taken-ml'),
              controller: _taken,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'How much did you really take today?',
                suffixText: 'ml',
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (ml != null && ml > widget.plan.targetMl + .5)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  taperOverTargetNote,
                  style: TextStyle(color: muted, fontSize: 12, height: 1.4),
                ),
              ),
            const SizedBox(height: 14),
            TaperScale(
              label: 'WITHDRAWAL (SWEATS, ACHES, STOMACH, RESTLESS)',
              words: taperSymptomWords,
              value: _symptoms,
              color: magenta,
              onChanged: (v) => setState(() => _symptoms = v),
            ),
            if ((_symptoms ?? 0) >= taperStrongSymptoms)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Strong today. Consider HOLD on the plan screen. Check the '
                  'warning signs: any of them means hospital or your SOS '
                  'contact, not more syrup.',
                  style: TextStyle(color: magenta, fontSize: 12, height: 1.4),
                ),
              ),
            const SizedBox(height: 12),
            TaperScale(
              label: 'SLEEP LAST NIGHT',
              words: taperSleepWords,
              value: _sleep,
              color: cyan,
              onChanged: (v) => setState(() => _sleep = v),
            ),
            const SizedBox(height: 12),
            TaperScale(
              label: 'MOOD',
              words: taperMoodWords,
              value: _mood,
              color: purple,
              onChanged: (v) => setState(() => _mood = v),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const ValueKey('taper-log-as-use'),
              contentPadding: EdgeInsets.zero,
              value: _logAsUse,
              onChanged: (v) => setState(() => _logAsUse = v),
              title: const Text('Add it to my history as use'),
              subtitle: Text(
                extra > .5
                    ? 'Logs ${formatMl(extra.toDouble())} of lean now. Taper days are '
                          'use days, so the clean timer restarts. Honest.'
                    : 'Already in your history today. Nothing new is logged.',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 8),
            GlowButton(
              key: const ValueKey('taper-checkin-save'),
              label: _busy ? 'SAVING…' : 'SAVE CHECK-IN',
              color: complete ? toxic : muted,
              icon: Icons.check,
              onTap: complete && !_busy ? _save : () {},
            ),
          ],
        ),
      ),
    );
  }
}
