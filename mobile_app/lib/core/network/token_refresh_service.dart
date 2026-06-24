import 'package:dio/dio.dart';

import '../storage/token_storage.dart';
import '../../data/models/auth_response.dart';
import 'api_config.dart';

/// Refreshes access tokens via `POST /auth/refresh` without using [ApiClient] interceptors
/// (avoids recursion). Coalesces concurrent 401s into a single refresh.
class TokenRefreshService {
  TokenRefreshService({required TokenStorage tokenStorage})
      : _tokenStorage = tokenStorage;

  final TokenStorage _tokenStorage;
  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: Duration(milliseconds: ApiConfig.connectTimeout),
      receiveTimeout: Duration(milliseconds: ApiConfig.receiveTimeout),
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    ),
  );

  Future<bool>? _inFlight;

  /// Returns true if a new access token was stored; false if refresh is impossible or failed.
  Future<bool> tryRefresh() {
    if (_inFlight != null) return _inFlight!;
    _inFlight = _performRefresh().whenComplete(() => _inFlight = null);
    return _inFlight!;
  }

  Future<bool> _performRefresh() async {
    final rt = _tokenStorage.refreshToken;
    if (rt == null || rt.isEmpty) {
      await _tokenStorage.clear();
      return false;
    }
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': rt},
      );
      final data = res.data;
      if (data == null) return false;
      final auth = AuthResponse.fromJson(data);
      await _tokenStorage.saveTokens(
        accessToken: auth.accessToken,
        refreshToken: auth.refreshToken,
        expiresIn: auth.expiresIn,
        user: auth.user.toJson(),
      );
      return true;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401) {
        await _tokenStorage.clear();
      }
      return false;
    }
  }
}
