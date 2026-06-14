class TripAirTimelineEntry {
  const TripAirTimelineEntry({
    required this.date,
    required this.label,
    required this.aqi,
    required this.aqiLevel,
    required this.isGood,
    required this.progress,
  });

  factory TripAirTimelineEntry.fromJson(Map<String, dynamic> json) {
    return TripAirTimelineEntry(
      date: json['date'] as String? ?? '',
      label: json['label'] as String? ?? '',
      aqi: (json['aqi'] as num?)?.round() ?? 0,
      aqiLevel: json['aqiLevel'] as String? ?? '',
      isGood: json['isGood'] as bool? ?? false,
      progress: (json['progress'] as num?)?.toDouble() ?? 0,
    );
  }

  final String date;
  final String label;
  final int aqi;
  final String aqiLevel;
  final bool isGood;
  final double progress;
}

class TripAirWindowInsight {
  const TripAirWindowInsight({
    required this.bestLabel,
    required this.bestAqi,
    required this.worstLabel,
    required this.worstAqi,
    required this.averageAqi,
  });

  factory TripAirWindowInsight.fromJson(Map<String, dynamic> json) {
    final best = Map<String, dynamic>.from(json['bestDay'] as Map? ?? {});
    final worst = Map<String, dynamic>.from(json['worstDay'] as Map? ?? {});
    return TripAirWindowInsight(
      bestLabel: best['label'] as String? ?? '',
      bestAqi: (best['aqi'] as num?)?.round() ?? 0,
      worstLabel: worst['label'] as String? ?? '',
      worstAqi: (worst['aqi'] as num?)?.round() ?? 0,
      averageAqi: (json['averageAqi'] as num?)?.round() ?? 0,
    );
  }

  final String bestLabel;
  final int bestAqi;
  final String worstLabel;
  final int worstAqi;
  final int averageAqi;
}

class TripOriginComparison {
  const TripOriginComparison({
    required this.originLabel,
    required this.originAqi,
    required this.originAqiLevel,
    required this.destinationAqi,
    required this.destinationAqiLevel,
    required this.deltaAqi,
    required this.summary,
  });

  factory TripOriginComparison.fromJson(Map<String, dynamic> json) {
    return TripOriginComparison(
      originLabel: json['originLabel'] as String? ?? '',
      originAqi: (json['originAqi'] as num?)?.round() ?? 0,
      originAqiLevel: json['originAqiLevel'] as String? ?? '',
      destinationAqi: (json['destinationAqi'] as num?)?.round() ?? 0,
      destinationAqiLevel: json['destinationAqiLevel'] as String? ?? '',
      deltaAqi: (json['deltaAqi'] as num?)?.round() ?? 0,
      summary: json['summary'] as String? ?? '',
    );
  }

  final String originLabel;
  final int originAqi;
  final String originAqiLevel;
  final int destinationAqi;
  final String destinationAqiLevel;
  final int deltaAqi;
  final String summary;
}

class TripGuidanceItem {
  const TripGuidanceItem({
    required this.iconKey,
    required this.title,
    required this.description,
  });

  factory TripGuidanceItem.fromJson(Map<String, dynamic> json) {
    return TripGuidanceItem(
      iconKey: json['icon'] as String? ?? 'masks',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
    );
  }

  final String iconKey;
  final String title;
  final String description;
}

class TripMapViewport {
  const TripMapViewport({required this.lat, required this.lon});

  factory TripMapViewport.fromJson(Map<String, dynamic> json) {
    return TripMapViewport(
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0,
    );
  }

  final double lat;
  final double lon;
}

class TripDetail {
  const TripDetail({
    required this.id,
    required this.tripName,
    required this.destination,
    required this.dates,
    required this.aqi,
    required this.aqiLevel,
    required this.status,
    this.imageUrl,
    required this.airTimeline,
    this.airWindowInsight,
    this.originComparison,
    required this.transportGuidance,
    required this.healthGuidance,
    this.temperature = 24,
    this.condition = 'Mostly Sunny',
    this.humidity = 52,
    this.transportMode,
    this.startDate,
    this.endDate,
    this.mapViewport,
  });

  factory TripDetail.fromJson(Map<String, dynamic> json) {
    final timelineRaw = json['airTimeline'] as List<dynamic>? ?? [];
    final transportRaw = json['transportGuidance'] as List<dynamic>? ?? [];
    final healthRaw = json['healthGuidance'] as List<dynamic>? ?? [];

    TripAirWindowInsight? insight;
    final insightMap = json['airWindowInsight'];
    if (insightMap is Map<String, dynamic>) {
      insight = TripAirWindowInsight.fromJson(insightMap);
    }

    TripOriginComparison? origin;
    final originMap = json['originComparison'];
    if (originMap is Map<String, dynamic>) {
      origin = TripOriginComparison.fromJson(originMap);
    }

    final weather = json['weather'] is Map
        ? Map<String, dynamic>.from(json['weather'] as Map)
        : <String, dynamic>{};

    TripMapViewport? viewport;
    final vp = json['mapViewport'];
    if (vp is Map<String, dynamic>) {
      viewport = TripMapViewport.fromJson(vp);
    }

    return TripDetail(
      id: json['id'] as String? ?? '',
      tripName: json['tripName'] as String? ?? json['destination'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      dates: json['dates'] as String? ?? '',
      aqi: (json['aqi'] as num?)?.round() ?? 0,
      aqiLevel: json['aqiLevel'] as String? ?? '',
      status: json['status'] as String? ?? 'upcoming',
      imageUrl: json['imageUrl'] as String?,
      airTimeline: timelineRaw
          .map((e) => TripAirTimelineEntry.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
      airWindowInsight: insight,
      originComparison: origin,
      transportGuidance: transportRaw
          .map((e) => TripGuidanceItem.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
      healthGuidance: healthRaw
          .map((e) => TripGuidanceItem.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
      temperature: (weather['temperature'] as num?)?.round() ?? 24,
      condition: weather['condition'] as String? ?? 'Mostly Sunny',
      humidity: (weather['humidity'] as num?)?.round() ?? 52,
      transportMode: json['transportMode'] as String?,
      startDate: json['startDate'] as String?,
      endDate: json['endDate'] as String?,
      mapViewport: viewport,
    );
  }

  bool get hasValidAqi => aqi >= 0;
  bool get isUpcoming => status == 'upcoming';
  bool get isCompleted => status == 'completed';

  final String id;
  final String tripName;
  final String destination;
  final String dates;
  final int aqi;
  final String aqiLevel;
  final String status;
  final String? imageUrl;
  final List<TripAirTimelineEntry> airTimeline;
  final TripAirWindowInsight? airWindowInsight;
  final TripOriginComparison? originComparison;
  final List<TripGuidanceItem> transportGuidance;
  final List<TripGuidanceItem> healthGuidance;
  final int temperature;
  final String condition;
  final int humidity;
  final String? transportMode;
  final String? startDate;
  final String? endDate;
  final TripMapViewport? mapViewport;
}
