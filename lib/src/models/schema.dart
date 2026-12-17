part of 'models.dart';

abstract class BaseSchema {
  /// [fields] used for querying, filtering and faceting.
  final Set<Field> fields;

  /// The synonym sets feature allows you to define search terms that should
  /// be considered equivalent.
  final Set<String>? synonymSets;

  /// List of curation set names associated with this collection.
  final Set<String>? curationSets;

  /// The fields within the metadata object are persisted and returned in the
  /// GET /collections end-point.
  final Map<String, String>? metadata;

  BaseSchema(
    this.fields, {
    this.synonymSets,
    this.curationSets,
    this.metadata,
  });

  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{};
    if (fields.isNotEmpty) {
      map['fields'] = fields.map((field) => field.toMap()).toList();
    }
    map['synonym_sets'] = synonymSets?.toList() ?? [];
    map['curation_sets'] = curationSets?.toList() ?? [];
    map['metadata'] = metadata ?? {};
    return map;
  }

  /// The schema as [toMap] sends it, with credentials such as embedding API
  /// keys and private keys replaced by `***`, so it is safe to log.
  @override
  String toString() => _redactCredentials(toMap()).toString();
}

/// Keys whose values are credentials, left out of string representations.
const _credentialKeys = {
  'api_key',
  'access_token',
  'refresh_token',
  'client_secret',
  'private_key',
};

/// A copy of [value] with the value of every [_credentialKeys] key, at any
/// depth, replaced by `***`.
Object? _redactCredentials(Object? value) => switch (value) {
      Map() => {
          for (final MapEntry(:key, value: inner) in value.entries)
            key: _credentialKeys.contains(key) && inner != null
                ? '***'
                : _redactCredentials(inner),
        },
      List() => [for (final item in value) _redactCredentials(item)],
      _ => value,
    };

class Schema extends BaseSchema {
  /// [name] of the collection.
  final String name;

  /// Number of documents currently in the collection [name].
  final int? documentCount;

  /// A field in [fields] which will determine the order in which the search
  /// results are ranked when a `sort_by` clause is not provided during
  /// searching.
  final Field? defaultSortingField;

  /// Boolean to enable nested fields on the schema, only available for typesense 0.24 or more
  final bool? enableNestedFields;

  /// Timestamp when the collection was created.
  final int? createdAt;

  /// Number of memory shards used by the collection.
  final int? numMemoryShards;

  /// List of special characters to index at the collection level.
  final List<String>? symbolsToIndex;

  /// List of characters to use as token separators at the collection level.
  final List<String>? tokenSeparators;

  /// Model used to transcribe voice queries for this collection.
  final VoiceQueryModel? voiceQueryModel;

  Schema(
    this.name,
    super.fields, {
    this.defaultSortingField,
    this.documentCount,
    this.enableNestedFields,
    this.createdAt,
    this.numMemoryShards,
    this.symbolsToIndex,
    this.tokenSeparators,
    this.voiceQueryModel,
    super.curationSets,
    super.synonymSets,
    super.metadata,
  });

  factory Schema.fromMap(Map<String, dynamic> map) {
    if ((map['name'] as String).isEmpty) {
      throw ArgumentError('Ensure Schema.name is not empty');
    }
    final Set<Field> fields = (map['fields'] != null)
        ? (map['fields'] as List).map((field) => Field.fromMap(field)).toSet()
        : {};

    final String? sortingFieldName = map['default_sorting_field'];
    final Field? defaultSortingField = (fields.isNotEmpty &&
            sortingFieldName != null &&
            sortingFieldName.isNotEmpty)
        ? fields.firstWhere(
            (field) => map['default_sorting_field'] == field.name,
            orElse: () => throw _defaultSortingFieldNotInSchema(
              sortingFieldName,
            ),
          )
        : null;
    final bool? enableNestedFields = map["enable_nested_fields"];

    return Schema(
      map['name'],
      fields,
      defaultSortingField: defaultSortingField,
      documentCount: map['num_documents'] ?? 0,
      enableNestedFields: enableNestedFields,
      createdAt: map['created_at'],
      numMemoryShards: map['num_memory_shards'],
      symbolsToIndex: (map['symbols_to_index'] as List?)?.cast<String>(),
      tokenSeparators: (map['token_separators'] as List?)?.cast<String>(),
      voiceQueryModel: map['voice_query_model'] == null
          ? null
          : VoiceQueryModel.fromJson(
              map['voice_query_model'] as Map<String, dynamic>),
      curationSets: (map['curation_sets'] as List?)?.cast<String>().toSet(),
      synonymSets: (map['synonym_sets'] as List?)?.cast<String>().toSet(),
      metadata: (map['metadata'] as Map?)?.cast<String, String>(),
    );
  }

  @override
  Map<String, dynamic> toMap() {
    final map = super.toMap();
    map['name'] = name;
    if (defaultSortingField != null) {
      map['default_sorting_field'] = defaultSortingField!.name;
    }
    if (documentCount != null) {
      map['num_documents'] = documentCount;
    }
    if (enableNestedFields != null) {
      map['enable_nested_fields'] = enableNestedFields;
    }
    if (createdAt != null) {
      map['created_at'] = createdAt;
    }
    if (numMemoryShards != null) {
      map['num_memory_shards'] = numMemoryShards;
    }
    if (symbolsToIndex != null) {
      map['symbols_to_index'] = symbolsToIndex;
    }
    if (tokenSeparators != null) {
      map['token_separators'] = tokenSeparators;
    }
    if (voiceQueryModel != null) {
      map['voice_query_model'] = voiceQueryModel!.toJson();
    }
    return map;
  }
}

/// Progress of a schema change running on a collection.
///
/// The spec makes every field optional, so each may be null.
final class SchemaChangeStatus {
  /// Name of the collection being changed.
  final String? collection;

  /// Number of documents validated so far.
  final int? validatedDocs;

  /// Number of documents altered so far.
  final int? alteredDocs;

  SchemaChangeStatus({this.collection, this.validatedDocs, this.alteredDocs});

  factory SchemaChangeStatus.fromJson(Map<String, dynamic> json) =>
      SchemaChangeStatus(
        collection: json['collection'] as String?,
        validatedDocs: json['validated_docs'] as int?,
        alteredDocs: json['altered_docs'] as int?,
      );
}

/// Model used to transcribe voice queries.
final class VoiceQueryModel {
  /// For example `ts/whisper/base.en`.
  final String? modelName;

  VoiceQueryModel({this.modelName});

  factory VoiceQueryModel.fromJson(Map<String, dynamic> json) =>
      VoiceQueryModel(modelName: json['model_name'] as String?);

  Map<String, dynamic> toJson() => {
        if (modelName != null) 'model_name': modelName,
      };
}

class UpdateSchema extends BaseSchema {
  UpdateSchema(Set<UpdateField> super.fields,
      {super.synonymSets, super.curationSets, super.metadata});

  factory UpdateSchema.fromMap(Map<String, dynamic> map) {
    final Set<UpdateField> fields = (map['fields'] != null)
        ? (map['fields'] as List)
            .map((field) => UpdateField.fromMap(field))
            .toSet()
        : {};

    return UpdateSchema(
      fields,
      synonymSets: (map['synonym_sets'] as List?)?.cast<String>().toSet(),
      curationSets: (map['curation_sets'] as List?)?.cast<String>().toSet(),
      metadata: (map['metadata'] as Map?)?.cast<String, String>(),
    );
  }

  @override
  Map<String, dynamic> toMap() {
    final map = super.toMap();
    return map;
  }
}

ArgumentError _defaultSortingFieldNotInSchema(String name) =>
    ArgumentError('Ensure defaultSortingField "$name" is present in fields');
