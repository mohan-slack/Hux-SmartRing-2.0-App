/// HUX Health-Store Adapter — the v1 LAUNCH data source
/// ----------------------------------------------------
/// Reads REAL data from Apple Health (iOS) / Health Connect (Android)
/// via the `health` package and maps it through health_mappers.dart
/// into the same [RingAdapter] contract every source implements.
/// Release builds use this by default (see main.dart): v1 ships without
/// the HUX ring, so there is no battery or buzz — [getRingInfo] reports
/// battery as unavailable and Home hides the ring card.
///
/// READ-ONLY: this adapter never requests write permissions and never
/// calls any of the `health` package's write* methods.
///
/// See health_mappers.dart's file-level doc comment for the SDNN vs
/// RMSSD warning and the stage-less-sleep caveat — both apply here.

import 'dart:async';
import 'dart:io';

import 'package:health/health.dart' as hk;

import '../ring_adapter.dart';
import '../ring_models.dart';
import '../health_sources.dart';
import 'health_kit_changes.dart';
import 'health_mappers.dart';

class HealthStoreRingAdapter implements RingAdapter {
  final hk.Health _health;

  final _connState = StreamController<RingConnectionState>.broadcast();

  /// No live feed concept for this adapter — health apps aren't a
  /// streaming source the way a BLE ring is. Kept open (never fed any
  /// events) so callers can still subscribe exactly like they would
  /// against [MockRingAdapter], per the shared [RingAdapter] contract.
  final _liveSnapshots = StreamController<HealthSnapshot>.broadcast();

  /// Same story as [_liveSnapshots]: no battery concept for a phone's
  /// health app, so this simply never emits.
  final _battery = StreamController<int>.broadcast();

  RingConnectionState _state = RingConnectionState.disconnected;

  /// How much earlier than `since` sleep data is fetched (see syncSince).
  static const sleepLookBack = Duration(hours: 18);

  /// Types turned into running totals per day — fetched from `since`.
  static Set<hk.HealthDataType> get _cumulativeTypes => {
        hk.HealthDataType.STEPS,
        hk.HealthDataType.ACTIVE_ENERGY_BURNED,
        _distanceType,
      };

  /// Walking distance: a different type per platform (both metres).
  static hk.HealthDataType get _distanceType =>
      Platform.isIOS ? hk.HealthDataType.DISTANCE_WALKING_RUNNING : hk.HealthDataType.DISTANCE_DELTA;

  /// After each sync: which app sent what, plus daily distance (see
  /// health_sources.dart). Optional; failures never affect the sync.
  final Future<void> Function(HealthSourceReport report)? onReport;

  /// Android only: where the Health Connect "changes" token for sleep
  /// is kept between syncs (see [sleepWindowStart]). Optional.
  final Future<String?> Function()? readChangesToken;
  final Future<void> Function(String? token)? writeChangesToken;

  /// iPhone only: what changed in Apple Health sleep since the last
  /// sync (see health_kit_changes.dart). Optional.
  final Future<SleepChanges?> Function()? iosSleepChanges;

  HealthStoreRingAdapter({
    hk.Health? health,
    this.onReport,
    this.readChangesToken,
    this.writeChangesToken,
    this.iosSleepChanges,
  })
      : _health = health ?? hk.Health();

  /// Health Connect keeps history readable for 30 days by default.
  static const maxCatchUp = Duration(days: 29);

  /// When a deleted night is reported, re-read this far back.
  static const deletionCatchUp = Duration(days: 7);

  /// Where sleep reading should start. Normally [since] minus the
  /// look-back; earlier when Health Connect reports a night that
  /// arrived late (a ring synced days after) or a deletion. Never more
  /// than [maxCatchUp] back.
  static DateTime sleepWindowStart({
    required DateTime since,
    required DateTime now,
    DateTime? earliestChange,
    bool hadDeletions = false,
  }) {
    final normal = since.subtract(sleepLookBack);
    var start = normal;
    if (earliestChange != null) {
      final e = earliestChange.subtract(const Duration(hours: 1));
      if (e.isBefore(start)) start = e;
    }
    if (hadDeletions) {
      final d = now.subtract(deletionCatchUp);
      if (d.isBefore(start)) start = d;
    }
    // The cap only limits how far a CHANGE widens the window; a normal
    // read (e.g. the very first sync) keeps its own start.
    if (!start.isBefore(normal)) return normal;
    final floor = now.subtract(maxCatchUp);
    if (!start.isBefore(floor)) return start;
    return floor.isBefore(normal) ? floor : normal;
  }

  /// Reads what changed in sleep since the last token: the earliest
  /// changed night and whether anything was deleted. Null = unknown
  /// (iOS, no token yet, expired, or an error): read as usual.
  Future<SleepChanges?> _sleepChanges() async {
    if (Platform.isIOS) {
      try {
        return await iosSleepChanges?.call();
      } catch (_) {
        return null;
      }
    }
    final read = readChangesToken;
    if (!Platform.isAndroid || read == null) return null;
    try {
      final saved = await read();
      if (saved == null || saved.isEmpty) return null;
      var token = saved;
      DateTime? earliest;
      final deletedIds = <String>{};
      for (var page = 0; page < 20; page++) {
        final r = await _health.getChanges(changesToken: token);
        if (r == null || r.changesTokenExpired) return null;
        for (final p in r.upsertedDataPoints) {
          if (earliest == null || p.dateFrom.isBefore(earliest)) earliest = p.dateFrom;
        }
        deletedIds.addAll(r.deletedRecordIds);
        token = r.nextChangesToken;
        if (!r.hasMore) break;
      }
      await writeChangesToken?.call(token);
      return (earliest: earliest, deleted: deletedIds.isNotEmpty, deletedIds: deletedIds);
    } catch (_) {
      return null;
    }
  }

  /// A fresh token after a full read, so the next sync can see changes.
  Future<void> _renewChangesToken() async {
    final write = writeChangesToken;
    if (!Platform.isAndroid || write == null) return;
    try {
      await write(await _health.getChangesToken(types: _sleepTypes.toList()));
    } catch (_) {
      // Without a token the next sync simply reads as usual.
    }
  }

  /// HRV type is platform-specific, not just differently-scaled data on
  /// a shared type (see the file-level HRV NOTE): querying
  /// HEART_RATE_VARIABILITY_RMSSD on Apple Health throws ("Not
  /// available on platform HealthPlatformType.appleHealth") rather than
  /// returning empty, and HealthKit doesn't expose RMSSD at all. Health
  /// Connect's equivalent is RMSSD. So this is the one type picked per
  /// platform rather than requested unconditionally like the rest.
  static hk.HealthDataType get _hrvType => Platform.isIOS
      ? hk.HealthDataType.HEART_RATE_VARIABILITY_SDNN
      : hk.HealthDataType.HEART_RATE_VARIABILITY_RMSSD;

  static List<hk.HealthDataType> get _readTypes => [
        hk.HealthDataType.HEART_RATE,
        _hrvType,
        hk.HealthDataType.BLOOD_OXYGEN,
        hk.HealthDataType.STEPS,
        // BODY_TEMPERATURE is deliberately NOT read in v1: nothing on
        // screen shows it and the privacy notice doesn't list it (Health
        // Connect review rejects unused permissions).
        hk.HealthDataType.RESPIRATORY_RATE,
        hk.HealthDataType.ACTIVE_ENERGY_BURNED,
        _distanceType,
        hk.HealthDataType.SLEEP_ASLEEP,
        hk.HealthDataType.SLEEP_AWAKE,
        hk.HealthDataType.SLEEP_DEEP,
        hk.HealthDataType.SLEEP_LIGHT,
        hk.HealthDataType.SLEEP_REM,
        // A plain manually-entered sleep span in Apple Health (no
        // sleep-tracking app/Watch involved) writes ONLY this type —
        // see health_mappers.dart's _stageFor doc comment. Without
        // requesting/querying it, the simulator's manual-Health-data
        // verification trick (README) would silently see zero nights.
        hk.HealthDataType.SLEEP_IN_BED,
      ];

  static const _sleepTypes = {
    hk.HealthDataType.SLEEP_ASLEEP,
    hk.HealthDataType.SLEEP_AWAKE,
    hk.HealthDataType.SLEEP_DEEP,
    hk.HealthDataType.SLEEP_LIGHT,
    hk.HealthDataType.SLEEP_REM,
    hk.HealthDataType.SLEEP_IN_BED,
  };

  void _setState(RingConnectionState s) {
    _state = s;
    _connState.add(s);
  }

  @override
  Stream<RingConnectionState> get connectionState => _connState.stream;

  @override
  Stream<HealthSnapshot> get liveSnapshots => _liveSnapshots.stream;

  @override
  Stream<int> get batteryPercent => _battery.stream;

  @override
  Future<RingInfo> connect({Duration timeout = const Duration(seconds: 30)}) async {
    _setState(RingConnectionState.scanning);

    bool granted;
    try {
      // Inside the try: a configure() failure must surface as a
      // RingConnectionException like any other "can't reach health app".
      await _health.configure();
      _setState(RingConnectionState.connecting);
      granted = await _health.requestAuthorization(_readTypes);
    } catch (_) {
      _setState(RingConnectionState.disconnected);
      throw const RingConnectionException(
          "Couldn't reach your health app. Make sure it's set up on this "
          'device and try again.',
          retryable: false);
    }

    // NOTE: on iOS, HealthKit will not disclose per-type grant status
    // for privacy reasons — `granted` here only confirms the
    // permission sheet was shown without error, not that every type
    // was actually allowed. A sync can still come back with gaps for
    // types the user quietly denied; that reads the same as any other
    // missing reading (null is normal, per this app's usual contract).
    if (!granted) {
      _setState(RingConnectionState.disconnected);
      throw const RingConnectionException(
          "Health data access wasn't granted. You can turn it on in your "
          'health app\'s settings and try again.',
          retryable: false);
    }

    _setState(RingConnectionState.connected);
    return getRingInfo();
  }

  @override
  Future<void> disconnect() async {
    _setState(RingConnectionState.disconnected);
  }

  @override
  Future<SyncResult> syncSince(DateTime since) async {
    if (_state != RingConnectionState.connected) {
      throw const RingConnectionException('Cannot sync: not connected');
    }
    _setState(RingConnectionState.syncing);
    final now = DateTime.now();

    // Queried one type at a time, not as one batched call: some
    // (type, platform) combinations throw rather than returning empty
    // — HEART_RATE_VARIABILITY_RMSSD on Apple Health does exactly
    // this ("Not available on platform HealthPlatformType.appleHealth")
    // even though _hrvType already avoids requesting it there. A
    // single unsupported or quietly-denied type must not take down
    // the rest of the sync.
    // Sleep (and the HR/HRV/SpO2/breathing averaged over it) is fetched
    // from further back than steps/energy: a night that STARTED before
    // `since` must come back whole. Starting at `since` returned only
    // its tail (e.g. 06:30–07:00), and that fragment then replaced the
    // full stored night. Steps/energy stay at `since` (local midnight)
    // because they're rebuilt as running totals per day.
    final changes = await _sleepChanges();
    final sleepSince = sleepWindowStart(
      since: since,
      now: now,
      earliestChange: changes?.earliest,
      hadDeletions: changes?.deleted ?? false,
    );
    final points = <hk.HealthDataPoint>[];
    for (final type in _readTypes) {
      try {
        points.addAll(await _health.getHealthDataFromTypes(
          types: [type],
          startTime: _cumulativeTypes.contains(type) ? since : sleepSince,
          endTime: now,
        ));
      } catch (e) {
        // Dev-tool logging only, not user-facing.
        // ignore: avoid_print
        print('HealthStoreRingAdapter: skipping ${type.name} — $e');
      }
    }

    List<hk.HealthDataPoint> byType(hk.HealthDataType type) =>
        points.where((p) => p.type == type).toList();

    final report = onReport;
    if (report != null) {
      try {
        await report(_sourceReport(points, now, since));
      } catch (_) {
        // A bonus summary: never fail the sync over it.
      }
    }

    final hrPoints = byType(hk.HealthDataType.HEART_RATE);
    final hrvPoints = byType(_hrvType);
    final spo2Points = byType(hk.HealthDataType.BLOOD_OXYGEN);
    // A sample that STARTED before `since` (e.g. 23:55–00:05) would land
    // in the previous day as a tiny partial total and overwrite that
    // day's real one — drop it; the previous sync already counted it.
    List<hk.HealthDataPoint> fromSince(hk.HealthDataType type) =>
        byType(type).where((p) => !p.dateFrom.isBefore(since)).toList();
    final stepPoints = fromSince(hk.HealthDataType.STEPS);
    final tempPoints = byType(hk.HealthDataType.BODY_TEMPERATURE);
    final respRatePoints = byType(hk.HealthDataType.RESPIRATORY_RATE);
    final activeEnergyPoints = fromSince(hk.HealthDataType.ACTIVE_ENERGY_BURNED);
    final sleepPoints = points.where((p) => _sleepTypes.contains(p.type)).toList();

    // NOTE: no mapStress call here, and HealthSnapshot.stressIndex is
    // left at its default null for every mapped snapshot — neither
    // Apple Health nor Health Connect gives this dev adapter an honest
    // stress reading, and fabricating one would violate the DEMO/DEV
    // banner's promise that this data is real. HUX's own derived stress
    // (from HRV depression) is computed in MeaningEngine instead.
    final snapshots = mergeSnapshots([
      mapHrSamples(hrPoints),
      mapHrvSamples(hrvPoints),
      mapSpo2(spo2Points),
      mapSteps(stepPoints),
      mapBodyTemp(tempPoints),
      mapRespiratoryRate(respRatePoints),
      mapActiveEnergy(activeEnergyPoints),
    ]);

    final mappedSessions = mapSleepSessions(
      // Drop nights whose very first sample sits at the edge of the
      // look-back window: they may themselves be clipped.
      sleepPoints,
      clippedBefore: sleepSince.add(const Duration(minutes: 1)),
      hrPoints: hrPoints,
      hrvPoints: hrvPoints,
      spo2Points: spo2Points,
      tempPoints: tempPoints,
      respRatePoints: respRatePoints,
    );

    for (final mapped in mappedSessions) {
      if (!mapped.hadRealStages) {
        // Dev-tool logging only, not user-facing: lets whoever's
        // running this against their own health data notice why a
        // particular night's deep/REM looks thin.
        // ignore: avoid_print
        print('HealthStoreRingAdapter: night starting '
            '${mapped.session.bedtime} came from a stage-less source '
            '(no deep/REM breakdown) — mapped to a single light '
            'segment. Deep/REM will read as under-reported for this '
            'night.');
      }
    }

    if (changes == null) await _renewChangesToken();

    _setState(RingConnectionState.connected);
    return SyncResult(
      snapshots: snapshots,
      sleepSessions: [for (final mapped in mappedSessions) mapped.session],
      syncedUpTo: now,
      deletedSleepIds: changes?.deletedIds ?? const {},
    );
  }

  /// Who sent each kind of data in [points], and walking distance per day
  /// (from the one source with the most, like steps — never added up).
  HealthSourceReport _sourceReport(List<hk.HealthDataPoint> points, DateTime now, DateTime since) {
    HealthKind? kindOf(hk.HealthDataType t) {
      if (_sleepTypes.contains(t)) return HealthKind.sleep;
      if (t == _hrvType) return HealthKind.hrv;
      if (t == _distanceType) return HealthKind.distance;
      return switch (t) {
        hk.HealthDataType.HEART_RATE => HealthKind.heartRate,
        hk.HealthDataType.BLOOD_OXYGEN => HealthKind.spo2,
        hk.HealthDataType.RESPIRATORY_RATE => HealthKind.breathing,
        hk.HealthDataType.STEPS => HealthKind.steps,
        hk.HealthDataType.ACTIVE_ENERGY_BURNED => HealthKind.activeEnergy,
        _ => null,
      };
    }

    final counts = <HealthKind, Map<String, int>>{};
    final last = <HealthKind, DateTime>{};
    final distance = <String, Map<String, double>>{}; // day -> source -> metres
    for (final p in points) {
      final k = kindOf(p.type);
      if (k == null) continue;
      final src = HealthSourceReport.friendlySource(p.sourceName.isEmpty ? p.sourceId : p.sourceName);
      (counts[k] ??= {})[src] = (counts[k]![src] ?? 0) + 1;
      final l = last[k];
      if (l == null || p.dateTo.isAfter(l)) last[k] = p.dateTo;
      // Same rule as steps: a sample from before `since` would land as a
      // partial total on the previous day and overwrite the real one.
      if (k == HealthKind.distance && !p.dateFrom.isBefore(since)) {
        final v = p.value;
        if (v is hk.NumericHealthValue) {
          final day = HealthSourceReport.dayKey(p.dateFrom.toLocal());
          (distance[day] ??= {})[src] = (distance[day]![src] ?? 0) + v.numericValue.toDouble();
        }
      }
    }
    return HealthSourceReport(
      kinds: {
        for (final e in counts.entries)
          e.key: KindSources(
            (e.value.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).map((x) => x.key).toList(),
            last[e.key],
          ),
      },
      distanceByDay: {
        for (final e in distance.entries) e.key: e.value.values.reduce((a, b) => a > b ? a : b),
      },
      checkedAt: now,
    );
  }

  @override
  Future<void> vibrate() async {
    // No vibration concept for a phone reading its own health app.
  }

  @override
  Future<RingInfo> getRingInfo() async => RingInfo(
        deviceId: 'health-app',
        name: Platform.isAndroid ? 'Health Connect' : 'Apple Health',
        firmwareVersion: Platform.isAndroid ? 'healthconnect' : 'healthkit',
        // -1 = "no battery" (same sentinel the BLE adapter uses): Home
        // only shows the ring card when a real battery reading exists.
        batteryPercent: -1,
      );

  @override
  Future<void> dispose() async {
    await _connState.close();
    await _liveSnapshots.close();
    await _battery.close();
  }
}
