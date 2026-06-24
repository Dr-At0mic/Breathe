import 'package:flutter_dotenv/flutter_dotenv.dart';

/// API configuration for Breathe backend.
abstract final class ApiConfig {
  /// Base URL from [.env] key `API_BASE_URL`.
  /// Falls back to production if the key is missing or empty.
  static String get baseUrl {
    final raw = dotenv.env['API_BASE_URL']?.trim();
    if (raw == null || raw.isEmpty) {
      return _defaultBaseUrl;
    }
    final url = raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
    return url;
  }

  static const String _defaultBaseUrl = 'https://api.breathe.app/v1';

  /// Seconds between automatic background refreshes (saved locations, detail, home forecast, tab bus).
  /// Env: `BACKGROUND_REFRESH_INTERVAL_SEC`. Default **300** (5 minutes). Minimum **30** to avoid abuse.
  static int get backgroundRefreshIntervalSec {
    final raw = dotenv.env['BACKGROUND_REFRESH_INTERVAL_SEC']?.trim();
    if (raw == null || raw.isEmpty) return 300;
    final n = int.tryParse(raw);
    if (n == null) return 300;
    if (n < 30) return 30;
    if (n > 86400) return 86400;
    return n;
  }

  static Duration get backgroundRefreshInterval =>
      Duration(seconds: backgroundRefreshIntervalSec);

  /// `true` when running on Android emulator / similar — [localhostReplacementHost] uses `10.0.2.2`.
  /// Physical devices: set `IS_EMULATOR=false` (or omit) and set [lanHost] so media URLs work.
  static bool get isEmulator {
    final v = dotenv.env['IS_EMULATOR']?.trim().toLowerCase();
    return v == 'true' || v == '1' || v == 'yes';
  }

  /// Your PC IPv4 for a **real phone** on the same Wi‑Fi (e.g. `192.168.1.100`).
  /// Used to rewrite `http://localhost:PORT/...` avatar/media URLs when `IS_EMULATOR` is false.
  static String? get lanHost {
    final h = dotenv.env['LAN_HOST']?.trim();
    if (h == null || h.isEmpty) return null;
    return h.split(':').first;
  }

  /// Host only (no port) substituted for `localhost` / `127.0.0.1` in [rewriteLocalhostForDeviceUrl].
  static String? get localhostReplacementHost {
    if (isEmulator) return '10.0.2.2';
    return lanHost;
  }

  /// Rewrites local-only media URLs so emulators/phones can load them.
  static String rewriteLocalhostForDeviceUrl(String url) {
    final host = localhostReplacementHost;
    if (host == null || host.isEmpty) return url;
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    if (uri.host != 'localhost' && uri.host != '127.0.0.1') return url;
    return uri.replace(host: host).toString();
  }

  /// Connection timeout in milliseconds.
  static const int connectTimeout = 15000;

  /// Receive timeout in milliseconds.
  static const int receiveTimeout = 15000;

  /// Receive timeout for `GET /air-quality/home-bundle` only (heavy payload / upstream calls).
  ///
  /// Env: `HOME_BUNDLE_RECEIVE_TIMEOUT_MS`. Default **60000**. Clamped 5000–300000.
  static int get homeBundleReceiveTimeoutMs {
    final raw = dotenv.env['HOME_BUNDLE_RECEIVE_TIMEOUT_MS']?.trim();
    if (raw == null || raw.isEmpty) return 60000;
    final n = int.tryParse(raw);
    if (n == null) return 60000;
    if (n < 5000) return 5000;
    if (n > 300000) return 300000;
    return n;
  }

  /// Auth header key.
  static const String authHeader = 'Authorization';

  /// Bearer prefix for tokens.
  static const String bearerPrefix = 'Bearer ';

  /// Sent on every request so the backend can associate traffic with device location.
  static const String clientLatitude = 'X-Client-Latitude';
  static const String clientLongitude = 'X-Client-Longitude';
  static const String clientLocationAccuracy = 'X-Client-Location-Accuracy';
  static const String clientLocationLabel = 'X-Client-Location-Label';
  static const String clientLocationSource = 'X-Client-Location-Source';
}
