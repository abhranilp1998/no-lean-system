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
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/application/recovery_provider.dart';
import 'package:no_lean/features/taper/domain/taper_plan.dart';
import 'package:no_lean/features/taper/presentation/taper_guide_screen.dart';
import 'package:no_lean/features/taper/presentation/taper_progress_card.dart';
import 'package:no_lean/features/taper/presentation/taper_screen.dart';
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

final fixtureNow = DateTime(2026, 12, 1, 21);

Map<String, dynamic> fixtureState() => {
  'stateVersion': 17,
  'bottleMl': 100.0,
  'events': [
    {
      'id': 'start',
      'type': 'recoveryStart',
      'timestamp': DateTime(2026, 10, 1).toIso8601String(),
      'metadata': <String, dynamic>{},
    },
    for (final (i, d, ml) in [(1, 30, 100.0), (2, 28, 80.0), (3, 27, 90.0)])
      {
        'id': 'r$i',
        'type': 'relapse',
        'timestamp': DateTime(2026, 11, d, 22).toIso8601String(),
        'metadata': {
          'relapseType': 'fullLean',
          'amount': ml,
          'unit': 'ml',
          'amountMl': ml,
        },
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
        home: RepaintBoundary(key: _captureKey, child: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

Future<void> runningPlan(RecoveryController c) async {
  await c.startTaper(startMl: 90, pace: TaperPace.gentle);
  await c.recordTaperCheckIn(
    takenMl: 95,
    symptoms: 3,
    sleep: 0,
    mood: 1,
    logAsUse: false,
  );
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

  testWidgets('setup: prefilled from logs, gentle by default, starts plan', (
    tester,
  ) async {
    final c = await pump(
      tester,
      TaperScreen(nowOverride: fixtureNow),
      height: 1900,
    );
    expect(find.byKey(const ValueKey('taper-setup')), findsOneWidget);
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('taper-start-ml')),
    );
    expect(field.controller!.text, '90');
    expect(find.textContaining('average of 3 days'), findsOneWidget);
    expect(find.byKey(const ValueKey('taper-preview')), findsOneWidget);
    expect(find.textContaining('90 ml  →  80 ml'), findsOneWidget);
    expect(find.byKey(const ValueKey('taper-safety-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('taper-benzo-note')), findsOneWidget);
    await capture(tester, '01_setup');

    await tester.tap(find.byKey(const ValueKey('taper-start')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.taper.active!.pace, TaperPace.gentle);
    expect(c.taper.active!.targetMl, 90);
    expect(find.byKey(const ValueKey('taper-plan')), findsOneWidget);
  });

  testWidgets('setup rejects a silly amount', (tester) async {
    final c = await pump(
      tester,
      TaperScreen(nowOverride: fixtureNow),
      height: 1900,
    );
    await tester.enterText(find.byKey(const ValueKey('taper-start-ml')), '2');
    await tester.pump();
    expect(find.textContaining('between 5 ml and 2,000 ml'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('taper-start')));
    await tester.pumpAndSettle();
    expect(c.taper.active, isNull);
  });

  testWidgets('plan: target, hold suggestion, hold works, next step locked', (
    tester,
  ) async {
    final c = await pump(
      tester,
      TaperScreen(nowOverride: fixtureNow),
      height: 2600,
      prepare: runningPlan,
    );
    expect(find.byKey(const ValueKey('taper-target')), findsOneWidget);
    expect(find.text('90 ml'), findsWidgets);
    expect(find.byKey(const ValueKey('taper-hold-suggestion')), findsOneWidget);
    expect(find.textContaining('Over target today'), findsOneWidget);
    final next = tester.widget<ButtonStyleButton>(
      find.byKey(const ValueKey('taper-next')),
    );
    expect(next.onPressed, isNull, reason: 'never moves down early');
    await capture(tester, '02_plan');

    await tester.tap(find.byKey(const ValueKey('taper-hold')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(c.taper.active!.holds, 1);
    expect(c.taper.active!.targetMl, 90);
  });

  testWidgets('check-in sheet saves and logs use honestly', (tester) async {
    final c = await pump(
      tester,
      TaperScreen(nowOverride: fixtureNow),
      height: 1400,
      prepare: (c) => c.startTaper(startMl: 90, pace: TaperPace.standard),
    );
    await tester.tap(find.byKey(const ValueKey('taper-checkin')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('taper-checkin-sheet')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('taper-taken-ml')), '85');
    await tester.tap(find.text('Mild'));
    await tester.tap(find.byKey(const ValueKey('SLEEP LAST NIGHT-1')));
    await tester.tap(find.byKey(const ValueKey('MOOD-2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Logs 85 ml of lean now'), findsOneWidget);
    await capture(tester, '03_checkin');
    await tester.tap(find.byKey(const ValueKey('taper-checkin-save')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    final ci = c.taper.active!.checkInFor(fixtureNow)!;
    expect(ci.takenMl, 85);
    expect(ci.symptoms, 1);
    expect(ci.loggedAsUse, isTrue);
    expect(
      c.events.where((e) => e.metadata['source'] == 'taper'),
      hasLength(1),
    );
  });

  testWidgets('guide: warning signs, benzo note, no helpline numbers', (
    tester,
  ) async {
    await pump(tester, const TaperGuideScreen(), height: 3300);
    expect(find.byKey(const ValueKey('taper-guide')), findsOneWidget);
    expect(find.textContaining('A seizure'), findsOneWidget);
    expect(find.textContaining('seizures'), findsWidgets);
    expect(find.byKey(const ValueKey('taper-sos')), findsOneWidget);
    expect(find.byKey(const ValueKey('taper-guide-after-cut')), findsOneWidget);
    final allText = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join(' ');
    expect(allText, isNot(contains('112')));
    expect(allText, isNot(contains('helpline')));
    expect(RegExp(r'\b(?!20[12]\d\b)\d{3,}\b').hasMatch(allText), isFalse);
    await capture(tester, '04_safety_guide');
  });

  testWidgets('dashboard card: way in, then progress', (tester) async {
    await pump(
      tester,
      Scaffold(body: TaperProgressCard(now: fixtureNow)),
      height: 400,
    );
    expect(find.byKey(const ValueKey('dashboard-taper-start')), findsOneWidget);

    await pump(
      tester,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(18),
          child: TaperProgressCard(now: fixtureNow),
        ),
      ),
      height: 400,
      prepare: runningPlan,
    );
    expect(find.byKey(const ValueKey('dashboard-taper-card')), findsOneWidget);
    expect(find.textContaining('step 1/'), findsOneWidget);
    expect(find.text('CHECKED IN'), findsOneWidget);
    await capture(tester, '05_dashboard_card');
  });
}
