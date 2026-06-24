import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persistent storage for auth tokens.
class TokenStorage {
  TokenStorage(this._prefs);

  final SharedPreferences _prefs;

  static const _keyAccessToken = 'breathe_access_token';
  static const _keyRefreshToken = 'breathe_refresh_token';
  static const _keyExpiresAt = 'breathe_expires_at';
  static const _keyUser = 'breathe_user';

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresIn,
    Map<String, dynamic>? user,
  }) async {
    await Future.wait([
      _prefs.setString(_keyAccessToken, accessToken),
      _prefs.setString(_keyRefreshToken, refreshToken),
      _prefs.setInt(
        _keyExpiresAt,
        DateTime.now().millisecondsSinceEpoch + (expiresIn * 1000),
      ),
      if (user != null) _prefs.setString(_keyUser, jsonEncode(user)),
    ]);
  }

  String? get accessToken => _prefs.getString(_keyAccessToken);
  String? get refreshToken => _prefs.getString(_keyRefreshToken);

  Map<String, dynamic>? get storedUser {
    final raw = _prefs.getString(_keyUser);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  bool get hasValidToken => accessToken != null && accessToken!.isNotEmpty;

  Future<void> clear() async {
    await Future.wait([
      _prefs.remove(_keyAccessToken),
      _prefs.remove(_keyRefreshToken),
      _prefs.remove(_keyExpiresAt),
      _prefs.remove(_keyUser),
    ]);
  }

  /// Merges [fields] into cached user JSON (e.g. after avatar upload).
  Future<void> mergeStoredUser(Map<String, dynamic> fields) async {
    final cur = storedUser;
    if (cur == null) return;
    cur.addAll(fields);
    await _prefs.setString(_keyUser, jsonEncode(cur));
  }
}
