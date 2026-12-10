import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/save_action.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../recovery/application/recovery_provider.dart';
import '../domain/body_baseline.dart';
import '../domain/reality_check_state.dart';
import '../domain/receipts.dart';

/// BODY: THEN vs NOW card for the Reality check screen. Shows his body
/// receipts when a baseline and a weight are set, otherwise how to set one.
class BodyThenNowCard extends ConsumerWidget {
  const BodyThenNowCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recovery = ref.watch(recoveryProvider);
    final rc = recovery.realityCheck;
    final List<Receipt> body = recovery.bodyReceipts;
    final base = rc.body;
    final latest = rc.sortedWeights.isEmpty ? null : rc.sortedWeights.last;
    final String hint;
    if (base == null) {
      hint =
          'Set what you weighed when you were fit. Your log does the rest. Private, on this phone only.';
    } else if (latest == null) {
      hint = 'Fit weight saved. Log your weight now to see the difference.';
    } else if (!rc.receipts) {
      hint = 'Receipts are off. Turn them on to see then vs now.';
    } else if (body.isEmpty) {
      hint = 'You are within 1 kg of your fit weight. Keep it that way.';
    } else {
      hint = '';
    }
    return GlassCard(
      key: const ValueKey('reality-body-then-now'),
      accent: magenta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'THEN VS NOW',
                  style: eyebrowStyle.copyWith(color: magenta),
                ),
              ),
              TextButton(
                key: const ValueKey('reality-body-edit'),
                onPressed: () => BodyBaselineScreen.open(context),
                child: Text(base == null ? 'SET FIT WEIGHT' : 'EDIT'),
              ),
            ],
          ),
          if (hint.isNotEmpty)
            Text(hint, style: const TextStyle(fontSize: 12, color: muted)),
          for (final r in body)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                r.text,
                key: ValueKey('reality-body-${r.id}'),
                style: const TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Private "fit" baseline: plain number fields, nothing leaves the phone.
class BodyBaselineScreen extends ConsumerStatefulWidget {
  const BodyBaselineScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const BodyBaselineScreen()));

  @override
  ConsumerState<BodyBaselineScreen> createState() => _BodyBaselineState();
}

class _BodyBaselineState extends ConsumerState<BodyBaselineScreen> {
  final _fitKg = TextEditingController();
  final _year = TextEditingController();
  final _month = TextEditingController();
  final _nowKg = TextEditingController();
  final _height = TextEditingController();
  final _fitWaist = TextEditingController();
  final _waistNow = TextEditingController();
  String? _error;

  String _fmt(num? v) => v == null
      ? ''
      : (v == v.roundToDouble() ? v.round().toString() : v.toString());

  @override
  void initState() {
    super.initState();
    final b = ref.read(recoveryProvider).realityCheck.body;
    if (b != null) {
      _fitKg.text = _fmt(b.fitKg);
      _year.text = _fmt(b.fitYear);
      _month.text = _fmt(b.fitMonth);
      _height.text = _fmt(b.heightCm);
      _fitWaist.text = _fmt(b.fitWaistCm);
      _waistNow.text = _fmt(b.waistNowCm);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _fitKg,
      _year,
      _month,
      _nowKg,
      _height,
      _fitWaist,
      _waistNow,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _d(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));
  int? _i(TextEditingController c) => int.tryParse(c.text.trim());
  bool _empty(TextEditingController c) => c.text.trim().isEmpty;

  Future<void> _save() async {
    final recovery = ref.read(recoveryProvider);
    final now = DateTime.now();
    final fit = _d(_fitKg);
    String? err;
    if (fit == null || !WeightEntry.isValidKg(fit)) {
      err = 'Fit weight: 25–300 kg.';
    } else if (!_empty(_year) && !BodyBaseline.validYear(_i(_year), now)) {
      err = 'Year: ${BodyBaseline.minYear}–${now.year}.';
    } else if (!_empty(_month) &&
        (_empty(_year) || !BodyBaseline.validMonth(_i(_month)))) {
      err = 'Month: 1–12, with a year.';
    } else if (!_empty(_nowKg) &&
        (_d(_nowKg) == null || !WeightEntry.isValidKg(_d(_nowKg)!))) {
      err = 'Weight now: 25–300 kg.';
    } else if (!_empty(_height) && !BodyBaseline.validHeight(_d(_height))) {
      err = 'Height: 120–230 cm.';
    } else if ((!_empty(_fitWaist) &&
            !BodyBaseline.validWaist(_d(_fitWaist))) ||
        (!_empty(_waistNow) && !BodyBaseline.validWaist(_d(_waistNow)))) {
      err = 'Waist: 40–200 cm.';
    }
    final baseline = err != null
        ? null
        : BodyBaseline(
            fitKg: fit!,
            fitYear: _empty(_year) ? null : _i(_year),
            fitMonth: _empty(_month) ? null : _i(_month),
            heightCm: _empty(_height) ? null : _d(_height),
            fitWaistCm: _empty(_fitWaist) ? null : _d(_fitWaist),
            waistNowCm: _empty(_waistNow) ? null : _d(_waistNow),
            updatedAt: now,
          );
    if (baseline != null && !baseline.isValid(now)) {
      err = 'The fit month can\'t be in the future.';
    }
    setState(() => _error = err);
    if (err != null || baseline == null) return;
    final nowKg = _empty(_nowKg) ? null : _d(_nowKg);
    final ok = await saveAction(context, () async {
      await recovery.setBodyBaseline(baseline);
      if (nowKg != null) await recovery.addWeight(nowKg);
    });
    if (ok && mounted) await Navigator.of(context).maybePop();
  }

  Widget _field(
    String key,
    String label,
    TextEditingController c, {
    String? suffix,
    String? help,
    bool decimal = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      key: ValueKey('body-$key'),
      controller: c,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        helperText: help,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final recovery = ref.watch(recoveryProvider);
    final latest = recovery.realityCheck.sortedWeights.isEmpty
        ? null
        : recovery.realityCheck.sortedWeights.last;
    final hasBase = recovery.realityCheck.body != null;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('BODY: THEN VS NOW')),
      body: ListView(
        key: const ValueKey('body-baseline-screen'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text(
            'Private. Stays on this phone and in your own backups. Never shown after you log a use and never in a notification. Leave anything you don\'t know empty: the app never guesses.',
            style: TextStyle(color: muted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 14),
          GlassCard(
            accent: magenta,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'WHEN YOU WERE FIT',
                  style: eyebrowStyle.copyWith(color: magenta),
                ),
                const SizedBox(height: 10),
                _field('fit-kg', 'Weight then', _fitKg, suffix: 'kg'),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        'fit-year',
                        'Year',
                        _year,
                        help: 'Optional',
                        decimal: false,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _field(
                        'fit-month',
                        'Month (1–12)',
                        _month,
                        help: 'Optional',
                        decimal: false,
                      ),
                    ),
                  ],
                ),
                _field(
                  'fit-waist',
                  'Waist then',
                  _fitWaist,
                  suffix: 'cm',
                  help: 'Optional',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            accent: red,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NOW', style: eyebrowStyle.copyWith(color: red)),
                const SizedBox(height: 10),
                _field(
                  'now-kg',
                  'Weight now',
                  _nowKg,
                  suffix: 'kg',
                  help: latest == null
                      ? 'Adds an entry to your weight log'
                      : 'Last logged ${_fmt(latest.kg)} kg. Fill in to log a new one',
                ),
                _field(
                  'waist-now',
                  'Waist now',
                  _waistNow,
                  suffix: 'cm',
                  help: 'Optional',
                ),
                _field(
                  'height',
                  'Height',
                  _height,
                  suffix: 'cm',
                  help: 'Optional, for BMI',
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _error!,
                key: const ValueKey('body-error'),
                style: const TextStyle(color: red, fontSize: 12),
              ),
            ),
          const SizedBox(height: 14),
          FilledButton(
            key: const ValueKey('body-save'),
            onPressed: _save,
            child: const Text('SAVE'),
          ),
          if (hasBase)
            TextButton(
              key: const ValueKey('body-clear'),
              onPressed: () async {
                final ok = await saveAction(
                  context,
                  () => ref.read(recoveryProvider).setBodyBaseline(null),
                );
                if (ok && context.mounted) {
                  await Navigator.of(context).maybePop();
                }
              },
              child: const Text('CLEAR FIT BASELINE'),
            ),
        ],
      ),
    );
  }
}
