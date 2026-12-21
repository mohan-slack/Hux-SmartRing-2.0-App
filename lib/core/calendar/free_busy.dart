/// Calendar free/busy: when the user is busy today, so Today's verdict
/// can say when the session fits ("Free 6:30–7:15 pm").
///
/// Privacy, by design:
///  * Off until the user turns it on (Why this? sheet) and grants access.
///  * Native code returns start and end times only. Android asks the
///    calendar provider for BEGIN, END, ALL_DAY and AVAILABILITY columns
///    and never for TITLE, location, notes or attendees. iOS reads the
///    same four facts from each event and sends nothing else to Dart.
///  * Busy times live in memory for the day's verdict. Never stored,
///    never sent off the phone, never in analytics.
///  * All-day events, events marked free, cancelled events and invites
///    the user declined don't count as busy.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../storage/health_store.dart';

/// One busy stretch. No title, no place: only when.
@immutable
class BusyBlock {
  final DateTime start;
  final DateTime end;

  const BusyBlock(this.start, this.end);

  @override
  bool operator ==(Object other) => other is BusyBlock && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// A free stretch in the user's day.
@immutable
class FreeWindow {
  final DateTime start;
  final DateTime end;

  const FreeWindow(this.start, this.end);

  Duration get length => end.difference(start);

  /// "6:30–7:15 pm" or "11:40 am–12:30 pm".
  String get label {
    final a = clockLabel(start), b = clockLabel(end);
    final sameHalf = (start.hour < 12) == (end.hour < 12);
    return sameHalf ? '${a.replaceAll(RegExp(r' [ap]m$'), '')}–$b' : '$a–$b';
  }

  @override
  bool operator ==(Object other) => other is FreeWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// "7 am", "6:30 pm".
String clockLabel(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute == 0 ? '' : ':${t.minute.toString().padLeft(2, '0')}';
  return '$h$m ${t.hour < 12 ? 'am' : 'pm'}';
}

class FreeBusy {
  const FreeBusy._();

  /// The waking part of the day HUX suggests within.
  static const dayStartHour = 6;
  static const dayEndHour = 21; // 9 pm

  /// A short buffer around meetings, to change and get there.
  static const buffer = Duration(minutes: 10);

  /// Free windows today from [now] (rounded up to 5 minutes) to 9 pm.
  static List<FreeWindow> windows(List<BusyBlock> busy, DateTime now) {
    final dayStart = DateTime(now.year, now.month, now.day, dayStartHour);
    final dayEnd = DateTime(now.year, now.month, now.day, dayEndHour);
    var from = now.isAfter(dayStart) ? _roundUp5(now) : dayStart;
    if (!from.isBefore(dayEnd)) return const [];

    final blocks = [
      for (final b in busy)
        if (b.end.isAfter(b.start)) BusyBlock(b.start.subtract(buffer), b.end.add(buffer)),
    ]..sort((a, b) => a.start.compareTo(b.start));

    final out = <FreeWindow>[];
    for (final b in blocks) {
      if (!b.end.isAfter(from)) continue;
      if (!b.start.isBefore(dayEnd)) break;
      if (b.start.isAfter(from)) out.add(FreeWindow(from, b.start));
      if (b.end.isAfter(from)) from = b.end;
      if (!from.isBefore(dayEnd)) return out;
    }
    if (from.isBefore(dayEnd)) out.add(FreeWindow(from, dayEnd));
    return out;
  }

  /// [free] with the stretch [from]..[to] cut out (hot hours, a fast).
  static List<FreeWindow> without(List<FreeWindow> free, DateTime from, DateTime to) => [
        for (final w in free) ...[
          if (w.start.isBefore(from)) FreeWindow(w.start, w.end.isBefore(from) ? w.end : from),
          if (w.end.isAfter(to)) FreeWindow(w.start.isAfter(to) ? w.start : to, w.end),
        ],
      ];

  /// The first window that fits [minutes], trimmed to that length.
  static FreeWindow? firstFit(List<FreeWindow> free, int minutes) {
    final need = Duration(minutes: minutes);
    for (final w in free) {
      if (w.length >= need) return FreeWindow(w.start, w.start.add(need));
    }
    return null;
  }

  static DateTime _roundUp5(DateTime t) {
    final base = DateTime(t.year, t.month, t.day, t.hour, t.minute);
    final extra = (5 - base.minute % 5) % 5;
    final r = base.add(Duration(minutes: extra));
    return r.isBefore(t) ? r.add(const Duration(minutes: 5)) : r;
  }
}

/// The user's switch: "Find a free time in my calendar" (off by default).
class CalendarPrefs {
  static const key = 'calendar_free_busy';

  const CalendarPrefs._();

  static Future<bool> on(HealthStore store) async {
    try {
      return await store.readSetting(key) == 'yes';
    } catch (_) {
      return false;
    }
  }

  static Future<void> set(HealthStore store, bool on) => store.writeSetting(key, on ? 'yes' : 'no');
}

/// Reads busy times from the phone's calendar.
abstract class CalendarAccess {
  /// Whether HUX may read the calendar; [ask] shows the system prompt.
  Future<bool> ready({bool ask = false});

  /// Busy blocks overlapping [from]..[to]. Empty when not allowed.
  Future<List<BusyBlock>> busy(DateTime from, DateTime to);
}

class NoCalendar implements CalendarAccess {
  const NoCalendar();

  @override
  Future<bool> ready({bool ask = false}) async => false;

  @override
  Future<List<BusyBlock>> busy(DateTime from, DateTime to) async => const [];
}

/// Fixed busy times for demo mode (HUX_SOURCE=mock): a 9:30 stand-up,
/// a lunch meeting and an afternoon block. No real calendar is read.
class DemoCalendar implements CalendarAccess {
  final DateTime Function() now;

  const DemoCalendar({this.now = DateTime.now});

  @override
  Future<bool> ready({bool ask = false}) async => true;

  @override
  Future<List<BusyBlock>> busy(DateTime from, DateTime to) async {
    final d = now();
    DateTime at(int h, int m) => DateTime(d.year, d.month, d.day, h, m);
    return [
      BusyBlock(at(9, 30), at(10, 0)),
      BusyBlock(at(12, 30), at(13, 30)),
      BusyBlock(at(14, 0), at(17, 30)),
    ];
  }
}

/// hux/calendar: MainActivity.kt (CalendarContract.Instances) and
/// AppDelegate.swift (EventKit).
class PhoneCalendar implements CalendarAccess {
  static const _channel = MethodChannel('hux/calendar');

  const PhoneCalendar();

  @override
  Future<bool> ready({bool ask = false}) async {
    try {
      return await _channel.invokeMethod<bool>('ready', {'ask': ask}) ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<BusyBlock>> busy(DateTime from, DateTime to) async {
    try {
      final raw = await _channel.invokeListMethod<Object?>('busy', {
        'from': from.millisecondsSinceEpoch,
        'to': to.millisecondsSinceEpoch,
      });
      return parse(raw ?? const []);
    } catch (_) {
      return const [];
    }
  }

  /// [[startMs, endMs], ...] from native. Anything else is ignored.
  @visibleForTesting
  static List<BusyBlock> parse(List<Object?> raw) => [
        for (final r in raw)
          if (r is List && r.length == 2 && r[0] is int && r[1] is int)
            BusyBlock(
              DateTime.fromMillisecondsSinceEpoch(r[0] as int),
              DateTime.fromMillisecondsSinceEpoch(r[1] as int),
            ),
      ];
}
