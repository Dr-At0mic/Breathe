class PredictedAqi {
  const PredictedAqi({
    required this.aqi,
    required this.quote,
    required this.source,
    this.pm25,
    this.o3,
    this.uv,
    this.safetyRangeValue,
    this.nearestCity,
  });

  factory PredictedAqi.fromJson(Map<String, dynamic> json) {
    final metrics = json['metrics'] as Map<String, dynamic>? ?? {};
    final next = json['nextHour'] as Map<String, dynamic>?;
    final model = json['model'] as Map<String, dynamic>?;
    return PredictedAqi(
      aqi: (json['aqi'] as num?)?.round() ?? 0,
      quote: json['quote'] as String? ?? '',
      source: json['source'] as String? ?? 'heuristic',
      pm25: next?['pm25']?.toString() ?? metrics['pm25']?.toString(),
      o3: metrics['o3']?.toString(),
      uv: metrics['uv']?.toString(),
      safetyRangeValue: (json['safetyRangeValue'] as num?)?.toDouble(),
      nearestCity: model?['nearestCity'] as String?,
    );
  }

  final int aqi;
  final String quote;
  final String source;
  final String? pm25;
  final String? o3;
  final String? uv;
  final double? safetyRangeValue;
  final String? nearestCity;
}
