/// Connect an Ultrahuman account (Ring AIR) through Ultrahuman's Partner
/// API (OAuth 2) so HUX can read nightly HRV, sleep stages and breathing.
///
/// Privacy (same design as Oura and WHOOP): the tokens stay on this phone
/// (secure storage). HUX's server function `ultrahuman-auth` only swaps
/// and refreshes tokens with the client secret, keeps nothing, and
/// revokes access when the user disconnects. Health data goes phone ↔
/// Ultrahuman directly.
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../oura/oura_auth.dart' show OuraTokens, OuraTokenStore, Pkce;

typedef UltrahumanTokens = OuraTokens;

class SecureUltrahumanTokenStore implements OuraTokenStore {
  static const _key = 'hux_ultrahuman_tokens_v1';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  @override
  Future<UltrahumanTokens?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      return raw == null ? null : UltrahumanTokens.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(UltrahumanTokens tokens) => _storage.write(key: _key, value: jsonEncode(tokens.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// The app's Ultrahuman connection, set at start-up when configured
/// (null = no Ultrahuman option on this build).
class UltrahumanConnection {
  const UltrahumanConnection._();
  static UltrahumanAuth? auth;
}

class UltrahumanConnectException implements Exception {
  final String message;
  const UltrahumanConnectException(this.message);
  @override
  String toString() => message;
}

typedef UltrahumanInvoker = Future<Object?> Function(String functionName, Map<String, Object?> body);
typedef UltrahumanBrowser = Future<String> Function(String url, String callbackScheme);

class UltrahumanAuth {
  static const authorizeUrl = 'https://auth.ultrahuman.com/authorise';
  static const callbackScheme = 'hux';

  /// Ring data only (sleep, HRV, heart rate). No CGM, no profile.
  static const scopes = 'ring_data';

  final String clientId;
  final String redirectUri;
  final UltrahumanInvoker invoke;
  final OuraTokenStore store;
  final UltrahumanBrowser browser;
  final DateTime Function() _now;

  UltrahumanAuth({
    required this.clientId,
    required this.redirectUri,
    required this.invoke,
    required this.store,
    required this.browser,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  Future<bool> get connected async => await store.read() != null;

  String authorizeFor(String state) => Uri.parse(authorizeUrl).replace(queryParameters: {
        'response_type': 'code',
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'scope': scopes,
        'state': state,
      }).toString();

  Future<void> connect() async {
    final state = Pkce.random(32);
    final String callback;
    try {
      callback = await browser(authorizeFor(state), callbackScheme);
    } catch (_) {
      throw const UltrahumanConnectException('Ultrahuman sign-in was closed.');
    }
    final q = Uri.parse(callback).queryParameters;
    if (q['error'] != null) throw const UltrahumanConnectException('Ultrahuman access was not allowed.');
    if (q['state'] != state) throw const UltrahumanConnectException("Ultrahuman sign-in didn't match. Please try again.");
    final code = q['code'];
    if (code == null || code.isEmpty) throw const UltrahumanConnectException('Ultrahuman sign-in did not finish.');
    final Object? reply;
    try {
      reply = await invoke('ultrahuman-auth', {'action': 'exchange', 'code': code});
    } catch (_) {
      throw const UltrahumanConnectException("Couldn't connect Ultrahuman right now. Please try again.");
    }
    final tokens = UltrahumanTokens.fromReply(reply, _now());
    if (tokens == null) throw const UltrahumanConnectException("Couldn't connect Ultrahuman right now. Please try again.");
    await store.write(tokens);
  }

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
      final reply = await invoke('ultrahuman-auth', {'action': 'refresh', 'refresh_token': refresh});
      final next = UltrahumanTokens.fromReply(reply, _now());
      if (next == null) {
        await store.clear();
        return null;
      }
      // A refresh returns a new refresh token: always keep the new one.
      await store.write(UltrahumanTokens(next.access, next.refresh ?? refresh, next.expiresAt));
      return next.access;
    } catch (e) {
      if ('$e'.contains('ultrahuman_rejected')) await store.clear();
      return null;
    }
  }

  /// Forgets the tokens on the phone and asks Ultrahuman to revoke them
  /// (best effort: offline still disconnects here).
  Future<void> disconnect() async {
    final t = await store.read();
    await store.clear();
    if (t == null) return;
    try {
      await invoke('ultrahuman-auth', {'action': 'revoke', 'token': t.refresh ?? t.access});
    } catch (_) {}
  }
}
