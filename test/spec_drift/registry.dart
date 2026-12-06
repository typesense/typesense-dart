/// What the drift test needs to know about the client that the spec cannot
/// tell it: which call reaches each operation, and which models read and
/// write which schemas. This is the file to edit when you add an endpoint or a
/// model. See CONTRIBUTING.md.
library;

import 'package:typesense/typesense.dart';

/// How a caller reaches each spec operation through the client.
///
/// [query] holds a sample value for every query param the spec lists, and
/// [body] a sample request body. Each call passes on as much of them as the
/// client's API allows. Path params use their own name as the sample value,
/// or `1` for integers. An operation missing here is reported as not
/// implemented.
typedef Call = Future<Object?> Function(
    Client client, Map<String, dynamic> query, dynamic body);

final Map<String, Call> calls = {
  // Collections
  'getCollections': (c, q, b) => c.collections.retrieve(),
  'createCollection': (c, q, b) => c.collections.create(Schema.fromMap(b)),
  'getCollection': (c, q, b) => c.collection('collectionName').retrieve(),
  'updateCollection': (c, q, b) =>
      c.collection('collectionName').update(UpdateSchema.fromMap(b)),
  'deleteCollection': (c, q, b) => c.collection('collectionName').delete(),

  // Documents
  'indexDocument': (c, q, b) =>
      c.collection('collectionName').documents.create(b, options: q),
  'updateDocuments': (c, q, b) =>
      c.collection('collectionName').documents.updateByFilter(b, q),
  'deleteDocuments': (c, q, b) => c
      .collection('collectionName')
      .documents
      .delete(q.map((key, value) => MapEntry(key, '$value'))),
  'searchCollection': (c, q, b) =>
      c.collection('collectionName').documents.search(q),
  'exportDocuments': (c, q, b) =>
      c.collection('collectionName').documents.exportJSONL(queryParams: q),
  'importDocuments': (c, q, b) =>
      c.collection('collectionName').documents.importJSONL('{}', options: q),
  'getDocument': (c, q, b) =>
      c.collection('collectionName').document('documentId').retrieve(),
  'updateDocument': (c, q, b) => c
      .collection('collectionName')
      .document('documentId')
      .update(b, options: q),
  'deleteDocument': (c, q, b) =>
      c.collection('collectionName').document('documentId').delete(),
  'multiSearch': (c, q, b) => c.multiSearch
      .perform(b, queryParams: q.map((key, value) => MapEntry(key, '$value'))),

  // Synonym sets
  'retrieveSynonymSets': (c, q, b) => c.synonymSets.retrieve(),
  'retrieveSynonymSet': (c, q, b) => c.synonymSet('synonymSetName').retrieve(),
  'upsertSynonymSet': (c, q, b) =>
      c.synonymSet('synonymSetName').upsert(SynonymSetCreateSchema.fromJson(b)),
  'deleteSynonymSet': (c, q, b) => c.synonymSet('synonymSetName').delete(),
  'retrieveSynonymSetItems': (c, q, b) =>
      c.synonymSet('synonymSetName').items().retrieve(),
  'retrieveSynonymSetItem': (c, q, b) =>
      c.synonymSet('synonymSetName').item('itemId').retrieve(),
  'upsertSynonymSetItem': (c, q, b) => c
      .synonymSet('synonymSetName')
      .item('itemId')
      .upsert(SynonymItemSchema.fromJson({...b, 'id': 'itemId'})),
  'deleteSynonymSetItem': (c, q, b) =>
      c.synonymSet('synonymSetName').item('itemId').delete(),

  // Curation sets
  'retrieveCurationSets': (c, q, b) => c.curationSets.retrieve(),
  'retrieveCurationSet': (c, q, b) =>
      c.curationSet('curationSetName').retrieve(),
  'upsertCurationSet': (c, q, b) =>
      c.curationSet('curationSetName').upsert(_curationSetUpsert(b)),
  'deleteCurationSet': (c, q, b) => c.curationSet('curationSetName').delete(),
  'retrieveCurationSetItems': (c, q, b) =>
      c.curationSet('curationSetName').items().retrieve(),
  'retrieveCurationSetItem': (c, q, b) =>
      c.curationSet('curationSetName').item('itemId').retrieve(),
  'upsertCurationSetItem': (c, q, b) => c
      .curationSet('curationSetName')
      .item('itemId')
      .upsert(CurationObjectSchema.fromJson(b)),
  'deleteCurationSetItem': (c, q, b) =>
      c.curationSet('curationSetName').item('itemId').delete(),

  // Conversation models
  'retrieveAllConversationModels': (c, q, b) =>
      c.conversationsModels.retrieve(),
  'createConversationModel': (c, q, b) =>
      c.conversationsModels.create(ConversationModelCreateSchema.fromJson(b)),
  'retrieveConversationModel': (c, q, b) =>
      c.conversationModel('modelId').retrieve(),
  'updateConversationModel': (c, q, b) => c
      .conversationModel('modelId')
      .update(ConversationModelCreateSchema.fromJson(b)),
  'deleteConversationModel': (c, q, b) =>
      c.conversationModel('modelId').delete(),

  // Keys
  'getKeys': (c, q, b) => c.keys.retrieve(),
  'createKey': (c, q, b) => c.keys.create(b),
  'getKey': (c, q, b) => c.key(1).retrieve(),
  'deleteKey': (c, q, b) => c.key(1).delete(),

  // Aliases
  'getAliases': (c, q, b) => c.aliases.retrieve(),
  'upsertAlias': (c, q, b) =>
      c.aliases.upsert('aliasName', Map<String, String>.from(b)),
  'getAlias': (c, q, b) => c.alias('aliasName').retrieve(),
  'deleteAlias': (c, q, b) => c.alias('aliasName').delete(),

  // Cluster
  'debug': (c, q, b) => c.debug.retrieve(),
  'health': (c, q, b) => c.health.retrieve(),
  'retrieveMetrics': (c, q, b) => c.metrics.retrieve(),
  'retrieveAPIStats': (c, q, b) => c.stats.retrieve(),
  'takeSnapshot': (c, q, b) =>
      c.operations.createSnapshot(q['snapshot_path'] as String),
  'vote': (c, q, b) => c.operations.initLeaderElection(),
  'toggleSlowRequestLog': (c, q, b) => c.operations.toggleSlowRequestLog(
      Duration(milliseconds: b['log-slow-requests-time-ms'] as int)),

  // Analytics
  'createAnalyticsEvent': (c, q, b) =>
      c.analytics.events().create(_analyticsEvent(b)),
  'getAnalyticsEvents': (c, q, b) => c.analytics.events().retrieve(
        userId: q['user_id'] as String,
        name: q['name'] as String,
        n: q['n'] as int,
      ),
  'flushAnalytics': (c, q, b) => c.analytics.events().flush(),
  'getAnalyticsStatus': (c, q, b) => c.analytics.events().status(),
  'createAnalyticsRule': (c, q, b) =>
      c.analytics.rules().create(AnalyticsRuleCreateSchema.fromJson(b)),
  'retrieveAnalyticsRules': (c, q, b) =>
      c.analytics.rules().retrieve(ruleTag: q['rule_tag'] as String?),
  'upsertAnalyticsRule': (c, q, b) =>
      c.analytics.rules().upsert('ruleName', _analyticsRuleUpsert(b)),
  'retrieveAnalyticsRule': (c, q, b) => c.analytics.rule('ruleName').retrieve(),
  'deleteAnalyticsRule': (c, q, b) => c.analytics.rule('ruleName').delete(),

  // Stopwords
  'retrieveStopwordsSets': (c, q, b) => c.stopwords.retrieve(),
  'upsertStopwordsSet': (c, q, b) =>
      c.stopwords.upsert('setId', _stopwordCreate(b)),
  'retrieveStopwordsSet': (c, q, b) => c.stopword('setId').retrieve(),
  'deleteStopwordsSet': (c, q, b) => c.stopword('setId').delete(),

  // Presets
  'retrieveAllPresets': (c, q, b) => c.presets.retrieve(),
  'retrievePreset': (c, q, b) => c.preset('presetId').retrieve(),
  'upsertPreset': (c, q, b) => c.presets.upsert('presetId', b),
  'deletePreset': (c, q, b) => c.preset('presetId').delete(),

  // Stemming
  'listStemmingDictionaries': (c, q, b) => c.stemming.dictionaries.retrieve(),
  'getStemmingDictionary': (c, q, b) =>
      c.stemming.dictionary('dictionaryId').retrieve(),
  'importStemmingDictionary': (c, q, b) =>
      c.stemming.dictionaries.upsertRaw(q['id'] as String, '{}'),

  // Natural language search models
  'retrieveAllNLSearchModels': (c, q, b) => c.nlSearchModels.retrieve(),
  'createNLSearchModel': (c, q, b) =>
      c.nlSearchModels.create(NLSearchModelCreateSchema.fromJson(b)),
  'retrieveNLSearchModel': (c, q, b) => c.nlSearchModel('modelId').retrieve(),
  'updateNLSearchModel': (c, q, b) =>
      c.nlSearchModel('modelId').update(NLSearchModelUpdateSchema.fromJson(b)),
  'deleteNLSearchModel': (c, q, b) => c.nlSearchModel('modelId').delete(),
};

/// Response bodies for operations whose spec response is not JSON, or whose
/// sample the client cannot parse.
const Map<String, String> responseBodies = {
  'exportDocuments': '{}',
  'importDocuments': '{"success": true}',
  'importStemmingDictionary': '{"word": "x", "root": "x"}',
};

// Request models that have no `fromJson`, built from a spec sample the way a
// caller would fill them in.
CurationSetUpsertSchema _curationSetUpsert(Map<String, dynamic> json) =>
    CurationSetUpsertSchema(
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

/// Request models, keyed by `DartClass/SpecSchema`: each builds the model from
/// a full spec sample and returns what the client would send.
final Map<String, Map<String, dynamic> Function(Map<String, dynamic>)> writes =
    {
  'Field/Field': (json) => Field.fromMap(json).toMap(),
  'Schema/CollectionSchema': (json) => Schema.fromMap(json).toMap(),
  'UpdateSchema/CollectionUpdateSchema': (json) =>
      UpdateSchema.fromMap(json).toMap(),
  'SynonymSetCreateSchema/SynonymSetCreateSchema': (json) =>
      SynonymSetCreateSchema.fromJson(json).toJson(),
  'SynonymItemSchema/SynonymItemUpsertSchema': (json) =>
      SynonymItemSchema.fromJson({...json, 'id': 'x'}).toJson(),
  'CurationSetUpsertSchema/CurationSetCreateSchema': (json) =>
      _curationSetUpsert(json).toJson(),
  'CurationObjectSchema/CurationItemCreateSchema': (json) =>
      CurationObjectSchema.fromJson(json).toJson(),
  'ConversationModelCreateSchema/ConversationModelCreateSchema': (json) =>
      ConversationModelCreateSchema.fromJson(json).toJson(),
  'NLSearchModelCreateSchema/NLSearchModelCreateSchema': (json) =>
      NLSearchModelCreateSchema.fromJson(json).toJson(),
  'NLSearchModelUpdateSchema/NLSearchModelUpdateSchema': (json) =>
      NLSearchModelUpdateSchema.fromJson(json).toJson(),
  'AnalyticsRuleCreateSchema/AnalyticsRuleCreate': (json) =>
      AnalyticsRuleCreateSchema.fromJson(json).toJson(),
  'AnalyticsRuleUpsertSchema/AnalyticsRuleUpdate': (json) =>
      _analyticsRuleUpsert(json).toJson(),
  'AnalyticsEventCreateSchema/AnalyticsEvent': (json) =>
      _analyticsEvent(json).toJson(),
  'StopwordCreateSchema/StopwordsSetUpsertSchema': (json) =>
      _stopwordCreate(json).toJson(),
};

/// Response models, keyed by `DartClass/SpecSchema`: each parses the spec
/// response that the client parses it from.
final Map<String, void Function(Map<String, dynamic>)> reads = {
  'Field/Field': Field.fromMap,
  'Schema/CollectionResponse': Schema.fromMap,
  'UpdateSchema/CollectionUpdateSchema': UpdateSchema.fromMap,
  'SynonymSetSchema/SynonymSetSchema': SynonymSetSchema.fromJson,
  'SynonymSetRetrieveSchema/SynonymSetSchema':
      SynonymSetRetrieveSchema.fromJson,
  'SynonymSetCreateSchema/SynonymSetSchema': SynonymSetCreateSchema.fromJson,
  'SynonymItemSchema/SynonymItemSchema': SynonymItemSchema.fromJson,
  'SynonymSetDeleteSchema/SynonymSetDeleteSchema':
      SynonymSetDeleteSchema.fromJson,
  'SynonymItemDeleteSchema/SynonymItemDeleteSchema':
      SynonymItemDeleteSchema.fromJson,
  'CurationSetSchema/CurationSetSchema': CurationSetSchema.fromJson,
  'CurationSetsListEntrySchema/CurationSetSchema':
      CurationSetsListEntrySchema.fromJson,
  'CurationObjectSchema/CurationItemSchema': CurationObjectSchema.fromJson,
  'CurationSetDeleteResponseSchema/CurationSetDeleteSchema':
      CurationSetDeleteResponseSchema.fromJson,
  'CurationItemDeleteResponseSchema/CurationItemDeleteSchema':
      CurationItemDeleteResponseSchema.fromJson,
  'ConversationModelSchema/ConversationModelSchema':
      ConversationModelSchema.fromJson,
  'ConversationModelCreateSchema/ConversationModelSchema':
      ConversationModelCreateSchema.fromJson,
  'NLSearchModelSchema/NLSearchModelSchema': NLSearchModelSchema.fromJson,
  'NLSearchModelDeleteSchema/NLSearchModelDeleteSchema':
      NLSearchModelDeleteSchema.fromJson,
  'AnalyticsRuleSchema/AnalyticsRule': AnalyticsRuleSchema.fromJson,
  'AnalyticsStatus/AnalyticsStatus': AnalyticsStatus.fromJson,
  'AnalyticsEventCreateResponse/AnalyticsEventCreateResponse':
      AnalyticsEventCreateResponse.fromJson,
  'AnalyticsEventsRetrieveSchema/AnalyticsEventsResponse':
      AnalyticsEventsRetrieveSchema.fromJson,
  'StopwordSchema/StopwordsSetRetrieveSchema': StopwordSchema.fromJson,
  'StopwordsRetrieveSchema/StopwordsSetsRetrieveAllSchema':
      StopwordsRetrieveSchema.fromJson,
  'StemmingDictionarySchema/StemmingDictionary':
      StemmingDictionarySchema.fromJson,
};

/// Sample values the generic ones would make invalid for the client, by
/// schema name and then property name.
const Map<String, Map<String, Object>> sampleOverrides = {
  // `Field.type` is a free-form string in the spec, but the client only knows
  // the documented types.
  'Field': {'type': 'string'},
};
