import 'documents.dart';
import 'exceptions/exceptions.dart';
import 'collections.dart';
import 'services/api_call.dart';

class Document {
  final String _collectionName, _documentId;
  final ApiCall _apiCall;

  const Document(String collectionName, String documentId, ApiCall apiCall)
      : _collectionName = collectionName,
        _documentId = documentId,
        _apiCall = apiCall;

  /// Deletes a document.
  ///
  /// With [ignoreNotFound], deleting a document that does not exist returns
  /// `{"id": documentId}` instead of throwing [ObjectNotFound].
  Future<Map<String, dynamic>> delete({bool? ignoreNotFound}) async {
    return await _apiCall.delete(
      _endpointPath,
      queryParams:
          ignoreNotFound == null ? null : {'ignore_not_found': ignoreNotFound},
    );
  }

  /// Retrieves a document from a collection.
  ///
  /// [includeFields] and [excludeFields] limit which fields of the document
  /// are returned.
  Future<Map<String, dynamic>> retrieve({
    List<String>? includeFields,
    List<String>? excludeFields,
  }) async {
    final queryParams = <String, dynamic>{
      if (includeFields != null) 'include_fields': includeFields.join(','),
      if (excludeFields != null) 'exclude_fields': excludeFields.join(','),
    };
    return await _apiCall.get(
      _endpointPath,
      queryParams: queryParams.isEmpty ? null : queryParams,
    );
  }

  /// Updates a document.
  ///
  /// Partial updates, which only update a subset of the document fields, are
  /// allowed.
  Future<Map<String, dynamic>> update(
    Map<String, dynamic> partialDocument, {
    Map<String, dynamic>? options,
  }) async {
    return await _apiCall.patch(_endpointPath,
        bodyParameters: partialDocument, queryParams: options);
  }

  String get _endpointPath =>
      '${Collections.resourcepath}/$_collectionName${Documents.resourcepath}/$_documentId';
}
