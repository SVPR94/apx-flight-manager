// SPDX-License-Identifier: CC-BY-NC-4.0
// Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
// Author: Savita Pawar (SVPR94)
// Created: 2026
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/tokens.dart';
import 'storage.dart';

/// Silver (daylight) or Graphite (night), remembered between runs.
final class AppearanceController extends Notifier<AlloyPalette> {
  @override
  AlloyPalette build() => ref.read(settingsStoreProvider).get<String>('appearance') == 'graphite'
      ? AlloyPalette.graphite
      : AlloyPalette.silver;

  void set(AlloyPalette p) {
    state = p;
    ref.read(settingsStoreProvider).set('appearance', p == AlloyPalette.graphite ? 'graphite' : 'silver');
  }
}

final appearanceProvider = NotifierProvider<AppearanceController, AlloyPalette>(AppearanceController.new);

/// UI scale (Settings → General): 1 is the designed size. Below 1 the panels,
/// text and icons shrink and more of the map shows; above 1 they grow.
/// Phones start smaller, since the layout was drawn for tablets and desktops.
final class UiScaleController extends Notifier<double> {
  static const min = 0.6, max = 1.4, step = 0.05;

  /// The starting scale: 85 % on Android (phones and tablets alike), 100 % elsewhere.
  static double get platformDefault => Platform.isAndroid ? 0.85 : 1.0;

  @override
  double build() {
    final saved = ref.read(settingsStoreProvider).get<num>('ui_scale')?.toDouble();
    return (saved ?? platformDefault).clamp(min, max);
  }

  void set(double v) {
    state = ((v / step).round() * step).clamp(min, max);
    ref.read(settingsStoreProvider).set('ui_scale', state);
  }
}

final uiScaleProvider = NotifierProvider<UiScaleController, double>(UiScaleController.new);
