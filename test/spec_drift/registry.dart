/// What the drift test needs to know about the client that the spec cannot
/// tell it: which call reaches each operation, and which model parses each
/// response. This is the file to edit when you add an endpoint or a model.
/// Spec operations and schemas are values of [Op] and [SpecSchema], generated
/// from the spec. See CONTRIBUTING.md.
library;

import 'package:typesense/typesense.dart';

import 'spec_ids.g.dart';

export 'spec_ids.g.dart';

/// How a caller reaches each spec operation through the client.
///
/// [query] holds a sample value for every query param the spec lists, and
/// [body] a sample request body. Each call passes on as much of them as the
/// client's API allows. When the spec's body is a `oneOf`, the call runs once
/// with a sample of each option, and passes it to the client method that
/// sends that shape. Path params use their own name as the sample value,
/// or `1` for integers. An operation missing here is reported as not
/// implemented.
typedef Call = Future<Object?> Function(
    Client client, Map<String, dynamic> query, dynamic body);

final Map<Op, Call> calls = {
  // Collections
  Op.getCollections: (c, q, b) => c.collections.retrieve(
        excludeFields: [q['exclude_fields'] as String],
        limit: q['limit'] as int,
        offset: q['offset'] as int,
      ),
  Op.createCollection: (c, q, b) => c.collections.create(
        Schema.fromMap(b),
        srcName: q['src_name'] as String,
        copyDocuments: q['copy_documents'] as bool,
      ),
  Op.getCollection: (c, q, b) => c.collection('collectionName').retrieve(),
  Op.updateCollection: (c, q, b) =>
      c.collection('collectionName').update(UpdateSchema.fromMap(b)),
  Op.deleteCollection: (c, q, b) => c
      .collection('collectionName')
      .delete(compactStore: q['compact_store'] as bool),

  // Documents
  Op.indexDocument: (c, q, b) {
    final documents = c.collection('collectionName').documents;
    return switch (q['action']) {
      'create' => documents.create(b, options: q),
      'update' => documents.update(b, options: q),
      'upsert' => documents.upsert(b, options: q),
      'emplace' => documents.emplace(b, options: q),
      final action => throw ArgumentError('No call for action=$action'),
    };
  },
  Op.updateDocuments: (c, q, b) =>
      c.collection('collectionName').documents.updateByFilter(b, q),
  Op.deleteDocuments: (c, q, b) =>
      c.collection('collectionName').documents.delete(q),
  Op.searchCollection: (c, q, b) =>
      c.collection('collectionName').documents.search(q),
  Op.exportDocuments: (c, q, b) =>
      c.collection('collectionName').documents.exportJSONL(
            batchSize: q.remove('batch_size') as int,
            queryParams: q,
          ),
  Op.importDocuments: (c, q, b) =>
      c.collection('collectionName').documents.importJSONL('{}', options: q),
  Op.getDocument: (c, q, b) =>
      c.collection('collectionName').document('documentId').retrieve(
        includeFields: [q['include_fields'] as String],
        excludeFields: [q['exclude_fields'] as String],
      ),
  Op.updateDocument: (c, q, b) => c
      .collection('collectionName')
      .document('documentId')
      .update(b, options: q),
  Op.deleteDocument: (c, q, b) => c
      .collection('collectionName')
      .document('documentId')
      .delete(ignoreNotFound: q['ignore_not_found'] as bool),
  Op.multiSearch: (c, q, b) => c.multiSearch.perform(b, queryParams: q),

  // Synonym sets
  Op.retrieveSynonymSets: (c, q, b) => c.synonymSets.retrieve(),
  Op.retrieveSynonymSet: (c, q, b) => c.synonymSet('synonymSetName').retrieve(),
  Op.upsertSynonymSet: (c, q, b) =>
      c.synonymSet('synonymSetName').upsert(SynonymSetCreateSchema.fromJson(b)),
  Op.deleteSynonymSet: (c, q, b) => c.synonymSet('synonymSetName').delete(),
  Op.retrieveSynonymSetItems: (c, q, b) =>
      c.synonymSet('synonymSetName').items().retrieve(),
  Op.retrieveSynonymSetItem: (c, q, b) =>
      c.synonymSet('synonymSetName').item('itemId').retrieve(),
  Op.upsertSynonymSetItem: (c, q, b) => c
      .synonymSet('synonymSetName')
      .item('itemId')
      .upsert(SynonymItemSchema.fromJson({...b, 'id': 'itemId'})),
  Op.deleteSynonymSetItem: (c, q, b) =>
      c.synonymSet('synonymSetName').item('itemId').delete(),

  // Curation sets
  Op.retrieveCurationSets: (c, q, b) => c.curationSets.retrieve(),
  Op.retrieveCurationSet: (c, q, b) =>
      c.curationSet('curationSetName').retrieve(),
  Op.upsertCurationSet: (c, q, b) =>
      c.curationSet('curationSetName').upsert(_curationSetUpsert(b)),
  Op.deleteCurationSet: (c, q, b) => c.curationSet('curationSetName').delete(),
  Op.retrieveCurationSetItems: (c, q, b) =>
      c.curationSet('curationSetName').items().retrieve(),
  Op.retrieveCurationSetItem: (c, q, b) =>
      c.curationSet('curationSetName').item('itemId').retrieve(),
  Op.upsertCurationSetItem: (c, q, b) => c
      .curationSet('curationSetName')
      .item('itemId')
      .upsert(CurationObjectSchema.fromJson(b)),
  Op.deleteCurationSetItem: (c, q, b) =>
      c.curationSet('curationSetName').item('itemId').delete(),

  // Conversation models
  Op.retrieveAllConversationModels: (c, q, b) =>
      c.conversationsModels.retrieve(),
  Op.createConversationModel: (c, q, b) =>
      c.conversationsModels.create(ConversationModelCreateSchema.fromJson(b)),
  Op.retrieveConversationModel: (c, q, b) =>
      c.conversationModel('modelId').retrieve(),
  Op.updateConversationModel: (c, q, b) => c
      .conversationModel('modelId')
      .update(ConversationModelCreateSchema.fromJson(b)),
  Op.deleteConversationModel: (c, q, b) =>
      c.conversationModel('modelId').delete(),

  // Keys
  Op.getKeys: (c, q, b) => c.keys.retrieve(),
  Op.createKey: (c, q, b) => c.keys.create(b),
  Op.getKey: (c, q, b) => c.key(1).retrieve(),
  Op.deleteKey: (c, q, b) => c.key(1).delete(),

  // Aliases
  Op.getAliases: (c, q, b) => c.aliases.retrieve(),
  Op.upsertAlias: (c, q, b) =>
      c.aliases.upsert('aliasName', Map<String, String>.from(b)),
  Op.getAlias: (c, q, b) => c.alias('aliasName').retrieve(),
  Op.deleteAlias: (c, q, b) => c.alias('aliasName').delete(),

  // Cluster
  Op.debug: (c, q, b) => c.debug.retrieve(),
  Op.health: (c, q, b) => c.health.retrieve(),
  Op.retrieveMetrics: (c, q, b) => c.metrics.retrieve(),
  Op.retrieveAPIStats: (c, q, b) => c.stats.retrieve(),
  Op.takeSnapshot: (c, q, b) =>
      c.operations.createSnapshot(q['snapshot_path'] as String),
  Op.vote: (c, q, b) => c.operations.initLeaderElection(),
  Op.getSchemaChanges: (c, q, b) => c.operations.getSchemaChanges(),
  Op.clearCache: (c, q, b) => c.operations.clearCache(),
  Op.compactDb: (c, q, b) => c.operations.compactDb(),
  Op.toggleSlowRequestLog: (c, q, b) => c.operations.toggleSlowRequestLog(
      Duration(milliseconds: b['log-slow-requests-time-ms'] as int)),

  // Analytics
  Op.createAnalyticsEvent: (c, q, b) =>
      c.analytics.events().create(_analyticsEvent(b)),
  Op.getAnalyticsEvents: (c, q, b) => c.analytics.events().retrieve(
        userId: q['user_id'] as String,
        name: q['name'] as String,
        n: q['n'] as int,
      ),
  Op.flushAnalytics: (c, q, b) => c.analytics.events().flush(),
  Op.getAnalyticsStatus: (c, q, b) => c.analytics.events().status(),
  // The spec takes one rule or a list of them.
  Op.createAnalyticsRule: (c, q, b) => b is List
      ? c.analytics.rules().createMany([
          for (final rule in b) AnalyticsRuleCreateSchema.fromJson(rule),
        ])
      : c.analytics.rules().create(AnalyticsRuleCreateSchema.fromJson(b)),
  Op.retrieveAnalyticsRules: (c, q, b) =>
      c.analytics.rules().retrieve(ruleTag: q['rule_tag'] as String?),
  Op.upsertAnalyticsRule: (c, q, b) =>
      c.analytics.rules().upsert('ruleName', _analyticsRuleUpsert(b)),
  Op.retrieveAnalyticsRule: (c, q, b) =>
      c.analytics.rule('ruleName').retrieve(),
  Op.deleteAnalyticsRule: (c, q, b) => c.analytics.rule('ruleName').delete(),

  // Stopwords
  Op.retrieveStopwordsSets: (c, q, b) => c.stopwords.retrieve(),
  Op.upsertStopwordsSet: (c, q, b) =>
      c.stopwords.upsert('setId', _stopwordCreate(b)),
  Op.retrieveStopwordsSet: (c, q, b) => c.stopword('setId').retrieve(),
  Op.deleteStopwordsSet: (c, q, b) => c.stopword('setId').delete(),

  // Presets
  Op.retrieveAllPresets: (c, q, b) => c.presets.retrieve(),
  Op.retrievePreset: (c, q, b) => c.preset('presetId').retrieve(),
  Op.upsertPreset: (c, q, b) => c.presets.upsert('presetId', b),
  Op.deletePreset: (c, q, b) => c.preset('presetId').delete(),

  // Stemming
  Op.listStemmingDictionaries: (c, q, b) => c.stemming.dictionaries.retrieve(),
  Op.getStemmingDictionary: (c, q, b) =>
      c.stemming.dictionary('dictionaryId').retrieve(),
  Op.importStemmingDictionary: (c, q, b) =>
      c.stemming.dictionaries.upsertRaw(q['id'] as String, '{}'),

  // Natural language search models
  Op.retrieveAllNLSearchModels: (c, q, b) => c.nlSearchModels.retrieve(),
  Op.createNLSearchModel: (c, q, b) =>
      c.nlSearchModels.create(NLSearchModelCreateSchema.fromJson(b)),
  Op.retrieveNLSearchModel: (c, q, b) => c.nlSearchModel('modelId').retrieve(),
  Op.updateNLSearchModel: (c, q, b) =>
      c.nlSearchModel('modelId').update(NLSearchModelUpdateSchema.fromJson(b)),
  Op.deleteNLSearchModel: (c, q, b) => c.nlSearchModel('modelId').delete(),
};

/// Calls where the full query sample prevents sending the full request body.
final Map<Op, Call> bodyCalls = {
  // Cloning only sends the destination name. Check ordinary creation too.
  Op.createCollection: (c, q, b) => c.collections.create(Schema.fromMap(b)),
};

/// Response bodies for operations whose spec response is not JSON, or whose
/// sample the client cannot parse.
const Map<Op, String> responseBodies = {
  Op.exportDocuments: '{}',
  Op.importDocuments: '{"success": true}',
  Op.importStemmingDictionary: '{"word": "x", "root": "x"}',
};

// Request models that have no `fromJson`, built from a spec sample the way a
// caller would fill them in.
CurationSetUpsertSchema _curationSetUpsert(Map<String, dynamic> json) =>
    CurationSetUpsertSchema(
      description: json['description'] as String?,
      items: [
        for (final item in json['items'] as List)
          CurationObjectSchema.fromJson(item as Map<String, dynamic>),
      ],
    );

AnalyticsEventCreateSchema _analyticsEvent(Map<String, dynamic> json) =>
    AnalyticsEventCreateSchema(
      name: json['name'] as String,
      type: json['event_type'] as String?,
      data: json['data'] as Map<String, dynamic>,
    );

AnalyticsRuleUpsertSchema _analyticsRuleUpsert(Map<String, dynamic> json) =>
    AnalyticsRuleUpsertSchema(
      name: json['name'] as String?,
      type: json['type'] as String?,
      collection: json['collection'] as String?,
      eventType: json['event_type'] as String?,
      ruleTag: json['rule_tag'] as String?,
      params: json['params'] == null
          ? null
          : AnalyticsRuleParams.fromJson(
              json['params'] as Map<String, dynamic>),
    );

StopwordCreateSchema _stopwordCreate(Map<String, dynamic> json) =>
    StopwordCreateSchema(
      stopwords: (json['stopwords'] as List).cast<String>(),
      locale: json['locale'] as String?,
    );

/// A response model, and the spec response it is parsed from: a named
/// [schema], or the inline response of an operation. [at] narrows that to an
/// inline object inside it, such as `params`, `events[]`, or, for an option
/// of a `oneOf`, `oneOf[1]`: see `Spec.at`.
class Read<T> {
  final T Function(Map<String, dynamic>) parse;
  final SpecSchema? schema;
  final Op? response;
  final String? at;

  const Read(this.parse, {this.schema, this.response, this.at})
      : assert((schema == null) != (response == null),
            'Give either schema or response.');

  /// `DartClass/SpecSchema`, `DartClass/operationId`, or either with `.at`
  /// appended: how the allowlist and test names refer to this check.
  String get id =>
      '$T/${schema?.name ?? response!.name}${at == null ? '' : '.$at'}';
}

/// The response models whose reads are checked. Use `schema:` when the spec
/// response is a named schema, and `response:` for an inline one.
///
/// A model that copies a nested object (`Map<String, dynamic>.from(...)`)
/// before parsing it hides those reads from the check, so the model that
/// parses the copy needs its own entry here, with `at:` if the nested object
/// is inline.
final reads = [
  Read(Field.fromMap, schema: SpecSchema.Field),
  Read(Schema.fromMap, schema: SpecSchema.CollectionResponse),
  Read(UpdateSchema.fromMap, schema: SpecSchema.CollectionUpdateSchema),
  Read(SynonymSetSchema.fromJson, schema: SpecSchema.SynonymSetSchema),
  Read(SynonymSetRetrieveSchema.fromJson, schema: SpecSchema.SynonymSetSchema),
  Read(SynonymSetCreateSchema.fromJson, schema: SpecSchema.SynonymSetSchema),
  Read(SynonymItemSchema.fromJson, schema: SpecSchema.SynonymItemSchema),
  Read(SynonymSetDeleteSchema.fromJson,
      schema: SpecSchema.SynonymSetDeleteSchema),
  Read(SynonymItemDeleteSchema.fromJson,
      schema: SpecSchema.SynonymItemDeleteSchema),
  Read(CurationSetSchema.fromJson, schema: SpecSchema.CurationSetSchema),
  Read(CurationSetsListEntrySchema.fromJson,
      schema: SpecSchema.CurationSetSchema),
  Read(CurationObjectSchema.fromJson, schema: SpecSchema.CurationItemSchema),
  Read(CurationSetDeleteResponseSchema.fromJson,
      schema: SpecSchema.CurationSetDeleteSchema),
  Read(CurationItemDeleteResponseSchema.fromJson,
      schema: SpecSchema.CurationItemDeleteSchema),
  Read(ConversationModelSchema.fromJson,
      schema: SpecSchema.ConversationModelSchema),
  Read(ConversationModelCreateSchema.fromJson,
      schema: SpecSchema.ConversationModelSchema),
  Read(NLSearchModelSchema.fromJson, schema: SpecSchema.NLSearchModelSchema),
  Read(NLSearchModelDeleteSchema.fromJson,
      schema: SpecSchema.NLSearchModelDeleteSchema),
  Read(AnalyticsRuleSchema.fromJson, schema: SpecSchema.AnalyticsRule),
  Read(AnalyticsStatus.fromJson, schema: SpecSchema.AnalyticsStatus),
  Read(AnalyticsEventCreateResponse.fromJson,
      schema: SpecSchema.AnalyticsEventCreateResponse),
  Read(AnalyticsEventsRetrieveSchema.fromJson,
      schema: SpecSchema.AnalyticsEventsResponse),
  Read(StopwordSchema.fromJson, schema: SpecSchema.StopwordsSetRetrieveSchema),
  Read(StopwordSchema.fromJson, schema: SpecSchema.StopwordsSetSchema),
  Read(StopwordDeleteSchema.fromJson, response: Op.deleteStopwordsSet),
  Read(StopwordsRetrieveSchema.fromJson,
      schema: SpecSchema.StopwordsSetsRetrieveAllSchema),
  Read(StemmingDictionarySchema.fromJson,
      schema: SpecSchema.StemmingDictionary),
  Read(SchemaChangeStatus.fromJson, schema: SpecSchema.SchemaChangeStatus),
  Read(SuccessStatus.fromJson, schema: SpecSchema.SuccessStatus),
  Read(StemmingDictionariesRetrieveSchema.fromJson,
      response: Op.listStemmingDictionaries),
  // Nested objects their parent models copy before parsing.
  Read(CurationObjectSchema.fromJson,
      schema: SpecSchema.CurationItemCreateSchema),
  Read(CurationRuleSchema.fromJson, schema: SpecSchema.CurationRule),
  Read(CurationIncludeSchema.fromJson, schema: SpecSchema.CurationInclude),
  Read(CurationExcludeSchema.fromJson, schema: SpecSchema.CurationExclude),
  Read(CurationDiversitySchema.fromJson,
      schema: SpecSchema.CurationItemCreateSchema, at: 'diversity'),
  Read(CurationDiversitySimilarityMetricSchema.fromJson,
      schema: SpecSchema.CurationItemCreateSchema,
      at: 'diversity.similarity_metric[]'),
  Read(AnalyticsRuleParams.fromJson,
      schema: SpecSchema.AnalyticsRuleCreate, at: 'params'),
  Read(AnalyticsEventItemSchema.fromJson,
      schema: SpecSchema.AnalyticsEventsResponse, at: 'events[]'),
  Read(StemmingDictionaryCreateSchema.fromJson,
      schema: SpecSchema.StemmingDictionary, at: 'words[]'),
];

/// Operations whose JSON response the client returns as a plain `Map` or
/// `List`, so there is no model whose reads could be checked.
const Set<Op> untypedResponses = {
  // Documents and search
  Op.indexDocument, Op.updateDocuments, Op.deleteDocuments, Op.searchCollection,
  Op.getDocument, Op.updateDocument, Op.deleteDocument, Op.multiSearch,
  // Keys and aliases
  Op.getKeys, Op.createKey, Op.getKey, Op.deleteKey,
  Op.getAliases, Op.upsertAlias, Op.getAlias, Op.deleteAlias,
  // Cluster
  Op.debug, Op.health, Op.retrieveMetrics, Op.retrieveAPIStats,
  // takeSnapshot, vote and toggleSlowRequestLog still return a plain Map, but
  // their spec response is SuccessStatus, which clearCache() and compactDb()
  // parse, so the read check covers it. Switching them is a breaking change.
  // Presets
  Op.retrieveAllPresets, Op.retrievePreset, Op.upsertPreset, Op.deletePreset,
};

/// Sample values the generic ones would make invalid for the client, by
/// schema name and then property name.
const Map<String, Map<String, Object>> sampleOverrides = {
  // `Field.type` and `Field.vec_dist` are free-form strings in the spec, but
  // the client only knows the documented values.
  'Field': {'type': 'string', 'vec_dist': 'ip'},
};
