import 'dart:convert';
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
import 'package:no_lean/features/recovery/domain/notification_policy.dart';
import 'package:no_lean/features/recovery/services/backup_service.dart';
import 'package:no_lean/features/reflection/domain/life_insights.dart';
import 'package:no_lean/features/reflection/domain/life_models.dart';
import 'package:no_lean/features/reflection/domain/own_words.dart';
import 'package:no_lean/features/reflection/presentation/plan_block_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/recovery_fakes.dart';
import 'reflection_fixture.dart';

final _captureKey = GlobalKey();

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

const work = WorkSchedule(
  enabled: true,
  workdays: {1, 2, 3, 4, 5, 6},
  startMinutes: 10 * 60,
  endMinutes: 19 * 60,
);

void main() {
  group('plan block timing (domain)', () {
    test('older blocks (no days / day-off fields) keep working as before', () {
      final b = PlanBlock.tryFromJson({
        'id': 'b1',
        'activity': 'Gym',
        'start': 1200,
        'minutes': 60,
      })!;
      expect(b.days, PlanBlock.allDays);
      expect(b.hasOffDayTime, isFalse);
      expect(b.remind, isFalse);
      expect(b.toJson(), {
        'id': 'b1',
        'activity': 'Gym',
        'start': 1200,
        'minutes': 60,
      }, reason: 'nothing new is written for an unchanged block');
    });

    test('days, day-off time and reminder round-trip', () {
      final b = PlanBlock.create(
        'Get off one stop early / walk the last stretch',
        startMinutes: 19 * 60 + 5,
        durationMinutes: 15,
        days: {1, 2, 3, 4, 5, 6},
        offDayStartMinutes: 17 * 60,
        offDayDurationMinutes: 45,
        remind: true,
        at: fixtureNow,
      );
      final back = PlanBlock.tryFromJson(
        jsonDecode(jsonEncode(b.toJson())) as Map,
      )!;
      expect(back.toJson(), b.toJson());
      expect(
        () => PlanBlock.create('x', startMinutes: 0, days: {}),
        throwsFormatException,
      );
      expect(
        () => PlanBlock.create('  ', startMinutes: 0),
        throwsFormatException,
      );
    });

    test('the plan uses the edited time: workday vs day off, chosen days', () {
      final b = PlanBlock.create(
        'Jog at the Lake',
        startMinutes: 19 * 60 + 30,
        durationMinutes: 20,
        days: {1, 3, 5, 7},
        offDayStartMinutes: 17 * 60,
        offDayDurationMinutes: 60,
        at: DateTime(2026, 11, 1),
      );
      final life = LifeState(plan: [b], work: work);
      final mon = placePlan(life, DateTime(2026, 12, 7)).single;
      expect(mon.start, DateTime(2026, 12, 7, 19, 30));
      expect(mon.end, DateTime(2026, 12, 7, 19, 50));
      expect(mon.fits, isTrue);
      final sun = placePlan(life, DateTime(2026, 12, 13)).single;
      expect(sun.start, DateTime(2026, 12, 13, 17));
      expect(sun.end, DateTime(2026, 12, 13, 18));
      expect(
        placePlan(life, DateTime(2026, 12, 8)),
        isEmpty,
        reason: 'not a Tuesday block',
      );
      // An override to "off day" switches to the day-off time.
      final off = life.copyWith(
        work: work.overrideDay(DateTime(2026, 12, 7), false),
      );
      expect(placePlan(off, DateTime(2026, 12, 7)).single.start.hour, 17);
      // Without work hours the normal time is used every day.
      final noWork = LifeState(plan: [b]);
      expect(placePlan(noWork, DateTime(2026, 12, 13)).single.start.hour, 19);
    });

    test('a block is never owed on a day it does not run', () {
      final b = PlanBlock.create(
        'Gym',
        startMinutes: 20 * 60,
        durationMinutes: 60,
        days: {1},
        at: DateTime(2026, 11, 1),
      );
      final owed = blocksToCheck(LifeState(plan: [b]), fixtureNow);
      expect(owed.every((p) => p.start.weekday == DateTime.monday), isTrue);
      expect(owed, hasLength(1));
    });

    test('reminders use the edited times and private wording', () {
      final a = PlanBlock.create(
        'Gym',
        startMinutes: 20 * 60,
        durationMinutes: 60,
        days: {1, 7},
        offDayStartMinutes: 9 * 60,
        remind: true,
      );
      final quiet = PlanBlock.create('Walk', startMinutes: 18 * 60);
      final life = LifeState(plan: [quiet, a], work: work);
      final slots = planBlockSlots(life, const NotificationPrefs());
      expect(slots.map((s) => s.id), [
        1007,
        1013,
      ], reason: 'block index 1: 1000 + 7 + (weekday - 1)');
      expect(slots.first.minutes, 20 * 60, reason: 'Monday is a workday');
      expect(
        slots.last.minutes,
        9 * 60,
        reason: 'Sunday uses the day-off time',
      );
      expect(slots.first.title, 'Gym');
      expect(slots.first.body, contains('20:00–21:00'));
      final hidden = planBlockSlots(
        life,
        const NotificationPrefs(hideSensitive: true),
      );
      expect(
        hidden.every(
          (s) =>
              s.title == neutralNotificationText.title &&
              s.body == neutralNotificationText.body,
        ),
        isTrue,
      );
    });
  });

  group('migration', () {
    Map<String, dynamic> oldReflection() => {
      'v': 1,
      'content': {
        'life': {
          'plan': [
            {'id': 'b1', 'activity': 'Gym', 'start': 1200, 'minutes': 60},
          ],
          'work': work.toJson(),
        },
      },
    };

    test(
      'a v18 state with old-shape plan blocks loads, keeps them, saves v19',
      () async {
        final store = MemoryRecoveryStore(
          jsonEncode({
            'stateVersion': 18,
            'events': <Object>[],
            'reflection': oldReflection(),
          }),
        );
        final c = RecoveryController(
          store: store,
          relapseLock: FakeRelapseLock(),
          now: () => fixtureNow,
        );
        await c.load();
        final b = c.reflectionContent.life.plan.single;
        expect(b.activity, 'Gym');
        expect(b.days, PlanBlock.allDays);
        await c.updateReflection(
          content: (x) => x.copyWith(
            life: x.life.copyWith(plan: [b.copyWith(startMinutes: 1230)]),
          ),
        );
        final saved = jsonDecode(store.value!) as Map<String, dynamic>;
        expect(saved['stateVersion'], 21);
        expect(jsonEncode(saved['reflection']), contains('"start":1230'));
      },
    );

    test(
      'a format-13 backup with old-shape blocks imports without loss',
      () async {
        final preview = BackupService().validateBackupJson(
          jsonEncode({
            'version': 13,
            'events': <Object>[],
            'preferences': <String, dynamic>{},
            'reflection': oldReflection(),
          }),
        );
        final c = RecoveryController(
          store: MemoryRecoveryStore(),
          relapseLock: FakeRelapseLock(),
          now: () => fixtureNow,
        );
        await c.load();
        await c.mergeImportedEvents(
          preview.events,
          importedReflection: preview.reflection,
        );
        expect(c.reflectionContent.life.plan.single.durationMinutes, 60);
        expect(c.reflectionContent.life.work.enabled, isTrue);
      },
    );
  });

  group('editor (widget)', () {
    setUpAll(() async {
      for (final family in ['NoLeanDisplay', 'NoLeanMono']) {
        await (FontLoader(
          family,
        )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
      }
      final sdk =
          Platform.environment['FLUTTER_ROOT'] ??
          '/home/box/sdk/flutter-3.47.2';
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

    Future<RecoveryController> pump(WidgetTester tester, Widget screen) async {
      tester.view.physicalSize = const Size(412, 1500);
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
            home: RepaintBoundary(
              key: _captureKey,
              child: Navigator(
                onGenerateRoute: (_) =>
                    MaterialPageRoute(builder: (_) => screen),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> saveAndWait(
      WidgetTester tester,
      RecoveryController c,
      bool Function() done,
    ) async {
      await tester.tap(find.byKey(const ValueKey('block-save')));
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 50 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('new custom item: name, time, length, days, day-off time, '
        'reminder', (tester) async {
      final c = await pump(
        tester,
        PlanBlockEditorScreen(nowOverride: fixtureNow),
      );
      final before = c.reflectionContent.life.plan.length;
      await tester.tap(find.byKey(const ValueKey('preset-4')));
      await tester.pump();
      expect(
        find.text('Get off one stop early / walk the last stretch'),
        findsWidgets,
      );
      await tester.enterText(
        find.byKey(const ValueKey('block-activity')),
        'Football at the park',
      );
      await tester.tap(find.byKey(const ValueKey('block-start-plus')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('block-start-plus')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('block-minutes-plus')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('block-day-7')));
      await tester.pump();
      expect(find.text('19:30'), findsOneWidget);
      expect(find.text('20 min'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('block-offday-switch')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('block-off-start-minus')));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('60').last);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('block-remind')));
      await tester.pump();
      await capture(tester, 'plan_time_editor');
      await saveAndWait(
        tester,
        c,
        () => c.reflectionContent.life.plan.length > before,
      );
      final b = c.reflectionContent.life.plan.last;
      expect(b.activity, 'Football at the park');
      expect(b.startMinutes, 19 * 60 + 30);
      expect(b.durationMinutes, 20);
      expect(b.days, {1, 2, 3, 4, 5, 6});
      expect(b.offDayStartMinutes, 19 * 60 + 15);
      expect(b.offDayDurationMinutes, 60);
      expect(b.remind, isTrue);
    });

    testWidgets(
      'editing an existing block changes its time; delete removes it',
      (tester) async {
        late RecoveryController c;
        await tester.runAsync(() async => c = await demoController());
        final gym = c.reflectionContent.life.plan.firstWhere(
          (b) => b.id == 'b-gym',
        );
        final c2 = await pump(
          tester,
          PlanBlockEditorScreen(block: gym, nowOverride: fixtureNow),
        );
        expect(find.text('EDIT BLOCK'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('block-start-minus')));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byKey(const ValueKey('block-minutes-minus')));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        await saveAndWait(
          tester,
          c2,
          () =>
              c2.reflectionContent.life.plan
                  .firstWhere((b) => b.id == 'b-gym')
                  .startMinutes !=
              20 * 60,
        );
        final edited = c2.reflectionContent.life.plan.firstWhere(
          (b) => b.id == 'b-gym',
        );
        expect(edited.startMinutes, 19 * 60 + 45);
        expect(edited.durationMinutes, 55);
        expect(edited.createdAt, gym.createdAt, reason: 'same block, same id');
      },
    );

    testWidgets('no name or no days: refused with a reason', (tester) async {
      final c = await pump(
        tester,
        PlanBlockEditorScreen(nowOverride: fixtureNow),
      );
      final before = c.reflectionContent.life.plan.length;
      await tester.tap(find.byKey(const ValueKey('block-save')));
      await tester.pump();
      expect(find.byKey(const ValueKey('block-error')), findsOneWidget);
      expect(c.reflectionContent.life.plan.length, before);
    });
  });
}
