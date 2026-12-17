import 'collections.dart';
import 'services/api_call.dart';

@Deprecated('Removed in Typesense Server v30. Use Client.synonymSets.')
class Synonyms {
  final String _collectionName;
  final ApiCall _apiCall;
  static const resourcepath = '/synonyms';

  const Synonyms(String collectionName, ApiCall apiCall)
      : _collectionName = collectionName,
        _apiCall = apiCall;

  /// Creates/updates a synonym corresponding to [synonymId].
  Future<Map<String, dynamic>> upsert(
      String synonymId, Map<String, dynamic> params) async {
    final response =
        await _apiCall.put('$_endpointPath/$synonymId', bodyParameters: params);
    return Map<String, dynamic>.from(response);
  }

  /// Retrieves all synonyms.
  Future<Map<String, dynamic>> retrieve() async {
    final response = await _apiCall.get(_endpointPath);
    return Map<String, dynamic>.from(response);
  }

  String get _endpointPath =>
      '${Collections.resourcepath}/$_collectionName$resourcepath';
}
