import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_lean/app/no_lean_app.dart';
import 'package:no_lean/features/recovery/application/recovery_controller.dart';
import 'package:no_lean/features/recovery/application/recovery_provider.dart';
import 'package:no_lean/features/recovery/domain/recovery_event.dart';
import 'package:no_lean/features/recovery/domain/risk_window.dart';
import 'package:no_lean/features/zones/services/location_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_location.dart';
import 'support/recovery_fakes.dart';

void main() {
  final captureDir = Platform.environment['NO_LEAN_CAPTURE_DIR'];
  final captureKey = GlobalKey();
  const helpKey = ValueKey('shell-help-now');

  setUpAll(() async {
    if (captureDir == null) return;
    for (final family in ['NoLeanDisplay', 'NoLeanMono']) {
      await (FontLoader(
        family,
      )..addFont(rootBundle.load('assets/fonts/$family.ttf'))).load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'NO LEAN',
      packageName: 'com.nolean.no_lean',
      version: 'test',
      buildNumber: '0',
      buildSignature: 'synthetic-help-test',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('no_lean/widget_actions'),
          (_) async => <String>[],
        );
  });

  Future<RecoveryController> pumpApp(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double scale = 1,
    String? pin,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final recovery = RecoveryController(
      store: MemoryRecoveryStore(),
      relapseLock: FakeRelapseLock(),
    );
    await recovery.load();
    await recovery.setSetting('reduceMotion', true);
    // Avoid a clock-dependent risk-window lock in the PIN entry test.
    final minute = DateTime.now().hour * 60 + DateTime.now().minute;
    await recovery.updateRiskWindow(
      RiskWindow(
        startMinutes: (minute + 180) % RiskWindow.minutesPerDay,
        endMinutes: (minute + 240) % RiskWindow.minutesPerDay,
      ),
    );
    if (pin != null) await recovery.enableRelapseLock(pin);
    final location = FakeLocationService(current: LocationAccess.denied);
    final container = ProviderContainer(
      overrides: [
        recoveryProvider.overrideWith((ref) => recovery),
        locationServiceProvider.overrideWithValue(location),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(location.controller.close);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(key: captureKey, child: const NoLeanApp()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    return recovery;
  }

  Future<void> capture(WidgetTester tester, String name) async {
    if (captureDir == null) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(captureKey),
      );
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(captureDir).create(recursive: true);
      await File(
        '$captureDir/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets('Help now is reachable without scrolling on all five tabs', (
    tester,
  ) async {
    await pumpApp(tester);
    final labels = ['Counter', 'Cravings', 'Progress', 'Timeline', 'Settings'];
    for (final label in labels) {
      await tester.tap(find.widgetWithText(NavigationDestination, label));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(helpKey).hitTestable(), findsOneWidget);
      final rect = tester.getRect(find.byKey(helpKey));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(844));
      expect(rect.height, greaterThanOrEqualTo(48));
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      expect(tester.takeException(), isNull);
      await capture(tester, 'help-now-${label.toLowerCase()}');
    }
    await tester.tap(find.byKey(helpKey));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('sos-screen')), findsOneWidget);
  });

  testWidgets('Help now opens SOS with a PIN set and keeps clean time intact', (
    tester,
  ) async {
    final recovery = await pumpApp(tester, pin: '1234');
    final lastDose = recovery.lastDose;
    final relapses = recovery.events
        .where((e) => e.type == RecoveryEventType.relapse)
        .length;
    await tester.tap(find.byKey(helpKey));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('sos-screen')), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(recovery.lastDose, lastDose);
    expect(
      recovery.events.where((e) => e.type == RecoveryEventType.relapse).length,
      relapses,
    );
    expect(recovery.requirePinAfterRelapse, isTrue);
  });

  testWidgets('two immediate Help now taps open a single SOS route', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(helpKey));
    await tester.tap(find.byKey(helpKey), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('sos-screen'), skipOffstage: false),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Help now fits a narrow screen at 200 percent text', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(320, 640), scale: 2);
    expect(find.byKey(helpKey).hitTestable(), findsOneWidget);
    final semantics = tester.ensureSemantics();
    try {
      expect(find.bySemanticsLabel('HELP NOW'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
    final rect = tester.getRect(find.byKey(helpKey));
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(320));
    expect(rect.bottom, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
    await capture(tester, 'help-now-320dp-200pct');
    await tester.tap(find.byKey(helpKey));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('sos-screen')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await capture(tester, 'help-now-sos-320dp-200pct');
  });
}
