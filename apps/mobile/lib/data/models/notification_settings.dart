/// `GET` / `PATCH` `/users/me/notifications`
class NotificationSettings {
  const NotificationSettings({
    this.enabled = true,
    this.criticalAqiAlerts,
    this.pushToken,
  });

  factory NotificationSettings.fromJson(Map<String, dynamic> json) {
    return NotificationSettings(
      enabled: json['enabled'] as bool? ?? true,
      criticalAqiAlerts: json['criticalAqiAlerts'] as bool?,
      pushToken: json['pushToken'] as String?,
    );
  }

  final bool enabled;
  final bool? criticalAqiAlerts;
  final String? pushToken;
}
