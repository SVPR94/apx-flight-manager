// SPDX-License-Identifier: CC-BY-NC-4.0
// Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
// Author: Savita Pawar (SVPR94)
// Created: 2026
import 'dart:io';

import 'package:apx_flight_manager/design/layout.dart';
import 'package:apx_flight_manager/main.dart';
import 'package:apx_flight_manager/state/appearance.dart';
import 'package:apx_flight_manager/state/screen_orientation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// A Galaxy S24 Ultra in portrait: 1440×3120 px at 3.75 → 384×832 logical.
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 3120);
  tester.view.devicePixelRatio = 3.75;
  addTearDown(tester.view.reset);
}

/// The same phone in landscape, the default on Android: 832×384 logical.
void _landscapePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(3120, 1440);
  tester.view.devicePixelRatio = 3.75;
  addTearDown(tester.view.reset);
}

Future<ProviderContainer> _pumpApp(WidgetTester tester, {List<Override> extra = const []}) async {
  await tester.pumpWidget(
    ProviderScope(overrides: [...testOverrides(tempDataDir()), ...extra], child: const FlightManagerApp()),
  );
  await tester.pump(const Duration(milliseconds: 300));
  return ProviderScope.containerOf(tester.element(find.byType(FlightManagerApp)));
}

Future<void> _go(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pump(const Duration(milliseconds: 300));
}

/// The app's own fonts, so widths match the phone (the default test font is
/// ~1.8× wider than Inter and would report overflows that never happen).
Future<void> _loadAppFonts() async {
  for (final (family, files) in const [
    ('Inter', ['Inter-Regular', 'Inter-Medium', 'Inter-SemiBold', 'Inter-Bold']),
    ('JetBrainsMono', ['JetBrainsMono-Medium', 'JetBrainsMono-SemiBold']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadAppFonts);

  testWidgets('Phone: bottom dock, every space lays out without overflow', (tester) async {
    _phone(tester);
    await _pumpApp(tester);

    // The dock is one row along the bottom; Exit moved into Settings.
    final labels = ['Fly', 'Plan', 'Vehicle', 'Link', 'Settings'];
    final ys = {for (final l in labels) tester.getCenter(find.text(l).last).dy};
    expect(ys, hasLength(1), reason: 'all dock items share one row');
    expect(ys.single, greaterThan(700), reason: 'the dock is at the bottom of an 832-high screen');
    expect(find.text('Exit'), findsNothing);

    for (final l in labels) {
      await _go(tester, l);
      expect(tester.takeException(), isNull, reason: '$l lays out on a phone');
    }
  });

  testWidgets('Phone: Settings is a list, then the page with a back bar', (tester) async {
    _phone(tester);
    await _pumpApp(tester);
    await _go(tester, 'Settings');

    expect(find.text('Exit'), findsOneWidget, reason: 'Exit is at the foot of the Settings list');
    expect(find.text('UI scale'), findsNothing);

    await _go(tester, 'General');
    expect(find.text('UI scale'), findsOneWidget);
    expect(find.text('Exit'), findsNothing);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('UI scale'), findsNothing);
    expect(find.text('Exit'), findsOneWidget);
  });

  for (final scale in const [0.6, 1.0, 1.2]) {
    testWidgets('Phone at ${(scale * 100).round()} %: every Settings and Vehicle section lays out without overflow', (
      tester,
    ) async {
      _phone(tester);
      final container = await _pumpApp(tester);
      container.read(uiScaleProvider.notifier).set(scale);
      await tester.pump(const Duration(milliseconds: 300));
      for (final (space, sections) in const [
        ('Settings', ['General', 'Units & Formats', 'Audio & Speech', 'Maps', 'Video', 'View Items', 'About']),
        (
          'Vehicle',
          ['Overview', 'Payloads', 'Sensor calibration', 'Failsafes & safety', 'Flight modes', 'All parameters'],
        ),
      ]) {
        await _go(tester, space);
        for (final section in sections) {
          // The list outgrows the screen at larger scales and builds lazily.
          await tester.scrollUntilVisible(
            find.text(section),
            80,
            scrollable: find.ancestor(of: find.text(sections.first), matching: find.byType(Scrollable)).first,
          );
          await tester.ensureVisible(find.text(section).last);
          await tester.pump();
          await tester.tap(find.text(section).last);
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: '$space → $section lays out on a phone');
          await tester.tap(find.byTooltip(space));
          await tester.pump(const Duration(milliseconds: 300));
        }
      }
    });
  }

  testWidgets('UI scale lays the app out in screen ÷ scale', (tester) async {
    _phone(tester);
    final container = await _pumpApp(tester);

    Size appSize() => MediaQuery.sizeOf(tester.element(find.text('Fly').last));
    expect(appSize().width, closeTo(384, 0.5));

    container.read(uiScaleProvider.notifier).set(0.8);
    await tester.pump(const Duration(milliseconds: 300));
    expect(appSize().width, closeTo(480, 0.5));
    expect(UiScale.of(tester.element(find.text('Fly').last)), closeTo(0.8, 1e-9));
    expect(tester.takeException(), isNull);

    // Clamped to the slider's range.
    container.read(uiScaleProvider.notifier).set(0.1);
    expect(container.read(uiScaleProvider), UiScaleController.min);
  });

  // 1.0 → 832×384 logical; 0.85 → 979×452; 0.6 (the Android default) →
  // 1387×640, taller than the short limit but still a phone: the screen's own
  // size keeps the phone layout.
  for (final scale in const [1.0, 0.85, 0.6]) {
    testWidgets('Landscape phone at ${(scale * 100).round()} %: side dock, every space and section lays out', (
      tester,
    ) async {
      _landscapePhone(tester);
      final container = await _pumpApp(tester);
      container.read(uiScaleProvider.notifier).set(scale);
      await tester.pump(const Duration(milliseconds: 300));

      // Short but wide: the side dock, as on a desktop, with Exit in it.
      expect(tester.getCenter(find.text('Fly').last).dx, lessThan(80));
      expect(tester.element(find.text('Fly').last).isShort, isTrue, reason: 'still a landscape phone');
      expect(find.text('Exit'), findsOneWidget);

      for (final space in const ['Fly', 'Plan', 'Vehicle', 'Link', 'Settings']) {
        await _go(tester, space);
        expect(tester.takeException(), isNull, reason: '$space lays out on a landscape phone');
      }

      for (final (space, sections) in const [
        ('Settings', ['General', 'Units & Formats', 'Audio & Speech', 'Maps', 'Video', 'View Items', 'About']),
        (
          'Vehicle',
          ['Overview', 'Payloads', 'Sensor calibration', 'Failsafes & safety', 'Flight modes', 'All parameters'],
        ),
      ]) {
        await _go(tester, space);
        for (final section in sections) {
          // The section list sits beside the page; it may scroll on 384 dp.
          await tester.scrollUntilVisible(
            find.text(section),
            80,
            scrollable: find.descendant(of: find.byKey(MasterDetail.listKey), matching: find.byType(Scrollable)).first,
          );
          await tester.pump();
          await tester.tap(find.text(section).first);
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull, reason: '$space → $section lays out on a landscape phone');
        }
      }
    });
  }

  for (final shown in const [true, false]) {
    testWidgets('Screen orientation option is ${shown ? 'shown on Android' : 'hidden on desktop'}', (tester) async {
      _landscapePhone(tester);
      await _pumpApp(tester, extra: [orientationOptionProvider.overrideWithValue(shown)]);
      await _go(tester, 'Settings');
      await _go(tester, 'General');
      expect(find.text('Screen orientation'), shown ? findsOneWidget : findsNothing);
      expect(find.text('UI scale'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Orientation choice persists and defaults to landscape', (tester) async {
    _landscapePhone(tester);
    final container = await _pumpApp(tester);
    expect(container.read(screenOrientationProvider), ScreenOrientationMode.landscape);
    container.read(screenOrientationProvider.notifier).set(ScreenOrientationMode.portrait);
    expect(container.read(screenOrientationProvider), ScreenOrientationMode.portrait);
  });

  testWidgets('Wide screens keep the side dock', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pumpApp(tester);
    expect(find.text('Exit'), findsOneWidget, reason: 'the side dock has Exit');
    expect(tester.getCenter(find.text('Fly').last).dx, lessThan(80));
  });
}
