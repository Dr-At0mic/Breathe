class ArchiveSummary {
  const ArchiveSummary({
    required this.totalDistanceKm,
    required this.avgAqiExposure,
    required this.avgAqiLabel,
    required this.ecoGrade,
    required this.ecoPercentile,
  });

  static const empty = ArchiveSummary(
    totalDistanceKm: 0,
    avgAqiExposure: 0,
    avgAqiLabel: '—',
    ecoGrade: '—',
    ecoPercentile: '—',
  );

  factory ArchiveSummary.fromJson(Map<String, dynamic> json) {
    return ArchiveSummary(
      totalDistanceKm: (json['totalDistanceKm'] as num?)?.round() ?? 0,
      avgAqiExposure: (json['avgAqiExposure'] as num?)?.round() ?? 0,
      avgAqiLabel: json['avgAqiLabel'] as String? ?? '',
      ecoGrade: json['ecoGrade'] as String? ?? '',
      ecoPercentile: json['ecoPercentile'] as String? ?? '',
    );
  }

  final int totalDistanceKm;
  final int avgAqiExposure;
  final String avgAqiLabel;
  final String ecoGrade;
  final String ecoPercentile;
}

class ArchiveJourneyItem {
  const ArchiveJourneyItem({
    required this.id,
    required this.tripTitle,
    required this.location,
    required this.dates,
    required this.aqi,
    required this.ecoScore,
    required this.imageUrl,
    this.aqiColor,
  });

  factory ArchiveJourneyItem.fromJson(Map<String, dynamic> json) {
    return ArchiveJourneyItem(
      id: json['id'] as String? ?? '',
      tripTitle: json['tripTitle'] as String? ?? '',
      location: json['location'] as String? ?? '',
      dates: json['dates'] as String? ?? '',
      aqi: (json['aqi'] as num?)?.round() ?? 0,
      ecoScore: (json['ecoScore'] as num?)?.round() ?? 0,
      imageUrl: json['imageUrl'] as String? ?? '',
      aqiColor: json['aqiColor'] as String?,
    );
  }

  final String id;
  final String tripTitle;
  final String location;
  final String dates;
  final int aqi;
  final int ecoScore;
  final String imageUrl;
  final String? aqiColor;
}

class ArchivePreservation {
  const ArchivePreservation({
    required this.co2AvoidedKg,
    required this.message,
    this.tripCount,
    this.totalDistanceKm,
  });

  factory ArchivePreservation.fromJson(Map<String, dynamic> json) {
    return ArchivePreservation(
      co2AvoidedKg: (json['co2AvoidedKg'] as num?)?.round() ?? 0,
      message: json['message'] as String? ?? '',
      tripCount: (json['tripCount'] as num?)?.toInt(),
      totalDistanceKm: (json['totalDistanceKm'] as num?)?.round(),
    );
  }

  final int co2AvoidedKg;
  final String message;
  final int? tripCount;
  final int? totalDistanceKm;
}

class ArchiveHealthImpact {
  const ArchiveHealthImpact({required this.label, required this.value});

  factory ArchiveHealthImpact.fromJson(Map<String, dynamic> json) {
    return ArchiveHealthImpact(
      label: json['label'] as String? ?? '',
      value: json['value'] as String? ?? '',
    );
  }

  final String label;
  final String value;
}

class ArchivePollutantRow {
  const ArchivePollutantRow({
    required this.name,
    required this.value,
    required this.progress,
  });

  factory ArchivePollutantRow.fromJson(Map<String, dynamic> json) {
    return ArchivePollutantRow(
      name: json['name'] as String? ?? '',
      value: json['value'] as String? ?? '',
      progress: (json['progress'] as num?)?.toDouble() ?? 0,
    );
  }

  final String name;
  final String value;
  final double progress;
}

class ArchiveKeyLocation {
  const ArchiveKeyLocation({
    required this.title,
    required this.subtitle,
    required this.aqi,
    required this.imageUrl,
  });

  factory ArchiveKeyLocation.fromJson(Map<String, dynamic> json) {
    return ArchiveKeyLocation(
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      aqi: (json['aqi'] as num?)?.round() ?? 0,
      imageUrl: json['imageUrl'] as String? ?? '',
    );
  }

  final String title;
  final String subtitle;
  final int aqi;
  final String imageUrl;
}

class ArchiveJourneyDetail {
  const ArchiveJourneyDetail({
    required this.id,
    required this.tripTitle,
    required this.location,
    required this.dates,
    required this.aqi,
    required this.ecoScore,
    required this.imageUrl,
    required this.distanceKm,
    required this.respiratoryInsight,
    required this.healthImpacts,
    required this.pollutantExposure,
    required this.keyLocations,
  });

  factory ArchiveJourneyDetail.fromJson(Map<String, dynamic> json) {
    final hi = json['healthImpacts'] as List<dynamic>? ?? [];
    final pe = json['pollutantExposure'] as List<dynamic>? ?? [];
    final kl = json['keyLocations'] as List<dynamic>? ?? [];
    return ArchiveJourneyDetail(
      id: json['id'] as String? ?? '',
      tripTitle: json['tripTitle'] as String? ?? '',
      location: json['location'] as String? ?? '',
      dates: json['dates'] as String? ?? '',
      aqi: (json['aqi'] as num?)?.round() ?? 0,
      ecoScore: (json['ecoScore'] as num?)?.round() ?? 0,
      imageUrl: json['imageUrl'] as String? ?? '',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
      respiratoryInsight: json['respiratoryInsight'] as String? ?? '',
      healthImpacts: hi
          .map((e) => ArchiveHealthImpact.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
      pollutantExposure: pe
          .map((e) => ArchivePollutantRow.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
      keyLocations: kl
          .map((e) => ArchiveKeyLocation.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
    );
  }

  final String id;
  final String tripTitle;
  final String location;
  final String dates;
  final int aqi;
  final int ecoScore;
  final String imageUrl;
  final double distanceKm;
  final String respiratoryInsight;
  final List<ArchiveHealthImpact> healthImpacts;
  final List<ArchivePollutantRow> pollutantExposure;
  final List<ArchiveKeyLocation> keyLocations;
}
