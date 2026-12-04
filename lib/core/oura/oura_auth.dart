/// Connect an Oura account (OAuth 2 with PKCE) so HUX can read what Oura
/// keeps out of Apple Health: nightly HRV, lowest heart rate, breathing.
///
/// Privacy: the tokens stay on this phone (secure storage). HUX's server
/// function `oura-auth` only swaps a code for tokens using the client
/// secret and keeps nothing; health data goes phone ↔ Oura directly.
library;

import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class OuraTokens {
  final String access;
  final String? refresh;
  final DateTime expiresAt;
  const OuraTokens(this.access, this.refresh, this.expiresAt);

  bool expiresSoon(DateTime now) => !expiresAt.isAfter(now.add(const Duration(minutes: 5)));

  Map<String, Object?> toJson() => {'a': access, 'r': refresh, 'e': expiresAt.toUtc().toIso8601String()};
  static OuraTokens? fromJson(Object? j) {
    if (j is! Map || j['a'] is! String) return null;
    final e = DateTime.tryParse('${j['e']}');
    return e == null ? null : OuraTokens(j['a'] as String, j['r'] as String?, e);
  }

  /// From the `oura-auth` function's reply.
  static OuraTokens? fromReply(Object? r, DateTime now) {
    if (r is! Map || r['access_token'] is! String || r['expires_in'] is! num) return null;
    return OuraTokens(
      r['access_token'] as String,
      r['refresh_token'] is String ? r['refresh_token'] as String : null,
      now.add(Duration(seconds: (r['expires_in'] as num).toInt())),
    );
  }
}

abstract class OuraTokenStore {
  Future<OuraTokens?> read();
  Future<void> write(OuraTokens tokens);
  Future<void> clear();
}

class SecureOuraTokenStore implements OuraTokenStore {
  static const _key = 'hux_oura_tokens_v1';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  @override
  Future<OuraTokens?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      return raw == null ? null : OuraTokens.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(OuraTokens tokens) => _storage.write(key: _key, value: jsonEncode(tokens.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// PKCE (RFC 7636): a random verifier and its SHA-256 challenge.
class Pkce {
  final String verifier;
  final String challenge;
  const Pkce(this.verifier, this.challenge);

  static const _chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';

  static String random(int length, [Random? rnd]) {
    final r = rnd ?? Random.secure();
    return List.generate(length, (_) => _chars[r.nextInt(_chars.length)]).join();
  }

  static Future<String> challengeFor(String verifier) async {
    final hash = await Sha256().hash(utf8.encode(verifier));
    return base64Url.encode(hash.bytes).replaceAll('=', '');
  }

  static Future<Pkce> create([Random? rnd]) async {
    final v = random(64, rnd);
    return Pkce(v, await challengeFor(v));
  }
}

/// The app's Oura connection, set at start-up when Oura is configured
/// (null = no Oura option on this build).
class OuraConnection {
  const OuraConnection._();
  static OuraAuth? auth;
}

class OuraConnectException implements Exception {
  final String message;
  const OuraConnectException(this.message);
  @override
  String toString() => message;
}

typedef OuraInvoker = Future<Object?> Function(String functionName, Map<String, Object?> body);

/// Opens a browser sheet at [url], returns the full callback URL.
typedef OuraBrowser = Future<String> Function(String url, String callbackScheme);

class OuraAuth {
  static const authorizeUrl = 'https://cloud.ouraring.com/oauth/authorize';
  static const callbackScheme = 'hux';

  /// Daily summaries (incl. sleep periods) and heart rate. Nothing else.
  static const scopes = 'daily heartrate';

  final String clientId;
  final String redirectUri;
  final OuraInvoker invoke;
  final OuraTokenStore store;
  final OuraBrowser browser;
  final DateTime Function() _now;

  OuraAuth({
    required this.clientId,
    required this.redirectUri,
    required this.invoke,
    required this.store,
    required this.browser,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  Future<bool> get connected async => await store.read() != null;

  /// The authorize URL for one attempt (pure; visible for tests).
  String authorizeFor(Pkce pkce, String state) => Uri.parse(authorizeUrl).replace(queryParameters: {
        'response_type': 'code',
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'scope': scopes,
        'state': state,
        'code_challenge': pkce.challenge,
        'code_challenge_method': 'S256',
      }).toString();

  /// Full connect flow. Throws [OuraConnectException] with a plain message.
  Future<void> connect() async {
    final pkce = await Pkce.create();
    final state = Pkce.random(32);
    final String callback;
    try {
      callback = await browser(authorizeFor(pkce, state), callbackScheme);
    } catch (_) {
      throw const OuraConnectException('Oura sign-in was closed.');
    }
    final q = Uri.parse(callback).queryParameters;
    if (q['error'] != null) throw const OuraConnectException('Oura access was not allowed.');
    if (q['state'] != state) throw const OuraConnectException("Oura sign-in didn't match. Please try again.");
    final code = q['code'];
    if (code == null || code.isEmpty) throw const OuraConnectException('Oura sign-in did not finish.');
    final Object? reply;
    try {
      reply = await invoke('oura-auth', {'action': 'exchange', 'code': code, 'code_verifier': pkce.verifier});
    } catch (_) {
      throw const OuraConnectException("Couldn't connect Oura right now. Please try again.");
    }
    final tokens = OuraTokens.fromReply(reply, _now());
    if (tokens == null) throw const OuraConnectException("Couldn't connect Oura right now. Please try again.");
    await store.write(tokens);
  }

  /// A valid access token, refreshing when needed; null when not
  /// connected or the connection was revoked (then it is cleared).
  Future<String?> accessToken({bool forceRefresh = false}) async {
    final t = await store.read();
    if (t == null) return null;
    if (!forceRefresh && !t.expiresSoon(_now())) return t.access;
    final refresh = t.refresh;
    if (refresh == null) {
      await store.clear();
      return null;
    }
    try {
      final reply = await invoke('oura-auth', {'action': 'refresh', 'refresh_token': refresh});
      final next = OuraTokens.fromReply(reply, _now());
      if (next == null) {
        await store.clear();
        return null;
      }
      // Oura refresh tokens are single-use: keep the new one.
      await store.write(OuraTokens(next.access, next.refresh ?? refresh, next.expiresAt));
      return next.access;
    } catch (e) {
      // Oura said no (revoked in the Oura app): forget the connection.
      // Offline or server down: keep the tokens and try next sync.
      if ('$e'.contains('oura_rejected')) await store.clear();
      return null;
    }
  }

  Future<void> disconnect() => store.clear();
}
