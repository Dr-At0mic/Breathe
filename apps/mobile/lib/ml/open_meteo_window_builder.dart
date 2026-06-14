import 'dart:math' as math;

import 'package:dio/dio.dart';

import 'model_bundle.dart';
import 'on_device_ml_config.dart';

const _airVars = <String, String>{
  'pm2_5': 'PM2.5',
  'pm10': 'PM10',
  'nitrogen_dioxide': 'NO2',
  'sulphur_dioxide': 'SO2',
  'carbon_monoxide': 'CO',
  'ozone': 'O3',
};

const _weatherVars = <String, String>{
  'temperature_2m': 'temperature',
  'relative_humidity_2m': 'humidity',
};

class WindowResult {
  const WindowResult({
    required this.raw,
    required this.times,
    required this.asof,
  });

  /// (C, W, F) raw feature window.
  final List<List<List<double>>> raw;
  final List<String> times;
  final String asof;
}

List<double> _ffillBfill(List<double?> col) {
  final out = col.map((v) => v?.toDouble() ?? double.nan).toList();
  var last = double.nan;
  for (var i = 0; i < out.length; i++) {
    if (out[i].isNaN) {
      out[i] = last;
    } else {
      last = out[i];
    }
  }
  var nxt = double.nan;
  for (var i = out.length - 1; i >= 0; i--) {
    if (out[i].isNaN) {
      out[i] = nxt;
    } else {
      nxt = out[i];
    }
  }
  for (var i = 0; i < out.length; i++) {
    if (out[i].isNaN) out[i] = 0;
  }
  return out;
}

Map<String, double> _temporalRow(DateTime t) {
  final hour = t.hour;
  final dow = t.weekday - 1; // Monday=0 .. Sunday=6
  final month = t.month;
  return {
    'hour_sin': math.sin(2 * math.pi * hour / 24),
    'hour_cos': math.cos(2 * math.pi * hour / 24),
    'dow_sin': math.sin(2 * math.pi * dow / 7),
    'dow_cos': math.cos(2 * math.pi * dow / 7),
    'month_sin': math.sin(2 * math.pi * month / 12),
    'month_cos': math.cos(2 * math.pi * month / 12),
  };
}

List<dynamic> _asList(dynamic payload) {
  if (payload is List) return payload;
  return [payload];
}

Future<dynamic> _getJson(Dio dio, String url, Map<String, dynamic> params) async {
  Object? lastExc;
  for (var attempt = 0; attempt < OnDeviceMlConfig.httpRetries; attempt++) {
    try {
      final res = await dio.get<dynamic>(url, queryParameters: params);
      return res.data;
    } catch (e) {
      lastExc = e;
    }
  }
  throw Exception('Open-Meteo request failed: $url: $lastExc');
}

/// Builds the (C, W, F) input window from live Open-Meteo data (server parity).
Future<WindowResult> buildWindow(ModelBundle bundle, Dio dio) async {
  final coords = bundle.cityCoords;
  final lats = coords.map((c) => c.lat.toString()).join(',');
  final lons = coords.map((c) => c.lon.toString()).join(',');
  final w = bundle.windowSize;
  final baseCols = bundle.baseFeatureCols;
  final temporalCols = bundle.temporalCols;
  final f = bundle.numFeatures;
  final c = bundle.numCities;

  final air = _asList(await _getJson(dio, OnDeviceMlConfig.openMeteoAirUrl, {
    'latitude': lats,
    'longitude': lons,
    'hourly': _airVars.keys.join(','),
    'timezone': OnDeviceMlConfig.timezone,
    'past_days': 4,
    'forecast_days': 1,
  }));
  final wx = _asList(await _getJson(dio, OnDeviceMlConfig.openMeteoWeatherUrl, {
    'latitude': lats,
    'longitude': lons,
    'hourly': _weatherVars.keys.join(','),
    'timezone': OnDeviceMlConfig.timezone,
    'past_days': 4,
    'forecast_days': 1,
  }));

  if (air.length != c || wx.length != c) {
    throw Exception(
      'Open-Meteo returned ${air.length} air / ${wx.length} weather entries, expected $c',
    );
  }

  final now = DateTime.now();
  final raw = List.generate(
    c,
    (_) => List.generate(w, (_) => List<double>.filled(f, 0)),
  );
  var windowTimes = <String>[];

  for (var ci = 0; ci < c; ci++) {
    final ah = (air[ci] as Map<String, dynamic>)['hourly'] as Map<String, dynamic>;
    final wh = (wx[ci] as Map<String, dynamic>)['hourly'] as Map<String, dynamic>;
    final aTime = (ah['time'] as List<dynamic>).cast<String>();
    final wTime = (wh['time'] as List<dynamic>).cast<String>();
    final wIdx = <String, int>{for (var j = 0; j < wTime.length; j++) wTime[j]: j};

    int? last;
    for (var j = aTime.length - 1; j >= 0; j--) {
      final ts = DateTime.parse(aTime[j]);
      final pm = ah['pm2_5'] as List<dynamic>;
      if (!ts.isAfter(now) && pm[j] != null) {
        last = j;
        break;
      }
    }
    last ??= aTime.length - 1;
    var start = math.max(0, last - w + 1);
    final idxs = List<int>.generate(last - start + 1, (i) => start + i);
    while (idxs.length < w) {
      idxs.insert(0, idxs.first);
    }

    final selTimes = idxs.map((j) => aTime[j]).toList();
    if (ci == 0) windowTimes = selTimes;

    final colArrays = <String, List<double>>{};
    for (final entry in _airVars.entries) {
      final vals = idxs
          .map((j) {
            final v = (ah[entry.key] as List<dynamic>)[j];
            return v == null ? null : (v as num).toDouble();
          })
          .toList();
      colArrays[entry.value] = _ffillBfill(vals);
    }
    for (final entry in _weatherVars.entries) {
      final vals = selTimes
          .map((t) {
            final j = wIdx[t];
            if (j == null) return null;
            final v = (wh[entry.key] as List<dynamic>)[j];
            return v == null ? null : (v as num).toDouble();
          })
          .toList();
      colArrays[entry.value] = _ffillBfill(vals);
    }

    for (var fi = 0; fi < baseCols.length; fi++) {
      final feat = baseCols[fi];
      final arr = colArrays[feat]!;
      for (var wi = 0; wi < w; wi++) {
        raw[ci][wi][fi] = arr[wi];
      }
    }

    for (var wi = 0; wi < selTimes.length; wi++) {
      final trow = _temporalRow(DateTime.parse(selTimes[wi]));
      for (var k = 0; k < temporalCols.length; k++) {
        raw[ci][wi][baseCols.length + k] = trow[temporalCols[k]]!;
      }
    }
  }

  return WindowResult(
    raw: raw,
    times: windowTimes,
    asof: windowTimes.isEmpty ? '' : windowTimes.last,
  );
}

Dio createOpenMeteoDio() => Dio(
      BaseOptions(
        connectTimeout: OnDeviceMlConfig.httpTimeout,
        receiveTimeout: OnDeviceMlConfig.httpTimeout,
        headers: {'User-Agent': 'breathe-mobile/1.0'},
      ),
    );
