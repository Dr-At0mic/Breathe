import 'air_quality_current.dart';
import 'air_quality_daily_forecast.dart';
import 'air_quality_hourly_forecast.dart';
import 'air_quality_peaks.dart';
import 'air_quality_recommendations.dart';
import 'air_quality_regional_comparison.dart';

/// Aggregated air-quality payload for the home screen and forecast insights.
class HomeAirData {
  const HomeAirData({
    required this.current,
    required this.hourly,
    required this.daily,
    this.recommendations,
    this.homeSummaryUnderAqi,
    this.regionalComparison,
    this.peaks,
  });

  factory HomeAirData.fromBundleJson(Map<String, dynamic> json) {
    final curRaw = json['current'];
    if (curRaw is! Map<String, dynamic>) {
      throw ArgumentError('home-bundle: missing current');
    }
    final current = AirQualityCurrent.fromJson(curRaw);

    final hourlyRaw = json['hourly'];
    final hourly = hourlyRaw is Map<String, dynamic>
        ? AirQualityHourlyForecast.fromJson(hourlyRaw)
        : AirQualityHourlyForecast.empty();

    final dailyRaw = json['daily'];
    final daily = dailyRaw is Map<String, dynamic>
        ? AirQualityDailyForecast.fromJson(dailyRaw)
        : AirQualityDailyForecast.empty();

    AirQualityRecommendations? recommendations;
    final recRaw = json['recommendations'];
    if (recRaw is Map<String, dynamic>) {
      recommendations = AirQualityRecommendations.fromJson(recRaw);
    }

    String? homeSummaryUnderAqi;
    final homeCopy = json['homeCopy'];
    if (homeCopy is Map<String, dynamic>) {
      final s = homeCopy['summaryUnderAqi'] as String?;
      if (s != null && s.trim().isNotEmpty) {
        homeSummaryUnderAqi = s.trim();
      }
    }

    RegionalComparisonResponse? regional;
    PeakPollutionResponse? peaks;
    final fx = json['forecastExtras'];
    if (fx is Map<String, dynamic>) {
      final regRaw = fx['regionalComparison'];
      if (regRaw is Map<String, dynamic>) {
        regional = RegionalComparisonResponse.fromJson(regRaw);
      }
      final peaksRaw = fx['peaks'];
      if (peaksRaw is Map<String, dynamic>) {
        peaks = PeakPollutionResponse.fromJson(peaksRaw);
      }
    }

    return HomeAirData(
      current: current,
      hourly: hourly,
      daily: daily,
      recommendations: recommendations,
      homeSummaryUnderAqi: homeSummaryUnderAqi,
      regionalComparison: regional,
      peaks: peaks,
    );
  }

  final AirQualityCurrent current;
  final AirQualityHourlyForecast hourly;
  final AirQualityDailyForecast daily;
  final AirQualityRecommendations? recommendations;

  /// Server-clipped line under the AQI gauge (preferred over raw narrative).
  final String? homeSummaryUnderAqi;

  /// Preloaded for [ForecastInsightsScreen] (optional).
  final RegionalComparisonResponse? regionalComparison;
  final PeakPollutionResponse? peaks;
}
