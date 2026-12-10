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
import 'package:no_lean/features/reality_check/domain/body_baseline.dart';
import 'package:no_lean/features/reality_check/presentation/body_baseline_screen.dart';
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

/// Made-up numbers only: a fit 72 kg in Dec 2023, 88 kg now.
Map<String, dynamic> bodyState() => {
  'stateVersion': 21,
  'dailySpend': 250.0,
  'events': [
    {
      'id': 'start',
      'type': 'recoveryStart',
      'timestamp': DateTime(2026, 6, 1).toIso8601String(),
      'metadata': <String, dynamic>{},
    },
    for (final (i, m, d) in [(1, 6, 8), (2, 9, 3), (3, 11, 20), (4, 12, 2)])
      {
        'id': 'r$i',
        'type': 'relapse',
        'timestamp': DateTime(2026, m, d, 19, 30).toIso8601String(),
        'metadata': {'relapseType': 'fullLean'},
      },
  ],
  'realityCheck': {
    'weights': [
      {'id': 'w1', 'at': '2026-09-01T09:00:00.000', 'kg': 84.0},
      {'id': 'w2', 'at': '2026-12-06T09:00:00.000', 'kg': 88.0},
    ],
    'body': BodyBaseline(
      fitKg: 72,
      fitYear: 2023,
      fitMonth: 12,
      heightCm: 175,
      fitWaistCm: 80,
      waistNowCm: 94,
      updatedAt: DateTime(2026, 12, 6),
    ).toJson(),
  },
};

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
      store: MemoryRecoveryStore(jsonEncode(state ?? bodyState())),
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

  testWidgets('Home deals a body receipt and a body AP line', (tester) async {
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
        await c.updateRealityForTest(
          c.realityCheck.copyWith(
            currentId: 'body_soda_can',
            homeTurn: 2,
            currentReceiptId: BodyReceiptIds.thenNow,
            receiptSeen: [BodyReceiptIds.thenNow],
            shownAt: fixtureNow,
          ),
        );
      },
    );
    expect(c.homeReceipt?.id, BodyReceiptIds.thenNow);
    expect(find.textContaining('16 kg heavier'), findsOneWidget);
    await capture(tester, '01_home_body_receipt');
    await tester.runAsync(
      () => c.updateRealityForTest(
        c.realityCheck.copyWith(
          homeTurn: 3,
          currentFriendId: 'ap_13_fittest_guy',
          shownAt: fixtureNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('fittest guy in the room'), findsOneWidget);
    expect(find.text('~ AP'), findsOneWidget);
    await capture(tester, '02_home_body_ap_line');
  });

  testWidgets('Reality check: THEN VS NOW in the BODY section and receipts', (
    tester,
  ) async {
    await pump(tester, const RealityCheckScreen(), height: 1500);
    expect(
      find.byKey(const ValueKey('reality-receipt-body_then_now')),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('reality-body-then-now')),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(find.text('BODY, FAT & TEETH'), findsWidgets);
    expect(find.byKey(const ValueKey('reality-body-body_bmi')), findsOneWidget);
    expect(find.textContaining('from 80 cm to 94 cm'), findsWidgets);
    await capture(tester, '03_reality_body_section');
  });

  testWidgets('baseline settings: prefilled, validates, saves', (tester) async {
    final c = await pump(tester, const BodyBaselineScreen(), height: 1000);
    expect(find.byKey(const ValueKey('body-fit-kg')), findsOneWidget);
    expect(find.text('72'), findsOneWidget);
    await capture(tester, '04_body_baseline_settings');
    await tester.enterText(find.byKey(const ValueKey('body-height')), '400');
    await tester.tap(find.byKey(const ValueKey('body-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('body-error')), findsOneWidget);
    expect(c.realityCheck.body!.heightCm, 175);
    await tester.enterText(find.byKey(const ValueKey('body-height')), '178');
    await tester.enterText(find.byKey(const ValueKey('body-now-kg')), '89.5');
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('body-save')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(c.realityCheck.body!.heightCm, 178);
    expect(c.realityCheck.sortedWeights.last.kg, 89.5);
  });

  testWidgets('no baseline: the card asks, nothing is guessed', (tester) async {
    final s = bodyState();
    (s['realityCheck'] as Map).remove('body');
    final c = await pump(
      tester,
      const Scaffold(
        backgroundColor: Colors.black,
        body: Padding(padding: EdgeInsets.all(16), child: BodyThenNowCard()),
      ),
      state: s,
      height: 400,
    );
    expect(c.bodyReceipts, isEmpty);
    expect(find.text('SET FIT WEIGHT'), findsOneWidget);
  });
}
