/// `GET` / `PATCH` `/users/me/health-preferences`
class HealthPreferences {
  const HealthPreferences({
    this.pollen = false,
    this.asthmaFriendly = false,
    this.uv = false,
    this.pm25 = false,
    this.auraInsightEnabled = true,
  });

  factory HealthPreferences.fromJson(Map<String, dynamic> json) {
    return HealthPreferences(
      pollen: json['pollen'] as bool? ?? false,
      asthmaFriendly: json['asthmaFriendly'] as bool? ?? false,
      uv: json['uv'] as bool? ?? false,
      pm25: json['pm25'] as bool? ?? false,
      // Backend default is `true` when the field is omitted.
      auraInsightEnabled: json['auraInsightEnabled'] as bool? ?? true,
    );
  }

  final bool pollen;
  final bool asthmaFriendly;
  final bool uv;
  final bool pm25;
  final bool auraInsightEnabled;

  /// Body for `PATCH /users/me/health-preferences` (includes Aura; see `docs/v1_profile.md`).
  Map<String, dynamic> toPatchBody() => {
        'pollen': pollen,
        'asthmaFriendly': asthmaFriendly,
        'uv': uv,
        'pm25': pm25,
        'auraInsightEnabled': auraInsightEnabled,
      };
}
