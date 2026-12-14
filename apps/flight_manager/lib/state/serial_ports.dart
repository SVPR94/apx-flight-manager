// SPDX-License-Identifier: CC-BY-NC-4.0
// Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
// Author: Savita Pawar (SVPR94)
// Created: 2026
import 'dart:async';
import 'dart:io';

import 'package:apx_link/apx_link.dart';
import 'package:flutter/services.dart';

const _methods = MethodChannel('apx/usb_serial');
const _events = EventChannel('apx/usb_serial/input');

/// USB-OTG serial on Android, backed by usb-serial-for-android through
/// UsbSerialBridge.kt (CDC-ACM, FTDI, CP210x, CH34x, PL2303).
/// Port names are USB device paths such as `/dev/bus/usb/001/002`.
final class AndroidUsbSerialPortAdapter implements SerialPortAdapter {
  final _input = StreamController<Uint8List>.broadcast();
  StreamSubscription<dynamic>? _sub;

  @override
  Stream<Uint8List> get input => _input.stream;

  @override
  Future<void> open(String port, int baudRate) async {
    // Listen before opening so the first bytes are not lost.
    _sub = _events.receiveBroadcastStream().listen(
      (data) => _input.add(data as Uint8List),
      onError: (Object e) => _input.addError(e is PlatformException ? (e.message ?? e.code) : e),
      onDone: () {
        if (!_input.isClosed) _input.close();
      },
    );
    try {
      await _methods.invokeMethod<void>('open', {'port': port, 'baudRate': baudRate});
    } on PlatformException catch (e) {
      await close();
      throw FileSystemException(e.message ?? e.code, port);
    }
  }

  @override
  Future<void> write(Uint8List data) => _methods.invokeMethod<void>('write', data);

  @override
  Future<void> close() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await _methods.invokeMethod<void>('close');
    } on PlatformException catch (_) {}
  }
}

final class AndroidUsbSerialPortEnumerator implements SerialPortEnumerator {
  const AndroidUsbSerialPortEnumerator();

  @override
  Future<List<SerialPortInfo>> list() async {
    final raw = await _methods.invokeListMethod<Map<Object?, Object?>>('list') ?? const [];
    return [
      for (final m in raw)
        SerialPortInfo(
          m['name']! as String,
          description: (m['description'] as String?) ?? '',
          vendorId: m['vendorId'] as int?,
          productId: m['productId'] as int?,
        ),
    ];
  }
}

/// The serial adapter for this platform.
SerialPortAdapter platformSerialAdapter() =>
    Platform.isAndroid ? AndroidUsbSerialPortAdapter() : PosixSerialPortAdapter();

/// The serial port enumerator for this platform.
SerialPortEnumerator platformSerialEnumerator() =>
    Platform.isAndroid ? const AndroidUsbSerialPortEnumerator() : const PosixSerialPortEnumerator();
