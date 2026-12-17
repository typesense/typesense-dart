part of 'models.dart';

class Field {
  /// [name] of the field.
  final String name;

  /// [Type] of field.
  final Type? type;

  /// If this field is an array containing multiple values.
  ///
  /// Applicable to the field with the [type]:
  /// [Type.string], [Type.int32], [Type.int64],
  /// [Type.float], [Type.bool] or [Type.geopoint]
  final bool isMultivalued;

  /// Used in case of a vector field. Represents the number of dimensions
  /// (length of the float array) that your embeddings contain.
  final int dimensions;

  /// If this field can be ommited in a document.
  final bool isOptional;

  /// If this field will be used in faceted search.
  final bool isFacetable;

  /// Declaring a field as non-indexable
  ///
  /// Setting this field to `false` ensures it is not indexed. This is useful
  /// when used along with auto schema detection.
  final bool shouldIndex;

  final String? locale;

  /// Enable sorting on a string field.
  ///
  /// Sorting is enabled by default on numerical and boolean fields.
  final bool sort;

  /// Enable infix search on a string field.
  ///
  /// Since infix searching requires an additional data structure it has to
  /// be enabled on a per-field basis.
  final bool enableInfixSearch;

  /// Connects a document to a field in another collection.
  ///
  /// Example value: `ReferencedCollectionName.fieldName`.
  final String? reference;

  /// Enable stemming for this string field.
  final bool stem;

  /// Whether to store the field value on disk.
  ///
  /// When set to `false`, the field value won't be stored on disk.
  final bool store;

  /// Enable range index for this numerical field.
  ///
  /// Useful for efficient range queries on numerical fields.
  final bool rangeIndex;

  /// List of characters to use as token separators for this field.
  ///
  /// Overrides the collection-level token_separators setting for this field.
  final List<String>? tokenSeparators;

  /// List of special characters to index as part of tokens for this field.
  ///
  /// Overrides the collection-level symbols_to_index setting for this field.
  final List<String>? symbolsToIndex;

  /// Custom stem dictionary for this field.
  ///
  /// Allows specifying custom stemming rules for this field.
  final String? stemDictionary;

  /// Maximum length to truncate the field value to.
  ///
  /// Token values longer than this will be truncated.
  final int? truncateLen;

  /// Allow documents to be indexed even when the document that [reference]
  /// points to does not exist yet.
  final bool? asyncReference;

  /// Delete this document once every document it references is deleted.
  ///
  /// Can only be `false` on a [reference] field with [asyncReference] set to
  /// `true`. The server defaults to `true`.
  final bool? cascadeDelete;

  /// Generates this vector field's values from other fields of the document
  /// with an embedding model.
  final FieldEmbed? embed;

  /// Distance metric used for vector search on this field. The server
  /// defaults to [VectorDistance.cosine].
  final VectorDistance? vecDist;

  /// Parameters of the HNSW index built for this vector field.
  final HnswParams? hnswParams;

  Field(
    this.name, {
    this.type,
    this.isMultivalued = false,
    this.dimensions = 0,
    this.isOptional = false,
    this.isFacetable = false,
    this.shouldIndex = true,
    this.locale,
    this.sort = false,
    this.enableInfixSearch = false,
    this.reference,
    this.stem = false,
    this.store = true,
    this.rangeIndex = false,
    this.tokenSeparators,
    this.symbolsToIndex,
    this.stemDictionary,
    this.truncateLen,
    this.asyncReference,
    this.cascadeDelete,
    this.embed,
    this.vecDist,
    this.hnswParams,
  }) {
    if (name.isEmpty) {
      throw ArgumentError('Ensure Field.name is not empty');
    }
  }

  factory Field.fromMap(Map<String, dynamic> map) {
    final isMultivalued =
        map['type']?.contains(_multivaluedExpression) ?? false;

    return Field(
      map['name'],
      type: map['type'] != null
          ? _Type.fromValue(map['type'], isMultivalued)
          : null,
      isMultivalued: isMultivalued,
      dimensions: map['num_dim'] ?? 0,
      isOptional: map['optional'] ?? false,
      isFacetable: map['facet'] ?? false,
      shouldIndex: map['index'] ?? true,
      locale: map['locale'],
      sort: map['sort'] ?? false,
      enableInfixSearch: map['infix'] ?? false,
      reference: map['reference'],
      stem: map['stem'] ?? false,
      store: map['store'] ?? true,
      rangeIndex: map['range_index'] ?? false,
      tokenSeparators: (map['token_separators'] as List?)?.cast<String>(),
      symbolsToIndex: (map['symbols_to_index'] as List?)?.cast<String>(),
      stemDictionary: map['stem_dictionary'],
      truncateLen: map['truncate_len'],
      asyncReference: map['async_reference'],
      cascadeDelete: map['cascade_delete'],
      embed: map['embed'] == null
          ? null
          : FieldEmbed.fromJson(map['embed'] as Map<String, dynamic>),
      vecDist: VectorDistance.fromValue(map['vec_dist'] as String?),
      hnswParams: map['hnsw_params'] == null
          ? null
          : HnswParams.fromJson(map['hnsw_params'] as Map<String, dynamic>),
    );
  }

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{};
    map['name'] = name;
    if (type != null) {
      map['type'] = type!.value(isMultivalued);
    }
    if (dimensions > 0) {
      map['num_dim'] = dimensions;
    }
    if (isOptional) {
      map['optional'] = true;
    }
    if (isFacetable) {
      map['facet'] = true;
    }
    if (!shouldIndex) {
      map['index'] = false;
    }
    if (locale != null) {
      map['locale'] = locale;
    }
    if (sort) {
      map['sort'] = true;
    }
    if (enableInfixSearch) {
      map['infix'] = true;
    }
    if (reference != null) {
      map['reference'] = reference;
    }
    if (stem) {
      map['stem'] = true;
    }
    if (!store) {
      map['store'] = false;
    }
    if (rangeIndex) {
      map['range_index'] = true;
    }
    if (tokenSeparators != null) {
      map['token_separators'] = tokenSeparators;
    }
    if (symbolsToIndex != null) {
      map['symbols_to_index'] = symbolsToIndex;
    }
    if (stemDictionary != null && stemDictionary!.isNotEmpty) {
      map['stem_dictionary'] = stemDictionary;
    }
    if (truncateLen != null) {
      map['truncate_len'] = truncateLen;
    }
    if (asyncReference != null) {
      map['async_reference'] = asyncReference;
    }
    if (cascadeDelete != null) {
      map['cascade_delete'] = cascadeDelete;
    }
    if (embed != null) {
      map['embed'] = embed!.toJson();
    }
    if (vecDist != null) {
      map['vec_dist'] = vecDist!.value;
    }
    if (hnswParams != null) {
      map['hnsw_params'] = hnswParams!.toJson();
    }
    return map;
  }

  @override
  String toString() {
    return '$name(${type?.value(isMultivalued) ?? ''})';
  }

  @override
  int get hashCode =>
      name.hashCode ^
      type.hashCode ^
      isMultivalued.hashCode ^
      dimensions.hashCode ^
      isOptional.hashCode ^
      isFacetable.hashCode ^
      shouldIndex.hashCode ^
      locale.hashCode ^
      sort.hashCode ^
      enableInfixSearch.hashCode ^
      reference.hashCode ^
      stem.hashCode ^
      store.hashCode ^
      rangeIndex.hashCode ^
      tokenSeparators.hashCode ^
      symbolsToIndex.hashCode ^
      stemDictionary.hashCode ^
      truncateLen.hashCode ^
      asyncReference.hashCode ^
      cascadeDelete.hashCode ^
      embed.hashCode ^
      vecDist.hashCode ^
      hnswParams.hashCode;

  @override
  bool operator ==(Object other) {
    return other is Field &&
        other.runtimeType == runtimeType &&
        other.name == name &&
        other.type == type &&
        other.isMultivalued == isMultivalued &&
        other.dimensions == dimensions &&
        other.isOptional == isOptional &&
        other.isFacetable == isFacetable &&
        other.shouldIndex == shouldIndex &&
        other.locale == locale &&
        other.sort == sort &&
        other.enableInfixSearch == enableInfixSearch &&
        other.reference == reference &&
        other.stem == stem &&
        other.store == store &&
        other.rangeIndex == rangeIndex &&
        _listEquals(other.tokenSeparators, tokenSeparators) &&
        _listEquals(other.symbolsToIndex, symbolsToIndex) &&
        other.stemDictionary == stemDictionary &&
        other.truncateLen == truncateLen &&
        other.asyncReference == asyncReference &&
        other.cascadeDelete == cascadeDelete &&
        other.embed == embed &&
        other.vecDist == vecDist &&
        other.hnswParams == hnswParams;
  }
}

bool _listEquals<T>(List<T>? a, List<T>? b) {
  if (a == null && b == null) return true;
  if (a == null || b == null) return false;
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Generates a vector field's values from other fields with an embedding model.
final class FieldEmbed {
  /// Names of the fields whose values are embedded.
  final List<String> from;

  final EmbedModelConfig modelConfig;

  FieldEmbed({required this.from, required this.modelConfig});

  factory FieldEmbed.fromJson(Map<String, dynamic> json) => FieldEmbed(
        from: (json['from'] as List).cast<String>(),
        modelConfig: EmbedModelConfig.fromJson(
            json['model_config'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'from': from,
        'model_config': modelConfig.toJson(),
      };

  @override
  int get hashCode => Object.hash(Object.hashAll(from), modelConfig);

  @override
  bool operator ==(Object other) =>
      other is FieldEmbed &&
      _listEquals(other.from, from) &&
      other.modelConfig == modelConfig;
}

/// The embedding model behind a [FieldEmbed], and the credentials to reach it.
final class EmbedModelConfig {
  /// For example `ts/all-MiniLM-L12-v2` or `openai/text-embedding-3-small`.
  final String modelName;
  final String? apiKey;
  final String? url;
  final String? accessToken;
  final String? refreshToken;
  final String? clientId;
  final String? clientSecret;
  final String? projectId;

  /// GCP region of the Vertex AI model. The server defaults to `us-central1`.
  final String? region;

  /// GCP service account credentials, used instead of [accessToken],
  /// [refreshToken], [clientId] and [clientSecret].
  final GcpServiceAccount? serviceAccount;

  /// GCP task type used when embedding documents. The server defaults to
  /// `RETRIEVAL_DOCUMENT`.
  final String? documentTask;

  /// GCP task type used when embedding queries. The server defaults to
  /// `RETRIEVAL_QUERY`.
  final String? queryTask;

  final String? indexingPrefix;
  final String? queryPrefix;

  EmbedModelConfig({
    required this.modelName,
    this.apiKey,
    this.url,
    this.accessToken,
    this.refreshToken,
    this.clientId,
    this.clientSecret,
    this.projectId,
    this.region,
    this.serviceAccount,
    this.documentTask,
    this.queryTask,
    this.indexingPrefix,
    this.queryPrefix,
  });

  factory EmbedModelConfig.fromJson(Map<String, dynamic> json) =>
      EmbedModelConfig(
        modelName: json['model_name'] as String,
        apiKey: json['api_key'] as String?,
        url: json['url'] as String?,
        accessToken: json['access_token'] as String?,
        refreshToken: json['refresh_token'] as String?,
        clientId: json['client_id'] as String?,
        clientSecret: json['client_secret'] as String?,
        projectId: json['project_id'] as String?,
        region: json['region'] as String?,
        serviceAccount: json['service_account'] == null
            ? null
            : GcpServiceAccount.fromJson(
                json['service_account'] as Map<String, dynamic>),
        documentTask: json['document_task'] as String?,
        queryTask: json['query_task'] as String?,
        indexingPrefix: json['indexing_prefix'] as String?,
        queryPrefix: json['query_prefix'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'model_name': modelName,
        if (apiKey != null) 'api_key': apiKey,
        if (url != null) 'url': url,
        if (accessToken != null) 'access_token': accessToken,
        if (refreshToken != null) 'refresh_token': refreshToken,
        if (clientId != null) 'client_id': clientId,
        if (clientSecret != null) 'client_secret': clientSecret,
        if (projectId != null) 'project_id': projectId,
        if (region != null) 'region': region,
        if (serviceAccount != null) 'service_account': serviceAccount!.toJson(),
        if (documentTask != null) 'document_task': documentTask,
        if (queryTask != null) 'query_task': queryTask,
        if (indexingPrefix != null) 'indexing_prefix': indexingPrefix,
        if (queryPrefix != null) 'query_prefix': queryPrefix,
      };

  @override
  int get hashCode => Object.hash(
        modelName,
        apiKey,
        url,
        accessToken,
        refreshToken,
        clientId,
        clientSecret,
        projectId,
        region,
        serviceAccount,
        documentTask,
        queryTask,
        indexingPrefix,
        queryPrefix,
      );

  @override
  bool operator ==(Object other) =>
      other is EmbedModelConfig &&
      other.modelName == modelName &&
      other.apiKey == apiKey &&
      other.url == url &&
      other.accessToken == accessToken &&
      other.refreshToken == refreshToken &&
      other.clientId == clientId &&
      other.clientSecret == clientSecret &&
      other.projectId == projectId &&
      other.region == region &&
      other.serviceAccount == serviceAccount &&
      other.documentTask == documentTask &&
      other.queryTask == queryTask &&
      other.indexingPrefix == indexingPrefix &&
      other.queryPrefix == queryPrefix;
}

/// GCP service account credentials for Vertex AI.
final class GcpServiceAccount {
  final String clientEmail;
  final String privateKey;

  /// The server defaults to `https://oauth2.googleapis.com/token`.
  final String? tokenUri;

  GcpServiceAccount({
    required this.clientEmail,
    required this.privateKey,
    this.tokenUri,
  });

  factory GcpServiceAccount.fromJson(Map<String, dynamic> json) =>
      GcpServiceAccount(
        clientEmail: json['client_email'] as String,
        privateKey: json['private_key'] as String,
        tokenUri: json['token_uri'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'client_email': clientEmail,
        'private_key': privateKey,
        if (tokenUri != null) 'token_uri': tokenUri,
      };

  @override
  int get hashCode => Object.hash(clientEmail, privateKey, tokenUri);

  @override
  bool operator ==(Object other) =>
      other is GcpServiceAccount &&
      other.clientEmail == clientEmail &&
      other.privateKey == privateKey &&
      other.tokenUri == tokenUri;
}

/// Distance metric used for vector search on a [Field].
enum VectorDistance {
  /// Cosine similarity. The server default.
  cosine('cosine'),

  /// Inner product.
  innerProduct('ip');

  const VectorDistance(this.value);

  /// The value the server sends and expects, such as `ip`.
  final String value;

  /// Returns the metric whose [value] is [value].
  ///
  /// Returns null for null and for a metric this client does not know yet, so
  /// that reading a schema from a newer server does not throw.
  static VectorDistance? fromValue(String? value) {
    for (final distance in values) {
      if (distance.value == value) return distance;
    }
    return null;
  }
}

/// Parameters of the HNSW index built for a vector field.
final class HnswParams {
  /// Size of the candidate list while building the index. The server defaults
  /// to 200.
  final int? efConstruction;

  /// Number of connections each node keeps in the index. The server defaults
  /// to 16.
  final int? m;

  HnswParams({this.efConstruction, this.m});

  factory HnswParams.fromJson(Map<String, dynamic> json) => HnswParams(
        efConstruction: json['ef_construction'] as int?,
        m: json['M'] as int?,
      );

  Map<String, dynamic> toJson() => {
        if (efConstruction != null) 'ef_construction': efConstruction,
        if (m != null) 'M': m,
      };

  @override
  int get hashCode => Object.hash(efConstruction, m);

  @override
  bool operator ==(Object other) =>
      other is HnswParams &&
      other.efConstruction == efConstruction &&
      other.m == m;
}

/// Used to update a colletion's fields.
///
/// Since Typesense currently only supports adding/deleting a field,
/// any modifications to an existing field should be expressed as a drop + add
/// operation.
class UpdateField extends Field {
  /// If this field should be dropped during collection update operation.
  final bool shouldDrop;

  UpdateField(
    super.name, {
    super.type,
    super.isMultivalued,
    super.dimensions,
    super.isOptional,
    super.isFacetable,
    super.shouldIndex,
    super.locale,
    super.sort,
    super.enableInfixSearch,
    super.reference,
    super.stem,
    super.store,
    super.rangeIndex,
    super.tokenSeparators,
    super.symbolsToIndex,
    super.stemDictionary,
    super.truncateLen,
    super.asyncReference,
    super.cascadeDelete,
    super.embed,
    super.vecDist,
    super.hnswParams,
    this.shouldDrop = false,
  });

  @override
  Map<String, dynamic> toMap() {
    final map = super.toMap();
    if (shouldDrop) {
      map['drop'] = true;
    }
    return map;
  }

  factory UpdateField.fromMap(Map<String, dynamic> map) {
    final field = Field.fromMap(map);

    return UpdateField(
      field.name,
      type: field.type,
      isMultivalued: field.isMultivalued,
      dimensions: field.dimensions,
      isOptional: field.isOptional,
      isFacetable: field.isFacetable,
      shouldIndex: field.shouldIndex,
      locale: field.locale,
      sort: field.sort,
      enableInfixSearch: field.enableInfixSearch,
      reference: field.reference,
      stem: field.stem,
      store: field.store,
      rangeIndex: field.rangeIndex,
      tokenSeparators: field.tokenSeparators,
      symbolsToIndex: field.symbolsToIndex,
      stemDictionary: field.stemDictionary,
      truncateLen: field.truncateLen,
      asyncReference: field.asyncReference,
      cascadeDelete: field.cascadeDelete,
      embed: field.embed,
      vecDist: field.vecDist,
      hnswParams: field.hnswParams,
      shouldDrop: map['drop'] ?? false,
    );
  }

  @override
  int get hashCode =>
      name.hashCode ^
      type.hashCode ^
      isMultivalued.hashCode ^
      dimensions.hashCode ^
      isOptional.hashCode ^
      isFacetable.hashCode ^
      shouldIndex.hashCode ^
      locale.hashCode ^
      sort.hashCode ^
      enableInfixSearch.hashCode ^
      shouldDrop.hashCode;

  @override
  bool operator ==(Object other) {
    return other is UpdateField &&
        other.runtimeType == runtimeType &&
        other.name == name &&
        other.type == type &&
        other.isMultivalued == isMultivalued &&
        other.dimensions == dimensions &&
        other.isOptional == isOptional &&
        other.isFacetable == isFacetable &&
        other.shouldIndex == shouldIndex &&
        other.locale == locale &&
        other.sort == sort &&
        other.enableInfixSearch == enableInfixSearch &&
        other.shouldDrop == shouldDrop;
  }
}

/// Enumerates the allowed field types.
///
/// [Type.auto] and [Type.stringify] are special field types that are used for
/// handling data sources with varying schema via automatic schema detection.
///
/// - [Type.auto] is used to let Typesense detect the type of the fields
/// automatically.
///
/// - [Type.stringify] (`string*`) is a way to store the field value (both
/// singular and multi-value/array values) as string.
///
/// [Type.geopoint] and [Type.geopolygon] are used to index locations, filter
/// and sort on them.
enum Type {
  string,
  int32,
  int64,
  float,
  bool,
  auto,
  stringify,
  geopoint,
  geopolygon,
  object,
  image,
}

extension _Type on Type {
  String value(bool isMultivalued) {
    switch (this) {
      case Type.string:
      case Type.int32:
      case Type.int64:
      case Type.float:
      case Type.bool:
      case Type.geopoint:
      case Type.geopolygon:
      case Type.object:
      case Type.image:
        final description = toString(),
            indexOfDot = description.indexOf('.'),
            value = description.substring(indexOfDot + 1);

        return isMultivalued ? '$value[]' : value;

      case Type.auto:
        return 'auto';

      case Type.stringify:
        return 'string*';
    }
  }

  static Type fromValue(String value, bool isMultiValued) =>
      Type.values.firstWhere(
        (type) => value == type.value(isMultiValued),
        orElse: () => throw ArgumentError('$value is not a defined Type.'),
      );
}

final _multivaluedExpression = RegExp(r'\[\]$');
