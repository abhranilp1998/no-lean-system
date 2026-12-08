import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/core/theme/app_theme.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/application/recovery_provider.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/reflection/domain/hobbies.dart';
import 'package:no_lean/features/reflection/presentation/fix_your_life_screen.dart';
import 'package:no_lean/features/reflection/presentation/hobby_picker_screen.dart';
import 'package:no_lean/features/reflection/presentation/nightly_reflection_screen.dart';
import 'package:no_lean/features/reflection/presentation/receipts_screen.dart';
import 'package:no_lean/features/reflection/presentation/reflection_calendar_screen.dart';
import 'package:no_lean/features/reflection/presentation/reflection_dashboard_card.dart';
import 'package:no_lean/features/reflection/presentation/reflection_hub_screen.dart';
import 'package:no_lean/features/reflection/presentation/work_alerts_milestones.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reflection_fixture.dart';

final _captureKey = GlobalKey();

/// No-op unless NO_LEAN_CAPTURE_DIR is set (same pattern as PR #45).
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

Future<RecoveryController> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  double height = 900,
}) async {
  tester.view.physicalSize = Size(412, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late RecoveryController c;
  await tester.runAsync(() async => c = await demoController());
  final container = ProviderContainer(
    overrides: [recoveryProvider.overrideWith((ref) => c)],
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
      for (final mono in ['monospace', 'DejaVu Sans Mono']) {
        final path = '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf';
        if (File(path).existsSync()) {
          await (FontLoader(mono)..addFont(f(path))).load();
        }
      }
      await (FontLoader(
        'MaterialIcons',
      )..addFont(f('$fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('receipts: NOT IMPROVING, the silence, and cited numbers', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      ReceiptsScreen(nowOverride: fixtureNow),
      height: 1700,
    );
    expect(find.byKey(const ValueKey('receipts-headline')), findsOneWidget);
    expect(find.text('YOU ARE NOT IMPROVING'), findsOneWidget);
    expect(find.textContaining('went silent'), findsWidgets);
    expect(find.textContaining("Silence isn't clean time"), findsWidgets);
    await capture(tester, '01_receipts_not_improving');
  });

  testWidgets('be honest: benzo-only back-log never resets the lean timer; '
      '"clean" is kept as his word', (tester) async {
    final c = await pumpScreen(
      tester,
      ReceiptsScreen(nowOverride: fixtureNow),
      height: 1700,
    );
    final before = c.lastDose;
    final evenings = [DateTime(2026, 12, 4), DateTime(2026, 12, 5)];
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: ProviderContainer(
          overrides: [recoveryProvider.overrideWith((ref) => c)],
        ),
        child: MaterialApp(
          theme: buildNoLeanTheme(reduceMotion: true),
          home: RepaintBoundary(
            key: _captureKey,
            child: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => HonestBacklogSheet(
                      evenings: evenings,
                      nowOverride: fixtureNow,
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await capture(tester, '09_be_honest_sheet');
    await tester.tap(find.text('Benzo only').first);
    await tester.tap(find.text('Clean (my word)').last);
    await tester.pump();
    final slips = c.events
        .where((e) => e.type == RecoveryEventType.relapse)
        .length;
    await tester.tap(find.text('SAVE'));
    for (var i = 0; i < 50 && c.reflectionContent.claims.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(
      c.events.where((e) => e.type == RecoveryEventType.relapse),
      hasLength(slips + 1),
    );
    expect(c.lastDose, before, reason: 'benzo-only never resets the timer');
    expect(
      c.reflectionContent.claims.map((x) => x.day),
      contains('2026-12-05'),
    );
  });

  testWidgets('nightly reflection: 3 questions, a promise, sleep and meals', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      NightlyReflectionScreen(nowOverride: fixtureNow),
      height: 2600,
    );
    final qs = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('q-'),
    );
    expect(qs, findsNWidgets(3));
    expect(find.byKey(const ValueKey('promise')), findsOneWidget);
    expect(
      find.textContaining('Maidan'),
      findsOneWidget,
      reason: 'the friend note shows',
    );
    await capture(tester, '03_nightly_reflection');
  });

  testWidgets('slip autopsy', (tester) async {
    await pumpScreen(
      tester,
      AutopsyScreen(nowOverride: fixtureNow),
      height: 1100,
    );
    expect(find.text('SLIP AUTOPSY'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('autopsy-later')),
      findsNothing,
      reason: 'LATER only shows when it opened by itself after an unlock',
    );
    await capture(tester, '04_autopsy');
  });

  testWidgets('hobby picker suggests 3 from the offline list', (tester) async {
    const quiz = HobbyQuiz(
      social: true,
      active: true,
      outdoor: true,
      budget: HobbyBudget.low,
    );
    await pumpScreen(
      tester,
      HobbyPickerScreen(nowOverride: fixtureNow, initial: quiz),
      height: 2200,
    );
    final picks = suggestHobbies(quiz);
    for (final h in picks) {
      expect(find.textContaining(h.name.toUpperCase()), findsWidgets);
    }
    await capture(tester, '05_hobby_picker');
  });

  testWidgets('fix your life: tonight\'s plan around work, clash marked', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      FixYourLifeScreen(nowOverride: fixtureNow),
      height: 2000,
    );
    expect(find.textContaining('Gym (Anytime, Gariahat)'), findsWidgets);
    expect(find.textContaining('Jog at Lake'), findsWidgets);
    expect(find.textContaining('Nivia football boots'), findsWidgets);
    await capture(tester, '06_fix_your_life_plan');
  });

  testWidgets('calendar: month grid and day details', (tester) async {
    await pumpScreen(
      tester,
      ReflectionCalendarScreen(nowOverride: fixtureNow),
      height: 1100,
    );
    expect(find.text('6'), findsWidgets);
    await capture(tester, '07_calendar');
    await tester.tap(find.text('6').first);
    await tester.pumpAndSettle();
    await capture(tester, '07b_calendar_day');
  });

  testWidgets('custom alerts show private-wording note and his alerts', (
    tester,
  ) async {
    await pumpScreen(tester, const CustomAlertsScreen(), height: 1000);
    expect(find.textContaining('Pack the gym bag'), findsOneWidget);
    expect(find.textContaining('Payday'), findsWidgets);
    await capture(tester, '08_custom_alerts');
  });

  testWidgets('work schedule and milestones render', (tester) async {
    await pumpScreen(
      tester,
      WorkScheduleScreen(nowOverride: fixtureNow),
      height: 1200,
    );
    await capture(tester, '10_work_schedule');
    await pumpScreen(
      tester,
      CustomMilestonesScreen(nowOverride: fixtureNow),
      height: 1100,
    );
    expect(find.textContaining('10 GYM SESSIONS'), findsOneWidget);
    await capture(tester, '11_milestones');
  });

  testWidgets('hub: autopsy owed for the unexamined slip', (tester) async {
    await pumpScreen(
      tester,
      ReflectionHubScreen(nowOverride: fixtureNow),
      height: 1500,
    );
    expect(find.text('AUTOPSY OWED'), findsOneWidget);
    await capture(tester, '02_hub');
  });

  testWidgets('dashboard tile names what is owed without opening content', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(children: [ReflectionDashboardTile()]),
          ),
        ),
      ),
      height: 240,
    );
    expect(find.byKey(const ValueKey('dashboard-reflection')), findsOneWidget);
    expect(find.textContaining('REFLECT'), findsOneWidget);
    await capture(tester, '00_dashboard_reflection_tile');
  });
}
