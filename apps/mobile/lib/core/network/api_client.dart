import 'package:dio/dio.dart';

import '../location/client_geo_context.dart';
import '../storage/token_storage.dart';
import 'api_config.dart';
import 'api_debug_log_interceptor.dart';
import 'token_refresh_service.dart';

/// Dio-based HTTP client for Breathe API.
class ApiClient {
  ApiClient({
    required this.tokenStorage,
    required this.clientGeoContext,
    required TokenRefreshService tokenRefresh,
    required void Function() onSessionExpired,
    Dio? dio,
  })  : _tokenRefresh = tokenRefresh,
        _onSessionExpired = onSessionExpired,
        _dio = dio ?? Dio(_baseOptions) {
    _dio.interceptors.add(_createClientGeoInterceptor());
    _dio.interceptors.add(_createAuthInterceptor());
    _dio.interceptors.add(_createAuthRetryInterceptor());
    if (apiDebugLoggingEnabled()) {
      _dio.interceptors.add(ApiDebugLogInterceptor());
    }
  }

  final TokenStorage tokenStorage;
  final ClientGeoContext clientGeoContext;
  final TokenRefreshService _tokenRefresh;
  final void Function() _onSessionExpired;
  final Dio _dio;

  static BaseOptions get _baseOptions => BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: Duration(milliseconds: ApiConfig.connectTimeout),
        receiveTimeout: Duration(milliseconds: ApiConfig.receiveTimeout),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      );

  Interceptor _createAuthInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = tokenStorage.accessToken;
        if (token != null && token.isNotEmpty) {
          options.headers[ApiConfig.authHeader] =
              '${ApiConfig.bearerPrefix}$token';
        }
        return handler.next(options);
      },
    );
  }

  Interceptor _createClientGeoInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) {
        final g = clientGeoContext;
        final lat = g.lat;
        final lon = g.lon;
        if (lat != null) {
          options.headers[ApiConfig.clientLatitude] = lat.toString();
        }
        if (lon != null) {
          options.headers[ApiConfig.clientLongitude] = lon.toString();
        }
        final acc = g.accuracyM;
        if (acc != null) {
          options.headers[ApiConfig.clientLocationAccuracy] = acc.toString();
        }
        final label = g.label.trim();
        if (label.isNotEmpty) {
          options.headers[ApiConfig.clientLocationLabel] =
              Uri.encodeComponent(label);
        }
        final hasCoords = lat != null && lon != null;
        final sendSource =
            hasCoords || label.isNotEmpty || g.source == 'saved';
        if (sendSource) {
          options.headers[ApiConfig.clientLocationSource] = g.source;
        }
        return handler.next(options);
      },
    );
  }

  static const _authRetryExtra = 'breathe_auth_retried';

  Interceptor _createAuthRetryInterceptor() {
    return InterceptorsWrapper(
      onError: (DioException err, ErrorInterceptorHandler handler) async {
        if (err.response?.statusCode != 401) {
          return handler.next(err);
        }
        final path = err.requestOptions.uri.path;
        if (path.contains('/auth/login') ||
            path.contains('/auth/register') ||
            path.contains('/auth/refresh')) {
          return handler.next(err);
        }
        final req = err.requestOptions;
        if (req.extra[_authRetryExtra] == true) {
          _onSessionExpired();
          return handler.next(err);
        }
        final ok = await _tokenRefresh.tryRefresh();
        if (!ok) {
          _onSessionExpired();
          return handler.next(err);
        }
        req.headers[ApiConfig.authHeader] =
            '${ApiConfig.bearerPrefix}${tokenStorage.accessToken}';
        req.extra[_authRetryExtra] = true;
        try {
          final res = await _dio.fetch(req);
          return handler.resolve(res);
        } on DioException catch (e) {
          if (e.response?.statusCode == 401) {
            _onSessionExpired();
          }
          return handler.next(e);
        }
      },
    );
  }

  Dio get dio => _dio;

  /// GET request
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) =>
      _dio.get<T>(path, queryParameters: queryParameters, options: options);

  /// POST request
  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) =>
      _dio.post<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );

  /// PATCH request
  Future<Response<T>> patch<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) =>
      _dio.patch<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );

  /// DELETE request
  Future<Response<T>> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) =>
      _dio.delete<T>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
}
