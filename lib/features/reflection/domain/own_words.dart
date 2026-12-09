import 'package:intl/intl.dart';

import '../../recovery/domain/notification_policy.dart';
import 'reflection_models.dart';
import 'receipts.dart';
import 'life_models.dart';

/// His sharpest past line, for the risk-window alert, the nightly reminder
/// and the home widget. Overlays don't show on every phone, so the push comes
/// from his own words instead.
class OwnWords {
  const OwnWords({required this.text, required this.at});

  final String text;
  final DateTime at;

  /// `"…" — you, 3 Dec`
  String get quoted =>
      '"$text" — you, ${DateFormat('d MMM').format(at.toLocal())}';
}

const _priority = [
  'the_lie',
  'lose_tomorrow',
  'cost_week',
  'the_cost',
  'excuse_now',
  'lied_today',
];

String _clip(String s, int max) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length > max ? '${t.substring(0, max - 1)}…' : t;
}

/// Picks: the newest broken promise, else the newest answer to the hardest
/// questions, else any newest answer of 15+ characters. Null when there is
/// nothing of his to quote.
OwnWords? sharpestLine(ReflectionContent content, {int maxLength = 120}) {
  final broken =
      content.promises.where((p) => p.status == PromiseStatus.broken).toList()
        ..sort((a, b) => b.madeAt.compareTo(a.madeAt));
  if (broken.isNotEmpty) {
    final p = broken.first;
    return OwnWords(
      text: _clip('I promised: ${p.text}. I broke it.', maxLength),
      at: p.madeAt,
    );
  }
  final entries = [...content.entries]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  for (final id in _priority) {
    for (final e in entries.take(30)) {
      final a = e.answerTo(id);
      if (a != null && a.trim().length >= 8) {
        return OwnWords(text: _clip(a, maxLength), at: e.createdAt);
      }
    }
  }
  for (final e in entries) {
    for (final a in e.answers) {
      if (a.questionId != 'promise' && a.answer.trim().length >= 15) {
        return OwnWords(text: _clip(a.answer, maxLength), at: e.createdAt);
      }
    }
  }
  return null;
}

/// The line added to risk-window alerts, or null. The alert itself still
/// goes through [NotificationPrefs.textFor], so private wording wins.
String? riskAlertOwnWords(
  ReflectionContent content,
  ReflectionSettings settings, {
  required bool hideSensitive,
}) {
  if (!settings.ownWordsPush || hideSensitive) return null;
  return sharpestLine(content)?.quoted;
}

/// The home-widget line, or empty. Widget privacy sends nothing personal.
String widgetOwnWords(
  ReflectionContent content,
  ReflectionSettings settings, {
  required bool widgetPrivacy,
}) {
  if (!settings.ownWordsPush || widgetPrivacy) return '';
  return sharpestLine(content, maxLength: 90)?.quoted ?? '';
}

/// The nightly reminder. Neutral when sensitive notification content is hidden.
NotificationText reflectionReminderText({
  required ReflectionContent content,
  required ReflectionSettings settings,
  required NotificationPrefs prefs,
  required String windowLabel,
}) {
  final tone = settings.tone;
  final words = settings.ownWordsPush ? sharpestLine(content)?.quoted : null;
  return prefs.textFor(
    tone.say(
      'NIGHTLY RECEIPT // BEFORE $windowLabel',
      'NIGHTLY CHECK-IN // BEFORE $windowLabel',
    ),
    [
      ?words,
      tone.say(
        'Three questions. Two minutes. No lying.',
        'Three questions, two minutes. Be honest.',
      ),
    ].join(' '),
  );
}

/// The weekly summary he can choose to share. Built only on request; never
/// sent anywhere by the app.
String buildShareSummary({
  required Receipts receipts,
  required ReflectionContent content,
  required DateTime now,
}) {
  final from = now.subtract(const Duration(days: 7));
  final week = content.entries.where((e) => e.createdAt.isAfter(from)).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final b = StringBuffer()
    ..writeln(
      'NO LEAN — my week, ${DateFormat('d MMM').format(from)}–${DateFormat('d MMM').format(now)}',
    )
    ..writeln()
    ..writeln(receipts.headline)
    ..writeAll(receipts.verdictLines.map((l) => '$l\n'));
  for (final s in receipts.sections) {
    b
      ..writeln()
      ..writeln(s.title)
      ..writeAll(s.lines.map((l) => '• $l\n'));
  }
  if (receipts.suspicion.signals.isNotEmpty) {
    b
      ..writeln()
      ..writeln('WHERE I WENT QUIET');
    for (final s in receipts.suspicion.signals) {
      b.writeln('• ${s.line}');
    }
  }
  if (week.isNotEmpty) {
    b
      ..writeln()
      ..writeln('WHAT I WROTE THIS WEEK');
    for (final e in week) {
      b.writeln(
        '${DateFormat('EEE d MMM').format(e.createdAt.toLocal())}${e.kind == ReflectionKind.autopsy ? ' (after a slip)' : ''}',
      );
      for (final a in e.answers) {
        b.writeln('  ${a.question}\n  → ${a.answer}');
      }
    }
  }
  return b.toString().trimRight();
}

/// One scheduled weekday slot of a custom alert.
typedef AlertSlot = ({
  int id,
  int weekday,
  int minutes,
  String title,
  String body,
});

/// First and last notification IDs for his own alerts:
/// 1100 + alertIndex × 7 + (weekday − 1), up to 12 alerts. Before 1.8.1 they
/// used 900–983, which collided with the app lock's Android notifications
/// (900 service, 901 block, 902 health alert).
const customAlertFirstId = 1100;
const customAlertLastId = 1183;

/// The old custom-alert range, kept only so upgrades can clear leftovers.
const legacyCustomAlertFirstId = 900;
const legacyCustomAlertLastId = 983;

/// App-lock IDs posted from Kotlin (AppLockService / AppLockHealth). Dart must
/// never blindly cancel these.
const appLockNotificationIds = {900, 901, 902};

/// Notification slots for his own alerts: one per enabled alert and weekday,
/// IDs [customAlertFirstId] + alertIndex × 7 + (weekday − 1). Text is already
/// filtered through the private wording setting.
List<AlertSlot> customAlertSlots(
  List<CustomAlertLike> alerts,
  NotificationPrefs prefs,
) {
  final out = <AlertSlot>[];
  for (var i = 0; i < alerts.length && i < 12; i++) {
    final a = alerts[i];
    if (!a.enabled) continue;
    final text = prefs.textFor(
      a.title,
      a.message.isEmpty ? 'Your own reminder.' : a.message,
    );
    for (final d in (a.days.toList()..sort())) {
      out.add((
        id: customAlertFirstId + i * 7 + (d - 1),
        weekday: d,
        minutes: a.minutes,
        title: text.title,
        body: text.body,
      ));
    }
  }
  return out;
}

/// The subset of a custom alert the scheduler needs.
abstract interface class CustomAlertLike {
  String get title;
  String get message;
  int get minutes;
  Set<int> get days;
  bool get enabled;
}

/// First and last notification IDs for plan-block reminders:
/// 1000 + blockIndex × 7 + (weekday − 1), up to 8 blocks.
const planReminderFirstId = 1000;
const planReminderLastId = 1055;

/// Reminders for plan blocks he switched "remind" on, at the edited time for
/// each weekday it runs: the day-off time on his usual off days when work
/// hours are set, otherwise the normal time. Text goes through the private
/// wording setting (neutral when sensitive content is hidden).
List<AlertSlot> planBlockSlots(LifeState life, NotificationPrefs prefs) {
  final out = <AlertSlot>[];
  for (var i = 0; i < life.plan.length && i < PlanBlock.maxBlocks; i++) {
    final b = life.plan[i];
    if (!b.remind) continue;
    for (final d in (b.days.toList()..sort())) {
      final off = life.work.enabled && !life.work.workdays.contains(d);
      final t = b.timesFor(offDay: off);
      final text = prefs.textFor(
        b.activity,
        'Your plan: ${PlanBlock.rangeLabel(t.start, t.minutes)}. Start it now.',
      );
      out.add((
        id: planReminderFirstId + i * 7 + (d - 1),
        weekday: d,
        minutes: t.start,
        title: text.title,
        body: text.body,
      ));
    }
  }
  return out;
}

/// Legacy custom-alert IDs that are safe to cancel on upgrade: every old ID
/// outside the app lock's, plus app-lock-range IDs only when [pendingIds]
/// shows a schedule the Dart side made.
List<int> legacyCustomAlertIdsToCancel(Iterable<int> pendingIds) {
  final pending = pendingIds.toSet();
  return [
    for (var id = legacyCustomAlertFirstId; id <= legacyCustomAlertLastId; id++)
      if (!appLockNotificationIds.contains(id) || pending.contains(id)) id,
  ];
}
