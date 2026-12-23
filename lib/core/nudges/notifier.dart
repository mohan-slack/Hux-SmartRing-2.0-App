/// The only thing in HUX that talks to the OS notification system —
/// behind an interface so the rest of the app (and tests) never touch
/// the plugin directly.
library;

import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'notification_budget.dart';
import 'nudge_planner.dart';
import 'sit_planner.dart';

abstract class Notifier {
  Future<void> init();

  /// Asks the OS for permission (Android 13+, iOS). True when granted.
  Future<bool> requestPermission();

  Future<void> scheduleDaily(DailyNudge nudge);
  Future<void> scheduleWeekly(WeeklyNudge nudge);
  Future<void> scheduleOnce({required int id, required DateTime at, required String title, required String body});
  Future<void> cancel(int id);

  /// Removes every HUX reminder (used when data or the account is deleted).
  Future<void> cancelAll();
}

/// Optional extra: an alarm-like daily notification (own channel, soft
/// chime, on-the-minute when the phone allows it).
abstract class WakeNotifier {
  /// [chime] false = a quiet heads-up. Returns true when the phone will
  /// deliver it on the minute, false when it may run a few minutes late.
  Future<bool> scheduleWake(DailyNudge nudge, {required bool chime});
}

class LocalNotifier implements Notifier, WakeNotifier, PendingSource {
  static const _channelId = 'hux_nudges';
  static const _channelName = 'Gentle nudges';
  static const _channelDescription = 'Walk reminders and other small, helpful nudges';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      // White "H" silhouette (res/drawable-*/ic_stat_hux.png); Android
      // shows small icons as a single colour, tinted with [color].
      icon: 'ic_stat_hux',
      color: Color(0xFFF567B5), // HuxColors.accentPink
    ),
    iOS: DarwinNotificationDetails(),
  );

  // Medicines get their own channel so muting walk nudges never mutes a
  // dose, and iPhone "time-sensitive" so Focus / Do Not Disturb let them
  // through (needs the Time Sensitive capability in Runner.entitlements).
  static const _medicineDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'hux_medicines',
      'Medicines',
      channelDescription: 'Dose times for medicines you added in Health Records',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      visibility: NotificationVisibility.private,
      icon: 'ic_stat_hux',
      color: Color(0xFFF567B5),
    ),
    iOS: DarwinNotificationDetails(interruptionLevel: InterruptionLevel.timeSensitive),
  );

  static const _healthDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'hux_health',
      'Health reminders',
      channelDescription: 'Follow-up visits, medicine expiry and weekly check-ins',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      visibility: NotificationVisibility.private,
      icon: 'ic_stat_hux',
      color: Color(0xFFF567B5),
    ),
    iOS: DarwinNotificationDetails(interruptionLevel: InterruptionLevel.timeSensitive),
  );

  /// Follow-ups, medicine expiry and the weekly Face check: important, but
  /// not a dose.
  static bool isHealthReminder(int id) =>
      (id >= NudgeIds.followUpBase && id < NudgeIds.followUpBase + 5) ||
      (id >= NudgeIds.cabinetBase && id < NudgeIds.cabinetBase + 5) ||
      id == NudgeIds.faceCheck;

  /// Which Android channel a reminder id goes to (tested).
  static String channelIdFor(int id) => _medicineLike(id)
      ? 'hux_medicines'
      : isHealthReminder(id)
          ? 'hux_health'
          : _channelId;

  /// Reminders that must arrive on the minute when the phone allows it.
  static bool needsOnTime(int id) => _medicineLike(id) || isHealthReminder(id);

  static bool _medicineLike(int id) => NudgeIds.isMedicine(id) || id == NudgeIds.testReminder;

  static NotificationDetails _detailsFor(int id) => _medicineLike(id)
      ? _medicineDetails
      : isHealthReminder(id)
          ? _healthDetails
          : _details;

  /// Android 12+: whether "Alarms & reminders" is allowed, so medicine
  /// reminders arrive on the minute. Always true elsewhere.
  Future<bool> canDeliverOnTime() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    try {
      return await android.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android's "Alarms & reminders" setting for HUX. Returns whether
  /// it's allowed afterwards. Call only after explaining why.
  Future<bool> requestOnTime() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    try {
      await android.requestExactAlarmsPermission();
    } catch (_) {}
    return canDeliverOnTime();
  }

  /// Exact for medicines and health reminders when allowed; otherwise the
  /// phone may deliver a little late (Android batches inexact alarms).
  Future<AndroidScheduleMode> _modeFor(int id) async =>
      needsOnTime(id) && await canDeliverOnTime()
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

  @override
  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Most HUX users are in India; a sane fallback beats UTC.
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        // Monochrome small icon; kept from resource shrinking by res/raw/keep.xml.
        android: AndroidInitializationSettings('@drawable/ic_stat_hux'),
        // Don't prompt at launch — we ask only when the user turns a nudge on.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  /// The phone's time zone changed (travel): point scheduling at the new
  /// zone. Returns true when it changed, so callers re-set every reminder
  /// (a daily 8 AM dose should stay 8 AM local time).
  Future<bool> refreshTimeZone() async {
    await init();
    try {
      final id = (await FlutterTimezone.getLocalTimezone()).identifier;
      if (id == tz.local.name) return false;
      tz.setLocalLocation(tz.getLocation(id));
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, sound: true) ?? false;
    return false;
  }

  @override
  Future<void> scheduleDaily(DailyNudge nudge) async {
    await init();
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, nudge.at.hour, nudge.at.minute);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id: nudge.id,
      scheduledDate: next,
      notificationDetails: _detailsFor(nudge.id),
      // Walk nudges stay inexact (no special permission needed); medicines
      // are exact when "Alarms & reminders" is allowed.
      androidScheduleMode: await _modeFor(nudge.id),
      title: nudge.title,
      body: nudge.body,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static const _wakeDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'hux_wake',
      'Gentle wake alarm',
      channelDescription: 'A soft rising chime at the wake time you set',
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      // res/raw/hux_gentle_wake.ogg (kept by res/raw/keep.xml).
      sound: RawResourceAndroidNotificationSound('hux_gentle_wake'),
      audioAttributesUsage: AudioAttributesUsage.alarm,
      visibility: NotificationVisibility.public,
      icon: 'ic_stat_hux',
      color: Color(0xFFF567B5),
    ),
    iOS: DarwinNotificationDetails(presentSound: true),
  );

  static const _wakeQuietDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'hux_wake_quiet',
      'Wake heads-up',
      channelDescription: 'A silent note 10 minutes before your wake alarm',
      importance: Importance.low,
      priority: Priority.low,
      playSound: false,
      enableVibration: false,
      icon: 'ic_stat_hux',
      color: Color(0xFFF567B5),
    ),
    iOS: DarwinNotificationDetails(presentSound: false),
  );

  @override
  Future<bool> scheduleWake(DailyNudge nudge, {required bool chime}) async {
    await init();
    // On-the-minute timing needs the user's OK on Android 12+; without it
    // the alarm still fires, possibly a few minutes late.
    var exact = true;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      try {
        exact = await android.canScheduleExactNotifications() ?? false;
        if (!exact && chime) {
          await android.requestExactAlarmsPermission();
          exact = await android.canScheduleExactNotifications() ?? false;
        }
      } catch (_) {
        exact = false;
      }
    }
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, nudge.at.hour, nudge.at.minute);
    if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id: nudge.id,
      scheduledDate: next,
      notificationDetails: chime ? _wakeDetails : _wakeQuietDetails,
      androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      title: nudge.title,
      body: nudge.body,
      matchDateTimeComponents: DateTimeComponents.time,
    );
    return exact;
  }

  @override
  Future<void> scheduleWeekly(WeeklyNudge nudge) async {
    await init();
    final now = tz.TZDateTime.now(tz.local);
    var next = tz.TZDateTime(tz.local, now.year, now.month, now.day, nudge.at.hour, nudge.at.minute);
    while (next.weekday != nudge.weekday || !next.isAfter(now)) {
      next = next.add(const Duration(days: 1));
    }
    await _plugin.zonedSchedule(
      id: nudge.id,
      scheduledDate: next,
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: nudge.title,
      body: nudge.body,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  @override
  Future<void> scheduleOnce({required int id, required DateTime at, required String title, required String body}) async {
    await init();
    final when = tz.TZDateTime.from(at, tz.local);
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: when,
      notificationDetails: _detailsFor(id),
      androidScheduleMode: await _modeFor(id),
      title: title,
      body: body,
    );
  }

  @override
  Future<Set<int>> pendingIds() async {
    await init();
    return {for (final r in await _plugin.pendingNotificationRequests()) r.id};
  }

  @override
  Future<void> cancel(int id) async {
    await init();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }
}
