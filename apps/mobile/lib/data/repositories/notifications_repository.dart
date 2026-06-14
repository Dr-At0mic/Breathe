import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/notification_item.dart';

class NotificationsRepository {
  NotificationsRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  Future<List<NotificationItem>> list({int limit = 30}) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/notifications',
        queryParameters: {'limit': limit},
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final raw = data['items'] as List<dynamic>? ?? [];
      return raw
          .map((e) => NotificationItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> markAllRead() async {
    try {
      await _api.post<Map<String, dynamic>>('/notifications/read-all');
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
