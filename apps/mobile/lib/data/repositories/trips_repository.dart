import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/driving_route_model.dart';
import '../models/trip_detail_model.dart';
import '../models/trip_list_models.dart';

class TripsRepository {
  TripsRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  Future<List<UpcomingTripSummary>> listUpcoming({int limit = 20}) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/trips',
        queryParameters: {'status': 'upcoming', 'limit': limit},
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final raw = data['upcoming'] as List<dynamic>? ?? [];
      return raw
          .map((e) => UpcomingTripSummary.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// OSRM driving routes + AQI scoring. Throws [ApiException] when the API rejects the request.
  Future<DrivingRouteResponse> getDrivingRoute(String tripId) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/trips/$tripId/driving-route',
      );
      final data = res.data;
      if (data == null) {
        throw ApiException(message: 'Empty driving-route response');
      }
      return DrivingRouteResponse.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<TripDetail> getTrip(
    String id, {
    bool compareWithPrimarySaved = true,
  }) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/trips/$id',
        queryParameters: {
          if (compareWithPrimarySaved) 'compareWithPrimarySaved': 'true',
        },
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return TripDetail.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> completeTrip(String id) async {
    try {
      await _api.post<Map<String, dynamic>>('/trips/$id/complete');
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<List<DraftTripSummary>> listDrafts({int limit = 20}) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/trips',
        queryParameters: {'status': 'draft', 'limit': limit},
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final raw = data['drafts'] as List<dynamic>? ?? [];
      return raw
          .map((e) => DraftTripSummary.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `YYYY-MM-DD` for [startDate] / [endDate].
  Future<TripDetail> createTrip({
    required String destination,
    String? tripName,
    String? placeId,
    String? originLabel,
    String? originPlaceId,
    double? originLat,
    double? originLon,
    required String startDate,
    required String endDate,
    required String transportMode,
    required bool aqiOptimizationEnabled,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/trips',
        data: {
          'destination': destination,
          if (tripName != null && tripName.trim().isNotEmpty) 'tripName': tripName.trim(),
          if (placeId != null && placeId.trim().isNotEmpty) 'placeId': placeId.trim(),
          if (originLabel != null && originLabel.trim().isNotEmpty)
            'originLabel': originLabel.trim(),
          if (originPlaceId != null && originPlaceId.trim().isNotEmpty)
            'originPlaceId': originPlaceId.trim(),
          if (originLat != null) 'originLat': originLat,
          if (originLon != null) 'originLon': originLon,
          'startDate': startDate,
          'endDate': endDate,
          'transportMode': transportMode,
          'aqiOptimizationEnabled': aqiOptimizationEnabled,
        },
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return TripDetail.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Returns draft id for lists; does not fetch full [TripDetail].
  Future<String> createDraft({
    required String destination,
    String? tripName,
    String? placeId,
    String? originLabel,
    String? originPlaceId,
    double? originLat,
    double? originLon,
    String? startDate,
    String? endDate,
    required String transportMode,
    required bool aqiOptimizationEnabled,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/trips/drafts',
        data: {
          'destination': destination,
          if (tripName != null && tripName.trim().isNotEmpty) 'tripName': tripName.trim(),
          if (placeId != null && placeId.trim().isNotEmpty) 'placeId': placeId.trim(),
          if (originLabel != null && originLabel.trim().isNotEmpty)
            'originLabel': originLabel.trim(),
          if (originPlaceId != null && originPlaceId.trim().isNotEmpty)
            'originPlaceId': originPlaceId.trim(),
          if (originLat != null) 'originLat': originLat,
          if (originLon != null) 'originLon': originLon,
          if (startDate != null && startDate.isNotEmpty) 'startDate': startDate,
          if (endDate != null && endDate.isNotEmpty) 'endDate': endDate,
          'transportMode': transportMode,
          'aqiOptimizationEnabled': aqiOptimizationEnabled,
        },
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final id = data['id'] as String?;
      if (id == null || id.isEmpty) throw ApiException(message: 'Draft id missing');
      return id;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<TripDetail> updateTrip(
    String id, {
    String? tripName,
    String? destination,
    String? startDate,
    String? endDate,
    String? transportMode,
  }) async {
    try {
      final res = await _api.patch<Map<String, dynamic>>(
        '/trips/$id',
        data: {
          if (tripName != null) 'tripName': tripName,
          if (destination != null) 'destination': destination,
          if (startDate != null) 'startDate': startDate,
          if (endDate != null) 'endDate': endDate,
          if (transportMode != null) 'transportMode': transportMode,
        },
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return TripDetail.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<TripDetail> confirmTrip(String id) async {
    try {
      final res = await _api.post<Map<String, dynamic>>('/trips/$id/confirm');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return TripDetail.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
