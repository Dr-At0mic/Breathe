/// Parameters for location-based air quality requests.
class AirQualityParams {
  const AirQualityParams({
    this.lat,
    this.lon,
    this.placeId,
    this.units,
  });

  final double? lat;
  final double? lon;
  final String? placeId;
  final String? units;

  Map<String, dynamic> toQuery() {
    final q = <String, dynamic>{};
    if (lat != null) q['lat'] = lat;
    if (lon != null) q['lon'] = lon;
    if (placeId != null && placeId!.isNotEmpty) q['placeId'] = placeId;
    if (units != null) q['units'] = units;
    return q;
  }
}
