/// WHOOP connect: sign-in flow, single-use refresh tokens, parsing sleep
/// and recovery, merging into stored nights, and the sync status. No
/// network: everything is faked.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/oura/oura_auth.dart';
import 'package:hux_app/core/ring/ring_models.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/whoop/whoop_auth.dart';
import 'package:hux_app/core/whoop/whoop_sleep.dart';
import 'package:hux_app/core/whoop/whoop_sync.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemTokens implements OuraTokenStore {
  OuraTokens? t;
  @override
  Future<OuraTokens?> read() async => t;
  @override
  Future<void> write(OuraTokens tokens) async => t = tokens;
  @override
  Future<void> clear() async => t = null;
}

void main() {
  final now = DateTime.utc(2026, 12, 3, 4);
  final bed = DateTime.utc(2026, 12, 2, 17, 30);

  Map<String, Object?> sleepJson({String id = 'S1', bool nap = false, String state = 'SCORED'}) => {
        'id': id,
        'start': bed.toIso8601String(),
        'end': bed.add(const Duration(hours: 8)).toIso8601String(),
        'timezone_offset': '+05:30',
        'nap': nap,
        'score_state': state,
        'score': {
          'stage_summary': {
            'total_in_bed_time_milli': 28800000,
            'total_awake_time_milli': 1800000,
            'total_light_sleep_time_milli': 14400000,
            'total_slow_wave_sleep_time_milli': 5400000,
            'total_rem_sleep_time_milli': 7200000,
          },
          'respiratory_rate': 15.2,
        },
      };

  Map<String, Object?> recoveryJson({String sleepId = 'S1', bool calibrating = false}) => {
        'cycle_id': 9,
        'sleep_id': sleepId,
        'score_state': 'SCORED',
        'score': {
          'user_calibrating': calibrating,
          'recovery_score': 44,
          'resting_heart_rate': 64,
          'hrv_rmssd_milli': 31.8,
          'skin_temp_celsius': 33.7,
        },
      };

  WhoopAuth auth(_MemTokens tokens, {String Function(String url)? browser, Object? reply}) => WhoopAuth(
        clientId: 'CID',
        redirectUri: 'https://x.supabase.co/functions/v1/whoop-auth',
        invoke: (_, _) async => reply ?? {'access_token': 'A2', 'refresh_token': 'R2', 'expires_in': 3600},
        store: tokens,
        browser: (url, _) async => browser == null ? '' : browser(url),
        now: () => now,
      );

  group('sign-in', () {
    test('asks for sleep, recovery and offline only, with an 8-character state', () {
      final url = Uri.parse(auth(_MemTokens()).authorizeFor('abcdefgh'));
      expect(url.queryParameters['scope'], 'read:sleep read:recovery offline');
      expect(url.queryParameters['state'], 'abcdefgh');
      expect(url.host, 'api.prod.whoop.com');
    });

    test('a good callback saves tokens; a wrong state saves nothing', () async {
      final good = _MemTokens();
      await auth(good, browser: (u) => 'hux://whoop?code=C1&state=${Uri.parse(u).queryParameters['state']}').connect();
      expect(good.t!.access, 'A2');

      final bad = _MemTokens();
      await expectLater(auth(bad, browser: (_) => 'hux://whoop?code=C1&state=nope0000').connect(),
          throwsA(isA<WhoopConnectException>()));
      expect(bad.t, isNull);
    });

    test('the new single-use refresh token is kept after a refresh', () async {
      final tokens = _MemTokens()..t = OuraTokens('A1', 'R1', now.add(const Duration(minutes: 1)));
      expect(await auth(tokens).accessToken(), 'A2');
      expect(tokens.t!.refresh, 'R2');
    });
  });

  group('parse and merge', () {
    test('a scored sleep plus its recovery gives HRV, breathing and skin temperature', () {
      final rec = WhoopNight.recoveryFromJson(recoveryJson())!;
      final n = WhoopNight.fromSleepJson(sleepJson())!.withRecovery(rec.value);
      expect(rec.key, 'S1');
      expect(n.asleep, const Duration(hours: 7, minutes: 30));
      expect(n.respiratoryRate, 15.2);
      expect(n.hrvRmssdMs, 31.8);
      expect(n.skinTempC, 33.7);
    });

    test('calibrating recoveries and naps are skipped', () {
      expect(WhoopNight.recoveryFromJson(recoveryJson(calibrating: true)), isNull);
      final nap = WhoopNight.fromSleepJson(sleepJson(nap: true))!;
      expect(WhoopSleepMerge.merge([nap], const []), isEmpty);
    });

    test('enriches the overlapping stored night and keeps its stages', () {
      final stored = SleepSession(
        bedtime: bed.add(const Duration(minutes: 5)),
        wakeTime: bed.add(const Duration(hours: 8)),
        segments: [SleepSegment(start: bed, end: bed.add(const Duration(hours: 8)), stage: SleepStage.deep)],
        avgHeartRateBpm: 58,
      );
      final n = WhoopNight.fromSleepJson(sleepJson())!.withRecovery(WhoopNight.recoveryFromJson(recoveryJson())!.value);
      final out = WhoopSleepMerge.merge([n], [stored]).single;
      expect(out.segments.single.stage, SleepStage.deep);
      expect(out.avgHrvMs, 32);
      expect(out.hrvSource, 'whoop-api');
      expect(out.avgHeartRateBpm, 58, reason: "WHOOP's resting HR is not copied as an average");
    });

    test('no stored night: a plain night of WHOOP\'s asleep time', () {
      final out = WhoopSleepMerge.merge([WhoopNight.fromSleepJson(sleepJson())!], const []).single;
      expect(out.totalSleep, const Duration(hours: 7, minutes: 30));
    });
  });

  group('sync', () {
    Future<SqliteHealthStore> open() async {
      sqfliteFfiInit();
      final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
      await store.deleteAllData();
      return store;
    }

    test('reads sleep and recovery pages, refreshes once on 401, saves the night', () async {
      final store = await open();
      final tokens = _MemTokens()..t = OuraTokens('A1', 'R1', now.add(const Duration(hours: 1)));
      final paths = <String>[];
      final sync = WhoopSync(
        auth: auth(tokens),
        store: store,
        now: () => now,
        fetch: (url, token) async {
          if (token == 'A1') return (401, '');
          paths.add(url.path);
          if (url.path.endsWith('/activity/sleep')) {
            return url.queryParameters['nextToken'] == null
                ? (200, jsonEncode({'records': <Object>[], 'next_token': 'P2'}))
                : (200, jsonEncode({'records': [sleepJson()], 'next_token': null}));
          }
          return (200, jsonEncode({'records': [recoveryJson()], 'next_token': null}));
        },
      );
      expect(await sync.run(), 1);
      expect(paths, ['/developer/v2/activity/sleep', '/developer/v2/activity/sleep', '/developer/v2/recovery']);
      final back = await store.sleepSessionsBetween(DateTime.utc(2026, 12, 1), now);
      expect(back.single.avgHrvMs, 32);
      final last = (await WhoopStatus.load(store))!;
      expect(last.state, WhoopState.ok);
      expect(last.nights, 1);
      expect(WhoopStatus.lastRead(last.at, last.nights, now.add(const Duration(minutes: 5))),
          'Last read 5 min ago: 1 night from WHOOP.');
      await store.close();
    });

    test('403 is recorded as no access; nothing saved', () async {
      final store = await open();
      final tokens = _MemTokens()..t = OuraTokens('A1', 'R1', now.add(const Duration(hours: 1)));
      final sync = WhoopSync(auth: auth(tokens), store: store, now: () => now, fetch: (_, _) async => (403, ''));
      expect(await sync.run(), 0);
      expect((await WhoopStatus.load(store))!.state, WhoopState.noAccess);
      await store.close();
    });

    test('not connected: does nothing', () async {
      final store = await open();
      final sync = WhoopSync(auth: auth(_MemTokens()), store: store, now: () => now, fetch: (_, _) async => (500, ''));
      expect(await sync.run(), 0);
      expect(await WhoopStatus.load(store), isNull);
      await store.close();
    });
  });
}
