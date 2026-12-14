// SPDX-License-Identifier: CC-BY-NC-4.0
// Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
// Author: Savita Pawar (SVPR94)
// Created: 2026
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'storage.dart';

/// How the app is held on Android. Landscape is the default, as in other
/// ground control stations; portrait (the compact phone layout) is opt-in.
enum ScreenOrientationMode { landscape, portrait }

/// Whether Settings → General offers the orientation choice: Android only
/// (desktop windows are not rotated). Overridden in tests.
final orientationOptionProvider = Provider<bool>((_) => Platform.isAndroid);

final class ScreenOrientationController extends Notifier<ScreenOrientationMode> {
  @override
  ScreenOrientationMode build() {
    final mode = ref.read(settingsStoreProvider).get<String>('screen_orientation') == 'portrait'
        ? ScreenOrientationMode.portrait
        : ScreenOrientationMode.landscape;
    applySystemUi(mode);
    return mode;
  }

  void set(ScreenOrientationMode mode) {
    state = mode;
    ref.read(settingsStoreProvider).set('screen_orientation', mode.name);
    applySystemUi(mode);
  }
}

final screenOrientationProvider = NotifierProvider<ScreenOrientationController, ScreenOrientationMode>(
  ScreenOrientationController.new,
);

/// Locks Android to [mode] (either way up) and sets the system bars:
/// landscape is full screen (bars appear on a swipe from the edge, like other
/// GCS apps on a phone), portrait keeps the status and navigation bars.
/// Also restores this after full-screen video. Does nothing off Android.
Future<void> applySystemUi(ScreenOrientationMode mode) async {
  if (!Platform.isAndroid) return;
  final landscape = mode == ScreenOrientationMode.landscape;
  await SystemChrome.setPreferredOrientations(
    landscape
        ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : const [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
  );
  await SystemChrome.setEnabledSystemUIMode(landscape ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
}
