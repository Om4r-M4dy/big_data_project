import '../../../../core/database/database_service.dart';
import '../models/search_result_model.dart';

abstract class SearchLocalDataSource {
  List<SearchResultModel> search(String query);
}

class SearchLocalDataSourceImpl implements SearchLocalDataSource {
  final DatabaseService dbService;

  SearchLocalDataSourceImpl(this.dbService);

  @override
  List<SearchResultModel> search(String query) {
    final rawResults = dbService.performSearch(query);
    return rawResults.map((json) => SearchResultModel.fromJson(json)).toList();
  }
}
