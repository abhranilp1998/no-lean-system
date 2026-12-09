import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/reality_check/domain/actionable_notices.dart';
import 'package:no_lean/features/reality_check/domain/reality_notifications.dart';
import 'package:no_lean/features/recovery/domain/notification_policy.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';
import 'package:no_lean/features/recovery/services/notification_service.dart';
import 'package:no_lean/features/tell/domain/tell_classifier.dart';

import '../support/relapse_form.dart';
import '../features/recovery/presentation/relapse_dose_form_test.dart'
    show pumpSheet, enter, save;

/// Regression tests for the Codex clean-up PR (one group per fix).
void main() {
  afterLogSheetTests();
  group('1. default risk window is 17:00–21:00', () {
    test('Dart default', () {
      const w = RiskWindow.defaultWindow();
      expect(w.startMinutes, 17 * 60);
      expect(w.endMinutes, 21 * 60);
      expect(w.label, contains('21:00'));
    });
  });

  group('2. no hand-picked Sunday shift', () {
    test('daily reality notices fire at the same minute every weekday', () {
      final plan = planRealityNotices(
        now: DateTime(2026, 12, 7, 6),
        window: const RiskWindow.defaultWindow(),
        includeFriendLines: true,
      );
      expect(plan, hasLength(7));
      final minutes = {for (final n in plan) n.at.hour * 60 + n.at.minute};
      expect(minutes, hasLength(1));
      expect(plan.any((n) => n.at.weekday == DateTime.sunday), isTrue);
    });
  });

  group('7. Tell defaults an unnamed use to lean', () {
    test('"I relapsed" is full lean, so the timer is never skipped', () {
      final r = classifyTell('I relapsed last night');
      expect(r.kind, TellKind.relapse);
      expect(r.useType, RelapseType.fullLean);
      expect(r.useType!.isLean, isTrue);
    });

    test('a named benzo stays benzo', () {
      final r = classifyTell('I took a xanax');
      expect(r.useType, RelapseType.benzo);
    });
  });

  group('8. private mode sends only neutral urge text', () {
    final urgeEvent = RecoveryEvent.create(
      type: RecoveryEventType.craving,
      timestamp: DateTime(2026, 12, 9, 18).toUtc(),
      metadata: {
        'intensity': 9,
        'trigger': 'Other',
        'note': 'Synthetic note that must not cross.',
      },
    );
    String body(NotificationPrefs prefs) {
      final urge = planStrongCravingNotice(
        [urgeEvent],
        DateTime(2026, 12, 9, 18),
        const NotificationPrefs(),
      )!;
      final json =
          jsonDecode(
                buildAdaptivePlanJson(
                  now: DateTime(2026, 12, 9, 18),
                  evenings: const [],
                  daily: const [],
                  urge: urge,
                  preferences: prefs,
                ),
              )
              as Map<String, dynamic>;
      return (json['urge'] as Map)['body'] as String;
    }

    test('private: exactly the shared neutral body', () {
      expect(
        body(const NotificationPrefs(hideSensitive: true)),
        neutralNotificationText.body,
      );
    });

    test('normal: the real reminder, still without the note', () {
      final text = body(const NotificationPrefs());
      expect(text, contains('9/10'));
      expect(text, isNot(contains('Synthetic')));
    });
  });

  group('6. log form keeps its sentence', () {
    testWidgets('mentions the work already done, and that only lean resets', (
      tester,
    ) async {
      await pumpSheet(tester);
      expect(
        find.textContaining('it does not erase the work already done'),
        findsOneWidget,
      );
      expect(find.textContaining('Only a lean entry resets'), findsOneWidget);
    });
  });
}

void afterLogSheetTests() {
  group('5. benzo-only save shows the after-log sheet', () {
    testWidgets('mixing fact and SOS, no lean receipt', (tester) async {
      await pumpSheet(tester);
      final dropdown = find.byKey(const ValueKey('relapse-type-0'));
      await revealInRelapseSheet(tester, dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('BENZO').last);
      await tester.pumpAndSettle();
      await enter(tester, 'relapse-note-0', 'Synthetic benzo-only entry.');
      await save(tester);
      // Benzo-only saves ask for one confirmation first.
      await tester.tap(find.text('SAVE IT'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reality-after-log')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('reality-text-danger_benzo_mix')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('reality-after-log-sos')),
        findsOneWidget,
      );
      expect(find.textContaining('YOUR RECEIPT'), findsNothing);
    });
  });
}
