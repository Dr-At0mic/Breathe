class SavedLocationItem {
  const SavedLocationItem({
    required this.id,
    required this.title,
    required this.address,
    required this.label,
    this.icon,
    required this.aqi,
    required this.aqiStatus,
    required this.isPrimary,
  });

  factory SavedLocationItem.fromJson(Map<String, dynamic> json) {
    return SavedLocationItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      address: json['address'] as String? ?? '',
      label: json['label'] as String? ?? '',
      icon: json['icon'] as String?,
      aqi: (json['aqi'] as num?)?.round() ?? 0,
      aqiStatus: json['aqiStatus'] as String? ?? '',
      isPrimary: json['isPrimary'] as bool? ?? false,
    );
  }

  final String id;
  final String title;
  final String address;
  final String label;
  final String? icon;
  final int aqi;
  final String aqiStatus;
  final bool isPrimary;

  /// Backend uses a negative [aqi] when Open-Meteo (or upstream) could not be reached.
  bool get hasValidAqi => aqi >= 0;
}

class CleanestTodayInfo {
  const CleanestTodayInfo({
    required this.locationId,
    required this.title,
    required this.message,
  });

  factory CleanestTodayInfo.fromJson(Map<String, dynamic> json) {
    return CleanestTodayInfo(
      locationId: json['locationId'] as String,
      title: json['title'] as String? ?? '',
      message: json['message'] as String? ?? '',
    );
  }

  final String locationId;
  final String title;
  final String message;
}

class SavedLocationsResult {
  const SavedLocationsResult({
    required this.locations,
    this.cleanestToday,
    required this.activeZonesCount,
  });

  factory SavedLocationsResult.fromJson(Map<String, dynamic> json) {
    final raw = json['locations'] as List<dynamic>? ?? [];
    return SavedLocationsResult(
      locations: raw
          .map((e) => SavedLocationItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      cleanestToday: json['cleanestToday'] != null
          ? CleanestTodayInfo.fromJson(
              Map<String, dynamic>.from(json['cleanestToday'] as Map),
            )
          : null,
      activeZonesCount: (json['activeZonesCount'] as num?)?.round() ?? 0,
    );
  }

  final List<SavedLocationItem> locations;
  final CleanestTodayInfo? cleanestToday;
  final int activeZonesCount;
}
