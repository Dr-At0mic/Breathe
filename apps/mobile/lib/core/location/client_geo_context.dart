import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../data/models/air_quality_params.dart';
import '../../data/models/current_location.dart';
import '../../data/repositories/location_repository.dart';

/// Last-known device / resolved location for UI and [X-Client-*] request headers.
class ClientGeoContext extends ChangeNotifier {
  double? _lat;
  double? _lon;
  double? _accuracyM;
  String _label = '';
  String _source = 'unknown';

  double? get lat => _lat;
  double? get lon => _lon;
  double? get accuracyM => _accuracyM;
  String get label => _label;
  String get source => _source;

  String get displayLabel =>
      _label.trim().isNotEmpty ? _label.trim() : 'Locating…';

  void setFallbackLabel(String label) {
    if (_label == label) return;
    _label = label;
    notifyListeners();
  }

  void setFromGps(
    double lat,
    double lon, {
    double? accuracyM,
    String? label,
  }) {
    _lat = lat;
    _lon = lon;
    _accuracyM = accuracyM;
    _source = 'gps';
    if (label != null && label.isNotEmpty) {
      _label = label;
    }
    notifyListeners();
  }

  void setFromSavedPlace({
    required double lat,
    required double lon,
    required String label,
  }) {
    _lat = lat;
    _lon = lon;
    _source = 'saved';
    _label = label;
    notifyListeners();
  }

  void clearCoords() {
    _lat = null;
    _lon = null;
    _accuracyM = null;
    _source = 'unknown';
    notifyListeners();
  }

  static const AirQualityParams _fallbackParams = AirQualityParams(
    lat: 40.7128,
    lon: -74.0060,
    units: 'imperial',
  );

  AirQualityParams airQualityParams() {
    if (_lat != null && _lon != null) {
      return AirQualityParams(lat: _lat, lon: _lon, units: 'imperial');
    }
    return _fallbackParams;
  }

  static const Duration _lastKnownLookupTimeout = Duration(seconds: 3);
  static const Duration _freshGpsTimeout = Duration(seconds: 12);

  /// OS last-known fix as a fallback when [getCurrentPosition] is slow indoors.
  Future<bool> refreshFromDeviceGps() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) return false;

    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return false;
    }

    Position? lastKnown;
    try {
      lastKnown = await Geolocator.getLastKnownPosition()
          .timeout(_lastKnownLookupTimeout);
    } on TimeoutException {
      lastKnown = null;
    } catch (_) {
      lastKnown = null;
    }

    var hadApproximate = false;
    if (lastKnown != null) {
      hadApproximate = true;
      setFromGps(
        lastKnown.latitude,
        lastKnown.longitude,
        accuracyM: lastKnown.accuracy,
      );
    }

    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      ).timeout(_freshGpsTimeout);
      setFromGps(p.latitude, p.longitude, accuracyM: p.accuracy);
      return true;
    } on TimeoutException {
      return hadApproximate;
    } catch (_) {
      return hadApproximate;
    }
  }

  Future<void> syncLabelFromBackend(LocationRepository repo) async {
    final la = _lat;
    final lo = _lon;
    if (la == null || lo == null) return;
    try {
      final cur = await repo.getCurrent(lat: la, lon: lo, useDeviceLocation: true);
      applyResolvedLocation(cur);
    } catch (_) {}
  }

  /// Updates the nav label from [GET /locations/current] (saved spot, lookup cache, or geocode).
  void applyResolvedLocation(CurrentLocation cur) {
    var text = cur.label.trim();
    if (text.isEmpty || text == 'Unknown') {
      final addr = cur.address?.trim();
      if (addr != null && addr.isNotEmpty) text = addr;
    }
    if (_isGenericCoordinateLabel(text)) {
      final addr = cur.address?.trim();
      if (addr != null &&
          addr.isNotEmpty &&
          !_isGenericCoordinateLabel(addr)) {
        text = addr;
      }
    }
    if (text.isNotEmpty && text != 'Unknown') {
      _label = text;
      notifyListeners();
    }
  }

  bool _isGenericCoordinateLabel(String s) {
    final t = s.trim();
    return t.startsWith('Location (') ||
        RegExp(r'^Location\s*\(\s*[\d.-]+').hasMatch(t);
  }
}
