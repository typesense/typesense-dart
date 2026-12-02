/// Checks the client against the Typesense OpenAPI spec in
/// `test/fixtures/openapi.yml`, without a running server.
///
/// Four kinds of drift are checked:
///
/// - **operations**: every spec operation has a client call that sends the
///   right method to the right path.
/// - **query params**: each call can send every query param the spec lists for
///   it, with the value the caller gave.
/// - **model writes**: a request model's `toJson`/`toMap` sends every key of its
///   spec schema, and nothing the spec does not know.
/// - **model reads**: a response model's `fromJson`/`fromMap` reads every key
///   of its spec schema.
///
/// Known gaps live in `test/fixtures/spec_drift_allowlist.yaml`. A gap that is
/// not listed fails the test, and so does a listed gap that has been fixed: the
/// entry must be removed in the same change. See CONTRIBUTING.md.
@TestOn('vm')
library;

import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:typesense/typesense.dart';
import 'package:yaml/yaml.dart';

const _specPath = 'test/fixtures/openapi.yml';
const _allowlistPath = 'test/fixtures/spec_drift_allowlist.yaml';

void main() {
  final spec = _Spec.load(_specPath);
  final allowlist = _Allowlist.load(_allowlistPath);

  group('operations', () {
    for (final op in spec.operations) {
      final call = _calls[op.id];
      test(op.id, () async {
        if (call == null) {
          allowlist.expectGaps(op.id, {
            'operations': {'not implemented'}
          });
          return;
        }
        allowlist.expectGaps(op.id, {'operations': const {}});

        final request = await _send(spec, op, call);
        expect(request, isNotNull,
            reason: '${op.id}: the client call sent no request.');
        expect(request!.method, op.method.toUpperCase(),
            reason: '${op.id}: wrong HTTP method.');
        expect(request.url.path, op.samplePath(spec),
            reason: '${op.id}: wrong path.');
      });
    }
  });

  group('query params', () {
    for (final op in spec.operations) {
      final call = _calls[op.id];
      // Run for calls without query params too, so the client sending any
      // params at all is caught.
      if (call == null) continue;

      test(op.id, () async {
        final expected = op.sampleQuery(spec);
        final request = await _send(spec, op, call);
        final sent = request!.url.queryParameters;

        allowlist.expectGaps(op.id, {
          'query_params': {
            for (final MapEntry(:key, :value) in expected.entries)
              if (sent[key] != _queryValue(value)) key,
          },
          'query_extras': {
            for (final key in sent.keys)
              if (!expected.containsKey(key)) key,
          },
        });
      });
    }
  });

  group('model writes', () {
    for (final MapEntry(key: id, value: write) in _writes.entries) {
      test(id, () {
        final schema = spec.schema(_specName(id));
        // Models often leave out a flag that holds its default, so a key
        // counts as sent when either value of every flag sends it.
        final diffs = [
          for (final flag in [true, false])
            spec.diffKeys(
              schema,
              write(spec.sample(schema, flag: flag) as Map<String, dynamic>),
            ),
        ];

        allowlist.expectGaps(id, {
          'model_writes': diffs.first.missing.intersection(diffs.last.missing),
          'model_extras': diffs.first.extra.union(diffs.last.extra),
        });
      });
    }
  });

  group('model reads', () {
    for (final MapEntry(key: id, value: read) in _reads.entries) {
      test(id, () {
        final schema = spec.schema(_specName(id));
        final reads = <String>{};
        read(_ReadRecorder(
          spec.sample(schema) as Map<String, dynamic>,
          reads,
        ));
        allowlist.expectGaps(id, {
          'model_reads': _outermost(spec.keyPaths(schema).difference(reads)),
        });
      });
    }
  });

  test('allowlist names only known operations and models', () {
    final known = {
      'operations': spec.operations.map((op) => op.id).toSet(),
      'query_params': _calls.keys.toSet(),
      'query_extras': _calls.keys.toSet(),
      'model_writes': _writes.keys.toSet(),
      'model_extras': _writes.keys.toSet(),
      'model_reads': _reads.keys.toSet(),
    };
    for (final MapEntry(key: section, value: entries)
        in allowlist.sections.entries) {
      expect(known.keys, contains(section),
          reason: 'Unknown allowlist section "$section".');
      expect(known[section]!.containsAll(entries.keys), isTrue,
          reason: 'Unknown ids in "$section": '
              '${entries.keys.toSet().difference(known[section]!)}');
    }
  });
}

/// How a caller reaches each spec operation through the client.
///
/// [query] holds a sample value for every query param the spec lists, and
/// [body] a sample request body. Each call passes on as much of them as the
/// client's API allows. Path params use their own name as the sample value,
/// or `1` for integers. An operation missing here is reported as not
/// implemented.
typedef _Call = Future<Object?> Function(
    Client client, Map<String, dynamic> query, dynamic body);

final Map<String, _Call> _calls = {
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
const Map<String, String> _responseBodies = {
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
final Map<String, Map<String, dynamic> Function(Map<String, dynamic>)> _writes =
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
final Map<String, void Function(Map<String, dynamic>)> _reads = {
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

/// Drops the paths whose parent is in [paths] too: when `embed` is missing,
/// `embed.from` adds nothing.
Set<String> _outermost(Set<String> paths) => {
      for (final path in paths)
        if (!paths.any((other) =>
            path.startsWith('$other.') || path.startsWith('$other[].')))
          path,
    };

String _specName(String checkId) => checkId.split('/').last;

/// Spec schemas that have their own check, so other checks do not descend
/// into them and report the same gap twice.
final Set<String> _checkedSchemas = {
  ..._writes.keys.map(_specName),
  ..._reads.keys.map(_specName),
};

/// Runs [call] for [op] against a fake server and returns the request it sent.
Future<http.Request?> _send(_Spec spec, _Operation op, _Call call) async {
  http.Request? sent;
  final client = Client(Configuration(
    'xyz',
    nodes: {
      Node(
        Protocol.http,
        'localhost',
        port: 8108,
        client: MockClient((request) async {
          sent ??= request;
          return http.Response(
            _responseBodies[op.id] ?? json.encode(op.sampleResponse(spec)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    },
    numRetries: 0,
  ));

  try {
    await call(client, op.sampleQuery(spec), op.sampleBody(spec));
  } on Object {
    // Only the request matters here. A response the client cannot parse is
    // not drift in what it sends.
  }
  return sent;
}

String _queryValue(Object? value) => value is List ? value.join(',') : '$value';

class _Operation {
  final String id, method, path;
  final Map<String, dynamic> definition;

  _Operation(this.id, this.method, this.path, this.definition);

  List<Map<String, dynamic>> get _params =>
      ((definition['parameters'] as List?) ?? const [])
          .cast<Map<String, dynamic>>();

  /// Query params as they go over the wire: a param whose schema is an object
  /// is spread into its properties.
  Map<String, Map<String, dynamic>> queryParams(_Spec spec) => {
        for (final param in _params.where((p) => p['in'] == 'query'))
          ...switch (spec.resolve(param['schema'])) {
            {'properties': final Map<String, dynamic> properties} =>
              properties.cast<String, Map<String, dynamic>>(),
            final schema => {param['name'] as String: schema},
          },
      };

  Map<String, dynamic> sampleQuery(_Spec spec) => {
        for (final MapEntry(:key, :value) in queryParams(spec).entries)
          key: spec.sample(value),
      };

  dynamic sampleBody(_Spec spec) {
    final content = definition['requestBody']?['content'];
    final schema = content?['application/json']?['schema'];
    return schema == null ? null : spec.sample(schema);
  }

  dynamic sampleResponse(_Spec spec) {
    final responses = definition['responses'] as Map<String, dynamic>;
    final ok = responses.entries.firstWhere((e) => e.key.startsWith('2'));
    final schema = ok.value['content']?['application/json']?['schema'];
    return schema == null ? {} : spec.sample(schema);
  }

  String samplePath(_Spec spec) =>
      path.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
        final param = _params.firstWhere((p) => p['name'] == match[1]);
        return spec.resolve(param['schema'])['type'] == 'integer'
            ? '1'
            : match[1]!;
      });
}

class _Spec {
  final Map<String, dynamic> document;

  _Spec(this.document);

  factory _Spec.load(String path) =>
      _Spec(_plain(loadYaml(File(path).readAsStringSync())));

  Map<String, dynamic> get _schemas =>
      document['components']['schemas'] as Map<String, dynamic>;

  Map<String, dynamic> schema(String name) =>
      _schemas[name] as Map<String, dynamic>? ??
      (throw ArgumentError('No schema "$name" in $_specPath'));

  List<_Operation> get operations => [
        for (final MapEntry(key: path, value: methods)
            in (document['paths'] as Map<String, dynamic>).entries)
          for (final MapEntry(key: method, value: definition)
              in (methods as Map<String, dynamic>).entries)
            _Operation(definition['operationId'] as String, method, path,
                definition as Map<String, dynamic>),
      ];

  String? _refName(Map<String, dynamic> schema) =>
      (schema[r'$ref'] as String?)?.split('/').last;

  /// Follows `$ref`s and merges `allOf` parts into one schema.
  Map<String, dynamic> resolve(dynamic schema) {
    var current = schema as Map<String, dynamic>;
    for (var name = _refName(current); name != null; name = _refName(current)) {
      current = this.schema(name);
    }
    final parts = current['allOf'] as List?;
    if (parts == null) return current;

    final merged = <String, dynamic>{
      ...current,
      'type': 'object',
      'properties': <String, dynamic>{...?current['properties']},
    }..remove('allOf');
    for (final part in parts) {
      final resolved = resolve(part);
      (merged['properties'] as Map<String, dynamic>)
          .addAll((resolved['properties'] as Map<String, dynamic>?) ?? {});
    }
    return merged;
  }

  /// A value for [schema] with every property filled in. Enums take their last
  /// value, so a client that forces the first one is caught, and booleans take
  /// [flag].
  dynamic sample(dynamic schema, {bool flag = true, int depth = 0}) {
    final resolved = resolve(schema);
    if (resolved['enum'] case final List values) return values.last;
    if (resolved['oneOf'] ?? resolved['anyOf'] case final List options) {
      return sample(options.first, flag: flag, depth: depth);
    }
    final properties = resolved['properties'] as Map<String, dynamic>?;
    switch (resolved['type']) {
      case 'integer':
        return 1;
      case 'number':
        return 0.5;
      case 'boolean':
        return flag;
      case 'array':
        return depth > 6
            ? []
            : [sample(resolved['items'], flag: flag, depth: depth + 1)];
      case 'object' || null when properties != null:
        return {
          if (depth <= 6)
            for (final MapEntry(:key, :value) in properties.entries)
              key: _sampleOverrides[key] ??
                  sample(value, flag: flag, depth: depth + 1),
        };
      case 'object':
        return <String, dynamic>{};
      default:
        return 'x';
    }
  }

  /// Every key of [schema], with nested keys as `parent.child` and keys of
  /// array items as `parent[].child`. Schemas with their own check are not
  /// descended into.
  Set<String> keyPaths(Map<String, dynamic> schema, [String prefix = '']) {
    final paths = <String>{};
    final properties = resolve(schema)['properties'] as Map<String, dynamic>?;
    for (final MapEntry(:key, value: property) in (properties ?? {}).entries) {
      final path = '$prefix$key';
      paths.add(path);
      final (child, suffix) = _child(property as Map<String, dynamic>);
      if (child != null) paths.addAll(keyPaths(child, '$path$suffix.'));
    }
    return paths;
  }

  /// Compares the keys of [json] with those of [schema], descending the same
  /// way as [keyPaths].
  ({Set<String> missing, Set<String> extra}) diffKeys(
      Map<String, dynamic> schema, Map<String, dynamic> json,
      [String prefix = '']) {
    final missing = <String>{}, extra = <String>{};
    final properties = resolve(schema)['properties'] as Map<String, dynamic>?;
    if (properties == null) return (missing: missing, extra: extra);

    for (final MapEntry(:key, value: property) in properties.entries) {
      final path = '$prefix$key';
      if (!json.containsKey(key)) {
        missing.add(path);
        continue;
      }
      final (child, suffix) = _child(property as Map<String, dynamic>);
      final value = json[key];
      final nested = suffix.isEmpty
          ? value
          : (value is List && value.isNotEmpty ? value.first : null);
      if (child != null && nested is Map<String, dynamic>) {
        final diff = diffKeys(child, nested, '$path$suffix.');
        missing.addAll(diff.missing);
        extra.addAll(diff.extra);
      }
    }
    extra.addAll(json.keys
        .where((key) => !properties.containsKey(key))
        .map((key) => '$prefix$key'));
    return (missing: missing, extra: extra);
  }

  /// The object schema to descend into for [property], and the path suffix:
  /// `''` for an object, `'[]'` for an array of objects.
  (Map<String, dynamic>?, String) _child(Map<String, dynamic> property) {
    var suffix = '';
    var target = property;
    if (resolve(property)['type'] == 'array') {
      target = resolve(property)['items'] as Map<String, dynamic>;
      suffix = '[]';
    }
    if (_checkedSchemas.contains(_refName(target))) return (null, suffix);
    final resolved = resolve(target);
    return resolved['properties'] == null ? (null, suffix) : (resolved, suffix);
  }
}

/// Sample values the generic ones would make invalid for the client.
const Map<String, Object> _sampleOverrides = {
  // `Field.type` is a free-form string in the spec, but the client only knows
  // the documented types.
  'type': 'string',
};

/// A map that records the keys read from it, and from maps nested in it.
class _ReadRecorder extends MapBase<String, dynamic> {
  final Map<String, dynamic> _map;
  final Set<String> _reads;
  final String _prefix;

  _ReadRecorder(this._map, this._reads, [this._prefix = '']);

  @override
  dynamic operator [](Object? key) {
    if (!_map.containsKey(key)) return null;
    final path = '$_prefix$key';
    _reads.add(path);
    return switch (_map[key]) {
      Map<String, dynamic> map => _ReadRecorder(map, _reads, '$path.'),
      List list => [
          for (final item in list)
            item is Map<String, dynamic>
                ? _ReadRecorder(item, _reads, '$path[].')
                : item,
        ],
      final value => value,
    };
  }

  @override
  bool containsKey(Object? key) {
    _reads.add('$_prefix$key');
    return _map.containsKey(key);
  }

  @override
  void operator []=(String key, dynamic value) => _map[key] = value;

  @override
  void clear() => _map.clear();

  @override
  Iterable<String> get keys => _map.keys;

  @override
  dynamic remove(Object? key) => _map.remove(key);
}

class _Allowlist {
  final Map<String, Map<String, Set<String>>> sections;

  _Allowlist(this.sections);

  factory _Allowlist.load(String path) {
    final document = _plain(loadYaml(File(path).readAsStringSync())) as Map?;
    return _Allowlist({
      for (final MapEntry(key: section, value: entries)
          in (document ?? {}).entries)
        section as String: {
          for (final MapEntry(key: id, value: gaps)
              in ((entries as Map?) ?? {}).entries)
            id as String: switch (gaps) {
              List list => list.map((gap) => '$gap').toSet(),
              _ => {'not implemented'},
            },
        },
    });
  }

  /// Fails unless, in each section, the gaps found for [id] are exactly the
  /// allowlisted ones.
  void expectGaps(String id, Map<String, Set<String>> found) {
    final problems = <String>[];
    for (final MapEntry(key: section, value: gaps) in found.entries) {
      final allowed = sections[section]?[id] ?? const <String>{};
      final added = gaps.difference(allowed).toList()..sort();
      final fixed = allowed.difference(gaps).toList()..sort();
      if (added.isNotEmpty) {
        problems.add('$section > $id has new gaps. Fix them, or add them '
            'to $_allowlistPath: $added');
      }
      if (fixed.isNotEmpty) {
        problems.add('$section > $id no longer has these gaps. Remove them '
            'from $_allowlistPath: $fixed');
      }
    }
    if (problems.isNotEmpty) fail(problems.join('\n'));
  }
}

/// Converts parsed YAML into plain Dart maps and lists.
dynamic _plain(dynamic yaml) => switch (yaml) {
      YamlMap map => <String, dynamic>{
          for (final MapEntry(:key, :value) in map.entries)
            '$key': _plain(value),
        },
      YamlList list => [for (final item in list) _plain(item)],
      final value => value,
    };
