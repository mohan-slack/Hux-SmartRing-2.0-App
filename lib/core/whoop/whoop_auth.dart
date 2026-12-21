/// Connect a WHOOP account (OAuth 2) so HUX can read WHOOP's nightly HRV,
/// breathing rate and skin temperature.
///
/// Privacy (same design as Oura): the tokens stay on this phone (secure
/// storage). HUX's server function `whoop-auth` only swaps a code for
/// tokens with the client secret and keeps nothing; health data goes
/// phone ↔ WHOOP directly.
///
/// WHOOP terms that shape this: the user must authorise access; no WHOOP
/// data is used to train any AI model; none is shown to anyone else
/// without the user's opt-in.
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../oura/oura_auth.dart' show OuraTokens, OuraTokenStore, Pkce;

/// Token pair; same shape as Oura's, so the same class is used.
typedef WhoopTokens = OuraTokens;

class SecureWhoopTokenStore implements OuraTokenStore {
  static const _key = 'hux_whoop_tokens_v1';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  @override
  Future<WhoopTokens?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      return raw == null ? null : WhoopTokens.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(WhoopTokens tokens) => _storage.write(key: _key, value: jsonEncode(tokens.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// The app's WHOOP connection, set at start-up when WHOOP is configured
/// (null = no WHOOP option on this build).
class WhoopConnection {
  const WhoopConnection._();
  static WhoopAuth? auth;
}

class WhoopConnectException implements Exception {
  final String message;
  const WhoopConnectException(this.message);
  @override
  String toString() => message;
}

typedef WhoopInvoker = Future<Object?> Function(String functionName, Map<String, Object?> body);
typedef WhoopBrowser = Future<String> Function(String url, String callbackScheme);

class WhoopAuth {
  static const authorizeUrl = 'https://api.prod.whoop.com/oauth/oauth2/auth';
  static const callbackScheme = 'hux';

  /// Sleep and recovery only; `offline` is what gives a refresh token.
  static const scopes = 'read:sleep read:recovery offline';

  /// WHOOP asks for an 8-character state when the app makes it.
  static const stateLength = 8;

  final String clientId;
  final String redirectUri;
  final WhoopInvoker invoke;
  final OuraTokenStore store;
  final WhoopBrowser browser;
  final DateTime Function() _now;

  WhoopAuth({
    required this.clientId,
    required this.redirectUri,
    required this.invoke,
    required this.store,
    required this.browser,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  Future<bool> get connected async => await store.read() != null;

  /// The authorize URL for one attempt (pure; visible for tests).
  String authorizeFor(String state) => Uri.parse(authorizeUrl).replace(queryParameters: {
        'response_type': 'code',
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'scope': scopes,
        'state': state,
      }).toString();

  /// Full connect flow. Throws [WhoopConnectException] with a plain message.
  Future<void> connect() async {
    final state = Pkce.random(stateLength);
    final String callback;
    try {
      callback = await browser(authorizeFor(state), callbackScheme);
    } catch (_) {
      throw const WhoopConnectException('WHOOP sign-in was closed.');
    }
    final q = Uri.parse(callback).queryParameters;
    if (q['error'] != null) throw const WhoopConnectException('WHOOP access was not allowed.');
    if (q['state'] != state) throw const WhoopConnectException("WHOOP sign-in didn't match. Please try again.");
    final code = q['code'];
    if (code == null || code.isEmpty) throw const WhoopConnectException('WHOOP sign-in did not finish.');
    final Object? reply;
    try {
      reply = await invoke('whoop-auth', {'action': 'exchange', 'code': code});
    } catch (_) {
      throw const WhoopConnectException("Couldn't connect WHOOP right now. Please try again.");
    }
    final tokens = WhoopTokens.fromReply(reply, _now());
    if (tokens == null || tokens.refresh == null) {
      throw const WhoopConnectException("Couldn't connect WHOOP right now. Please try again.");
    }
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
      final reply = await invoke('whoop-auth', {'action': 'refresh', 'refresh_token': refresh});
      final next = WhoopTokens.fromReply(reply, _now());
      if (next == null) {
        await store.clear();
        return null;
      }
      // WHOOP refresh tokens are single-use: always keep the new one.
      await store.write(WhoopTokens(next.access, next.refresh ?? refresh, next.expiresAt));
      return next.access;
    } catch (e) {
      // WHOOP said no (revoked in the WHOOP app): forget the connection.
      // Offline or server down: keep the tokens and try next sync.
      if ('$e'.contains('whoop_rejected')) await store.clear();
      return null;
    }
  }

  Future<void> disconnect() => store.clear();
}
