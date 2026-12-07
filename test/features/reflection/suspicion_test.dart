import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';
import 'package:no_lean/features/reflection/domain/reflection_models.dart';
import 'package:no_lean/features/reflection/domain/suspicion.dart';

import 'reflection_test_helpers.dart';

const window = RiskWindow.defaultWindow();
final now = DateTime(2026, 12, 8, 12);

SuspicionReport run(
  List<RecoveryEvent> events, {
  ReflectionContent content = const ReflectionContent(),
  ReflectionSettings settings = const ReflectionSettings(
    reminderEnabled: false,
  ),
}) => computeSuspicion(
  events: events,
  window: window,
  content: content,
  settings: settings,
  now: now,
);

SuspicionSignal? signal(SuspicionReport r, String id) =>
    r.signals.where((s) => s.id == id).firstOrNull;

void main() {
  test('thin data is said out loud, not judged', () {
    final r = run([start(DateTime(2026, 12, 6, 9))]);
    expect(r.level, SuspicionLevel.thin);
    expect(r.thinReason, isNotNull);
  });

  test('silent evenings: morning pledges but nothing in the window', () {
    final r = run([
      start(DateTime(2026, 11, 20, 9)),
      for (var d = 0; d < 18; d++) pledge(DateTime(2026, 11, 20 + d, 9)),
    ]);
    final s = signal(r, 'silent_evenings')!;
    expect(s.line, contains('of the last 7 evenings'));
    expect(s.line, contains("Silence isn't clean time"));
    expect(s.line, contains(window.label));
    expect(r.level, SuspicionLevel.high);
    expect(r.suspectEvenings, hasLength(7));
    expect(s.receipts.join(' '), contains('7 Dec'));
  });

  test('evening check-ins every night: no silence signal', () {
    final r = run([
      start(DateTime(2026, 11, 20, 9)),
      for (var d = 0; d < 18; d++) checkIn(DateTime(2026, 11, 20 + d, 18)),
    ]);
    expect(signal(r, 'silent_evenings'), isNull);
    expect(r.level.index, lessThan(SuspicionLevel.medium.index));
  });

  test('"clean" claimed afterwards is listed separately as unverified', () {
    final events = [
      start(DateTime(2026, 11, 20, 9)),
      for (var d = 0; d < 18; d++)
        if (d != 15 && d != 16) checkIn(DateTime(2026, 11, 20 + d, 18)),
    ];
    final r = run(
      events,
      content: ReflectionContent(
        claims: [
          EveningClaim(day: '2026-12-05', claimedAt: DateTime(2026, 12, 8, 9)),
        ],
      ),
    );
    final s = signal(r, 'silent_evenings')!;
    expect(s.receipts.join(' '), contains('unverified'));
    expect(r.suspectEvenings.map((d) => d.day), [
      6,
    ], reason: 'the claimed evening is not offered for back-logging again');
  });

  test('skipped reflections since the reminder was switched on', () {
    final r = run(
      [
        start(DateTime(2026, 11, 20, 9)),
        for (var d = 0; d < 18; d++) checkIn(DateTime(2026, 11, 20 + d, 18)),
      ],
      settings: ReflectionSettings(enabledAt: DateTime(2026, 12, 4, 9)),
      content: ReflectionContent(
        entries: [
          ReflectionEntry.create(
            kind: ReflectionKind.nightly,
            at: DateTime(2026, 12, 6, 16),
            answers: const [],
          ),
        ],
      ),
    );
    final s = signal(r, 'skipped_reflections')!;
    expect(s.line, contains('3 of the last 4 nights'));
  });

  test('zone visit then nothing for 6 h; craving then nothing for 12 h', () {
    final r = run([
      start(DateTime(2026, 11, 20, 9)),
      for (var d = 0; d < 18; d++) checkIn(DateTime(2026, 11, 20 + d, 18)),
      ev(RecoveryEventType.zoneEntry, DateTime(2026, 12, 5, 22), {
        'zoneId': 'z',
        'zoneName': 'Old corner',
        'source': 'geofence',
      }),
      craving(DateTime(2026, 12, 6, 22, 30), intensity: 9),
    ]);
    expect(
      signal(r, 'zone_unanswered')!.receipts.single,
      contains('Old corner: 5 Dec, 22:00'),
    );
    expect(
      signal(r, 'craving_then_silence')!.receipts.single,
      contains('intensity 9/10'),
    );
  });

  test('logging gaps of 2+ days in the last 30', () {
    final r = run([
      start(DateTime(2026, 11, 1, 9)),
      checkIn(DateTime(2026, 11, 10, 18)),
      checkIn(DateTime(2026, 11, 25, 18)),
      checkIn(DateTime(2026, 12, 7, 18)),
    ]);
    expect(signal(r, 'logging_gaps'), isNotNull);
  });

  test('a streak far longer than his usual, while logging dried up', () {
    final events = <RecoveryEvent>[
      start(DateTime(2026, 9, 1, 9)),
      // Short runs, logging daily.
      for (final d in [3, 6, 9, 12]) slip(DateTime(2026, 9, d, 19)),
      for (var d = 1; d < 13; d++) checkIn(DateTime(2026, 9, d, 18)),
      // Since 12 Sep: almost nothing.
      checkIn(DateTime(2026, 10, 20, 18)),
    ];
    final r = run(events);
    expect(signal(r, 'too_clean'), isNotNull);
  });

  test('benzo-only slips are not resets for the streak check', () {
    final events = <RecoveryEvent>[
      start(DateTime(2026, 9, 1, 9)),
      for (final d in [3, 6, 9, 12])
        slip(DateTime(2026, 9, d, 19), type: RelapseType.benzo),
      for (var d = 1; d < 13; d++) checkIn(DateTime(2026, 9, d, 18)),
    ];
    expect(signal(run(events), 'too_clean'), isNull);
  });

  test(
    'a suspicion never touches the events (the timer only moves on a log)',
    () {
      final events = [
        start(DateTime(2026, 11, 20, 9)),
        for (var d = 0; d < 18; d++) pledge(DateTime(2026, 11, 20 + d, 9)),
      ];
      final before = [for (final e in events) e.toJson()];
      run(events);
      expect([for (final e in events) e.toJson()], before);
    },
  );
}
