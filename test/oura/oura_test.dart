/// Oura connect: PKCE, the sign-in flow, token refresh, and merging Oura
/// sleep periods into stored nights. No network: everything is faked.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/oura/oura_auth.dart';
import 'package:hux_app/core/oura/oura_sleep.dart';
import 'package:hux_app/core/oura/oura_sync.dart';
import 'package:hux_app/core/ring/ring_models.dart';
import 'package:hux_app/core/storage/sqlite_health_store.dart';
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

SleepSession _stored(DateTime bed, Duration len) => SleepSession(
      bedtime: bed,
      wakeTime: bed.add(len),
      segments: [SleepSegment(start: bed, end: bed.add(len), stage: SleepStage.deep)],
      avgHeartRateBpm: 58,
    );

void main() {
  final now = DateTime.utc(2026, 12, 3, 4);

  test('PKCE challenge matches RFC 7636 appendix B', () async {
    expect(await Pkce.challengeFor('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
    expect(Pkce.random(64).length, 64);
  });

  group('sign-in', () {
    late _MemTokens tokens;
    late List<Map<String, Object?>> calls;

    OuraAuth auth({required String Function(String url) callback, Object? Function(Map<String, Object?>)? reply}) {
      return OuraAuth(
        clientId: 'CID',
        redirectUri: 'https://x.supabase.co/functions/v1/oura-auth',
        invoke: (name, body) async {
          calls.add(body);
          return reply != null ? reply(body) : {'access_token': 'A1', 'refresh_token': 'R1', 'expires_in': 86400};
        },
        store: tokens,
        browser: (url, scheme) async => callback(url),
        now: () => now,
      );
    }

    setUp(() {
      tokens = _MemTokens();
      calls = [];
    });

    test('a good callback exchanges the code with the verifier and saves tokens', () async {
      final a = auth(callback: (url) {
        final q = Uri.parse(url).queryParameters;
        expect(q['client_id'], 'CID');
        expect(q['code_challenge_method'], 'S256');
        expect(q['scope'], 'daily heartrate');
        return 'hux://oura?code=C1&state=${q['state']}';
      });
      await a.connect();
      expect(calls.single['action'], 'exchange');
      expect(calls.single['code'], 'C1');
      expect((calls.single['code_verifier'] as String).length, 64);
      expect(tokens.t?.access, 'A1');
      expect(await a.connected, isTrue);
    });

    test('a wrong state or a denial is refused, nothing saved', () async {
      await expectLater(auth(callback: (_) => 'hux://oura?code=C1&state=other').connect(),
          throwsA(isA<OuraConnectException>()));
      await expectLater(auth(callback: (_) => 'hux://oura?error=access_denied').connect(),
          throwsA(isA<OuraConnectException>()));
      expect(calls, isEmpty);
      expect(tokens.t, isNull);
    });

    test('an expiring token is refreshed and the new single-use refresh token kept', () async {
      tokens.t = OuraTokens('OLD', 'R1', now.add(const Duration(minutes: 2)));
      final a = auth(callback: (_) => '', reply: (_) => {'access_token': 'A2', 'refresh_token': 'R2', 'expires_in': 86400});
      expect(await a.accessToken(), 'A2');
      expect(calls.single, {'action': 'refresh', 'refresh_token': 'R1'});
      expect(tokens.t?.refresh, 'R2');
    });

    test('a revoked connection is forgotten; a network error keeps it', () async {
      tokens.t = OuraTokens('OLD', 'R1', now);
      final revoked = OuraAuth(
        clientId: 'CID',
        redirectUri: 'r',
        invoke: (_, _) async => throw Exception('FunctionCallException(502: {"error":"oura_rejected"})'),
        store: tokens,
        browser: (_, _) async => '',
        now: () => now,
      );
      expect(await revoked.accessToken(), isNull);
      expect(tokens.t, isNull);

      tokens.t = OuraTokens('OLD', 'R1', now);
      final offline = OuraAuth(
        clientId: 'CID',
        redirectUri: 'r',
        invoke: (_, _) async => throw Exception('SocketException'),
        store: tokens,
        browser: (_, _) async => '',
        now: () => now,
      );
      expect(await offline.accessToken(), isNull);
      expect(tokens.t, isNotNull);
    });
  });

  group('merge', () {
    final bed = DateTime.utc(2026, 12, 1, 17, 30);
    OuraSleep oura({Duration shift = Duration.zero, Duration len = const Duration(hours: 7), String? type = 'long_sleep'}) =>
        OuraSleep(
          start: bed.add(shift),
          end: bed.add(shift).add(len),
          averageHrv: 52,
          averageHeartRate: 57,
          averageBreath: 14.5,
          totalSleepSeconds: 6 * 3600,
          type: type,
        );

    test('Oura enriches the overlapping stored night, keeping its stages', () {
      final s = _stored(bed.add(const Duration(minutes: 10)), const Duration(hours: 7));
      final out = OuraSleepMerge.merge([oura()], [s]).single;
      expect(out.bedtime, s.bedtime);
      expect(out.segments, s.segments);
      expect(out.avgHrvMs, 52);
      expect(out.hrvSource, OuraSleepMerge.hrvSource);
      expect(out.avgHeartRateBpm, 58); // the stored value wins
      expect(out.avgRespiratoryRateBrpm, 14.5);
    });

    test('no stored night: a plain night with Oura\'s total sleep', () {
      final out = OuraSleepMerge.merge([oura()], const []).single;
      expect(out.totalSleep, const Duration(hours: 6));
      expect(out.avgHrvMs, 52);
    });

    test('naps and deleted periods are ignored', () {
      expect(OuraSleepMerge.merge([oura(len: const Duration(minutes: 40)), oura(type: 'deleted')], const []), isEmpty);
    });

    test('reads the API fields', () {
      final o = OuraSleep.fromJson(jsonDecode(
          '{"bedtime_start":"2026-12-01T23:00:00+05:30","bedtime_end":"2026-12-02T06:30:00+05:30",'
          '"average_hrv":48,"average_heart_rate":56.5,"lowest_heart_rate":50,"average_breath":15.0,'
          '"total_sleep_duration":24000,"type":"long_sleep"}'))!;
      expect(o.start, DateTime.utc(2026, 12, 1, 17, 30));
      expect(o.averageHrv, 48);
      expect(o.totalSleepSeconds, 24000);
    });
  });

  test('sync: fetches pages, refreshes once on 401, saves merged nights', () async {
    sqfliteFfiInit();
    final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
    await store.deleteAllData();
    final bed = DateTime.utc(2026, 12, 1, 17, 30);
    await store.saveSleepSessions([_stored(bed, const Duration(hours: 7))]);

    final tokens = _MemTokens()..t = OuraTokens('A1', 'R1', now.add(const Duration(days: 1)));
    final auth = OuraAuth(
      clientId: 'CID',
      redirectUri: 'r',
      invoke: (_, _) async => {'access_token': 'A2', 'refresh_token': 'R2', 'expires_in': 86400},
      store: tokens,
      browser: (_, _) async => '',
      now: () => now,
    );
    final seen = <String>[];
    final sync = OuraSync(
      auth: auth,
      store: store,
      now: () => now,
      fetch: (url, token) async {
        seen.add(token);
        if (token == 'A1') return (401, '');
        final page = url.queryParameters['next_token'];
        final item = {
          'bedtime_start': bed.toIso8601String(),
          'bedtime_end': bed.add(const Duration(hours: 7)).toIso8601String(),
          'average_hrv': 61,
          'type': 'long_sleep',
        };
        return page == null
            ? (200, jsonEncode({'data': <Object>[], 'next_token': 'P2'}))
            : (200, jsonEncode({'data': [item], 'next_token': null}));
      },
    );
    expect(await sync.run(), 1);
    expect(seen, ['A1', 'A2', 'A2']);
    final back = await store.sleepSessionsBetween(DateTime.utc(2026, 11, 30), now);
    expect(back.single.avgHrvMs, 61);
    expect(back.single.hrvSource, 'oura-api');
    expect((await OuraStatus.load(store))!.state, OuraState.ok);
    await store.close();
  });

  group('sync status (Data sources line, no health data)', () {
    Future<(SqliteHealthStore, OuraSync)> setUpSync(Future<(int, String)> Function(Uri, String) fetch) async {
      sqfliteFfiInit();
      final store = await SqliteHealthStore.open(inMemoryDatabasePath, factory: databaseFactoryFfi);
      await store.deleteAllData();
      final tokens = _MemTokens()..t = OuraTokens('A1', 'R1', now.add(const Duration(days: 1)));
      final auth = OuraAuth(
        clientId: 'CID',
        redirectUri: 'r',
        invoke: (_, _) async => {'access_token': 'A2', 'refresh_token': 'R2', 'expires_in': 86400},
        store: tokens,
        browser: (_, _) async => '',
        now: () => now,
      );
      return (store, OuraSync(auth: auth, store: store, now: () => now, fetch: fetch));
    }

    test('403: Oura refuses this account (membership)', () async {
      final (store, sync) = await setUpSync((_, _) async => (403, ''));
      expect(await sync.run(), 0);
      expect((await OuraStatus.load(store))!.state, OuraState.noAccess);
      expect(OuraStatus.message(OuraState.noAccess), contains('Oura Membership'));
      await store.close();
    });

    test('401 even after a refresh: connect again', () async {
      final (store, sync) = await setUpSync((_, _) async => (401, ''));
      expect(await sync.run(), 0);
      expect((await OuraStatus.load(store))!.state, OuraState.reconnect);
      await store.close();
    });

    test('no network: tries again later, nothing thrown', () async {
      final (store, sync) = await setUpSync((_, _) async => throw const SocketException('offline'));
      expect(await sync.run(), 0);
      expect((await OuraStatus.load(store))!.state, OuraState.unavailable);
      await store.close();
    });
  });
}
