import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

const _kLogTag = '[BreatheHTTP]';

/// Logs outgoing requests and incoming responses for debugging.
/// Redacts `Authorization`; truncates very large bodies.
class ApiDebugLogInterceptor extends Interceptor {
  ApiDebugLogInterceptor({
    this.maxBodyChars = 8192,
  });

  final int maxBodyChars;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _log('→ ${options.method} ${_fullUri(options)}');
    final h = Map<String, dynamic>.from(options.headers);
    final auth = h['Authorization'] ?? h['authorization'];
    if (auth != null) {
      h['Authorization'] = _redactAuth(auth.toString());
    }
    _log('  headers: ${_truncate(jsonEncode(h))}');
    final data = options.data;
    if (data != null) {
      _log('  body: ${_truncate(_stringifyData(data))}');
    }
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    final r = response;
    _log(
      '← ${r.statusCode} ${r.requestOptions.method} ${_fullUri(r.requestOptions)}',
    );
    _log('  data: ${_truncate(_stringifyData(r.data))}');
    handler.next(r);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final req = err.requestOptions;
    _log(
      '✗ ${err.type} ${err.response?.statusCode ?? ''} ${req.method} ${_fullUri(req)} ${err.message ?? ''}',
    );
    final d = err.response?.data;
    if (d != null) {
      _log('  data: ${_truncate(_stringifyData(d))}');
    }
    handler.next(err);
  }

  static String _fullUri(RequestOptions o) {
    try {
      return o.uri.toString();
    } catch (_) {
      return '${o.baseUrl}${o.path}';
    }
  }

  static String _redactAuth(String v) {
    if (v.length <= 24) return '***';
    return '${v.substring(0, 12)}…(redacted)';
  }

  String _truncate(String s) {
    if (s.length <= maxBodyChars) return s;
    return '${s.substring(0, maxBodyChars)}… [${s.length - maxBodyChars} more chars]';
  }

  static String _stringifyData(dynamic data) {
    if (data is String) return data;
    try {
      return const JsonEncoder.withIndent('  ').convert(data);
    } catch (_) {
      return data.toString();
    }
  }

  static void _log(String message) {
    debugPrint('$_kLogTag $message');
  }
}

/// Default **on** in debug builds. Opt out: `API_DEBUG_LOG=false` in `.env`.
/// Release: set `API_DEBUG_LOG=true` to enable.
bool apiDebugLoggingEnabled() {
  final v = dotenv.env['API_DEBUG_LOG']?.trim().toLowerCase();
  if (v == 'false' || v == '0' || v == 'no') return false;
  if (kDebugMode) return true;
  return v == 'true' || v == '1' || v == 'yes';
}
