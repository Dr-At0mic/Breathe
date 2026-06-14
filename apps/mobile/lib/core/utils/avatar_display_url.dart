import '../network/api_config.dart';
import 'avatar_debug_log.dart';

/// Normalizes [avatarUrl] from `GET /users/me` for safe network image loading (avatars).
///
/// - Drops empty strings and non-HTTP internal refs (`garage:`, `s3://`) that
///   the backend may still serve if object storage presigning is misconfigured.
/// - Resolves root-relative paths (`/uploads/...`) against [ApiConfig.baseUrl].
String? avatarUrlForDisplay(String? raw) {
  if (raw == null) {
    logAvatarDebug('resolve: raw=null → no image');
    return null;
  }
  final s = raw.trim();
  if (s.isEmpty) {
    logAvatarDebug('resolve: raw empty → no image');
    return null;
  }

  final lower = s.toLowerCase();
  if (lower.startsWith('garage:') || lower.startsWith('s3://')) {
    logAvatarDebug('resolve: raw="$s" → dropped (non-HTTP storage ref)');
    return null;
  }

  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    final out = ApiConfig.rewriteLocalhostForDeviceUrl(s);
    logAvatarDebug(
      'resolve: api="$s"\n'
      '  → display="$out"\n'
      '  IS_EMULATOR=${ApiConfig.isEmulator} LAN_HOST=${ApiConfig.lanHost ?? "(unset)"}',
    );
    return out;
  }

  if (s.startsWith('/')) {
    try {
      final out = Uri.parse(ApiConfig.baseUrl).resolve(s).toString();
      logAvatarDebug('resolve: relative raw="$s" → display="$out"');
      return out;
    } catch (e) {
      logAvatarDebug('resolve: relative raw="$s" → error $e');
      return null;
    }
  }

  logAvatarDebug('resolve: passthrough raw="$s"');
  return s;
}
