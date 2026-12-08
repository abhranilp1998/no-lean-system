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

Future<RecoveryController> pump(
  WidgetTester tester,
  Widget screen, {
  double height = 900,
  Future<void> Function(RecoveryController c)? prepare,
}) async {
  tester.view.physicalSize = Size(412, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late RecoveryController c;
  await tester.runAsync(() async {
    c = RecoveryController(
      store: MemoryRecoveryStore(jsonEncode(fixtureState())),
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
    final first = c.realityCheck.currentId;
    await tester.tap(find.byKey(const ValueKey('reality-next')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.realityCheck.currentId, isNot(first));
    await tester.tap(find.byKey(const ValueKey('reality-next')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.realityCheck.homeShowsFriend, isTrue);
    expect(find.text('FROM AP'), findsOneWidget);
    await capture(tester, '06_home_ap_line');
  });

  testWidgets('after-log sheet: hard fact plus an AP line; hidden by toggle', (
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
      height: 800,
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.realityCheck.currentFriend, isNotNull);
    expect(find.text('FROM AP'), findsOneWidget);
    expect(find.textContaining('SOURCE: '), findsWidgets);
    await capture(tester, '07_after_log_fact_plus_ap');
    await tester.tap(find.byKey(const ValueKey('reality-after-log-done')));
    await tester.pumpAndSettle();

    await tester.runAsync(() => c.setRealityCheckPrefs(friendLines: false));
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reality-after-log')), findsOneWidget);
    expect(find.text('FROM AP'), findsNothing);
    await capture(tester, '08_after_log_ap_hidden');
  });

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
    expect(find.textContaining('SOURCE: '), findsWidgets);
    await capture(tester, '02_screen_top');

    await tester.tap(find.byKey(const ValueKey('reality-toggle-notify')));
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
    expect(find.byKey(const ValueKey('reality-after-log')), findsOneWidget);
    expect(c.realityCheck.current!.hard, isTrue);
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

  test('weight state is optional', () {
    expect(const RealityCheckState().weights, isEmpty);
  });
}
