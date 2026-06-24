/// Brief user info returned in auth responses.
class UserBrief {
  const UserBrief({
    required this.id,
    required this.email,
    this.displayName,
    this.avatarUrl,
    this.badges = const [],
  });

  factory UserBrief.fromJson(Map<String, dynamic> json) {
    return UserBrief(
      id: json['id']?.toString() ?? '',
      email: json['email'] as String? ?? '',
      displayName: json['displayName'] as String?,
      avatarUrl: _trimString(json['avatarUrl']),
      badges: (json['badges'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
    );
  }

  final String id;
  final String email;
  final String? displayName;
  final String? avatarUrl;
  final List<String> badges;

  static String? _trimString(dynamic value) {
    if (value is! String) return null;
    final t = value.trim();
    return t.isEmpty ? null : t;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
        'badges': badges,
      };
}
