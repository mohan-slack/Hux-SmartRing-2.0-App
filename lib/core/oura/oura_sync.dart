/// Pulls recent Oura sleep periods straight from the Oura API (phone →
/// Oura, no HUX server in between) and merges them into stored nights.
/// Runs after each normal health sync when an Oura account is connected.
library;

import 'dart:convert';
import 'dart:io';

import '../storage/health_store.dart';
import 'oura_auth.dart';
import 'oura_sleep.dart';

/// How the last Oura read went, for Data sources. No health data.
enum OuraState {
  ok,

  /// Oura refused (403): Gen3 and newer rings need an active Oura
  /// Membership for apps to read their data.
  noAccess,

  /// Sign-in no longer works (revoked or expired): connect again.
  reconnect,

  /// Oura or the network didn't answer; next sync tries again.
  unavailable,
}

class OuraStatus {
  static const key = 'oura_last_status_v1';

  const OuraStatus._();

  static Future<void> save(HealthStore store, OuraState state, DateTime at) =>
      store.writeSetting(key, jsonEncode({'s': state.name, 'at': at.toUtc().toIso8601String()}));

  static Future<({OuraState state, DateTime at})?> load(HealthStore store) async {
    try {
      final j = jsonDecode(await store.readSetting(key) ?? '');
      final state = OuraState.values.where((v) => v.name == j['s']).firstOrNull;
      final at = DateTime.tryParse('${j['at']}');
      return state == null || at == null ? null : (state: state, at: at);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear(HealthStore store) => store.writeSetting(key, '');

  /// The line Data sources shows, or null when all is well.
  static String? message(OuraState s) => switch (s) {
        OuraState.ok => null,
        OuraState.noAccess => "Oura isn't sharing data with apps for this account. Newer Oura rings "
            '(Gen3 and later) need an active Oura Membership for this.',
        OuraState.reconnect => 'Your Oura sign-in has ended. Connect again to keep reading HRV from Oura.',
        OuraState.unavailable => "Couldn't reach Oura last time. HUX tries again on the next sync.",
      };
}

/// GET [url] with a bearer token; returns (status, body).
typedef OuraFetch = Future<(int, String)> Function(Uri url, String token);

class OuraSync {
  static const api = 'https://api.ouraring.com/v2/usercollection/sleep';

  /// Re-read this many days each time (Oura data can arrive late).
  static const days = 7;

  final OuraAuth auth;
  final HealthStore store;
  final OuraFetch fetch;
  final DateTime Function() _now;

  OuraSync({required this.auth, required this.store, OuraFetch? fetch, DateTime Function()? now})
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

  /// Returns how many nights were saved; 0 when not connected or offline.
  /// Records how it went in [OuraStatus] (never any health data).
  Future<int> run() async {
    if (!await auth.connected) return 0;
    final (state, saved) = await _read();
    await OuraStatus.save(store, state, _now());
    return saved;
  }

  Future<(OuraState, int)> _read() async {
    try {
      return await _readOnce();
    } catch (_) {
      return (OuraState.unavailable, 0);
    }
  }

  Future<(OuraState, int)> _readOnce() async {
    var token = await auth.accessToken();
    if (token == null) return (OuraState.reconnect, 0);
    final now = _now();
    final from = now.subtract(const Duration(days: days));
    final periods = <OuraSleep>[];
    String? next;
    var refreshed = false;
    for (var page = 0; page < 10; page++) {
      final url = Uri.parse(api).replace(queryParameters: {
        'start_date': _day(from),
        'end_date': _day(now.add(const Duration(days: 1))),
        'next_token': ?next,
      });
      final (status, body) = await fetch(url, token!);
      if (status == 401 && !refreshed) {
        refreshed = true;
        token = await auth.accessToken(forceRefresh: true);
        if (token == null) return (OuraState.reconnect, 0);
        page--;
        continue;
      }
      if (status == 401) return (OuraState.reconnect, 0);
      if (status == 403) return (OuraState.noAccess, 0);
      if (status != 200) return (OuraState.unavailable, 0);
      final Object? json;
      try {
        json = jsonDecode(body);
      } catch (_) {
        return (OuraState.unavailable, 0);
      }
      if (json is! Map) return (OuraState.unavailable, 0);
      final data = json['data'];
      if (data is List) {
        for (final d in data) {
          if (OuraSleep.fromJson(d) case final OuraSleep s) periods.add(s);
        }
      }
      next = json['next_token'] as String?;
      if (next == null || next.isEmpty) break;
    }
    if (periods.isEmpty) return (OuraState.ok, 0);
    final stored = await store.sleepSessionsBetween(from.subtract(const Duration(days: 1)), now);
    final merged = OuraSleepMerge.merge(periods, stored);
    if (merged.isEmpty) return (OuraState.ok, 0);
    return (OuraState.ok, await store.saveSleepSessions(merged));
  }
}
