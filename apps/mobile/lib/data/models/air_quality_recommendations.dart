/// Health recommendations (`GET /air-quality/recommendations` or `home-bundle`).
class AirQualityRecommendations {
  const AirQualityRecommendations({
    this.title,
    this.body,
    this.imageUrl,
    this.items = const [],
    this.personalization,
    this.structured,
    this.insightsSource,
  });

  factory AirQualityRecommendations.fromJson(Map<String, dynamic> json) {
    final itemsRaw = json['items'];
    final items = <RecommendationItem>[];
    if (itemsRaw is List) {
      for (final e in itemsRaw) {
        if (e is Map<String, dynamic>) {
          items.add(RecommendationItem.fromJson(e));
        }
      }
    }
    RecommendationsPersonalization? p;
    final pRaw = json['personalization'];
    if (pRaw is Map<String, dynamic>) {
      p = RecommendationsPersonalization.fromJson(pRaw);
    }
    HealthRecommendationsStructured? struct;
    final sRaw = json['structured'];
    if (sRaw is Map<String, dynamic>) {
      struct = HealthRecommendationsStructured.fromJson(sRaw);
    }
    return AirQualityRecommendations(
      title: json['title'] as String?,
      body: json['body'] as String?,
      imageUrl: json['imageUrl'] as String?,
      items: items,
      personalization: p,
      structured: struct,
      insightsSource: json['insightsSource'] as String?,
    );
  }

  final String? title;
  final String? body;
  final String? imageUrl;
  final List<RecommendationItem> items;
  final RecommendationsPersonalization? personalization;
  final HealthRecommendationsStructured? structured;
  final String? insightsSource;
}

/// Server-clipped header + content blocks for the health card (`home-bundle` / recommendations).
class HealthRecommendationsStructured {
  const HealthRecommendationsStructured({
    this.sectionLabel,
    this.header,
    this.content,
    this.items = const [],
  });

  factory HealthRecommendationsStructured.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final list = <HealthStructuredItem>[];
    if (rawItems is List) {
      for (final e in rawItems) {
        if (e is Map<String, dynamic>) {
          list.add(HealthStructuredItem.fromJson(e));
        }
      }
    }
    return HealthRecommendationsStructured(
      sectionLabel: json['sectionLabel'] as String?,
      header: json['header'] as String?,
      content: json['content'] as String?,
      items: list,
    );
  }

  final String? sectionLabel;
  final String? header;
  final String? content;
  final List<HealthStructuredItem> items;
}

class HealthStructuredItem {
  const HealthStructuredItem({
    this.icon,
    this.header,
    this.content,
  });

  factory HealthStructuredItem.fromJson(Map<String, dynamic> json) {
    return HealthStructuredItem(
      icon: json['icon'] as String?,
      header: json['header'] as String?,
      content: json['content'] as String?,
    );
  }

  final String? icon;
  final String? header;
  final String? content;
}

class RecommendationsPersonalization {
  const RecommendationsPersonalization({
    this.applied,
    this.source,
  });

  factory RecommendationsPersonalization.fromJson(Map<String, dynamic> json) {
    return RecommendationsPersonalization(
      applied: json['applied'] as bool?,
      source: json['source'] as String?,
    );
  }

  final bool? applied;
  final String? source;
}

class RecommendationItem {
  const RecommendationItem({
    this.iconKey,
    this.title,
    this.description,
  });

  factory RecommendationItem.fromJson(Map<String, dynamic> json) {
    return RecommendationItem(
      iconKey: json['icon'] as String?,
      title: json['title'] as String?,
      description: json['description'] as String?,
    );
  }

  final String? iconKey;
  final String? title;
  final String? description;
}
