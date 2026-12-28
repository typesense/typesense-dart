import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:typesense/typesense.dart';

void main() {
  final env = Platform.environment;
  final apiKey = env['TYPESENSE_API_KEY'] ?? 'xyz';
  final host = env['TYPESENSE_HOST'] ?? '127.0.0.1';
  final port = int.tryParse(env['TYPESENSE_PORT'] ?? '8108') ?? 8108;
  final protocolValue = env['TYPESENSE_PROTOCOL'] ?? 'http';
  final protocol = protocolValue == 'https' ? Protocol.https : Protocol.http;

  final companies = [
    {'id': '1', 'company_name': 'Stark Industries', 'num_employees': 5215},
    {'id': '2', 'company_name': 'Acme Corp', 'num_employees': 1002},
    {'id': '3', 'company_name': 'Dunder Mifflin', 'num_employees': 15},
  ];

  late Client client;
  late String collectionName;

  setUpAll(() {
    client = Client(Configuration(
      apiKey,
      nodes: {Node(protocol, host, port: port)},
    ));
  });

  setUp(() async {
    collectionName =
        'documents_dart_test_${DateTime.now().microsecondsSinceEpoch}';
    await client.collections.create(Schema(
      collectionName,
      {
        Field('company_name', type: Type.string),
        Field('num_employees', type: Type.int32),
      },
    ));
    await client
        .collection(collectionName)
        .documents
        .importJSONL(companies.map(json.encode).join('\n'));
  });

  tearDown(() async {
    await client.collection(collectionName).delete();
  });

  test('importJSONL() accepts numeric options', () async {
    final results = await client
        .collection(collectionName)
        .documents
        .importJSONL(json.encode(companies.first), options: {
      'action': 'upsert',
      'batch_size': 100,
    });

    expect(json.decode(results), equals({'success': true}));
  });

  test('search() accepts numeric parameters', () async {
    final results = await client.collection(collectionName).documents.search({
      'q': '*',
      'query_by': 'company_name',
      'per_page': 2,
    });

    expect(results['found'], equals(3));
    expect(results['hits'], hasLength(2));
  });

  test('search() uses server defaults for empty lists', () async {
    final results = await client.collection(collectionName).documents.search({
      'q': 'Star',
      'query_by': 'company_name',
      'prefix': <bool>[],
      'infix': <String>[],
      'num_typos': <int>[],
    });

    expect(results['found'], 1);
    expect(results['hits'][0]['document']['id'], '1');
  });

  test('search and updateByFilter require every filter_by clause', () async {
    final documents = client.collection(collectionName).documents;
    final filters = ['num_employees:>1000', 'num_employees:<2000'];

    final results = await documents.search({'q': '*', 'filter_by': filters});
    expect(results['found'], 1);
    expect(results['hits'][0]['document']['id'], '2');

    final updated = await documents
        .updateByFilter({'company_name': 'Updated'}, {'filter_by': filters});
    expect(updated['num_updated'], 1);
  });

  test('updateByFilter() updates the matching documents', () async {
    final documents = client.collection(collectionName).documents;

    expect(
        await documents.updateByFilter(
            {'company_name': 'Large'}, {'filter_by': 'num_employees:>1000'}),
        equals({'num_updated': 2}));
    expect(
        (await documents.search({
          'q': 'Large',
          'query_by': 'company_name',
        }))['found'],
        equals(2));
  });

  test('update() with filter_by updates only the document with the id',
      () async {
    final documents = client.collection(collectionName).documents;

    await documents.update({'id': '3', 'company_name': 'Large'},
        options: {'filter_by': 'num_employees:>1000'});
    expect(
        (await documents.search({
          'q': 'Large',
          'query_by': 'company_name',
        }))['found'],
        equals(1));
  });

  test('document().retrieve() returns only includeFields', () async {
    final document = await client
        .collection(collectionName)
        .document('1')
        .retrieve(includeFields: ['company_name']);

    expect(document, equals({'company_name': 'Stark Industries'}));
  });

  test('document().retrieve() leaves out excludeFields', () async {
    final document = await client
        .collection(collectionName)
        .document('1')
        .retrieve(excludeFields: ['num_employees', 'id']);

    expect(document, equals({'company_name': 'Stark Industries'}));
  });

  test('document().delete() with ignoreNotFound does not throw', () async {
    final document = client.collection(collectionName).document('missing');

    expect(
        await document.delete(ignoreNotFound: true), equals({'id': 'missing'}));
    await expectLater(document.delete(), throwsA(isA<ObjectNotFound>()));
  });

  for (final copy in [false, true]) {
    test('clone with copyDocuments=$copy and export in batches', () async {
      final name = '${collectionName}_clone';
      final clone = await client.collections.create(
        Schema(name, {}),
        srcName: collectionName,
        copyDocuments: copy,
      );
      addTearDown(() async {
        await client.collection(name).delete();
      });
      expect(clone.fields.map((field) => field.name), contains('company_name'));
      final data =
          await client.collection(name).documents.exportJSONL(batchSize: 1);
      expect(const LineSplitter().convert(data).map(jsonDecode),
          unorderedEquals(copy ? companies : []));
    });
  }

  test('collections.retrieve() pages and excludes fields', () async {
    final page = await client.collections.retrieve(
      excludeFields: ['fields'],
      limit: 1,
      offset: 0,
    );

    expect(page, hasLength(1));
    expect(page.single.fields, isEmpty);
  });

  test('collection().delete() accepts compactStore', () async {
    final name = '${collectionName}_compact';
    await client.collections.create(Schema(
      name,
      {Field('company_name', type: Type.string)},
    ));

    final deleted = await client.collection(name).delete(compactStore: true);
    expect(deleted.name, equals(name));
    await expectLater(
        client.collection(name).retrieve(), throwsA(isA<ObjectNotFound>()));
  });

  test('emplace() creates a new document and updates an existing one',
      () async {
    final documents = client.collection(collectionName).documents;

    await documents
        .emplace({'id': '4', 'company_name': 'Initech', 'num_employees': 80});
    await documents.emplace({'id': '1', 'num_employees': 6000});

    expect(await client.collection(collectionName).document('4').retrieve(),
        equals({'id': '4', 'company_name': 'Initech', 'num_employees': 80}));
    expect(
        await client.collection(collectionName).document('1').retrieve(),
        equals({
          'id': '1',
          'company_name': 'Stark Industries',
          'num_employees': 6000,
        }));
  });

  test('search() sends list parameters as comma-separated values', () async {
    final results = await client.collection(collectionName).documents.search({
      'q': 'Stark',
      'query_by': ['company_name'],
      'include_fields': ['id', 'company_name'],
    });

    expect(results['found'], equals(1));
    expect(results['hits'][0]['document'],
        equals({'id': '1', 'company_name': 'Stark Industries'}));
  });

  test('delete() accepts non-string parameters', () async {
    final results = await client
        .collection(collectionName)
        .documents
        .delete({'filter_by': 'num_employees:>1000', 'batch_size': 10});

    expect(results['num_deleted'], equals(2));
  });
}
