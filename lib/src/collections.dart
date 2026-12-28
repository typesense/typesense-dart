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

  /// Returns all collection schemas, newest first by default.
  ///
  /// Use [limit] and [offset] to page through collections. When either is
  /// greater than zero, the server does not guarantee newest-first ordering.
  ///
  /// [excludeFields] leaves those schema properties out of each collection,
  /// for example `['fields']` to list only names and counts. `name` cannot be
  /// excluded, because a [Schema] needs it; excluding `num_documents` reads as
  /// a [Schema.documentCount] of 0.
  ///
  /// Throws [ArgumentError] if [excludeFields] contains `name`.
  Future<List<Schema>> retrieve({
    List<String>? excludeFields,
    int? limit,
    int? offset,
  }) async {
    final excluded = excludeFields?.expand((entry) => entry.split(','));
    if (excluded?.any((field) => field.trim() == 'name') ?? false) {
      throw ArgumentError.value(excludeFields, 'excludeFields',
          'cannot contain "name": every Schema needs its name');
    }
    final queryParams = <String, dynamic>{
      if (excludeFields != null) 'exclude_fields': excludeFields,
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
  ///
  /// To clone an existing collection, pass its name as [srcName] and use
  /// `Schema('new_name', {})` for the destination. Only the destination name
  /// is sent. Typesense copies fields and settings, excluding metadata.
  /// Set [copyDocuments] to true to copy the documents too.
  Future<Schema> create(
    Schema schema, {
    String? srcName,
    bool copyDocuments = false,
  }) async {
    if (copyDocuments && srcName == null) {
      throw ArgumentError('copyDocuments requires srcName');
    }
    return Schema.fromMap(await _apicall.post(
      resourcepath,
      queryParams: srcName == null
          ? null
          : {
              'src_name': srcName,
              // Typesense checks presence only, so even false would copy.
              if (copyDocuments) 'copy_documents': true,
            },
      bodyParameters: srcName == null ? schema.toMap() : {'name': schema.name},
    ));
  }
}
