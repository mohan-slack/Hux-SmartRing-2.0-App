/// Reads the last few days from Ultrahuman's Partner API (phone →
/// Ultrahuman, no HUX server in between) and merges nights into the store.
/// Runs after each normal health sync when Ultrahuman is connected.
library;

import 'dart:convert';
import 'dart:io';

import '../oura/oura_sync.dart' show OuraFetch;
import '../storage/health_store.dart';
import 'ultrahuman_auth.dart';
import 'ultrahuman_sleep.dart';

/// How the last read went, for Data sources. Counts only, no health data.
enum UltrahumanState { ok, noAccess, reconnect, unavailable }

class UltrahumanStatus {
  static const key = 'ultrahuman_last_status_v1';

  const UltrahumanStatus._();

  static Future<void> save(HealthStore store, UltrahumanState state, DateTime at, {int nights = 0}) => store.writeSetting(
      key, jsonEncode({'s': state.name, 'at': at.toUtc().toIso8601String(), 'n': nights}));

  static Future<({UltrahumanState state, DateTime at, int nights})?> load(HealthStore store) async {
    try {
      final j = jsonDecode(await store.readSetting(key) ?? '');
      final state = UltrahumanState.values.where((v) => v.name == j['s']).firstOrNull;
      final at = DateTime.tryParse('${j['at']}');
      final n = j['n'] is int ? j['n'] as int : 0;
      return state == null || at == null ? null : (state: state, at: at, nights: n);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear(HealthStore store) => store.writeSetting(key, '');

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
        ? 'Last read $ago: no nights from Ultrahuman in the last ${UltrahumanSync.days} days yet.'
        : 'Last read $ago: $nights night${nights == 1 ? '' : 's'} from Ultrahuman.';
  }

  static String? message(UltrahumanState s) => switch (s) {
        UltrahumanState.ok => null,
        UltrahumanState.noAccess => "Ultrahuman isn't sharing ring data for this account. Check that ring data is allowed.",
        UltrahumanState.reconnect => 'Your Ultrahuman sign-in has ended. Connect again to keep reading HRV from Ultrahuman.',
        UltrahumanState.unavailable => "Couldn't reach Ultrahuman last time. HUX tries again on the next sync.",
      };
}

class UltrahumanSync {
  static const metricsUrl = 'https://partner.ultrahuman.com/api/partners/v1/user_data/metrics';

  /// Days read each time (one request per day; data can arrive late).
  static const days = 5;

  final UltrahumanAuth auth;
  final HealthStore store;
  final OuraFetch fetch;
  final DateTime Function() _now;

  UltrahumanSync({required this.auth, required this.store, OuraFetch? fetch, DateTime Function()? now})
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

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<int> run() async {
    if (!await auth.connected) return 0;
    var (state, saved, nights) = (UltrahumanState.unavailable, 0, 0);
    try {
      (state, saved, nights) = await _read();
    } catch (_) {}
    await UltrahumanStatus.save(store, state, _now(), nights: nights);
    return saved;
  }

  Future<(UltrahumanState, int, int)> _read() async {
    var token = await auth.accessToken();
    if (token == null) return (UltrahumanState.reconnect, 0, 0);
    var refreshed = false;
    final now = _now().toLocal();
    final found = <UltrahumanNight>[];
    for (var i = 0; i < days; i++) {
      final day = DateTime(now.year, now.month, now.day - i);
      final url = Uri.parse(metricsUrl).replace(queryParameters: {'date': _day(day)});
      var (status, body) = await fetch(url, token!);
      if (status == 401 && !refreshed) {
        refreshed = true;
        token = await auth.accessToken(forceRefresh: true);
        if (token == null) return (UltrahumanState.reconnect, 0, found.length);
        (status, body) = await fetch(url, token);
      }
      if (status == 401) return (UltrahumanState.reconnect, 0, found.length);
      if (status == 403) return (UltrahumanState.noAccess, 0, found.length);
      if (status != 200) return (UltrahumanState.unavailable, 0, found.length);
      final n = UltrahumanNight.fromMetrics(jsonDecode(body));
      if (n != null && !found.any((f) => f.start == n.start)) found.add(n);
    }
    if (found.isEmpty) return (UltrahumanState.ok, 0, 0);
    final stored = await store.sleepSessionsBetween(
        DateTime(now.year, now.month, now.day - days - 1).toUtc(), _now().toUtc());
    final merged = UltrahumanSleepMerge.merge(found, stored);
    final saved = merged.isEmpty ? 0 : await store.saveSleepSessions(merged);
    return (UltrahumanState.ok, saved, found.length);
  }
}
