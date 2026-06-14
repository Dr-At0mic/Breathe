/// US EPA PM2.5 → AQI conversion (24-hour breakpoints). Mirrors server `aqi.util.ts`.
abstract final class AqiUtil {
  static const _pm25Breakpoints = <({double cLow, double cHigh, int aLow, int aHigh})>[
    (cLow: 0.0, cHigh: 12.0, aLow: 0, aHigh: 50),
    (cLow: 12.1, cHigh: 35.4, aLow: 51, aHigh: 100),
    (cLow: 35.5, cHigh: 55.4, aLow: 101, aHigh: 150),
    (cLow: 55.5, cHigh: 150.4, aLow: 151, aHigh: 200),
    (cLow: 150.5, cHigh: 250.4, aLow: 201, aHigh: 300),
    (cLow: 250.5, cHigh: 350.4, aLow: 301, aHigh: 400),
    (cLow: 350.5, cHigh: 500.4, aLow: 401, aHigh: 500),
  ];

  static int pm25ToUsAqi(double pm25) {
    if (pm25.isNaN || pm25 < 0) return 0;
    final c = (pm25 * 10).round() / 10;
    for (final bp in _pm25Breakpoints) {
      if (c >= bp.cLow && c <= bp.cHigh) {
        return ((bp.aHigh - bp.aLow) / (bp.cHigh - bp.cLow) * (c - bp.cLow) + bp.aLow)
            .round();
      }
    }
    return 500;
  }

  static String aqiCategory(int aqi) {
    if (aqi <= 50) return 'Good';
    if (aqi <= 100) return 'Moderate';
    if (aqi <= 150) return 'Unhealthy for Sensitive Groups';
    if (aqi <= 200) return 'Unhealthy';
    if (aqi <= 300) return 'Very Unhealthy';
    return 'Hazardous';
  }

  static String recommendationForAqi(int aqi) {
    if (aqi <= 50) {
      return 'Air quality is good — a great time for outdoor activities.';
    }
    if (aqi <= 100) {
      return 'Air quality is acceptable; unusually sensitive people should take it easy outdoors.';
    }
    if (aqi <= 150) {
      return 'Sensitive groups should limit prolonged outdoor exertion.';
    }
    if (aqi <= 200) {
      return 'Reduce prolonged or heavy outdoor exertion; consider a mask outdoors.';
    }
    if (aqi <= 300) {
      return 'Avoid outdoor exertion; keep windows closed and use air purification if available.';
    }
    return 'Hazardous air — stay indoors and avoid all outdoor activity.';
  }
}
