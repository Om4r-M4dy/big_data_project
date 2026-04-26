import '../entities/search_result.dart';

abstract class SearchRepository {
  List<SearchResult> search(String query);
}
