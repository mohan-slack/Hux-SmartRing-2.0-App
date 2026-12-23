/// Pulls recent WHOOP sleeps and recoveries straight from the WHOOP API
/// (phone → WHOOP, no HUX server in between) and merges them into stored
/// nights. Runs after each normal health sync when WHOOP is connected.
library;

import 'dart:convert';
import 'dart:io';

import '../oura/oura_sync.dart' show OuraFetch;
import '../storage/health_store.dart';
import 'whoop_auth.dart';
import 'whoop_sleep.dart';

/// How the last WHOOP read went, for Data sources. No health data.
enum WhoopState { ok, noAccess, reconnect, unavailable }

class WhoopStatus {
  static const key = 'whoop_last_status_v1';

  const WhoopStatus._();

  /// [nights] = WHOOP nights read in the window (a count, no health data).
  static Future<void> save(HealthStore store, WhoopState state, DateTime at, {int nights = 0}) => store.writeSetting(
      key, jsonEncode({'s': state.name, 'at': at.toUtc().toIso8601String(), 'n': nights}));

  static Future<({WhoopState state, DateTime at, int nights})?> load(HealthStore store) async {
    try {
      final j = jsonDecode(await store.readSetting(key) ?? '');
      final state = WhoopState.values.where((v) => v.name == j['s']).firstOrNull;
      final at = DateTime.tryParse('${j['at']}');
      final n = j['n'] is int ? j['n'] as int : 0;
      return state == null || at == null ? null : (state: state, at: at, nights: n);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear(HealthStore store) => store.writeSetting(key, '');

  /// "Last read 5 min ago: 6 nights from WHOOP."
  static String lastRead(DateTime at, int nights, DateTime now) {
    final d = now.difference(at);
    final ago = d.inMinutes < 1
        ? 'just now'
        : d.inMinutes < 60
            ? '${d.inMinutes} min ago'
            : d.inHours < 24
                ? '${d.inHours} h ago'
                : '${d.inDays} day${d.inDays == 1 ? '' : 's'} ago';
    return nights == 0
        ? 'Last read $ago: no scored nights from WHOOP in the last ${WhoopSync.days} days yet.'
        : 'Last read $ago: $nights night${nights == 1 ? '' : 's'} from WHOOP.';
  }

  static String? message(WhoopState s) => switch (s) {
        WhoopState.ok => null,
        WhoopState.noAccess => "WHOOP isn't sharing data with apps for this account. Check your WHOOP membership.",
        WhoopState.reconnect => 'Your WHOOP sign-in has ended. Connect again to keep reading HRV from WHOOP.',
        WhoopState.unavailable => "Couldn't reach WHOOP last time. HUX tries again on the next sync.",
      };
}

class WhoopSync {
  /// API v2. Base path per WHOOP's developer docs; check it on the first
  /// real connection (the docs list paths as /v2/activity/sleep, /v2/recovery).
  static const base = 'https://api.prod.whoop.com/developer';
  static const sleepPath = '/v2/activity/sleep';
  static const recoveryPath = '/v2/recovery';

  /// Re-read this many days each time (scores can arrive late).
  static const days = 7;

  /// WHOOP's page size limit.
  static const pageSize = 25;

  final WhoopAuth auth;
  final HealthStore store;
  final OuraFetch fetch;
  final DateTime Function() _now;

  WhoopSync({required this.auth, required this.store, OuraFetch? fetch, DateTime Function()? now})
      : fetch = fetch ?? _httpGet,
        _now = now ?? DateTime.now;

  static Future<(int, String)> _httpGet(Uri url, String token) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(url);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set(HttpHeaders.userAgentHeader, 'HUX/1.0');
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join();
      return (res.statusCode, body);
    } finally {
      client.close(force: true);
    }
  }

  /// Returns how many nights were saved; 0 when not connected or offline.
  Future<int> run() async {
    if (!await auth.connected) return 0;
    var (state, saved) = (WhoopState.unavailable, 0);
    _nights = 0;
    try {
      (state, saved) = await _read();
    } catch (_) {}
    await WhoopStatus.save(store, state, _now(), nights: _nights);
    return saved;
  }

  String? _token;
  bool _refreshed = false;
  int _nights = 0;

  /// All records of one collection in the window, following next_token.
  Future<(WhoopState, List<Object?>)> _collection(String path, DateTime from, DateTime to) async {
    final out = <Object?>[];
    String? next;
    for (var page = 0; page < 20; page++) {
      final url = Uri.parse('$base$path').replace(queryParameters: {
        'start': from.toUtc().toIso8601String(),
        'end': to.toUtc().toIso8601String(),
        'limit': '$pageSize',
        'nextToken': ?next,
      });
      final (status, body) = await fetch(url, _token!);
      if (status == 401 && !_refreshed) {
        _refreshed = true;
        _token = await auth.accessToken(forceRefresh: true);
        if (_token == null) return (WhoopState.reconnect, out);
        page--;
        continue;
      }
      if (status == 401) return (WhoopState.reconnect, out);
      if (status == 403) return (WhoopState.noAccess, out);
      if (status != 200) return (WhoopState.unavailable, out);
      final json = jsonDecode(body);
      if (json is! Map) return (WhoopState.unavailable, out);
      if (json['records'] case final List r) out.addAll(r);
      next = json['next_token'] as String?;
      if (next == null || next.isEmpty) break;
    }
    return (WhoopState.ok, out);
  }

  Future<(WhoopState, int)> _read() async {
    _refreshed = false;
    _token = await auth.accessToken();
    if (_token == null) return (WhoopState.reconnect, 0);
    final now = _now();
    final from = now.subtract(const Duration(days: days));
    final to = now.add(const Duration(hours: 1));

    final (sleepState, sleeps) = await _collection(sleepPath, from, to);
    if (sleepState != WhoopState.ok) return (sleepState, 0);
    final (recState, recs) = await _collection(recoveryPath, from, to);
    // Sleep without recovery is still worth saving; report the problem.
    final recovery = {
      for (final r in recs)
        if (WhoopNight.recoveryFromJson(r) case final e?) e.key: e.value,
    };
    final nights = [
      for (final s in sleeps)
        if (WhoopNight.fromSleepJson(s) case final n?) n.withRecovery(recovery[n.id]),
    ];
    _nights = nights.where((n) => !n.nap).length;
    if (nights.isEmpty) return (recState, 0);
    final stored = await store.sleepSessionsBetween(from.subtract(const Duration(days: 1)), now);
    final merged = WhoopSleepMerge.merge(nights, stored);
    if (merged.isEmpty) return (recState, 0);
    return (recState, await store.saveSleepSessions(merged));
  }
}
