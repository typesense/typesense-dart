import 'collections.dart';
import 'synonyms.dart';
import 'services/api_call.dart';

@Deprecated('Removed in Typesense Server v30. Use Client.synonymSets.')
class Synonym {
  final String _collectionName, _synonymId;
  final ApiCall _apiCall;

  const Synonym(String collectionName, String synonymId, ApiCall apiCall)
      : _collectionName = collectionName,
        _synonymId = synonymId,
        _apiCall = apiCall;

  /// Retrieves a synonym.
  Future<Map<String, dynamic>> retrieve() async {
    final response = await _apiCall.get(_endpointPath);
    return Map<String, dynamic>.from(response);
  }

  /// Deletes a synonym.
  Future<Map<String, dynamic>> delete() async {
    final response = await _apiCall.delete(_endpointPath);
    return Map<String, dynamic>.from(response);
  }

  String get _endpointPath =>
      '${Collections.resourcepath}/$_collectionName${Synonyms.resourcepath}/$_synonymId';
}
