import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/domain/notification_policy.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';

/// Must match EveningCheckInReceiver.inQuietMinutes (EveningCheckInQuietTest.kt).
void main() {
  NotificationPrefs prefs(int start, int end) => NotificationPrefs(
    quietHoursEnabled: true,
    quietHours: RiskWindow(startMinutes: start, endMinutes: end),
    hideSensitive: false,
  );
  DateTime at(int h, int m) => DateTime(2026, 12, 9, h, m);

  test('overnight quiet hours: start inclusive, end exclusive', () {
    final p = prefs(22 * 60, 7 * 60);
    expect(p.inQuietHours(at(22, 0)), isTrue);
    expect(p.inQuietHours(at(6, 59)), isTrue);
    expect(p.inQuietHours(at(7, 0)), isFalse);
    expect(p.inQuietHours(at(21, 59)), isFalse);
  });

  test('same-day quiet hours: end exclusive', () {
    final p = prefs(13 * 60, 15 * 60);
    expect(p.inQuietHours(at(13, 0)), isTrue);
    expect(p.inQuietHours(at(14, 59)), isTrue);
    expect(p.inQuietHours(at(15, 0)), isFalse);
  });

  test('start == end is all day; disabled is never quiet', () {
    expect(prefs(9 * 60, 9 * 60).inQuietHours(at(3, 0)), isTrue);
    const off = NotificationPrefs(
      quietHoursEnabled: false,
      quietHours: RiskWindow(startMinutes: 0, endMinutes: 600),
      hideSensitive: false,
    );
    expect(off.inQuietHours(at(3, 0)), isFalse);
  });

  test('Dart and native rule agree on every minute', () {
    for (final (s, e) in [(1320, 420), (780, 900), (540, 540), (0, 1439)]) {
      for (var m = 0; m < 1440; m++) {
        final native = s == e
            ? true
            : s < e
            ? m >= s && m < e
            : m >= s || m < e;
        expect(NotificationPrefs.quietMinute(s, e, m), native);
      }
    }
  });
}
