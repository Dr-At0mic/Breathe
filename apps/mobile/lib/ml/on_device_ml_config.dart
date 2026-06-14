import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Feature flag and runtime settings for on-device ONNX inference.
abstract final class OnDeviceMlConfig {
  /// When true (default), predicted AQI tries local ONNX before the API.
  static bool get enabled {
    final v = dotenv.env['ON_DEVICE_ML']?.trim().toLowerCase();
    if (v == 'false' || v == '0' || v == 'no') return false;
    return true;
  }

  static const String timezone = 'Asia/Kolkata';
  static const String openMeteoAirUrl =
      'https://air-quality-api.open-meteo.com/v1/air-quality';
  static const String openMeteoWeatherUrl =
      'https://api.open-meteo.com/v1/forecast';

  static const Duration httpTimeout = Duration(seconds: 25);
  static const int httpRetries = 3;

  static const String onnxAsset = 'assets/ml/student_air_quality.onnx';
  static const String metadataAsset = 'assets/ml/model_metadata.json';
  static const String scalersAsset = 'assets/ml/scalers.json';
}
