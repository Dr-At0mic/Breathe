import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../data/models/predicted_aqi.dart';
import 'aqi_util.dart';
import 'geo_util.dart';
import 'model_bundle.dart';
import 'on_device_ml_config.dart';
import 'onnx_predictor.dart';
import 'open_meteo_window_builder.dart';

/// On-device GCN-TransGRU student inference with Open-Meteo window assembly.
class OnDeviceMlService {
  OnDeviceMlService({Dio? openMeteoDio})
      : _dio = openMeteoDio ?? createOpenMeteoDio();

  final Dio _dio;
  ModelBundle? _bundle;
  OnnxPredictor? _predictor;
  Future<void>? _initFuture;

  bool get isReady => _predictor != null;

  Future<void> ensureInitialized() {
    _initFuture ??= _init();
    return _initFuture!;
  }

  Future<void> _init() async {
    _bundle = await ModelBundle.load();
    _predictor = await OnnxPredictor.create(_bundle!);
  }

  /// Returns nearest-city forecast as [PredictedAqi], or null if inference fails.
  Future<PredictedAqi?> predict({required double lat, required double lon}) async {
    if (!OnDeviceMlConfig.enabled) return null;
    try {
      await ensureInitialized();
      final bundle = _bundle!;
      final predictor = _predictor!;
      final window = await buildWindow(bundle, _dio);
      final physical = await predictor.predictFromRaw(window.raw);

      var bestCi = 0;
      var bestDist = double.infinity;
      for (var i = 0; i < bundle.numCities; i++) {
        final coord = bundle.cityCoords[i];
        final d = haversineKm(lat, lon, coord.lat, coord.lon);
        if (d < bestDist) {
          bestDist = d;
          bestCi = i;
        }
      }

      final pm25 = math.max(0.0, physical[bestCi][0]);
      final aqi = AqiUtil.pm25ToUsAqi(pm25);
      final city = bundle.cities[bestCi];

      return PredictedAqi(
        aqi: aqi,
        quote: AqiUtil.recommendationForAqi(aqi),
        source: 'on_device',
        pm25: pm25.round().toString(),
        o3: '08',
        uv: aqi <= 50 ? 'Low' : aqi <= 100 ? 'Moderate' : 'High',
        safetyRangeValue: aqi / 100,
        nearestCity: city,
      );
    } catch (_) {
      return null;
    }
  }
}
