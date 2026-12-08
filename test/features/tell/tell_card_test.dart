import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/application/recovery_provider.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';
import 'package:no_lean/features/recovery/domain/use_check.dart';
import 'package:no_lean/features/recovery/presentation/relapse_log_sheet.dart';
import 'package:no_lean/features/tell/data/feedback_store.dart';
import 'package:no_lean/features/tell/presentation/tell_me_anything_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/recovery_fakes.dart';

void main() {
  Future<void> say(WidgetTester t, String s) async {
    final field = find.byKey(const ValueKey('tell-input'));
    final submit = find.byKey(const ValueKey('tell-submit'));
    await t.ensureVisible(field);
    await t.enterText(field, s);
    await t.ensureVisible(submit);
    await t.tap(submit);
    await t.pumpAndSettle();
  }

  testWidgets('offers the matching action; feedback is kept on-device', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final queued = <UseCheck>[];
    final recovery = RecoveryController(
      relapseLock: FakeRelapseLock(),
      scheduleUseCheck: (c) async {
        queued.add(c);
        return true;
      },
      cancelUseCheck: () async {},
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [recoveryProvider.overrideWith((_) => recovery)],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: TellMeAnythingCard()),
          ),
        ),
      ),
    );
    await say(t, 'I relapsed 2 hours ago');
    expect(find.byKey(const ValueKey('tell-log-relapse')), findsOneWidget);
    await say(t, 'about to buy, craving hard');
    expect(find.byKey(const ValueKey('tell-open-sos')), findsOneWidget);
    // "About to use" queues (A)'s follow-up.
    expect(queued.single.trigger, UseCheckTrigger.aboutToUse);
    await say(t, "Craving 9/10 didn't use yet");
    final rate = find.byKey(const ValueKey('tell-log-craving'));
    await t.ensureVisible(rate);
    await t.tap(rate);
    await t.pumpAndSettle();
    expect(find.text('Intensity  /  9 of 10'), findsOneWidget);
    Navigator.of(t.element(find.byType(Slider))).pop();
    await t.pumpAndSettle();

    const report = 'Took Xanax and had a beer an hour ago.';
    await say(t, report);
    expect(find.byKey(const ValueKey('tell-call-help')), findsOneWidget);
    final review = find.byKey(const ValueKey('tell-log-relapse'));
    await t.ensureVisible(review);
    await t.tap(review);
    await t.pumpAndSettle();
    final log = t.widget<RelapseLogSheet>(find.byType(RelapseLogSheet));
    expect(log.initialType, RelapseType.benzo);
    expect(log.initialNote, report);
    expect(log.initialOccurredAt, isNotNull);
    expect(recovery.events, isEmpty);
    Navigator.of(t.element(find.byType(RelapseLogSheet))).pop();
    await t.pumpAndSettle();

    await say(t, 'Same as always, I dunno');
    expect(find.byKey(const ValueKey('tell-log-craving')), findsOneWidget);
    expect(find.byKey(const ValueKey('tell-log-relapse')), findsOneWidget);
    // Ordinary replies keep the KEEP FOR AP button.
    final keep = find.byKey(const ValueKey('tell-save-feedback'));
    expect(keep, findsOneWidget);
    expect(find.text('KEEP FOR AP'), findsOneWidget);
    await t.ensureVisible(keep);
    await t.tap(keep);
    await t.pumpAndSettle();
    expect(find.textContaining('Saved for AP'), findsOneWidget);
    expect(
      (await FeedbackStore().load()).single.text,
      'Same as always, I dunno',
    );
    expect(recovery.events, isEmpty);
    await say(t, 'I am craving pizza after work');
    expect(queued, hasLength(1));
    await say(t, 'the notification button is broken');
    expect(find.textContaining('Saved for AP'), findsOneWidget);
    final notes = await FeedbackStore().load();
    expect(notes.last.text, 'the notification button is broken');
    expect(notes.last.at.isUtc, isTrue);
  });
}
