import '../../recovery/application/recovery_controller.dart';
import '../domain/promise_ledger.dart';
import '../domain/receipts.dart';

/// Receipts from everything the controller already holds.
Receipts receiptsFor(RecoveryController r, DateTime now) => computeReceipts(
  ReceiptInputs(
    events: r.events,
    window: r.riskWindow,
    now: now,
    lastDose: r.lastDose,
    longestStreakDays: r.longestStreak,
    dailySpend: r.dailySpend,
    moneyKept: r.moneySaved,
    companion: r.companion,
    letters: r.futureLetters,
    content: r.reflectionContent.copyWith(
      promises: applySlipEvidence(r.reflectionContent.promises, r.events, now),
    ),
    settings: r.reflectionSettings,
  ),
);
