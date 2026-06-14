import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/archive_models.dart';

class ArchiveRepository {
  ArchiveRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  Future<ArchiveSummary> getSummary() async {
    try {
      final res = await _api.get<Map<String, dynamic>>('/archive/summary');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return ArchiveSummary.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<List<ArchiveJourneyItem>> listJourneys({int limit = 20, int offset = 0}) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/archive/journeys',
        queryParameters: {'limit': limit, 'offset': offset},
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final raw = data['journeys'] as List<dynamic>? ?? [];
      return raw
          .map((e) => ArchiveJourneyItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<ArchiveJourneyDetail> getJourneyDetail(String id) async {
    try {
      final res = await _api.get<Map<String, dynamic>>('/archive/journeys/$id');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return ArchiveJourneyDetail.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<ArchivePreservation> getPreservation() async {
    try {
      final res = await _api.get<Map<String, dynamic>>('/archive/preservation');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return ArchivePreservation.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<String> exportCarbonReport() async {
    try {
      final res = await _api.post<Map<String, dynamic>>('/archive/export-carbon-report');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final url = data['downloadUrl'] as String?;
      if (url == null || url.isEmpty) {
        throw ApiException(message: 'Download URL missing');
      }
      return url;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
