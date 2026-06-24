/// Current location response (for top nav, home default).
class CurrentLocation {
  const CurrentLocation({
    required this.label,
    this.placeId,
    this.lat,
    this.lon,
    this.address,
  });

  factory CurrentLocation.fromJson(Map<String, dynamic> json) {
    return CurrentLocation(
      label: json['label'] as String? ?? 'Unknown',
      placeId: json['placeId'] as String?,
      lat: (json['lat'] as num?)?.toDouble(),
      lon: (json['lon'] as num?)?.toDouble(),
      address: json['address'] as String?,
    );
  }

  final String label;
  final String? placeId;
  final double? lat;
  final double? lon;
  final String? address;
}
