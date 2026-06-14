/// Place row from `GET /locations/search` or `GET /locations/places/:id`.
class PlaceSearchResult {
  const PlaceSearchResult({
    required this.placeId,
    required this.displayName,
    required this.address,
    required this.lat,
    required this.lon,
    this.type,
  });

  factory PlaceSearchResult.fromJson(Map<String, dynamic> json) {
    return PlaceSearchResult(
      placeId: json['placeId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      address: json['address'] as String? ?? '',
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0,
      type: json['type'] as String?,
    );
  }

  final String placeId;
  final String displayName;
  final String address;
  final double lat;
  final double lon;
  final String? type;
}
