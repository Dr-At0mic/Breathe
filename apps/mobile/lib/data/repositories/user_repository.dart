import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/avatar_debug_log.dart';
import '../models/health_preferences.dart';
import '../models/notification_settings.dart';
import '../models/user_brief.dart';

/// Authenticated user profile, health prefs, notifications, avatar.
class UserRepository {
  UserRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  /// `GET /users/me`
  Future<UserBrief> getMe() async {
    try {
      final res = await _api.get<Map<String, dynamic>>('/users/me');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final u = UserBrief.fromJson(data);
      logAvatarDebug(
        'GET /users/me avatarUrl from JSON: ${data['avatarUrl']}\n'
        '  parsed UserBrief.avatarUrl: ${u.avatarUrl}',
      );
      return u;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `PATCH /users/me`
  Future<UserBrief> patchProfile({
    String? displayName,
    String? avatarUrl,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (displayName != null) body['displayName'] = displayName;
      if (avatarUrl != null) body['avatarUrl'] = avatarUrl;
      final res = await _api.patch<Map<String, dynamic>>(
        '/users/me',
        data: body,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return UserBrief.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `POST /users/me/avatar` — multipart field `file`.
  Future<String> uploadAvatar(String filePath) async {
    try {
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(filePath),
      });
      final res = await _api.dio.post<Map<String, dynamic>>(
        '/users/me/avatar',
        data: formData,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final url = (data['avatarUrl'] as String?)?.trim();
      if (url != null && url.isNotEmpty) {
        return url;
      }
      // Upload succeeded but presign may be unavailable — same URL as GET /users/me.
      final me = await getMe();
      final resolved = me.avatarUrl?.trim();
      if (resolved != null && resolved.isNotEmpty) {
        return resolved;
      }
      throw ApiException(
        message:
            'Avatar uploaded but no viewable URL was returned. For local dev, configure '
            'Garage/S3 presigning (GARAGE_*) so avatars resolve to HTTPS.',
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `GET /users/me/health-preferences`
  Future<HealthPreferences> getHealthPreferences() async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/users/me/health-preferences',
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return HealthPreferences.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `PATCH /users/me/health-preferences`
  Future<HealthPreferences> patchHealthPreferences(
    HealthPreferences preferences,
  ) async {
    try {
      final res = await _api.patch<Map<String, dynamic>>(
        '/users/me/health-preferences',
        data: preferences.toPatchBody(),
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return HealthPreferences.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `GET /users/me/notifications`
  Future<NotificationSettings> getNotificationSettings() async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/users/me/notifications',
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return NotificationSettings.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `PATCH /users/me/notifications`
  Future<NotificationSettings> patchNotificationSettings({
    required bool enabled,
  }) async {
    try {
      final res = await _api.patch<Map<String, dynamic>>(
        '/users/me/notifications',
        data: {'enabled': enabled},
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return NotificationSettings.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `POST /users/me/push-token` — register FCM/APNs device token.
  Future<void> registerPushToken({
    required String token,
    required String platform,
  }) async {
    try {
      await _api.post<void>(
        '/users/me/push-token',
        data: {'token': token, 'platform': platform},
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
