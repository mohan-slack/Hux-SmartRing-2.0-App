/// Pulls recent Oura sleep periods straight from the Oura API (phone →
/// Oura, no HUX server in between) and merges them into stored nights.
/// Runs after each normal health sync when an Oura account is connected.
library;

import 'dart:convert';
import 'dart:io';

import '../storage/health_store.dart';
import 'oura_auth.dart';
import 'oura_sleep.dart';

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
  Future<int> run() async {
    var token = await auth.accessToken();
    if (token == null) return 0;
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
        if (token == null) return 0;
        page--;
        continue;
      }
      if (status != 200) return 0;
      final Object? json;
      try {
        json = jsonDecode(body);
      } catch (_) {
        return 0;
      }
      if (json is! Map) return 0;
      final data = json['data'];
      if (data is List) {
        for (final d in data) {
          if (OuraSleep.fromJson(d) case final OuraSleep s) periods.add(s);
        }
      }
      next = json['next_token'] as String?;
      if (next == null || next.isEmpty) break;
    }
    if (periods.isEmpty) return 0;
    final stored = await store.sleepSessionsBetween(from.subtract(const Duration(days: 1)), now);
    final merged = OuraSleepMerge.merge(periods, stored);
    if (merged.isEmpty) return 0;
    return store.saveSleepSessions(merged);
  }
}
