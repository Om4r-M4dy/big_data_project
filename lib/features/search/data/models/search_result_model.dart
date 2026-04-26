import '../../domain/entities/search_result.dart';

class SearchResultModel extends SearchResult {
  SearchResultModel({
    required super.url,
    required super.title,
    required super.content,
  });

  factory SearchResultModel.fromJson(Map<String, dynamic> json) {
    return SearchResultModel(
      url: json['url'] ?? '',
      title: json['title'] ?? 'No Title',
      content: json['content'] ?? '',
    );
  }
}
