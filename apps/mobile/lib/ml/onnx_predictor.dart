import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'model_bundle.dart';

/// ONNX Runtime wrapper — normalise, infer, denormalise (ml-serving parity).
class OnnxPredictor {
  OnnxPredictor._(this._bundle, this._session);

  final ModelBundle _bundle;
  final OrtSession _session;

  static Future<OnnxPredictor> create(ModelBundle bundle) async {
    final ort = OnnxRuntime();
    final session = await ort.createSessionFromAsset(
      'assets/ml/student_air_quality.onnx',
    );
    return OnnxPredictor._(bundle, session);
  }

  List<List<List<double>>> normalizeWindow(List<List<List<double>>> raw) {
    final c = _bundle.numCities;
    final w = _bundle.windowSize;
    final f = _bundle.numFeatures;
    final out = List.generate(
      c,
      (ci) => List.generate(
        w,
        (wi) => List<double>.generate(f, (fi) {
          final mn = _bundle.minPerCity[ci][fi];
          final rng = _bundle.rangePerCity[ci][fi];
          return (raw[ci][wi][fi] - mn) / rng;
        }),
      ),
    );
    return out;
  }

  List<List<double>> denormalizeTargets(List<List<double>> scaled) {
    final ti = _bundle.targetIndices;
    return List.generate(scaled.length, (ci) {
      return List.generate(ti.length, (tiIdx) {
        final fi = ti[tiIdx];
        return scaled[ci][tiIdx] * _bundle.rangePerCity[ci][fi] + _bundle.minPerCity[ci][fi];
      });
    });
  }

  /// Raw (C, W, F) → physical-unit predictions (C, T).
  Future<List<List<double>>> predictFromRaw(List<List<List<double>>> raw) async {
    final norm = normalizeWindow(raw);
    final predScaled = await _inferNormalized(norm);
    return denormalizeTargets(predScaled);
  }

  Future<List<List<double>>> _inferNormalized(List<List<List<double>>> windowNorm) async {
    final c = _bundle.numCities;
    final w = _bundle.windowSize;
    final f = _bundle.numFeatures;
    final t = _bundle.targetCols.length;

    final flat = <double>[];
    for (var ci = 0; ci < c; ci++) {
      for (var wi = 0; wi < w; wi++) {
        for (var fi = 0; fi < f; fi++) {
          flat.add(windowNorm[ci][wi][fi]);
        }
      }
    }

    final inputName = _session.inputNames.first;
    final outputName = _session.outputNames.first;
    final input = await OrtValue.fromList(flat, [1, c, w, f]);
    try {
      final outputs = await _session.run({inputName: input});
      try {
        final outList = await outputs[outputName]!.asList();
        final flat = _flattenNums(outList);
        final need = c * t;
        final slice = flat.length >= need ? flat.sublist(flat.length - need) : flat;
        final phys = List.generate(c, (ci) => List<double>.filled(t, 0));
        for (var ci = 0; ci < c; ci++) {
          for (var ti = 0; ti < t; ti++) {
            phys[ci][ti] = slice[ci * t + ti];
          }
        }
        return phys;
      } finally {
        for (final tensor in outputs.values) {
          tensor.dispose();
        }
      }
    } finally {
      input.dispose();
    }
  }

  Future<void> close() => _session.close();
}

List<double> _flattenNums(dynamic x) {
  if (x is List) {
    return x.expand(_flattenNums).toList();
  }
  return [(x as num).toDouble()];
}
