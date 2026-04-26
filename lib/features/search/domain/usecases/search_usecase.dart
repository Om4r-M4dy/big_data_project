import '../entities/search_result.dart';
import '../repositories/search_repository.dart';

class SearchUseCase {
  final SearchRepository repository;

  SearchUseCase(this.repository);

  List<SearchResult> call(String query) {
    return repository.search(query);
  }
}
