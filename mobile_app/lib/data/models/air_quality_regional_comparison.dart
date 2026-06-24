/// `GET /air-quality/regional-comparison`
class RegionalComparisonResponse {
  const RegionalComparisonResponse({
    required this.reference,
    this.peers = const [],
  });

  factory RegionalComparisonResponse.fromJson(Map<String, dynamic> json) {
    final refRaw = json['reference'];
    RegionalReference reference;
    if (refRaw is Map<String, dynamic>) {
      reference = RegionalReference.fromJson(refRaw);
    } else {
      reference = const RegionalReference(label: '', aqi: 0, aqiLevel: '');
    }
    final peersRaw = json['peers'];
    final peers = <RegionalPeer>[];
    if (peersRaw is List) {
      for (final e in peersRaw) {
        if (e is Map<String, dynamic>) {
          peers.add(RegionalPeer.fromJson(e));
        }
      }
    }
    return RegionalComparisonResponse(reference: reference, peers: peers);
  }

  final RegionalReference reference;
  final List<RegionalPeer> peers;
}

class RegionalReference {
  const RegionalReference({
    required this.label,
    required this.aqi,
    required this.aqiLevel,
  });

  factory RegionalReference.fromJson(Map<String, dynamic> json) {
    return RegionalReference(
      label: json['label'] as String? ?? '',
      aqi: (json['aqi'] as num?)?.toInt() ?? 0,
      aqiLevel: json['aqiLevel'] as String? ?? '',
    );
  }

  final String label;
  final int aqi;
  final String aqiLevel;
}

class RegionalPeer {
  const RegionalPeer({
    required this.label,
    required this.distanceKm,
    required this.aqi,
    required this.aqiLevel,
  });

  factory RegionalPeer.fromJson(Map<String, dynamic> json) {
    return RegionalPeer(
      label: json['label'] as String? ?? '',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
      aqi: (json['aqi'] as num?)?.toInt() ?? 0,
      aqiLevel: json['aqiLevel'] as String? ?? '',
    );
  }

  final String label;
  final double distanceKm;
  final int aqi;
  final String aqiLevel;
}
