import 'dart:convert';

import 'package:latlong2/latlong.dart';

const Distance _routeDistance = Distance();

/// True when origin/destination are usable on a map.
bool drivingRouteHasValidEndpoints(DrivingRouteResponse r) {
  return _finiteLatLon(r.origin.lat, r.origin.lon) &&
      _finiteLatLon(r.destination.lat, r.destination.lon);
}

bool _finiteLatLon(double lat, double lon) {
  return lat.isFinite &&
      lon.isFinite &&
      lat >= -90 &&
      lat <= 90 &&
      lon >= -180 &&
      lon <= 180;
}

/// OSRM graph may not include the trip region (e.g. Liechtenstein extract vs India).
/// Reject geometries whose points lie far from both endpoints — avoids broken maps / ANRs.
bool isOsrmGeometryTrustworthy(DrivingRouteResponse r) {
  if (r.routes.isEmpty) return false;
  ScoredRoute main = r.routes.first;
  for (final x in r.routes) {
    if (x.recommended) {
      main = x;
      break;
    }
  }

  if (main.distanceMeters <= 0 && main.durationSeconds <= 0) return false;

  final pts = lineStringToLatLngs(main.geometry);
  if (pts.length < 2) return false;

  final o = LatLng(r.origin.lat, r.origin.lon);
  final dest = LatLng(r.destination.lat, r.destination.lon);
  const maxM = 400000.0;

  for (final p in pts) {
    final m1 = _routeDistance(o, p);
    final m2 = _routeDistance(dest, p);
    if (m1 > maxM && m2 > maxM) return false;
  }
  return true;
}

class DrivingRouteResponse {
  const DrivingRouteResponse({
    required this.tripId,
    required this.aqiOptimizationEnabled,
    this.routeSelectionStrategy,
    required this.origin,
    required this.destination,
    required this.routes,
    this.attribution,
  });

  factory DrivingRouteResponse.fromJson(Map<String, dynamic> json) {
    final rawRoutes = json['routes'] as List<dynamic>? ?? [];
    return DrivingRouteResponse(
      tripId: json['tripId'] as String? ?? '',
      aqiOptimizationEnabled: json['aqiOptimizationEnabled'] as bool? ?? false,
      routeSelectionStrategy: json['routeSelectionStrategy'] as String?,
      origin: RouteEndpoint.fromJson(
        Map<String, dynamic>.from(json['origin'] as Map? ?? {}),
      ),
      destination: RouteEndpoint.fromJson(
        Map<String, dynamic>.from(json['destination'] as Map? ?? {}),
      ),
      routes: rawRoutes
          .map((e) => ScoredRoute.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      attribution: json['attribution'] as String?,
    );
  }

  final String tripId;
  final bool aqiOptimizationEnabled;
  final String? routeSelectionStrategy;
  final RouteEndpoint origin;
  final RouteEndpoint destination;
  final List<ScoredRoute> routes;
  final String? attribution;
}

class RouteEndpoint {
  const RouteEndpoint({
    required this.label,
    required this.lat,
    required this.lon,
  });

  factory RouteEndpoint.fromJson(Map<String, dynamic> json) {
    return RouteEndpoint(
      label: json['label'] as String? ?? '',
      lat: (json['lat'] as num?)?.toDouble() ?? 0,
      lon: (json['lon'] as num?)?.toDouble() ?? 0,
    );
  }

  final String label;
  final double lat;
  final double lon;
}

class AqiAlongRoute {
  const AqiAlongRoute({
    this.meanAqi,
    this.maxAqi,
    required this.sampleCount,
  });

  factory AqiAlongRoute.fromJson(Map<String, dynamic> json) {
    return AqiAlongRoute(
      meanAqi: (json['meanAqi'] as num?)?.round(),
      maxAqi: (json['maxAqi'] as num?)?.round(),
      sampleCount: (json['sampleCount'] as num?)?.round() ?? 0,
    );
  }

  final int? meanAqi;
  final int? maxAqi;
  final int sampleCount;
}

class ScoredRoute {
  const ScoredRoute({
    required this.distanceMeters,
    required this.durationSeconds,
    this.geometry,
    required this.aqiAlongRoute,
    required this.recommended,
    required this.rank,
  });

  factory ScoredRoute.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? geom;
    final g = json['geometry'];
    if (g is Map) geom = Map<String, dynamic>.from(g);
    if (geom == null && g is String) {
      final t = g.trim();
      if (t.startsWith('{')) {
        try {
          final decoded = jsonDecode(t);
          if (decoded is Map) geom = Map<String, dynamic>.from(decoded);
        } catch (_) {}
      }
    }
    return ScoredRoute(
      distanceMeters: (json['distanceMeters'] as num?)?.round() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.round() ?? 0,
      geometry: geom,
      aqiAlongRoute: AqiAlongRoute.fromJson(
        Map<String, dynamic>.from(json['aqiAlongRoute'] as Map? ?? {}),
      ),
      recommended: json['recommended'] as bool? ?? false,
      rank: (json['rank'] as num?)?.round() ?? 0,
    );
  }

  final int distanceMeters;
  final int durationSeconds;
  final Map<String, dynamic>? geometry;
  final AqiAlongRoute aqiAlongRoute;
  final bool recommended;
  final int rank;
}

/// GeoJSON LineString [lon, lat] → map points.
List<LatLng> lineStringToLatLngs(Map<String, dynamic>? g) {
  if (g == null) return [];
  if (g['type'] != 'LineString') return [];
  final raw = g['coordinates'];
  if (raw is! List) return [];
  final out = <LatLng>[];
  for (final c in raw) {
    if (c is List && c.length >= 2) {
      final lon = (c[0] as num).toDouble();
      final lat = (c[1] as num).toDouble();
      out.add(LatLng(lat, lon));
    }
  }
  return out;
}
