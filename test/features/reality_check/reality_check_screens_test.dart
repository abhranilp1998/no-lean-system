import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/core/theme/app_theme.dart';
import 'package:no_lean/features/companion/presentation/companion_common.dart';
import 'package:no_lean/features/reality_check/domain/reality_check_state.dart';
import 'package:no_lean/features/reality_check/presentation/reality_check_screen.dart';
import 'package:no_lean/features/reality_check/presentation/reality_check_widgets.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/application/recovery_provider.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/relapse_log_entry.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';
import 'package:no_lean/features/reality_check/domain/receipts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/recovery_fakes.dart';

final _captureKey = GlobalKey();

/// Writes a PNG only when NO_LEAN_CAPTURE_DIR is set.
Future<void> capture(WidgetTester tester, String name) async {
  final dir = Platform.environment['NO_LEAN_CAPTURE_DIR'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_captureKey),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(dir).create(recursive: true);
    await File('$dir/$name.png').writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

final fixtureNow = DateTime(2026, 12, 8, 21);

Map<String, dynamic> fixtureState() => {
  'stateVersion': 17,
  'bottleMl': 100.0,
  'dailySpend': 300.0,
  'events': [
    {
      'id': 'start',
      'type': 'recoveryStart',
      'timestamp': DateTime(2026, 10, 1).toIso8601String(),
      'metadata': <String, dynamic>{},
    },
    for (final (i, d, h, ml) in [
      (1, 20, 18, 100.0),
      (2, 24, 19, 120.0),
      (3, 28, 23, 90.0),
      (4, 2, 20, 100.0),
    ])
      {
        'id': 'r$i',
        'type': 'relapse',
        'timestamp': DateTime(2026, d < 10 ? 12 : 11, d, h).toIso8601String(),
        'metadata': {
          'relapseType': 'fullLean',
          'amount': ml,
          'unit': 'ml',
          'amountMl': ml,
          'cost': 350.0,
        },
      },
    {
      'id': 'b1',
      'type': 'relapse',
      'timestamp': DateTime(2026, 11, 28, 22).toIso8601String(),
      'metadata': {'relapseType': 'benzo', 'amount': 1.0, 'unit': 'tablet'},
    },
  ],
};

/// Synthetic heavy month for the receipt screenshots (no real data).
Map<String, dynamic> receiptState() {
  var n = 0;
  Map<String, dynamic> e(String type, DateTime at, Map<String, dynamic> m) => {
    'id': 's${n++}',
    'type': type,
    'timestamp': at.toIso8601String(),
    'metadata': m,
  };
  return {
    'stateVersion': 18,
    'dailySpend': 250.0,
    'events': [
      e('recoveryStart', DateTime(2026, 11, 1), {}),
      for (var day = 2; day <= 30; day++)
        if (day < 14 || day > 19)
          e('relapse', DateTime(2026, 11, day, 19, 5 + day), {
            'relapseType': 'fullLean',
            'cost': 250.0,
            'attemptedSos': false,
            'contextTags': ['After Work'],
          }),
      for (final day in [1, 3, 5, 7])
        e('relapse', DateTime(2026, 12, day, 19, 40), {
          'relapseType': 'fullLean',
          'cost': 250.0,
        }),
      for (final day in [1, 8, 15, 22, 29])
        e('relapse', DateTime(2026, 11, day, 16), {'relapseType': 'fullLean'}),
      e('relapse', DateTime(2026, 11, 10, 22), {'relapseType': 'benzo'}),
      for (final day in [3, 4, 6, 9])
        e('craving', DateTime(2026, 11, day, 18), {
          'intensity': 9,
          'trigger': 'After Work',
          'note': '',
        }),
      for (final day in [14, 16, 18])
        e('sosStart', DateTime(2026, 11, day, 19), {}),
      for (final day in [4, 5, 6]) e('pledge', DateTime(2026, 11, day, 9), {}),
      e('relapse', DateTime(2026, 12, 6, 19, 50), {
        'relapseType': 'fullLean',
        'note': 'I am done wasting my evenings on this.',
      }),
    ],
  };
}

Future<RecoveryController> pump(
  WidgetTester tester,
  Widget screen, {
  Map<String, dynamic>? state,
  double height = 900,
  Future<void> Function(RecoveryController c)? prepare,
}) async {
  tester.view.physicalSize = Size(412, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late RecoveryController c;
  await tester.runAsync(() async {
    c = RecoveryController(
      store: MemoryRecoveryStore(jsonEncode(state ?? fixtureState())),
      relapseLock: FakeRelapseLock(),
      now: () => fixtureNow,
      scheduleRealityNotices: (_) async {},
    );
    await c.load();
    await prepare?.call(c);
  });
  final container = ProviderContainer(
    overrides: [
      recoveryProvider.overrideWith((ref) => c),
      trustedContactProvider.overrideWith((ref) async => null),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildNoLeanTheme(reduceMotion: true),
        builder: (context, child) =>
            RepaintBoundary(key: _captureKey, child: child),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final family in ['NoLeanDisplay', 'NoLeanMono']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
    final sdk =
        Platform.environment['FLUTTER_ROOT'] ?? '/home/box/sdk/flutter-3.47.2';
    final fonts = '$sdk/bin/cache/artifacts/material_fonts';
    Future<ByteData> f(String p) async =>
        ByteData.sublistView(await File(p).readAsBytes());
    if (File('$fonts/Roboto-Regular.ttf').existsSync()) {
      await (FontLoader('Roboto')
            ..addFont(f('$fonts/Roboto-Regular.ttf'))
            ..addFont(f('$fonts/Roboto-Bold.ttf')))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(f('$fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Home card shows a fact, NEXT rotates without repeats', (
    tester,
  ) async {
    final c = await pump(
      tester,
      const Scaffold(
        backgroundColor: Colors.black,
        body: Padding(
          padding: EdgeInsets.all(16),
          child: SingleChildScrollView(child: RealityCheckCard()),
        ),
      ),
      height: 520,
      prepare: (c) async {
        // Show the personal codeine fact first for the screenshot.
        await c.updateRealityForTest(
          c.realityCheck.copyWith(
            currentId: 'danger_codeine_mg',
            shownAt: fixtureNow,
            seen: ['danger_codeine_mg'],
          ),
        );
      },
    );
    expect(find.byKey(const ValueKey('reality-card')), findsOneWidget);
    expect(find.textContaining('820 mg of codeine'), findsOneWidget);
    expect(find.text('YOUR DATA'), findsOneWidget);
    await capture(tester, '01_home_card');
    // The fixture starts at home turn 0, so NEXT gives turns 1, 2 (facts)
    // and 3 (an AP line).
    await tester.tap(find.byKey(const ValueKey('reality-next')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.realityCheck.homeShowsFriend, isFalse);
    expect(c.realityCheck.currentId, isNot('danger_codeine_mg'));
    // Turn 2 is a receipt (the fixture supports the 30-day spend one).
    await tester.tap(find.byKey(const ValueKey('reality-next')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.homeReceipt, isNotNull);
    expect(find.text('YOUR RECEIPT · FROM YOUR OWN LOG'), findsOneWidget);
    await capture(tester, '09_home_receipt');
    await tester.tap(find.byKey(const ValueKey('reality-next')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.realityCheck.homeShowsFriend, isTrue);
    expect(find.text('~ AP'), findsOneWidget);
    await capture(tester, '06_home_ap_line');
  });

  testWidgets(
    'after-log sheet gives facts and direct SOS in both AP settings',
    (tester) async {
      final c = await pump(
        tester,
        Builder(
          builder: (context) => Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: TextButton(
                key: const ValueKey('open'),
                onPressed: () => showRealityAfterLogSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        height: 800,
      );
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      // Fix 3: AP's line is back under the fact, signed.
      expect(find.text('~ AP'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('reality-after-log-sos')),
        findsOneWidget,
      );
      expect(find.textContaining('SOURCE: '), findsWidgets);
      await capture(tester, '07_after_log_safety_fact');
      await tester.tap(find.byKey(const ValueKey('reality-after-log-done')));
      await tester.pumpAndSettle();

      await tester.runAsync(() => c.setRealityCheckPrefs(friendLines: false));
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reality-after-log')), findsOneWidget);
      expect(find.text('~ AP'), findsNothing);
      await capture(tester, '08_after_log_ap_hidden');
    },
  );

  testWidgets('Reality check screen: numbers, weight, toggles, sources', (
    tester,
  ) async {
    final c = await pump(
      tester,
      const RealityCheckScreen(),
      height: 1700,
      prepare: (c) async {
        await c.addWeight(72, at: DateTime(2026, 11, 1));
        await c.addWeight(74.6, at: DateTime(2026, 12, 7));
      },
    );
    expect(find.byKey(const ValueKey('reality-numbers')), findsOneWidget);
    expect(find.text('820 mg'), findsOneWidget);
    expect(find.text('₹1,400'), findsWidgets);
    expect(find.text('up 2.6 kg'), findsOneWidget);
    await capture(tester, '02_screen_top');
    final notify = find.byKey(const ValueKey('reality-toggle-notify'));
    await tester.scrollUntilVisible(
      notify,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(notify);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.realityCheck.notify, isTrue);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('reality-fact-danger_benzo_mix')),
      400,
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('You logged lean and benzos on the same day once'),
      findsOneWidget,
    );
    await capture(tester, '03_screen_danger');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('reality-fact-law_punishment')),
      400,
    );
    await tester.pumpAndSettle();
    await capture(tester, '04_screen_law_money');
  });

  testWidgets('after-log sheet shows a hard fact', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () => showRealityAfterLogSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      height: 800,
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reality-after-log')), findsOneWidget);
    expect(find.byKey(const ValueKey('reality-after-log-sos')), findsOneWidget);
    expect(find.text('LOGGED. NOW READ THIS.'), findsOneWidget);
    await capture(tester, '05_after_log');
    await tester.tap(find.byKey(const ValueKey('reality-after-log-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reality-after-log')), findsNothing);
  });

  testWidgets('after-log sheet is skipped when turned off', (tester) async {
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () => showRealityAfterLogSheet(context),
          child: const Text('open'),
        ),
      ),
      prepare: (c) => c.setRealityCheckPrefs(afterLog: false),
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reality-after-log')), findsNothing);
  });

  testWidgets('receipts: after-log (factual), screen list, Home', (
    tester,
  ) async {
    final c = await pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () => showRealityAfterLogSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      state: receiptState(),
      height: 900,
    );
    expect(c.receipts.first.id, 'hour_cluster');
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    // The after-log receipt rotates with each log, so just check it is a
    // factual one from his own log.
    expect(c.afterLogReceipt, isNotNull);
    expect(c.afterLogReceipt!.afterLogText, isNotNull);
    expect(
      find.textContaining(c.afterLogReceipt!.afterLogText!),
      findsOneWidget,
    );
    expect(find.text('~ AP'), findsOneWidget);
    expect(find.byKey(const ValueKey('reality-after-log-sos')), findsOneWidget);
    await capture(tester, '10_after_log_receipt');
  });

  testWidgets('receipts list on the reality check screen; toggle hides it', (
    tester,
  ) async {
    final c = await pump(
      tester,
      const RealityCheckScreen(),
      state: receiptState(),
      height: 1900,
    );
    expect(find.byKey(const ValueKey('reality-receipts')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reality-receipt-own_words_0')),
      findsOneWidget,
    );
    expect(
      find.textContaining('you wrote "I am done wasting my evenings on this"'),
      findsOneWidget,
    );
    await capture(tester, '11_screen_receipts');
    await tester.runAsync(() => c.setRealityCheckPrefs(receipts: false));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reality-receipts')), findsNothing);
  });

  testWidgets('Home receipt turn shows his hour pattern', (tester) async {
    final c = await pump(
      tester,
      const Scaffold(
        backgroundColor: Colors.black,
        body: Padding(
          padding: EdgeInsets.all(16),
          child: SingleChildScrollView(child: RealityCheckCard()),
        ),
      ),
      state: receiptState(),
      height: 420,
      prepare: (c) => c.updateRealityForTest(
        c.realityCheck.copyWith(
          homeTurn: 1,
          currentId: 'danger_codeine_mg',
          seen: ['danger_codeine_mg'],
          shownAt: fixtureNow,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('reality-next')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.homeReceipt?.id, 'hour_cluster');
    expect(find.textContaining('Tonight is no different.'), findsOneWidget);
    await capture(tester, '12_home_receipt_hours');
  });

  testWidgets('benzo-only log: mixing fact + SOS, no lean receipt', (
    tester,
  ) async {
    final c = await pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () =>
                  showRealityAfterLogSheet(context, type: RelapseType.benzo),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      state: receiptState(),
      height: 900,
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.afterLogReceipt, isNull);
    expect(find.byKey(const ValueKey('reality-after-log')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reality-text-danger_benzo_mix')),
      findsOneWidget,
    );
    // Never claims he logged lean when he only logged a benzo.
    expect(find.textContaining('You logged lean'), findsNothing);
    expect(find.text('YOUR DATA'), findsNothing);
    expect(find.byKey(const ValueKey('reality-after-log-sos')), findsOneWidget);
    expect(find.textContaining('hour_cluster'), findsNothing);
    expect(find.textContaining('uses were all'), findsNothing);
    await capture(tester, '14_after_log_benzo_only');
  });

  testWidgets('alcohol-only log: alcohol fact, no lean receipt', (
    tester,
  ) async {
    final c = await pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: TextButton(
              key: const ValueKey('open'),
              onPressed: () =>
                  showRealityAfterLogSheet(context, type: RelapseType.alcohol),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      state: receiptState(),
      height: 900,
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.afterLogReceipt, isNull);
    expect(
      find.textContaining('Alcohol hits the same breathing'),
      findsWidgets,
    );
    expect(find.byKey(const ValueKey('reality-after-log-sos')), findsOneWidget);
    await capture(tester, '15_after_log_alcohol_only');
  });

  testWidgets('after-log receipt, fact and AP line rotate between logs', (
    tester,
  ) async {
    final base = receiptState();
    final more = receiptState();
    (more['events'] as List).add({
      'id': 'extra-lean',
      'type': 'relapse',
      'timestamp': DateTime(2026, 12, 7, 20).toIso8601String(),
      'metadata': {'relapseType': 'fullLean'},
    });
    final first = await pump(tester, const SizedBox(), state: base);
    final factA = await tester.runAsync(() => first.drawAfterLogFact());
    final receiptA = first.afterLogReceipt?.id;
    final friendA = first.afterLogFriend?.id;
    final second = await pump(tester, const SizedBox(), state: more);
    final factB = await tester.runAsync(() => second.drawAfterLogFact());
    expect(factB, isNot(factA));
    expect(second.afterLogReceipt?.id, isNot(receiptA));
    expect(second.afterLogFriend?.id, isNot(friendA));
    // Rotating never touches the Home deck.
    expect(second.realityCheck.currentFriendId, isNull);
    await tester.runAsync(
      () => second.setRealityCheckPrefs(friendLines: false),
    );
    expect(second.afterLogFriend, isNull);
  });

  testWidgets('Reality check screen keeps its opening line and AP subtitle', (
    tester,
  ) async {
    await pump(
      tester,
      const RealityCheckScreen(),
      state: receiptState(),
      height: 1700,
    );
    expect(
      find.text(
        'No comfort. Sourced facts, your numbers where the app has them. Everything is on this phone.',
      ),
      findsOneWidget,
    );
    await capture(tester, '16_reality_screen_header');
    final toggle = find.byKey(const ValueKey('reality-toggle-friend-lines'));
    await tester.scrollUntilVisible(
      toggle,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('under the fact after a log'), findsOneWidget);
    await capture(tester, '17_ap_toggle_subtitle');
  });

  test('restored receipt copy for Home and the list', () {
    final r = computeReceipts(
      events: [
        for (final e in (receiptState()['events'] as List))
          RecoveryEvent.fromJson(Map<String, dynamic>.from(e as Map)),
      ],
      now: fixtureNow,
      riskWindow: const RiskWindow.defaultWindow(),
    );
    String text(ReceiptKind k) => r.firstWhere((x) => x.kind == k).text;
    expect(text(ReceiptKind.hourCluster), endsWith('Tonight is no different.'));
    expect(
      text(ReceiptKind.silentEvenings),
      endsWith('Silence is where it wins.'),
    );
    expect(text(ReceiptKind.sosWorks), endsWith('It works when you press it.'));
    // The after-log wording stays plain.
    for (final x in r) {
      final a = x.afterLogText;
      if (a == null) continue;
      expect(a, isNot(contains('Silence is where it wins')));
      expect(a, isNot(contains('Tonight is no different')));
      expect(a, isNot(contains('It works when you press it')));
    }
  });

  test('weight state is optional', () {
    expect(const RealityCheckState().weights, isEmpty);
  });
}
