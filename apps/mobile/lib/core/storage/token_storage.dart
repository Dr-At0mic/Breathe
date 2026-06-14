import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Encrypted persistence for auth tokens with an in-memory cache for sync reads.
///
/// Access / refresh tokens live in [FlutterSecureStorage]. Cached user profile
/// (display name, avatar URL) stays in [SharedPreferences] — not secret.
class TokenStorage {
  TokenStorage({
    required SharedPreferences prefs,
    FlutterSecureStorage? secure,
  })  : _prefs = prefs,
        _secure = secure ?? _defaultSecureStorage();

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  static const _legacyAccessKey = 'breathe_access_token';
  static const _legacyRefreshKey = 'breathe_refresh_token';
  static const _legacyExpiresKey = 'breathe_expires_at';

  static const _accessKey = 'breathe_access_token';
  static const _refreshKey = 'breathe_refresh_token';
  static const _expiresKey = 'breathe_expires_at';
  static const _userKey = 'breathe_user';

  String? _accessToken;
  String? _refreshToken;
  bool _loaded = false;

  static FlutterSecureStorage _defaultSecureStorage() {
    return const FlutterSecureStorage(
      aOptions: AndroidOptions(resetOnError: true),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    );
  }

  /// Load secure tokens into memory. Call once during app startup before API use.
  Future<void> init() async {
    if (_loaded) return;
    await _migrateFromLegacyPrefsIfNeeded();

    final values = await Future.wait([
      _secure.read(key: _accessKey),
      _secure.read(key: _refreshKey),
    ]);
    _accessToken = values[0];
    _refreshToken = values[1];
    _loaded = true;
  }

  Future<void> _migrateFromLegacyPrefsIfNeeded() async {
    final legacyAccess = _prefs.getString(_legacyAccessKey);
    final legacyRefresh = _prefs.getString(_legacyRefreshKey);
    if (legacyAccess == null && legacyRefresh == null) return;

    final legacyExpires = _prefs.getInt(_legacyExpiresKey);
    final writes = <Future<void>>[
      if (legacyAccess != null)
        _secure.write(key: _accessKey, value: legacyAccess),
      if (legacyRefresh != null)
        _secure.write(key: _refreshKey, value: legacyRefresh),
      if (legacyExpires != null)
        _secure.write(key: _expiresKey, value: legacyExpires.toString()),
    ];
    if (writes.isNotEmpty) await Future.wait(writes);

    await Future.wait([
      _prefs.remove(_legacyAccessKey),
      _prefs.remove(_legacyRefreshKey),
      _prefs.remove(_legacyExpiresKey),
    ]);
  }

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresIn,
    Map<String, dynamic>? user,
  }) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    final expiresAt =
        DateTime.now().millisecondsSinceEpoch + (expiresIn * 1000);

    await Future.wait([
      _secure.write(key: _accessKey, value: accessToken),
      _secure.write(key: _refreshKey, value: refreshToken),
      _secure.write(key: _expiresKey, value: expiresAt.toString()),
      if (user != null) _prefs.setString(_userKey, jsonEncode(user)),
    ]);
  }

  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;

  Map<String, dynamic>? get storedUser {
    final raw = _prefs.getString(_userKey);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  bool get hasValidToken =>
      _accessToken != null && _accessToken!.isNotEmpty;

  Future<void> clear() async {
    _accessToken = null;
    _refreshToken = null;
    await Future.wait([
      _secure.delete(key: _accessKey),
      _secure.delete(key: _refreshKey),
      _secure.delete(key: _expiresKey),
      _prefs.remove(_userKey),
    ]);
  }

  /// Merges [fields] into cached user JSON (e.g. after avatar upload).
  Future<void> mergeStoredUser(Map<String, dynamic> fields) async {
    final cur = storedUser;
    if (cur == null) return;
    cur.addAll(fields);
    await _prefs.setString(_userKey, jsonEncode(cur));
  }
}
