/// iPhone: what changed in Apple Health sleep since the last sync, from
/// a HealthKit anchored query in AppDelegate.swift (hux/health_changes).
/// Android uses Health Connect change tokens instead (in the adapter).
library;

import 'package:flutter/services.dart';

/// What changed in sleep since the last sync: the earliest new/edited
/// sample, and the ids of deleted samples (so their nights can go).
typedef SleepChanges = ({DateTime? earliest, bool deleted, Set<String> deletedIds});

class HealthKitChanges {
  const HealthKitChanges._();
  static const _channel = MethodChannel('hux/health_changes');

  /// Earliest changed sleep start and whether anything was deleted, or
  /// null when unknown (first call, error, not an iPhone): read as usual.
  static Future<SleepChanges?> sleep() async {
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('sleepChanges');
      return parse(r);
    } catch (_) {
      return null;
    }
  }

  /// "As soon as last night arrives" (iPhone): HUX is woken by Apple
  /// Health when a new night lands and sends the morning note then.
  static Future<bool> arrivalNote() async {
    try {
      return await _channel.invokeMethod<bool>('arrivalNote') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Turns it on or off; on asks for notification permission. Returns
  /// whether it is on afterwards.
  static Future<bool> setArrivalNote(bool on) async {
    try {
      return await _channel.invokeMethod<bool>('setArrivalNote', {'on': on}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Pure: turns the native reply into the record. Visible for tests.
  static SleepChanges? parse(Map<String, Object?>? r) {
    if (r == null || r['first'] == true) return null;
    final ms = r['earliestMs'];
    final ids = r['deletedIds'];
    return (
      earliest: ms is int ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true) : null,
      deleted: r['deleted'] == true,
      deletedIds: {if (ids is List) for (final x in ids) if (x is String) x},
    );
  }
}
