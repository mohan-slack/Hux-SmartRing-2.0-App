/// Files shared into HUX from other apps: "Share → HUX" on Android, and
/// "Open in HUX" / "Copy to HUX" on iPhone (WhatsApp, Files, Mail).
///
/// The native side (MainActivity.kt, AppDelegate.swift IncomingFilesPlugin)
/// copies each file into the app's private cache and keeps its path until
/// Dart takes it. Paths are only read on the phone; nothing is uploaded.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class IncomingFiles {
  IncomingFiles._();

  static const _channel = MethodChannel('hux/incoming');

  /// Bumped when a file arrives while the app is open.
  static final arrivals = ValueNotifier<int>(0);
  static bool _listening = false;

  static void listen() {
    if (_listening || !(Platform.isAndroid || Platform.isIOS)) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'arrived') arrivals.value++;
    });
  }

  /// Files waiting to be read, oldest first. Each is returned once.
  static Future<List<String>> take() async {
    if (!(Platform.isAndroid || Platform.isIOS)) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('take');
      return [for (final p in raw ?? const []) if (p is String && p.isNotEmpty) p];
    } catch (_) {
      return const [];
    }
  }

  /// Removes a copied file once it has been read (its pages are kept
  /// encrypted in Health Records, or discarded if the user cancels).
  static Future<void> discard(String path) async {
    try {
      await File(path).delete();
    } catch (_) {}
  }
}
