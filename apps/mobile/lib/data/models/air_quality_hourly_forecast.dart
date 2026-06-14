/// Hourly AQI forecast (`GET /air-quality/forecast/hourly`).
class AirQualityHourlyForecast {
  const AirQualityHourlyForecast({this.slots = const []});

  factory AirQualityHourlyForecast.fromJson(Map<String, dynamic> json) {
    final raw = json['slots'];
    final list = <ForecastHourlySlot>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) {
          list.add(ForecastHourlySlot.fromJson(e));
        }
      }
    }
    return AirQualityHourlyForecast(slots: list);
  }

  final List<ForecastHourlySlot> slots;

  static AirQualityHourlyForecast empty() =>
      const AirQualityHourlyForecast(slots: []);
}

class ForecastHourlySlot {
  const ForecastHourlySlot({
    required this.time,
    required this.label,
    required this.aqi,
    required this.barHeights,
    required this.useTertiary,
  });

  factory ForecastHourlySlot.fromJson(Map<String, dynamic> json) {
    final aqi = (json['aqi'] as num?)?.toInt() ?? 0;
    List<double> heights = _parseBarHeights(json['barHeights']);
    if (heights.isEmpty) {
      heights = _defaultBarHeightsFromAqi(aqi);
    }
    return ForecastHourlySlot(
      time: json['time'] as String? ?? '',
      label: json['label'] as String? ??
          json['time'] as String? ??
          '',
      aqi: aqi,
      barHeights: heights,
      useTertiary: json['useTertiary'] as bool? ?? false,
    );
  }

  final String time;
  final String label;
  final int aqi;
  final List<double> barHeights;
  final bool useTertiary;

  static List<double> _parseBarHeights(dynamic raw) {
    if (raw is! List) return const [];
    final out = <double>[];
    for (final e in raw) {
      if (e is num) out.add(e.toDouble().clamp(0.0, 1.0));
    }
    return out;
  }

  static List<double> _defaultBarHeightsFromAqi(int aqi) {
    final v = (aqi / 120.0).clamp(0.2, 1.0);
    return [v * 0.65, v, v * 0.8];
  }
}
