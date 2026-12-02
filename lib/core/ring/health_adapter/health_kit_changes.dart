/// iPhone: what changed in Apple Health sleep since the last sync, from
/// a HealthKit anchored query in AppDelegate.swift (hux/health_changes).
/// Android uses Health Connect change tokens instead (in the adapter).
library;

import 'package:flutter/services.dart';

class HealthKitChanges {
  const HealthKitChanges._();
  static const _channel = MethodChannel('hux/health_changes');

  /// Earliest changed sleep start and whether anything was deleted, or
  /// null when unknown (first call, error, not an iPhone): read as usual.
  static Future<({DateTime? earliest, bool deleted})?> sleep() async {
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('sleepChanges');
      return parse(r);
    } catch (_) {
      return null;
    }
  }

  /// Pure: turns the native reply into the record. Visible for tests.
  static ({DateTime? earliest, bool deleted})? parse(Map<String, Object?>? r) {
    if (r == null || r['first'] == true) return null;
    final ms = r['earliestMs'];
    return (
      earliest: ms is int ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true) : null,
      deleted: r['deleted'] == true,
    );
  }
}
