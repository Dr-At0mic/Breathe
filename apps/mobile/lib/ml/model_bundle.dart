import 'dart:convert';

import 'package:flutter/services.dart';

import 'on_device_ml_config.dart';

class CityCoord {
  const CityCoord({required this.name, required this.lat, required this.lon});

  factory CityCoord.fromJson(Map<String, dynamic> json) => CityCoord(
        name: json['name'] as String,
        lat: (json['lat'] as num).toDouble(),
        lon: (json['lon'] as num).toDouble(),
      );

  final String name;
  final double lat;
  final double lon;
}

/// Loaded model contract + per-city MinMax scalers (mirrors ml-serving `Predictor`).
class ModelBundle {
  ModelBundle({
    required this.modelVersion,
    required this.windowSize,
    required this.numFeatures,
    required this.cities,
    required this.cityCoords,
    required this.baseFeatureCols,
    required this.temporalCols,
    required this.targetCols,
    required this.targetIndices,
    required this.minPerCity,
    required this.rangePerCity,
  });

  final String modelVersion;
  final int windowSize;
  final int numFeatures;
  final List<String> cities;
  final List<CityCoord> cityCoords;
  final List<String> baseFeatureCols;
  final List<String> temporalCols;
  final List<String> targetCols;
  final List<int> targetIndices;
  final List<List<double>> minPerCity;
  final List<List<double>> rangePerCity;

  int get numCities => cities.length;

  static Future<ModelBundle> load() async {
    final metaRaw = await rootBundle.loadString(OnDeviceMlConfig.metadataAsset);
    final scalersRaw = await rootBundle.loadString(OnDeviceMlConfig.scalersAsset);
    final meta = jsonDecode(metaRaw) as Map<String, dynamic>;
    final scalersDoc = jsonDecode(scalersRaw) as Map<String, dynamic>;
    final scalerMap = scalersDoc['scalers'] as Map<String, dynamic>;

    final cities = (meta['cities'] as List<dynamic>).cast<String>();
    final cityCoords = (meta['city_coords'] as List<dynamic>)
        .map((e) => CityCoord.fromJson(e as Map<String, dynamic>))
        .toList();
    final f = meta['num_features'] as int;
    final minPerCity = <List<double>>[];
    final rangePerCity = <List<double>>[];

    for (final city in cities) {
      final entry = scalerMap[city] as Map<String, dynamic>;
      final mins = (entry['min'] as List<dynamic>).map((v) => (v as num).toDouble()).toList();
      final maxs = (entry['max'] as List<dynamic>).map((v) => (v as num).toDouble()).toList();
      final ranges = <double>[];
      for (var i = 0; i < f; i++) {
        final diff = maxs[i] - mins[i];
        ranges.add(diff == 0 ? 1.0 : diff);
      }
      minPerCity.add(mins);
      rangePerCity.add(ranges);
    }

    return ModelBundle(
      modelVersion: meta['model_version'] as String,
      windowSize: meta['window_size'] as int,
      numFeatures: f,
      cities: cities,
      cityCoords: cityCoords,
      baseFeatureCols: (meta['base_feature_cols'] as List<dynamic>).cast<String>(),
      temporalCols: (meta['temporal_cols'] as List<dynamic>).cast<String>(),
      targetCols: (meta['target_cols'] as List<dynamic>).cast<String>(),
      targetIndices: (meta['target_indices'] as List<dynamic>).cast<int>(),
      minPerCity: minPerCity,
      rangePerCity: rangePerCity,
    );
  }
}
