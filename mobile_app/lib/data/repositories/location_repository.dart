import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/current_location.dart';
import '../models/place_search_result.dart';
import '../models/saved_location_item.dart';

/// Repository for location/geocoding.
class LocationRepository {
  LocationRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  /// Resolve current location (label for top nav).
  Future<CurrentLocation> getCurrent({
    double? lat,
    double? lon,
    bool? useDeviceLocation,
  }) async {
    try {
      final q = <String, dynamic>{};
      if (lat != null) q['lat'] = lat;
      if (lon != null) q['lon'] = lon;
      if (useDeviceLocation != null) q['useDeviceLocation'] = useDeviceLocation;

      final res = await _api.get<Map<String, dynamic>>(
        '/locations/current',
        queryParameters: q.isEmpty ? null : q,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return CurrentLocation.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Default location when API is unavailable or not yet called.
  static CurrentLocation get defaultLocation => const CurrentLocation(
        label: 'New York, NY',
        lat: 40.7128,
        lon: -74.0060,
        address: 'New York, NY, USA',
      );

  Future<SavedLocationsResult> listSaved({String? search}) async {
    try {
      final q = <String, dynamic>{};
      if (search != null && search.trim().isNotEmpty) {
        q['search'] = search.trim();
      }
      final res = await _api.get<Map<String, dynamic>>(
        '/locations/saved',
        queryParameters: q.isEmpty ? null : q,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return SavedLocationsResult.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `GET /locations/saved/:id` — AQI + forecast + composition for detail screen.
  Future<Map<String, dynamic>> getSavedDetail(String id) async {
    try {
      final res = await _api.get<Map<String, dynamic>>('/locations/saved/$id');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<List<PlaceSearchResult>> searchPlaces(String query, {int limit = 12}) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/locations/search',
        queryParameters: {'q': query, 'limit': limit},
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      final raw = data['results'] as List<dynamic>? ?? [];
      return raw
          .map((e) => PlaceSearchResult.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<PlaceSearchResult> getPlaceDetails(String placeId) async {
    try {
      final res = await _api.get<Map<String, dynamic>>('/locations/places/$placeId');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return PlaceSearchResult.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> addSaved({
    required String address,
    required String displayName,
    required String label,
    required String placeId,
    required double lat,
    required double lon,
  }) async {
    try {
      final res = await _api.post<Map<String, dynamic>>(
        '/locations/saved',
        data: {
          'address': address,
          'displayName': displayName,
          'label': label,
          'placeId': placeId,
          'lat': lat,
          'lon': lon,
        },
      );
      return res.data ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `PATCH /locations/saved/:id` — display name, icon, label, coordinates (optional fields).
  Future<Map<String, dynamic>> updateSaved({
    required String id,
    String? displayName,
    String? icon,
    String? label,
    double? lat,
    double? lon,
    String? address,
    String? placeId,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (displayName != null) body['displayName'] = displayName;
      if (icon != null) body['icon'] = icon;
      if (label != null) body['label'] = label;
      if (lat != null) body['lat'] = lat;
      if (lon != null) body['lon'] = lon;
      if (address != null) body['address'] = address;
      if (placeId != null) body['placeId'] = placeId;
      if (body.isEmpty) {
        throw ApiException(message: 'Nothing to update');
      }
      final res = await _api.patch<Map<String, dynamic>>(
        '/locations/saved/$id',
        data: body,
      );
      return res.data ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `DELETE /locations/saved/:id`
  Future<void> deleteSaved(String id) async {
    try {
      await _api.delete<void>('/locations/saved/$id');
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// `POST /locations/saved/:id/set-primary` — only one primary per user (backend clears others).
  Future<void> setSavedPrimary(String id) async {
    try {
      await _api.post<void>('/locations/saved/$id/set-primary');
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
