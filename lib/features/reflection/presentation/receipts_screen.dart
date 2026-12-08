import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../recovery/application/recovery_controller.dart';
import '../../recovery/application/recovery_provider.dart';
import '../../recovery/domain/relapse_log_entry.dart';
import '../../recovery/presentation/relapse_auth_dialog.dart';
import '../application/reflection_facts.dart';
import '../domain/receipts.dart';
import '../domain/reflection_models.dart';
import '../domain/suspicion.dart';
import '../domain/own_words.dart';
import 'reflection_common.dart';

Color verdictColor(Verdict v) => switch (v) {
  Verdict.notImproving => red,
  Verdict.flat => magenta,
  Verdict.improving => toxic,
  Verdict.thinData => muted,
};

/// The mirror: his real numbers, thrown back at him.
class ReceiptsScreen extends ConsumerWidget {
  const ReceiptsScreen({this.nowOverride, this.share, super.key});
  final DateTime? nowOverride;

  /// Test hook for the share sheet.
  final Future<void> Function(String text)? share;

  static Future<void> open(BuildContext context, {DateTime? now}) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ReceiptsScreen(nowOverride: now)),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(recoveryProvider);
    final now = nowOverride ?? DateTime.now();
    final receipts = receiptsFor(r, now);
    final s = receipts.suspicion;
    final color = verdictColor(receipts.verdict);
    return RfPage(
      title: 'RECEIPTS',
      actions: [
        IconButton(
          tooltip: 'Share my week',
          icon: const Icon(Icons.ios_share),
          onPressed: () => shareWeek(context, r, now, share: share),
        ),
      ],
      children: [
        Text(
          receipts.headline,
          key: const ValueKey('receipts-headline'),
          style: displayFont(fontSize: 26, color: color),
        ),
        const SizedBox(height: 8),
        for (final l in receipts.verdictLines)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              l,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ),
        const SizedBox(height: 10),
        if (s.signals.isNotEmpty || s.thinReason != null)
          RfCard(
            title: 'SILENCE ISN\'T CLEAN TIME · ${s.level.name.toUpperCase()}',
            accent: s.level == SuspicionLevel.high ? red : magenta,
            lines: [
              ?s.thinReason,
              for (final sig in s.signals) ...[
                sig.line,
                for (final x in sig.receipts) '  · $x',
              ],
            ],
            footer: s.suspectEvenings.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: RfButton(
                      'BE HONEST: LOG WHAT YOU SKIPPED',
                      color: magenta,
                      icon: Icons.edit_note,
                      onPressed: () =>
                          showHonestBacklogSheet(context, s.suspectEvenings),
                    ),
                  ),
          ),
        for (final sec in receipts.sections)
          RfCard(
            title: sec.title,
            lines: sec.lines,
            accent: sec.credit ? toxic : cyan,
          ),
        const SizedBox(height: 6),
        const Text(
          'Every number above comes from what you logged in this app. Nothing is guessed except where it says "estimate".',
          style: TextStyle(color: muted, fontSize: 12),
        ),
      ],
    );
  }
}

/// User-initiated share of the weekly summary. Shows exactly what will be
/// shared first; nothing is ever sent automatically.
Future<void> shareWeek(
  BuildContext context,
  RecoveryController r,
  DateTime now, {
  Future<void> Function(String)? share,
}) async {
  final text = buildShareSummary(
    receipts: receiptsFor(r, now),
    content: r.reflectionContent,
    now: now,
  );
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: panel,
      title: const Text('Share this week?'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Text(text, style: const TextStyle(fontSize: 12)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('CANCEL'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('SHARE'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  if (share != null) {
    await share(text);
  } else {
    await SharePlus.instance.share(
      ShareParams(text: text, subject: 'My NO LEAN week'),
    );
  }
}

enum _Honest { skip, lean, benzo, mixed, clean }

/// "Be honest": back-log use on the evenings he went silent. Saving a use
/// is a real relapse log (the same protected flow, one authentication);
/// "clean" is stored as an unverified claim and never touches the timer.
Future<void> showHonestBacklogSheet(
  BuildContext context,
  List<DateTime> evenings,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: ink,
  builder: (_) => HonestBacklogSheet(evenings: evenings),
);

class HonestBacklogSheet extends ConsumerStatefulWidget {
  const HonestBacklogSheet({
    required this.evenings,
    this.nowOverride,
    super.key,
  });
  final List<DateTime> evenings;
  final DateTime? nowOverride;

  @override
  ConsumerState<HonestBacklogSheet> createState() => _HonestState();
}

class _HonestState extends ConsumerState<HonestBacklogSheet> {
  late final Map<DateTime, _Honest> _choice = {
    for (final d in widget.evenings) d: _Honest.skip,
  };
  String? _error;
  bool _saving = false;

  DateTime get _now => widget.nowOverride ?? DateTime.now();

  Future<void> _save() async {
    final r = ref.read(recoveryProvider);
    final entries = <RelapseLogEntry>[];
    final claims = <EveningClaim>[];
    for (final e in _choice.entries) {
      final b = eveningBounds(e.key, r.riskWindow);
      var at = b.start.add(
        Duration(minutes: r.riskWindow.durationMinutes ~/ 2),
      );
      if (at.isAfter(_now)) at = _now.subtract(const Duration(minutes: 1));
      final note =
          'Back-logged honestly from Receipts: silent evening of ${DateFormat('d MMM').format(e.key)}.';
      switch (e.value) {
        case _Honest.skip:
          break;
        case _Honest.clean:
          claims.add(EveningClaim(day: eveningKey(e.key), claimedAt: _now));
        case _Honest.lean:
          entries.add(
            RelapseLogEntry(
              occurredAt: at,
              type: RelapseType.fullLean,
              note: note,
              attemptedSos: false,
            ),
          );
        case _Honest.benzo:
          entries.add(
            RelapseLogEntry(
              occurredAt: at,
              type: RelapseType.benzo,
              note: note,
              attemptedSos: false,
            ),
          );
        case _Honest.mixed:
          entries.add(
            RelapseLogEntry(
              occurredAt: at,
              type: RelapseType.fullLean,
              note: note,
              attemptedSos: false,
            ),
          );
          entries.add(
            RelapseLogEntry(
              occurredAt: at.add(const Duration(minutes: 1)),
              type: RelapseType.benzo,
              note: note,
              attemptedSos: false,
            ),
          );
      }
    }
    if (entries.isEmpty && claims.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    try {
      if (entries.isNotEmpty) {
        var result = await r.recordRelapse(
          entries: entries,
          source: 'honestBacklog',
        );
        if (result == ProtectedActionResult.authenticationRequired && mounted) {
          final pin = await showRelapsePinDialog(
            context,
            actionLabel: 'SAVE HONEST LOG',
          );
          if (pin == null) return;
          result = await r.recordRelapse(
            entries: entries,
            source: 'honestBacklog',
            pin: pin,
            tryBiometrics: false,
          );
        }
        if (result != ProtectedActionResult.completed) {
          setState(() => _error = result.failureMessage);
          return;
        }
      }
      if (claims.isNotEmpty) {
        await r.updateReflection(
          content: (c) => c.copyWith(claims: [...c.claims, ...claims]),
        );
      }
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              entries.isEmpty
                  ? 'Noted as your word, not as proof.'
                  : 'Logged. That took more guts than using did.',
            ),
          ),
        );
      }
    } catch (e) {
      setState(() => _error = 'Could not save. Nothing was changed.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final window = ref.watch(recoveryProvider).riskWindow;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('BE HONEST', style: displayFont(fontSize: 22, color: magenta)),
            const SizedBox(height: 6),
            Text(
              'These evenings (${window.label}) went silent. Say what happened. A use resets the timer only if it was lean; benzo-only never does. "Clean" is kept as your word.',
              style: const TextStyle(color: muted, height: 1.4),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final d in widget.evenings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('EEE d MMM').format(d),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final o in _Honest.values)
                                ChoiceChip(
                                  label: Text(switch (o) {
                                    _Honest.skip => 'Not now',
                                    _Honest.lean => 'Used lean',
                                    _Honest.benzo => 'Benzo only',
                                    _Honest.mixed => 'Mixed',
                                    _Honest.clean => 'Clean (my word)',
                                  }),
                                  selected: _choice[d] == o,
                                  onSelected: (_) =>
                                      setState(() => _choice[d] = o),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: red)),
              ),
            RfButton(
              _saving ? 'SAVING…' : 'SAVE',
              color: magenta,
              icon: Icons.check,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
