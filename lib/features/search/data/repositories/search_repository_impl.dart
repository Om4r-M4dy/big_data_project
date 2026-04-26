import '../../domain/entities/search_result.dart';
import '../../domain/repositories/search_repository.dart';
import '../datasources/search_local_datasource.dart';

class SearchRepositoryImpl implements SearchRepository {
  final SearchLocalDataSource localDataSource;

  SearchRepositoryImpl(this.localDataSource);

  @override
  List<SearchResult> search(String query) {
    return localDataSource.search(query);
  }
}
