import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';

class HelpItem {
  const HelpItem({required this.id, required this.title, required this.body});

  factory HelpItem.fromJson(Map<String, dynamic> json) {
    return HelpItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
    );
  }

  final String id;
  final String title;
  final String body;
}

class HelpContent {
  const HelpContent({
    required this.faqUrl,
    required this.conciergeUrl,
    required this.items,
  });

  factory HelpContent.fromJson(Map<String, dynamic> json) {
    final raw = json['items'] as List<dynamic>? ?? [];
    return HelpContent(
      faqUrl: json['faqUrl'] as String? ?? '',
      conciergeUrl: json['conciergeUrl'] as String? ?? '',
      items: raw
          .map((e) => HelpItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  final String faqUrl;
  final String conciergeUrl;
  final List<HelpItem> items;
}

class ContentRepository {
  ContentRepository({required ApiClient apiClient}) : _api = apiClient;

  final ApiClient _api;

  Future<HelpContent> getHelp() async {
    try {
      final res = await _api.get<Map<String, dynamic>>('/content/help');
      final data = res.data;
      if (data == null) throw ApiException(message: 'Empty response');
      return HelpContent.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
