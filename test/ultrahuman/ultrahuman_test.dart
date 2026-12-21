/// Ultrahuman connect: sign-in, rotating refresh tokens, revoke on
/// disconnect, parsing the daily metrics, merging, and the sync status.
/// No network: everything is faked.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/oura/oura_auth.dart';
import 'package:hux_app/core/ring/ring_models.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
import 'package:hux_app/core/ultrahuman/ultrahuman_auth.dart';
import 'package:hux_app/core/ultrahuman/ultrahuman_sleep.dart';
import 'package:hux_app/core/ultrahuman/ultrahuman_sync.dart';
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
  final now = DateTime.utc(2026, 12, 21, 4);
  final bed = DateTime.utc(2026, 12, 20, 17, 30);
  int s(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;

  Map<String, Object?> metrics({bool withSleep = true}) => {
        'data': {
          'latest_time_zone': 'Asia/Kolkata',
          'metric_data': [
            {'type': 'avg_sleep_hrv', 'object': {'value': 42, 'day_start_timestamp': s(bed)}},
            {'type': 'sleep_rhr', 'object': {'value': 54, 'day_start_timestamp': s(bed)}},
            {'type': 'recovery_index', 'object': {'value': 81, 'title': 'Recovery Index'}},
            if (withSleep)
              {
                'type': 'Sleep',
                'object': {
                  'bedtime_start': s(bed),
                  'bedtime_end': s(bed.add(const Duration(hours: 8))),
                  'quick_metrics': [
                    {'type': 'time_in_bed', 'value': 28800},
                    {'type': 'total_sleep', 'value': 25200},
                  ],
                  'sleep_graph': {
                    'title': 'Sleep',
                    'data': [
                      {'start': s(bed), 'end': s(bed.add(const Duration(hours: 1))), 'type': 'light_sleep'},
                      {'start': s(bed.add(const Duration(hours: 1))), 'end': s(bed.add(const Duration(hours: 3))), 'type': 'deep_sleep'},
                      {'start': s(bed.add(const Duration(hours: 3))), 'end': s(bed.add(const Duration(hours: 4))), 'type': 'awake'},
                      {'start': s(bed.add(const Duration(hours: 4))), 'end': s(bed.add(const Duration(hours: 8))), 'type': 'rem_sleep'},
                    ],
                  },
                  'respiratory_graph': {
                    'gist_object': {'avg': 14.5, 'min': 12, 'max': 17}
                  },
                },
              },
          ],
        },
        'status': 200,
      };

  UltrahumanAuth auth(_MemTokens tokens, {List<Map<String, Object?>>? calls, String Function(String)? browser}) =>
      UltrahumanAuth(
        clientId: 'CID',
        redirectUri: 'https://x.supabase.co/functions/v1/ultrahuman-auth',
        invoke: (_, body) async {
          calls?.add(body);
          return body['action'] == 'revoke'
              ? {'revoked': true}
              : {'access_token': 'A2', 'refresh_token': 'R2', 'expires_in': 86400};
        },
        store: tokens,
        browser: (url, _) async => browser == null ? '' : browser(url),
        now: () => now,
      );

  test('asks for ring data only', () {
    final url = Uri.parse(auth(_MemTokens()).authorizeFor('st'));
    expect(url.host, 'auth.ultrahuman.com');
    expect(url.queryParameters['scope'], 'ring_data');
  });

  test('sign-in saves tokens; refresh keeps the new refresh token; disconnect revokes', () async {
    final tokens = _MemTokens();
    final calls = <Map<String, Object?>>[];
    final a = auth(tokens, calls: calls, browser: (u) => 'hux://ultrahuman?code=C1&state=${Uri.parse(u).queryParameters['state']}');
    await a.connect();
    expect(tokens.t!.refresh, 'R2');

    tokens.t = OuraTokens('A1', 'R1', now.add(const Duration(minutes: 1)));
    expect(await a.accessToken(), 'A2');
    expect(tokens.t!.refresh, 'R2');

    await a.disconnect();
    expect(tokens.t, isNull);
    expect(calls.last, {'action': 'revoke', 'token': 'R2'});
  });

  test('daily metrics: times, total sleep, stages, HRV and breathing; scores not copied', () {
    final n = UltrahumanNight.fromMetrics(metrics())!;
    expect(n.start, bed);
    expect(n.asleep, const Duration(hours: 7));
    expect(n.stages.map((x) => x.stage), [SleepStage.light, SleepStage.deep, SleepStage.awake, SleepStage.rem]);
    expect(n.hrvMs, 42);
    expect(n.breathing, 14.5);
    expect(UltrahumanNight.fromMetrics(metrics(withSleep: false)), isNull);
  });

  test('no stored night: a night with Ultrahuman\'s own stages', () {
    final out = UltrahumanSleepMerge.merge([UltrahumanNight.fromMetrics(metrics())!], const []).single;
    expect(out.totalSleep, const Duration(hours: 7));
    expect(out.hrvSource, 'ultrahuman-api');
    expect(out.avgHeartRateBpm, isNull, reason: 'sleep_rhr is a resting rate, not an average');
  });

  test('sync reads each day, refreshes once on 401, saves the night once', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final tokens = _MemTokens()..t = OuraTokens('A1', 'R1', now.add(const Duration(hours: 1)));
    final dates = <String>[];
    final sync = UltrahumanSync(
      auth: auth(tokens),
      store: store,
      now: () => now,
      fetch: (url, token) async {
        if (token == 'A1') return (401, '');
        dates.add(url.queryParameters['date']!);
        // The same night is returned for two days: saved once.
        return (200, jsonEncode(dates.length <= 2 ? metrics() : metrics(withSleep: false)));
      },
    );
    expect(await sync.run(), 1);
    expect(dates.length, UltrahumanSync.days);
    final last = (await UltrahumanStatus.load(store))!;
    expect(last.state, UltrahumanState.ok);
    expect(last.nights, 1);
    await store.close();
  });

  test('403 is recorded as no access', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final tokens = _MemTokens()..t = OuraTokens('A1', 'R1', now.add(const Duration(hours: 1)));
    final sync = UltrahumanSync(auth: auth(tokens), store: store, now: () => now, fetch: (_, _) async => (403, ''));
    expect(await sync.run(), 0);
    expect((await UltrahumanStatus.load(store))!.state, UltrahumanState.noAccess);
    await store.close();
  });
}
