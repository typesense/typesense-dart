import 'models/models.dart';
import 'services/api_call.dart';
import 'services/collections_api_call.dart';

class Collections {
  final ApiCall _apicall;
  final CollectionsApiCall _collectionsApiCall;
  static const String resourcepath = '/collections';

  Collections(ApiCall apicall, CollectionsApiCall collectionsApiCall)
      : _apicall = apicall,
        _collectionsApiCall = collectionsApiCall;

  /// Returns [Schema] of all your collections. The collections are returned
  /// sorted by creation date, with the most recent collections appearing first.
  ///
  /// [excludeFields] leaves those schema properties out of each collection,
  /// for example `['fields']` to list only names and counts. [limit] and
  /// [offset] page through the collections; by default all are returned.
  Future<List<Schema>> retrieve({
    List<String>? excludeFields,
    int? limit,
    int? offset,
  }) async {
    final queryParams = <String, dynamic>{
      if (excludeFields != null) 'exclude_fields': excludeFields.join(','),
      if (limit != null) 'limit': limit,
      if (offset != null) 'offset': offset,
    };
    return (await _collectionsApiCall.get(
      resourcepath,
      queryParams: queryParams.isEmpty ? null : queryParams,
    ))
        .map((schema) => Schema.fromMap(schema))
        .toList(growable: false);
  }

  /// Creates a new collection with the [schema].
  Future<Schema> create(Schema schema) async {
    return Schema.fromMap(await _apicall.post(
      resourcepath,
      bodyParameters: schema.toMap(),
    ));
  }
}
