/// A real wake alarm through Apple's AlarmKit (iOS 26+): it rings like
/// the Clock app, through Silent mode and Focus, with a system Stop
/// button on the Lock Screen.
///
/// Everywhere else (Android, older iPhones, permission refused) HUX
/// falls back to the alarm-style notification in LocalNotifier.
///
/// Native side: ios/Runner/AppDelegate.swift (WakeAlarmChannel).
library;

import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import 'nudge_planner.dart';

abstract class SystemAlarm {
  /// True when the system alarm can be used. [ask] true may show the
  /// one-time permission prompt; false never prompts (app start).
  Future<bool> ready({required bool ask});

  /// Replaces any HUX alarm with one ringing every day at [at].
  /// False when the system refused it.
  Future<bool> scheduleDaily(TimeOfDayHm at, String title);

  /// Removes every HUX system alarm.
  Future<void> cancelAll();
}

/// Used where AlarmKit does not exist (Android, tests).
class NoSystemAlarm implements SystemAlarm {
  const NoSystemAlarm();

  @override
  Future<bool> ready({required bool ask}) async => false;

  @override
  Future<bool> scheduleDaily(TimeOfDayHm at, String title) async => false;

  @override
  Future<void> cancelAll() async {}
}

class AlarmKitAlarm implements SystemAlarm {
  static const _channel = MethodChannel('hux/wakealarm');

  const AlarmKitAlarm();

  /// AlarmKit on iOS, nothing elsewhere.
  static SystemAlarm forPlatform() => Platform.isIOS ? const AlarmKitAlarm() : const NoSystemAlarm();

  @override
  Future<bool> ready({required bool ask}) async {
    try {
      return await _channel.invokeMethod<bool>('ready', {'ask': ask}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> scheduleDaily(TimeOfDayHm at, String title) async {
    try {
      return await _channel.invokeMethod<bool>('scheduleDaily', {
            'hour': at.hour,
            'minute': at.minute,
            'title': title,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _channel.invokeMethod<void>('cancelAll');
    } on PlatformException {
      // nothing scheduled or AlarmKit missing
    } on MissingPluginException {
      // older iOS / tests
    }
  }
}
