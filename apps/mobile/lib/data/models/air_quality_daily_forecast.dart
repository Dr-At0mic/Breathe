/// Daily AQI forecast (`GET /air-quality/forecast/daily`).
class AirQualityDailyForecast {
  const AirQualityDailyForecast({this.days = const []});

  factory AirQualityDailyForecast.fromJson(Map<String, dynamic> json) {
    final raw = json['days'];
    final list = <ForecastDay>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) {
          list.add(ForecastDay.fromJson(e));
        }
      }
    }
    return AirQualityDailyForecast(days: list);
  }

  final List<ForecastDay> days;

  static AirQualityDailyForecast empty() =>
      const AirQualityDailyForecast(days: []);
}

class ForecastDay {
  const ForecastDay({
    required this.date,
    required this.label,
    required this.aqi,
    required this.aqiLevel,
    required this.progressValue,
  });

  factory ForecastDay.fromJson(Map<String, dynamic> json) {
    final aqi = (json['aqi'] as num?)?.toInt() ?? 0;
    final progress = (json['progressValue'] as num?)?.toDouble() ??
        (aqi / 200.0).clamp(0.12, 1.0);
    return ForecastDay(
      date: json['date'] as String? ?? '',
      label: json['label'] as String? ?? json['date'] as String? ?? '',
      aqi: aqi,
      aqiLevel: json['aqiLevel'] as String? ?? '',
      progressValue: progress.clamp(0.0, 1.0),
    );
  }

  final String date;
  final String label;
  final int aqi;
  final String aqiLevel;
  final double progressValue;

  /// Short axis label for charts (e.g. Mon, Tue).
  String get trendShortLabel {
    if (date.length >= 10) {
      try {
        final d = DateTime.parse(date);
        const w = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        return w[d.weekday - 1];
      } catch (_) {}
    }
    if (label.length <= 4) return label;
    return label.split(' ').first;
  }
}
