/// SQLite implementation of [HealthStore].
/// ----------------------------------------
/// Schema decisions, recorded so nobody has to reverse-engineer them:
///
/// - `snapshots.ts` (epoch milliseconds, UTC) is the PRIMARY KEY.
///   That single choice makes saving idempotent at the database level:
///   duplicates cannot exist, no application-side dedupe code to get
///   wrong.
/// - Sleep sessions are unique on `bedtime`. Replacing a session
///   deletes and re-inserts its segments in one transaction, so a
///   reader can never observe a half-written night.
/// - All times are stored as UTC epoch ms and converted at the edges.
///   Timezones are a display concern, not a storage concern.
/// - `meta` is a tiny key-value table for the sync watermark and any
///   future flags. Not a dumping ground.

import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../modes/mode.dart';
import '../ring/ring_models.dart';
import 'health_store.dart';

class SqliteHealthStore implements HealthStore {
  final Database _db;

  SqliteHealthStore._(this._db);

  /// Schema history:
  /// v1 — snapshots, sleep_sessions, sleep_segments, meta.
  /// v2 — added mode_state (event modes: Big Day, Shaadi, Exam Season).
  /// v3 — added resp_rate/active_kcal/stress to snapshots and
  ///      avg_resp_rate to sleep_sessions (respiratory rate, active
  ///      calories, stress — see ring_models.dart). All new columns
  ///      default to NULL for existing rows; nothing else changes.
  ///
  /// Lifestyle modes (Night Shift, Fasting) added later reuse this same
  /// v2 `mode_state` table — it's already `(mode_id TEXT PRIMARY KEY,
  /// json TEXT)`, so a lifestyle mode is just a row under its own
  /// [LifestyleModeId] key, disjoint from the [ModeId] keys event modes
  /// use. No new column, no new table, no version bump.
  static const _schemaVersion = 5;

  /// Event-mode keys in the shared `mode_state` table — used to scope
  /// [saveModeState]/[loadModeState]/[clearModeState] so they only ever
  /// touch the (at most one) active EVENT mode, never a lifestyle row.
  static final List<String> _eventModeIds =
      ModeId.values.map((m) => m.name).toList(growable: false);

  static String get _eventModeIdPlaceholders =>
      List.filled(_eventModeIds.length, '?').join(',');

  /// Opens (and if needed creates) the database at [path].
  /// Pass an in-memory path in tests via sqflite_common_ffi.
  static Future<SqliteHealthStore> open(String path,
      {DatabaseFactory? factory}) async {
    final dbFactory = factory ?? databaseFactory;
    final db = await dbFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _createSchema,
        onUpgrade: _onUpgrade,
      ),
    );
    return SqliteHealthStore._(db);
  }

  static Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE snapshots (
        ts INTEGER PRIMARY KEY,
        hr INTEGER,
        hrv INTEGER,
        spo2 INTEGER,
        temp REAL,
        steps INTEGER,
        resp_rate INTEGER,
        active_kcal INTEGER,
        stress INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE sleep_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bedtime INTEGER NOT NULL UNIQUE,
        wake_time INTEGER NOT NULL,
        avg_hr INTEGER,
        avg_hrv INTEGER,
        min_spo2 INTEGER,
        avg_temp REAL,
        avg_resp_rate REAL,
        hrv_source TEXT,
        source_ids TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE sleep_segments (
        session_id INTEGER NOT NULL
          REFERENCES sleep_sessions(id) ON DELETE CASCADE,
        start_ts INTEGER NOT NULL,
        end_ts INTEGER NOT NULL,
        stage TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_segments_session ON sleep_segments(session_id)');
    await db.execute('''
      CREATE TABLE meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await _createModeStateTable(db);
  }

  static Future<void> _createModeStateTable(Database db) async {
    await db.execute('''
      CREATE TABLE mode_state (
        mode_id TEXT PRIMARY KEY,
        json TEXT NOT NULL
      )
    ''');
  }

  /// Migrations run in order; each `if` is a one-way step so opening a
  /// very old database still walks every version in between. v1->v2
  /// only ADDS a table — existing snapshots/sessions/watermark are
  /// never touched, see sqlite_health_store_test.dart for the proof.
  /// v2->v3 only ADDS columns, defaulting to NULL for every existing
  /// row — same "nothing breaks" guarantee.
  static Future<void> _onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createModeStateTable(db);
    }
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE snapshots ADD COLUMN resp_rate INTEGER');
      await db.execute('ALTER TABLE snapshots ADD COLUMN active_kcal INTEGER');
      await db.execute('ALTER TABLE snapshots ADD COLUMN stress INTEGER');
      await db.execute(
          'ALTER TABLE sleep_sessions ADD COLUMN avg_resp_rate REAL');
    }
    if (oldVersion < 4) {
      // v3->v4: which app the night's HRV came from (NULL for old rows).
      await db.execute('ALTER TABLE sleep_sessions ADD COLUMN hrv_source TEXT');
    }
    if (oldVersion < 5) {
      // v4->v5: the source app's sample ids per night (for deletions).
      await db.execute('ALTER TABLE sleep_sessions ADD COLUMN source_ids TEXT');
    }
  }

  // ---- snapshots ----------------------------------------------------

  @override
  Future<int> saveSnapshots(List<HealthSnapshot> snapshots) async {
    if (snapshots.isEmpty) return 0;
    // Merge per column, don't replace the whole row: a re-fetched
    // overlap bucket that is missing a metric must not blank out a value
    // already stored. A NEW non-null value still wins (the ring is the
    // source of truth). Two statements instead of SQLite UPSERT because
    // UPSERT needs SQLite 3.24+, newer than Android 8-10 ship.
    final batch = _db.batch();
    for (final s in snapshots) {
      final ts = s.timestamp.toUtc().millisecondsSinceEpoch;
      batch.insert('snapshots', {'ts': ts},
          conflictAlgorithm: ConflictAlgorithm.ignore);
      batch.rawUpdate('''
        UPDATE snapshots SET
          hr = COALESCE(?, hr),
          hrv = COALESCE(?, hrv),
          spo2 = COALESCE(?, spo2),
          temp = COALESCE(?, temp),
          steps = COALESCE(?, steps),
          resp_rate = COALESCE(?, resp_rate),
          active_kcal = COALESCE(?, active_kcal),
          stress = COALESCE(?, stress)
        WHERE ts = ?
      ''', [
        s.heartRateBpm,
        s.hrvMs,
        s.spo2Percent,
        s.skinTempCelsius,
        s.steps,
        s.respiratoryRateBrpm,
        s.activeEnergyKcal,
        s.stressIndex,
        ts,
      ]);
    }
    await batch.commit(noResult: true);
    return snapshots.length;
  }

  HealthSnapshot _snapshotFromRow(Map<String, Object?> r) => HealthSnapshot(
        timestamp: DateTime.fromMillisecondsSinceEpoch(r['ts'] as int,
            isUtc: true),
        heartRateBpm: r['hr'] as int?,
        hrvMs: r['hrv'] as int?,
        spo2Percent: r['spo2'] as int?,
        skinTempCelsius: (r['temp'] as num?)?.toDouble(),
        steps: r['steps'] as int?,
        respiratoryRateBrpm: r['resp_rate'] as int?,
        activeEnergyKcal: r['active_kcal'] as int?,
        stressIndex: r['stress'] as int?,
      );

  @override
  Future<List<HealthSnapshot>> snapshotsBetween(
      DateTime from, DateTime to) async {
    final rows = await _db.query(
      'snapshots',
      where: 'ts >= ? AND ts < ?',
      whereArgs: [
        from.toUtc().millisecondsSinceEpoch,
        to.toUtc().millisecondsSinceEpoch,
      ],
      orderBy: 'ts ASC',
    );
    return rows.map(_snapshotFromRow).toList();
  }

  @override
  Future<HealthSnapshot?> latestSnapshot() async {
    final rows = await _db.query('snapshots', orderBy: 'ts DESC', limit: 1);
    return rows.isEmpty ? null : _snapshotFromRow(rows.first);
  }

  // ---- sleep --------------------------------------------------------

  @override
  Future<int> saveSleepSessions(List<SleepSession> sessions) async {
    if (sessions.isEmpty) return 0;
    var saved = 0;
    await _db.transaction((txn) async {
      for (final session in sessions) {
        final bedtimeMs = session.bedtime.toUtc().millisecondsSinceEpoch;
        final wakeMs = session.wakeTime.toUtc().millisecondsSinceEpoch;

        // Never let a FRAGMENT replace a whole night: if a stored night
        // overlapping this one is longer and this one sits inside it
        // (a re-sync that only saw the tail of the night), keep the
        // stored one. A longer or different night still replaces it.
        final overlapping = await txn.query('sleep_sessions',
            columns: ['bedtime', 'wake_time'],
            where: 'bedtime = ? OR (bedtime < ? AND wake_time > ?)',
            whereArgs: [bedtimeMs, wakeMs, bedtimeMs]);
        const slackMs = 5 * 60 * 1000;
        final isFragment = overlapping.any((r) {
          final b = r['bedtime'] as int;
          final w = r['wake_time'] as int;
          final inside = bedtimeMs >= b - slackMs && wakeMs <= w + slackMs;
          return inside && (w - b) > (wakeMs - bedtimeMs) + slackMs;
        });
        if (isFragment) continue;

        // Replace any stored session that OVERLAPS this one in time, not
        // just one with the identical bedtime: a night first synced
        // mid-sleep is stored partially, then re-fetched whole with a
        // different start. Matching only on bedtime kept both as two
        // "nights". Segments cascade-delete via the foreign key.
        await txn.delete('sleep_sessions',
            where: 'bedtime = ? OR (bedtime < ? AND wake_time > ?)',
            whereArgs: [bedtimeMs, wakeMs, bedtimeMs]);

        final sessionId = await txn.insert('sleep_sessions', {
          'bedtime': bedtimeMs,
          'wake_time': session.wakeTime.toUtc().millisecondsSinceEpoch,
          'avg_hr': session.avgHeartRateBpm,
          'avg_hrv': session.avgHrvMs,
          'min_spo2': session.minSpo2Percent,
          'avg_temp': session.avgSkinTempCelsius,
          'avg_resp_rate': session.avgRespiratoryRateBrpm,
          'hrv_source': session.hrvSource,
          'source_ids': session.sourceIds.isEmpty ? null : session.sourceIds.join('\n'),
        });

        final batch = txn.batch();
        for (final seg in session.segments) {
          batch.insert('sleep_segments', {
            'session_id': sessionId,
            'start_ts': seg.start.toUtc().millisecondsSinceEpoch,
            'end_ts': seg.end.toUtc().millisecondsSinceEpoch,
            'stage': seg.stage.name,
          });
        }
        await batch.commit(noResult: true);
        saved++;
      }
    });
    return saved;
  }

  @override
  Future<int> deleteSleepBySourceIds(Set<String> ids) async {
    if (ids.isEmpty) return 0;
    final rows = await _db.query('sleep_sessions',
        columns: ['id', 'source_ids'], where: 'source_ids IS NOT NULL');
    final doomed = [
      for (final r in rows)
        if ((r['source_ids'] as String).split('\n').any(ids.contains)) r['id'] as int,
    ];
    if (doomed.isEmpty) return 0;
    // Segments go with them (ON DELETE CASCADE).
    await _db.delete('sleep_sessions',
        where: 'id IN (${List.filled(doomed.length, '?').join(',')})', whereArgs: doomed);
    return doomed.length;
  }

  Future<List<SleepSession>> _sessionsFromRows(
      DatabaseExecutor db, List<Map<String, Object?>> rows) async {
    final sessions = <SleepSession>[];
    for (final r in rows) {
      final segRows = await db.query(
        'sleep_segments',
        where: 'session_id = ?',
        whereArgs: [r['id']],
        orderBy: 'start_ts ASC',
      );
      sessions.add(SleepSession(
        bedtime: DateTime.fromMillisecondsSinceEpoch(r['bedtime'] as int,
            isUtc: true),
        wakeTime: DateTime.fromMillisecondsSinceEpoch(
            r['wake_time'] as int,
            isUtc: true),
        segments: segRows
            .map((s) => SleepSegment(
                  start: DateTime.fromMillisecondsSinceEpoch(
                      s['start_ts'] as int,
                      isUtc: true),
                  end: DateTime.fromMillisecondsSinceEpoch(
                      s['end_ts'] as int,
                      isUtc: true),
                  stage: SleepStage.values.byName(s['stage'] as String),
                ))
            .toList(),
        avgHeartRateBpm: r['avg_hr'] as int?,
        avgHrvMs: r['avg_hrv'] as int?,
        minSpo2Percent: r['min_spo2'] as int?,
        avgSkinTempCelsius: (r['avg_temp'] as num?)?.toDouble(),
        avgRespiratoryRateBrpm: (r['avg_resp_rate'] as num?)?.toDouble(),
        hrvSource: r['hrv_source'] as String?,
        sourceIds: (r['source_ids'] as String?)?.split('\n').where((x) => x.isNotEmpty).toList() ?? const [],
      ));
    }
    return sessions;
  }

  @override
  Future<List<SleepSession>> sleepSessionsBetween(
      DateTime from, DateTime to) async {
    final rows = await _db.query(
      'sleep_sessions',
      where: 'bedtime >= ? AND bedtime < ?',
      whereArgs: [
        from.toUtc().millisecondsSinceEpoch,
        to.toUtc().millisecondsSinceEpoch,
      ],
      orderBy: 'bedtime ASC',
    );
    return _sessionsFromRows(_db, rows);
  }

  /// "Last night" = the LONGEST session that ended within
  /// [mainSleepWindow] of the most recent one — so an afternoon nap, or
  /// the short second half of a night split by a long awake gap
  /// (Suhoor, a baby), never gets scored as the whole night.
  static const mainSleepWindow = Duration(hours: 16);

  @override
  Future<SleepSession?> latestSleepSession() async {
    final latest =
        await _db.query('sleep_sessions', orderBy: 'bedtime DESC', limit: 1);
    if (latest.isEmpty) return null;
    final latestWake = latest.first['wake_time'] as int;
    final rows = await _db.query(
      'sleep_sessions',
      where: 'wake_time >= ?',
      whereArgs: [latestWake - mainSleepWindow.inMilliseconds],
      orderBy: 'bedtime DESC',
    );
    final list = await _sessionsFromRows(_db, rows);
    list.sort((a, b) => b.totalSleep.compareTo(a.totalSleep));
    return list.first;
  }

  // ---- sync watermark ----------------------------------------------

  static const _watermarkKey = 'last_synced_up_to';

  @override
  Future<DateTime?> lastSyncedUpTo() async {
    final rows = await _db
        .query('meta', where: 'key = ?', whereArgs: [_watermarkKey]);
    if (rows.isEmpty) return null;
    return DateTime.fromMillisecondsSinceEpoch(
        int.parse(rows.first['value'] as String),
        isUtc: true);
  }

  @override
  Future<void> setLastSyncedUpTo(DateTime instant) async {
    await _db.insert(
      'meta',
      {
        'key': _watermarkKey,
        'value': instant.toUtc().millisecondsSinceEpoch.toString(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---- data owner (shared-device privacy) ---------------------------

  static const _ownerKey = 'data_owner_id';

  @override
  Future<String?> dataOwnerId() async {
    final rows =
        await _db.query('meta', where: 'key = ?', whereArgs: [_ownerKey]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  @override
  Future<void> setDataOwnerId(String userId) async {
    await _db.insert(
      'meta',
      {'key': _ownerKey, 'value': userId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---- generic settings ---------------------------------------------

  // Prefixed so a setting can never collide with the watermark/owner
  // keys that share the meta table.
  static String _settingKey(String key) => 'setting:$key';

  @override
  Future<String?> readSetting(String key) async {
    final rows = await _db
        .query('meta', where: 'key = ?', whereArgs: [_settingKey(key)]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  @override
  Future<void> writeSetting(String key, String value) async {
    await _db.insert(
      'meta',
      {'key': _settingKey(key), 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<Map<String, String>> allSettings() async {
    final rows = await _db.query('meta', where: 'key LIKE ?', whereArgs: ['setting:%']);
    return {
      for (final r in rows) (r['key'] as String).substring('setting:'.length): r['value'] as String,
    };
  }

  // ---- event modes ---------------------------------------------------

  @override
  Future<void> saveModeState(EventModeConfig config) async {
    await _db.transaction((txn) async {
      // Delete-then-insert enforces "at most one active EVENT mode"
      // even though mode_id is the primary key: switching from shaadi
      // to examSeason must not leave shaadi's row behind. Scoped to
      // event-mode keys only — a lifestyle row (night shift, fasting)
      // must survive an event mode being started or replaced.
      await txn.delete(
        'mode_state',
        where: 'mode_id IN ($_eventModeIdPlaceholders)',
        whereArgs: _eventModeIds,
      );
      await txn.insert('mode_state', {
        'mode_id': config.id.name,
        'json': jsonEncode(config.toJson()),
      });
    });
  }

  @override
  Future<EventModeConfig?> loadModeState() async {
    final rows = await _db.query(
      'mode_state',
      where: 'mode_id IN ($_eventModeIdPlaceholders)',
      whereArgs: _eventModeIds,
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final json = jsonDecode(rows.first['json'] as String) as Map<String, Object?>;
    return EventModeConfig.fromJson(json);
  }

  @override
  Future<void> clearModeState() async {
    await _db.delete(
      'mode_state',
      where: 'mode_id IN ($_eventModeIdPlaceholders)',
      whereArgs: _eventModeIds,
    );
  }

  // ---- lifestyle modes ------------------------------------------------
  // Each kind lives at its own fixed mode_id key (disjoint from the
  // event-mode keys above), so a plain REPLACE insert is enough to
  // enforce "at most one active mode of this kind" — no delete-then-
  // insert needed, and starting/ending one never touches the other
  // kind's row or the active event mode's row.

  @override
  Future<void> saveNightShiftState(NightShiftConfig config) async {
    await _db.insert(
      'mode_state',
      {
        'mode_id': LifestyleModeId.nightShift.name,
        'json': jsonEncode(config.toJson()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<NightShiftConfig?> loadNightShiftState() async {
    final rows = await _db.query('mode_state',
        where: 'mode_id = ?', whereArgs: [LifestyleModeId.nightShift.name]);
    if (rows.isEmpty) return null;
    return NightShiftConfig.fromJson(
        jsonDecode(rows.first['json'] as String) as Map<String, Object?>);
  }

  @override
  Future<void> clearNightShiftState() async {
    await _db.delete('mode_state',
        where: 'mode_id = ?', whereArgs: [LifestyleModeId.nightShift.name]);
  }

  @override
  Future<void> saveFastingState(FastingConfig config) async {
    await _db.insert(
      'mode_state',
      {
        'mode_id': LifestyleModeId.fasting.name,
        'json': jsonEncode(config.toJson()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<FastingConfig?> loadFastingState() async {
    final rows = await _db.query('mode_state',
        where: 'mode_id = ?', whereArgs: [LifestyleModeId.fasting.name]);
    if (rows.isEmpty) return null;
    return FastingConfig.fromJson(
        jsonDecode(rows.first['json'] as String) as Map<String, Object?>);
  }

  @override
  Future<void> clearFastingState() async {
    await _db.delete('mode_state',
        where: 'mode_id = ?', whereArgs: [LifestyleModeId.fasting.name]);
  }

  // ---- lifecycle ----------------------------------------------------

  @override
  Future<void> deleteAllData() async {
    await _db.transaction((txn) async {
      await txn.delete('sleep_segments');
      await txn.delete('sleep_sessions');
      await txn.delete('snapshots');
      await txn.delete('meta');
      await txn.delete('mode_state');
    });
  }

  /// Deletes synced readings (snapshots, nights, the sync watermark) but
  /// keeps settings: profile, food log, check-ins, consents. Used when
  /// the data source changes (demo ring → real health app), so simulated
  /// nights never mix with real ones.
  Future<void> clearSyncedReadings() async {
    await _db.transaction((txn) async {
      await txn.delete('sleep_segments');
      await txn.delete('sleep_sessions');
      await txn.delete('snapshots');
      await txn.delete('meta', where: 'key = ?', whereArgs: [_watermarkKey]);
    });
  }

  @override
  Future<void> close() => _db.close();
}
