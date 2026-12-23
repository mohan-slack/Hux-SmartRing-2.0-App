/// Keeping medicine reminders alive on Android phones whose makers add
/// their own battery savers (most phones sold in India). Each brand hides
/// the switch in a different place; menu names also change between
/// versions, so steps are worded to survive small differences.
///
/// Pure Dart except [BatteryGuide.check] and [BatteryGuide.openSettings],
/// which use the hux/device channel (MainActivity.kt).
library;

import 'dart:io';

import 'package:flutter/services.dart';

enum PhoneMaker { xiaomi, vivo, oppoFamily, samsung, other }

class BatteryGuide {
  const BatteryGuide._();

  static const _channel = MethodChannel('hux/device');

  /// Maps Android's manufacturer string to a brand family.
  static PhoneMaker makerOf(String manufacturer) {
    final m = manufacturer.toLowerCase();
    if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) return PhoneMaker.xiaomi;
    if (m.contains('vivo') || m.contains('iqoo')) return PhoneMaker.vivo;
    if (m.contains('oppo') || m.contains('realme') || m.contains('oneplus')) return PhoneMaker.oppoFamily;
    if (m.contains('samsung')) return PhoneMaker.samsung;
    return PhoneMaker.other;
  }

  static String brandName(PhoneMaker p) => switch (p) {
        PhoneMaker.xiaomi => 'Xiaomi, Redmi or POCO',
        PhoneMaker.vivo => 'Vivo or iQOO',
        PhoneMaker.oppoFamily => 'Oppo, Realme or OnePlus',
        PhoneMaker.samsung => 'Samsung',
        PhoneMaker.other => 'your phone',
      };

  /// Steps to keep HUX reminders on. Menu names can differ slightly by
  /// version; the screen says so.
  static List<String> steps(PhoneMaker p) => switch (p) {
        PhoneMaker.xiaomi => const [
            'Settings → Apps → Manage apps → HUX → Autostart: on',
            'Same screen → Battery saver → No restrictions',
            'Open recent apps, hold HUX and tap the lock so it isn\'t cleared',
          ],
        PhoneMaker.vivo => const [
            'Settings → Battery → Background power consumption management → HUX → Allow',
            'Settings → Apps → Autostart (or i Manager → App manager) → HUX: on',
            'Open recent apps and lock HUX (pull its card down)',
          ],
        PhoneMaker.oppoFamily => const [
            'Settings → Apps → App management → HUX → Battery usage',
            'Turn on "Allow background activity" and "Allow auto launch"',
            'Open recent apps and lock HUX',
          ],
        PhoneMaker.samsung => const [
            'Settings → Apps → HUX → Battery → Unrestricted',
            'Settings → Battery → Background usage limits: make sure HUX isn\'t in "Sleeping" or "Deep sleeping" apps',
          ],
        PhoneMaker.other => const [
            'Settings → Apps → HUX → Battery → Unrestricted (or "Don\'t optimise")',
          ],
      };

  /// (maker, whether Android's own battery optimisation is already off for HUX).
  /// Null off Android or when the phone won't say.
  static Future<(PhoneMaker, bool)?> check() async {
    if (!Platform.isAndroid) return null;
    try {
      final maker = makerOf(await _channel.invokeMethod<String>('manufacturer') ?? '');
      final free = await _channel.invokeMethod<bool>('ignoringBatteryOptimizations') ?? false;
      return (maker, free);
    } catch (_) {
      return null;
    }
  }

  /// Opens the system battery-optimisation list (or HUX's app settings).
  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<bool>('openBatterySettings');
    } catch (_) {}
  }
}
