import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';
import '../models/air_quality_current.dart';
import '../models/air_quality_daily_forecast.dart';
import '../models/air_quality_hourly_forecast.dart';
import '../models/air_quality_params.dart';
import '../models/air_quality_peaks.dart';
import '../models/air_quality_recommendations.dart';
import '../models/air_quality_regional_comparison.dart';
import '../models/home_air_data.dart';
import '../models/predicted_aqi.dart';
import '../../ml/on_device_ml_service.dart';

/// Repository for air quality data.
class AirQualityRepository {
  AirQualityRepository({
    required ApiClient apiClient,
    OnDeviceMlService? onDeviceMl,
  })  : _api = apiClient,
        _onDeviceMl = onDeviceMl;

  final ApiClient _api;
  final OnDeviceMlService? _onDeviceMl;

  /// Fetch current AQI for a location.
  Future<AirQualityCurrent> getCurrent(AirQualityParams params) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/current',
        queryParameters: params.toQuery(),
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return AirQualityCurrent.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Default coordinates until the app resolves device / saved location.
  static const AirQualityParams defaultHomeParams = AirQualityParams(
    lat: 40.7128,
    lon: -74.0060,
    units: 'imperial',
  );

  /// Fetch current AQI for a default location (e.g. New York).
  /// Uses placeId when backend supports it, or lat/lon fallback.
  Future<AirQualityCurrent> getCurrentDefault() async {
    return getCurrent(defaultHomeParams);
  }

  /// Hourly / 24h forecast (`GET /air-quality/forecast/hourly`).
  Future<AirQualityHourlyForecast> getForecastHourly(
    AirQualityParams params, {
    int hours = 24,
  }) async {
    try {
      final q = {...params.toQuery(), 'hours': hours};
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/forecast/hourly',
        queryParameters: q,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return AirQualityHourlyForecast.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Daily forecast for a date range (`GET /air-quality/forecast/daily`).
  Future<AirQualityDailyForecast> getForecastDaily(
    AirQualityParams params, {
    required String startDate,
    required String endDate,
  }) async {
    try {
      final q = {
        ...params.toQuery(),
        'startDate': startDate,
        'endDate': endDate,
      };
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/forecast/daily',
        queryParameters: q,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return AirQualityDailyForecast.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Directional peer AQIs vs reference point (`GET /air-quality/regional-comparison`).
  Future<RegionalComparisonResponse> getRegionalComparison(
    AirQualityParams params, {
    double? radiusKm,
    int? limit,
  }) async {
    try {
      final q = Map<String, dynamic>.from(params.toQuery());
      if (radiusKm != null) q['radiusKm'] = radiusKm;
      if (limit != null) q['limit'] = limit;
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/regional-comparison',
        queryParameters: q,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return RegionalComparisonResponse.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Forecast-window peak bands (`GET /air-quality/peaks`).
  Future<PeakPollutionResponse> getPeaks(
    AirQualityParams params, {
    int? windowDays,
  }) async {
    try {
      final q = Map<String, dynamic>.from(params.toQuery());
      if (windowDays != null) q['windowDays'] = windowDays;
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/peaks',
        queryParameters: q,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return PeakPollutionResponse.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Health-oriented copy + structured tips (`GET /air-quality/recommendations`).
  Future<AirQualityRecommendations> getRecommendations(
    AirQualityParams params,
  ) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/recommendations',
        queryParameters: params.toQuery(),
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return AirQualityRecommendations.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Home screen bundle: single `GET /air-quality/home-bundle` (current, forecasts,
  /// recommendations, forecast extras, clipped home summary).
  Future<HomeAirData> loadHomeDefault() => loadHome(defaultHomeParams);

  Future<HomeAirData> loadHome(AirQualityParams params) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/home-bundle',
        queryParameters: params.toQuery(),
        options: Options(
          receiveTimeout: Duration(
            milliseconds: ApiConfig.homeBundleReceiveTimeoutMs,
          ),
        ),
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return HomeAirData.fromBundleJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// ML / heuristic predicted AQI — on-device ONNX first, then `GET /air-quality/predicted`.
  Future<PredictedAqi> getPredicted(
    AirQualityParams params, {
    String? startDate,
    String? endDate,
  }) async {
    final lat = params.lat;
    final lon = params.lon;
    if (_onDeviceMl != null && lat != null && lon != null) {
      final local = await _onDeviceMl.predict(lat: lat, lon: lon);
      if (local != null) return local;
    }

    try {
      final q = Map<String, dynamic>.from(params.toQuery());
      if (startDate != null) q['startDate'] = startDate;
      if (endDate != null) q['endDate'] = endDate;
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/predicted',
        queryParameters: q,
      );
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return PredictedAqi.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Regional comparison + peak bands in one request (`GET /air-quality/forecast-extras`).
  Future<({RegionalComparisonResponse? regional, PeakPollutionResponse? peaks})>
      getForecastExtras(AirQualityParams params) async {
    try {
      final res = await _api.get<Map<String, dynamic>>(
        '/air-quality/forecast-extras',
        queryParameters: params.toQuery(),
      );
      final data = res.data;
      RegionalComparisonResponse? regional;
      PeakPollutionResponse? peaks;
      if (data != null) {
        final regRaw = data['regionalComparison'];
        if (regRaw is Map<String, dynamic>) {
          regional = RegionalComparisonResponse.fromJson(regRaw);
        }
        final peaksRaw = data['peaks'];
        if (peaksRaw is Map<String, dynamic>) {
          peaks = PeakPollutionResponse.fromJson(peaksRaw);
        }
      }
      return (regional: regional, peaks: peaks);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
