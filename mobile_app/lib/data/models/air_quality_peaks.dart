/// `GET /air-quality/peaks`
class PeakPollutionResponse {
  const PeakPollutionResponse({this.windows = const []});

  factory PeakPollutionResponse.fromJson(Map<String, dynamic> json) {
    final raw = json['windows'];
    final list = <PeakWindow>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) {
          list.add(PeakWindow.fromJson(e));
        }
      }
    }
    return PeakPollutionResponse(windows: list);
  }

  final List<PeakWindow> windows;
}

class PeakWindow {
  const PeakWindow({
    required this.id,
    required this.label,
    required this.typicalLocalTime,
    required this.relativeIntensity,
    required this.note,
  });

  factory PeakWindow.fromJson(Map<String, dynamic> json) {
    final ri = (json['relativeIntensity'] as num?)?.toDouble() ?? 0;
    return PeakWindow(
      id: json['id'] as String? ?? '',
      label: json['label'] as String? ?? '',
      typicalLocalTime: json['typicalLocalTime'] as String? ?? '',
      relativeIntensity: ri.clamp(0.0, 1.0),
      note: json['note'] as String? ?? '',
    );
  }

  final String id;
  final String label;
  final String typicalLocalTime;
  final double relativeIntensity;
  final String note;
}
