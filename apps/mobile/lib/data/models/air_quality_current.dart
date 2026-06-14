/// Current AQI and metrics for a location (includes optional weather + insights per OpenAPI).
class AirQualityCurrent {
  const AirQualityCurrent({
    required this.aqi,
    required this.aqiLevel,
    this.narrative,
    this.metrics = const {},
    this.updatedAt,
    this.weather,
    this.insights,
  });

  factory AirQualityCurrent.fromJson(Map<String, dynamic> json) {
    final metricsRaw = json['metrics'] as Map<String, dynamic>?;
    final metrics = <String, AirQualityMetric>{};
    if (metricsRaw != null) {
      for (final entry in metricsRaw.entries) {
        if (entry.value is Map) {
          metrics[entry.key] = AirQualityMetric.fromJson(
            entry.value as Map<String, dynamic>,
          );
        }
      }
    }
    WeatherSnapshot? weather;
    final w = json['weather'];
    if (w is Map<String, dynamic>) {
      weather = WeatherSnapshot.fromJson(w);
    }
    AirInsights? insights;
    final ins = json['insights'];
    if (ins is Map<String, dynamic>) {
      insights = AirInsights.fromJson(ins);
    }
    return AirQualityCurrent(
      aqi: (json['aqi'] as num?)?.toInt() ?? 0,
      aqiLevel: json['aqiLevel'] as String? ?? 'Unknown',
      narrative: json['narrative'] as String?,
      metrics: metrics,
      updatedAt: json['updatedAt'] as String?,
      weather: weather,
      insights: insights,
    );
  }

  final int aqi;
  final String aqiLevel;
  final String? narrative;
  final Map<String, AirQualityMetric> metrics;
  final String? updatedAt;
  final WeatherSnapshot? weather;
  final AirInsights? insights;

  String get displayNarrative {
    final n = narrative?.trim();
    final s = insights?.summary?.trim();
    if (n != null && n.isNotEmpty) return n;
    if (s != null && s.isNotEmpty) return s;
    return 'The air quality is ideal for most people. Enjoy your outdoor activities.';
  }
}

/// Single metric (e.g. PM2.5, humidity).
class AirQualityMetric {
  const AirQualityMetric({required this.value, this.unit});

  factory AirQualityMetric.fromJson(Map<String, dynamic> json) {
    return AirQualityMetric(
      value: (json['value'] as num?)?.toDouble() ?? 0,
      unit: json['unit'] as String?,
    );
  }

  final double value;
  final String? unit;
}

class WeatherSnapshot {
  const WeatherSnapshot({
    this.temperature,
    this.humidity,
    this.windSpeed,
    this.windDirectionDegrees,
    this.fetchedAt,
  });

  factory WeatherSnapshot.fromJson(Map<String, dynamic> json) {
    AirQualityMetric? m(String k) {
      final v = json[k];
      if (v is Map<String, dynamic>) return AirQualityMetric.fromJson(v);
      return null;
    }

    return WeatherSnapshot(
      temperature: m('temperature'),
      humidity: m('humidity'),
      windSpeed: m('windSpeed'),
      windDirectionDegrees: m('windDirectionDegrees'),
      fetchedAt: json['fetchedAt'] as String?,
    );
  }

  final AirQualityMetric? temperature;
  final AirQualityMetric? humidity;
  final AirQualityMetric? windSpeed;
  final AirQualityMetric? windDirectionDegrees;
  final String? fetchedAt;
}

class AirInsights {
  const AirInsights({
    this.summary,
    this.tips = const [],
    this.source,
  });

  factory AirInsights.fromJson(Map<String, dynamic> json) {
    final tipsRaw = json['tips'] as List<dynamic>?;
    return AirInsights(
      summary: json['summary'] as String?,
      tips: tipsRaw?.map((e) => e.toString()).toList() ?? [],
      source: json['source'] as String?,
    );
  }

  final String? summary;
  final List<String> tips;
  final String? source;
}
