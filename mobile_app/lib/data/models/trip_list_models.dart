class UpcomingTripSummary {
  const UpcomingTripSummary({
    required this.id,
    required this.tripName,
    required this.destination,
    this.placeId,
    this.imageUrl,
    required this.dates,
    required this.aqi,
    required this.aqiLevel,
    required this.temperature,
    required this.temperatureUnit,
    this.weatherCondition,
  });

  factory UpcomingTripSummary.fromJson(Map<String, dynamic> json) {
    return UpcomingTripSummary(
      id: json['id'] as String? ?? '',
      tripName: json['tripName'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      placeId: json['placeId'] as String?,
      imageUrl: json['imageUrl'] as String?,
      dates: json['dates'] as String? ?? '',
      aqi: (json['aqi'] as num?)?.round() ?? 0,
      aqiLevel: json['aqiLevel'] as String? ?? '',
      temperature: (json['temperature'] as num?)?.round() ?? 0,
      temperatureUnit: json['temperatureUnit'] as String? ?? 'C',
      weatherCondition: json['weatherCondition'] as String?,
    );
  }

  final String id;
  final String tripName;
  final String destination;
  final String? placeId;
  final String? imageUrl;
  final String dates;
  final int aqi;
  final String aqiLevel;
  final int temperature;
  final String temperatureUnit;
  final String? weatherCondition;
}

class DraftTripSummary {
  const DraftTripSummary({
    required this.id,
    required this.tripName,
    required this.destination,
    required this.dates,
    required this.datesFinalized,
    this.savedAgo,
    this.imageUrl,
  });

  factory DraftTripSummary.fromJson(Map<String, dynamic> json) {
    return DraftTripSummary(
      id: json['id'] as String? ?? '',
      tripName: json['tripName'] as String? ?? json['destination'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      dates: json['dates'] as String? ?? '',
      datesFinalized: json['datesFinalized'] as bool? ?? false,
      savedAgo: json['savedAgo'] as String?,
      imageUrl: json['imageUrl'] as String?,
    );
  }

  final String id;
  final String tripName;
  final String destination;
  final String dates;
  final bool datesFinalized;
  final String? savedAgo;
  final String? imageUrl;
}
