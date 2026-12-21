/// Home-screen widget: Charge and today's session, without opening HUX.
///
/// Dart sends one small JSON snapshot to the phone; the widget draws it.
/// Android: HuxWidgetProvider.kt. iOS: the HuxWidget extension
/// (ios/HuxWidget/HuxWidget.swift), sharing data through an App Group.
///
/// On the home screen anyone near the phone can see it, so it carries only
/// Charge and the session name — never health records, medicines,
/// sleep stages or any other reading.
library;

import 'dart:convert';

import 'package:flutter/services.dart';

import '../meaning/hux_charge.dart';
import '../plans/today_verdict.dart';

class WidgetSnapshot {
  /// "64", or "—" while Charge is learning.
  final String charge;
  final String headline;

  /// "Full body B · Light", "Brisk 100", "Done today".
  final String session;

  /// Demo builds say so on the widget too.
  final bool demo;
  final DateTime at;

  const WidgetSnapshot({required this.charge, required this.headline, required this.session, this.demo = false, required this.at});

  static WidgetSnapshot from({HuxCharge? charge, required TodayVerdict verdict, bool demo = false, required DateTime now}) {
    final s = verdict.session;
    final session = switch (s.kind) {
      TodayKind.done => 'Done today',
      TodayKind.startSomething => 'Pick a plan',
      _ => s.light ? '${s.title} · Light' : s.title,
    };
    return WidgetSnapshot(
      charge: charge?.value == null ? '—' : '${charge!.value}',
      headline: verdict.headline,
      session: session,
      demo: demo,
      at: now,
    );
  }

  Map<String, Object?> toJson() => {
        'charge': charge,
        'headline': headline,
        'session': session,
        'demo': demo,
        'at': at.toUtc().toIso8601String(),
      };
}

class HomeWidgetBridge {
  static const _channel = MethodChannel('hux/widget');

  const HomeWidgetBridge._();

  /// Sends [s] to the widget. Never throws (no widget, old OS, tests).
  static Future<void> publish(WidgetSnapshot s) async {
    try {
      await _channel.invokeMethod<void>('update', jsonEncode(s.toJson()));
    } on PlatformException {
      // Widget not set up on this phone.
    } on MissingPluginException {
      // Tests and platforms without the widget.
    }
  }
}
