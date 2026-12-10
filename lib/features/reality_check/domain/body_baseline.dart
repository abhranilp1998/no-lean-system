/// =====================================================================
/// BODY: THEN vs NOW.
///
/// An optional, private, on-device baseline: what he weighed when he was
/// fit, and (optionally) when that was, his height and waist. "Now" is the
/// latest entry in the weight log. Nothing here is guessed: a receipt is
/// emitted only when every number it uses was typed in by him.
///
/// Body receipts never appear right after a logged use and are never sent
/// as notifications (no weights on a lock screen). In the app only: the
/// Home deck, YOUR RECEIPTS and the BODY section of Reality check.
/// =====================================================================
library;

import 'package:intl/intl.dart';

import 'reality_check_state.dart';
import 'receipts.dart';

class BodyBaseline {
  const BodyBaseline({
    required this.fitKg,
    required this.updatedAt,
    this.fitYear,
    this.fitMonth,
    this.heightCm,
    this.fitWaistCm,
    this.waistNowCm,
  });

  static const minHeightCm = 120.0;
  static const maxHeightCm = 230.0;
  static const minWaistCm = 40.0;
  static const maxWaistCm = 200.0;
  static const minYear = 1990;

  /// Weight when he was fit (kg).
  final double fitKg;

  /// When he was that weight. Only used when both are set (no guessed
  /// months).
  final int? fitYear;
  final int? fitMonth;

  final double? heightCm;
  final double? fitWaistCm;
  final double? waistNowCm;

  /// Last edit. Imports keep the newer baseline.
  final DateTime updatedAt;

  /// First day of the month he was fit, only when year and month are set.
  DateTime? get fitDate => fitYear != null && fitMonth != null
      ? DateTime(fitYear!, fitMonth!)
      : null;

  static bool validHeight(double? v) =>
      v == null || (v.isFinite && v >= minHeightCm && v <= maxHeightCm);
  static bool validWaist(double? v) =>
      v == null || (v.isFinite && v >= minWaistCm && v <= maxWaistCm);
  static bool validYear(int? y, DateTime now) =>
      y == null || (y >= minYear && y <= now.year);
  static bool validMonth(int? m) => m == null || (m >= 1 && m <= 12);

  /// Whether every field is in range (and the fit month is not in the
  /// future).
  bool isValid(DateTime now) {
    if (!WeightEntry.isValidKg(fitKg)) return false;
    if (!validHeight(heightCm) ||
        !validWaist(fitWaistCm) ||
        !validWaist(waistNowCm)) {
      return false;
    }
    if (!validYear(fitYear, now) || !validMonth(fitMonth)) return false;
    final d = fitDate;
    if (d != null && d.isAfter(now)) return false;
    return true;
  }

  Map<String, Object?> toJson() => {
    'fitKg': fitKg,
    'fitYear': fitYear,
    'fitMonth': fitMonth,
    'heightCm': heightCm,
    'fitWaistCm': fitWaistCm,
    'waistNowCm': waistNowCm,
    'updatedAt': updatedAt.toIso8601String(),
  };

  /// Tolerant: unknown keys are ignored, a bad optional field is dropped,
  /// a missing or bad fit weight means no baseline. Never throws.
  static BodyBaseline? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kg = raw['fitKg'];
    if (kg is! num || !WeightEntry.isValidKg(kg.toDouble())) return null;
    double? num_(Object? v, bool Function(double?) ok) {
      if (v is! num) return null;
      final d = v.toDouble();
      return ok(d) ? d : null;
    }

    final y = raw['fitYear'];
    final m = raw['fitMonth'];
    final year = y is int && y >= minYear && y <= 3000 ? y : null;
    final month = m is int && validMonth(m) ? m : null;
    return BodyBaseline(
      fitKg: kg.toDouble(),
      fitYear: year,
      fitMonth: year == null ? null : month,
      heightCm: num_(raw['heightCm'], validHeight),
      fitWaistCm: num_(raw['fitWaistCm'], validWaist),
      waistNowCm: num_(raw['waistNowCm'], validWaist),
      updatedAt:
          DateTime.tryParse(raw['updatedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Body receipt ids (stable: the no-repeat deck stores them).
abstract final class BodyReceiptIds {
  static const thenNow = 'body_then_now';
  static const percent = 'body_percent';
  static const perMonth = 'body_per_month';
  static const kcal = 'body_kcal';
  static const waist = 'body_waist';
  static const bmi = 'body_bmi';
  static const all = [thenNow, percent, perMonth, kcal, waist, bmi];
}

/// Minimum change before a body receipt speaks.
abstract final class BodyThresholds {
  /// Below this the scale is noise, not a receipt.
  static const gainKgMin = 1.0;

  /// A per-month rate needs at least this many whole months.
  static const monthsMin = 1;

  static const waistGainCmMin = 2.0;

  /// IDF waist cut-off for central obesity, South Asian men.
  static const waistSouthAsianMenCm = 90.0;

  /// WHO 2004 public-health action points for Asian populations.
  static const bmiAsianIncreased = 23.0;
  static const bmiAsianHigh = 27.5;

  /// Rule-of-thumb kcal per kg of body weight (Hall 2008).
  static const kcalPerKg = 7700;
}

String _kg(double v) =>
    '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1)} kg';

String _num1(double v) => v.toStringAsFixed(1);

int _wholeMonths(DateTime from, DateTime to) {
  var m = (to.year - from.year) * 12 + (to.month - from.month);
  if (to.day < from.day) m -= 1;
  return m < 0 ? 0 : m;
}

String _months(int n) => n == 1 ? '1 month' : '$n months';

/// His body receipts, strongest first. Empty when there is no baseline, no
/// weight logged, or his weight is not at least [BodyThresholds.gainKgMin]
/// above the fit weight (waist and BMI receipts have their own checks).
///
/// [firstLeanUse] is his first logged lean use, used for the per-month
/// rate only when the baseline has no fit month.
List<Receipt> computeBodyReceipts({
  required BodyBaseline? baseline,
  required List<WeightEntry> weights,
  required DateTime now,
  DateTime? firstLeanUse,
}) {
  final b = baseline;
  if (b == null || !b.isValid(now)) return const [];
  final logged = [...weights.where((w) => !w.at.isAfter(now))]
    ..sort((a, c) => a.at.compareTo(c.at));
  final latest = logged.isEmpty ? null : logged.last;
  final out = <Receipt>[];
  Receipt make(String id, String text) =>
      Receipt(id: id, kind: ReceiptKind.body, text: text);

  final fitDate = b.fitDate;
  final whenFit = fitDate == null
      ? 'When you were fit'
      : 'In ${DateFormat('MMM yyyy').format(fitDate)}';

  if (latest != null) {
    final gain = latest.kg - b.fitKg;
    if (gain >= BodyThresholds.gainKgMin) {
      final gainText = _kg(gain);
      out.add(
        make(
          BodyReceiptIds.thenNow,
          '$whenFit you weighed ${_kg(b.fitKg)}. On '
          '${DateFormat('d MMM').format(latest.at.toLocal())} you logged '
          '${_kg(latest.kg)}. You are $gainText heavier than the fit version '
          'of you.',
        ),
      );
      final pct = (gain / b.fitKg * 100).round();
      if (pct >= 1) {
        out.add(
          make(
            BodyReceiptIds.percent,
            'That is $pct% more body than when you were fit.',
          ),
        );
      }
      // Per-month rate: from the fit month when he gave one, otherwise
      // from his first logged use (stated as such, never as a cause).
      final from = fitDate ?? firstLeanUse?.toLocal();
      if (from != null) {
        final months = _wholeMonths(from, latest.at.toLocal());
        if (months >= BodyThresholds.monthsMin) {
          final rate = gain / months;
          final since = fitDate != null
              ? 'Since ${DateFormat('MMM yyyy').format(fitDate)}'
              : 'Your first logged use was '
                    '${DateFormat('d MMM yyyy').format(from)}. Since then';
          out.add(
            make(
              BodyReceiptIds.perMonth,
              '$since: ${_months(months)}, $gainText up on your fit weight. '
              'That is ${_num1(rate)} kg a month.',
            ),
          );
        }
      }
      final kcal = (gain * BodyThresholds.kcalPerKg).round();
      out.add(
        make(
          BodyReceiptIds.kcal,
          '$gainText is roughly ${NumberFormat.decimalPattern('en_IN').format(kcal)} '
          'kcal eaten and never burned, by the 7,700 kcal per kg rule of thumb.',
        ),
      );
    }
  }

  final fitWaist = b.fitWaistCm;
  final waistNow = b.waistNowCm;
  if (waistNow != null) {
    final over = waistNow >= BodyThresholds.waistSouthAsianMenCm;
    final grew =
        fitWaist != null &&
        waistNow - fitWaist >= BodyThresholds.waistGainCmMin;
    if (grew || over) {
      final first = grew
          ? 'Your waist went from ${fitWaist.round()} cm to ${waistNow.round()} cm.'
          : 'Your waist is ${waistNow.round()} cm.';
      final line = over
          ? ' That is past the 90 cm line the IDF uses for central obesity in South Asian men.'
          : '';
      out.add(make(BodyReceiptIds.waist, '$first$line'));
    }
  }

  final h = b.heightCm;
  if (h != null && latest != null) {
    final m = h / 100;
    final bmiNow = latest.kg / (m * m);
    final bmiFit = b.fitKg / (m * m);
    if (bmiNow >= BodyThresholds.bmiAsianIncreased && bmiNow > bmiFit) {
      final band = bmiNow >= BodyThresholds.bmiAsianHigh
          ? 'past 27.5, the WHO action point for high risk in Asian people'
          : 'past 23, the WHO action point for increased risk in Asian people';
      out.add(
        make(
          BodyReceiptIds.bmi,
          'Your BMI is ${_num1(bmiNow)}, $band. When you were fit it was '
          '${_num1(bmiFit)}.',
        ),
      );
    }
  }
  return out;
}
