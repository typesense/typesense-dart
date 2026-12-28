import 'package:test/test.dart';
import 'package:mockito/mockito.dart';

import 'package:typesense/src/documents.dart';
import 'package:typesense/src/services/api_call.dart';
import 'package:typesense/src/exceptions/exceptions.dart';

import 'test_utils.mocks.dart';

void main() {
  late Documents documents;
  late MockApiCall mockApiCall;
  late MockDocumentsApiCall mockDocumentsApiCall;

  setUp(() {
    mockApiCall = MockApiCall();
    mockDocumentsApiCall = MockDocumentsApiCall();
    documents = Documents("companies", mockApiCall, mockDocumentsApiCall);
  });

  group("Documents", () {
    test('has a resourcepath', () {
      expect(Documents.resourcepath, equals('/documents'));
    });
    test("create() calls ApiCall.post()", () async {
      final document = {
        'id': '124',
        'company_name': 'Stark Industries',
        'num_employees': 5215,
        'country': 'USA',
      };
      when(mockApiCall.post("/collections/companies/documents",
              bodyParameters: document, queryParams: {'action': 'create'}))
          .thenAnswer((realInvocation) => Future.value(document));
      expect(await documents.create(document), equals(document));
    });
    test("upsert() calls ApiCall.post()", () async {
      final document = {
        'id': '124',
        'company_name': 'Stark Industries',
        'num_employees': 5215,
        'country': 'USA',
      };
      when(mockApiCall.post("/collections/companies/documents",
              bodyParameters: document, queryParams: {"action": "upsert"}))
          .thenAnswer((realInvocation) => Future.value(document));
      expect(await documents.upsert(document), equals(document));
    });
    test("emplace() calls ApiCall.post()", () async {
      final document = {'id': '124', 'country': 'USA'};
      when(mockApiCall.post("/collections/companies/documents",
              bodyParameters: document,
              queryParams: {"dirty_values": "drop", "action": "emplace"}))
          .thenAnswer((realInvocation) => Future.value(document));
      expect(
          await documents.emplace(document, options: {
            "dirty_values": "drop",
            "action": "create",
          }),
          equals(document));
    });
    test("update() calls ApiCall.post()", () async {
      final document = {
        'company_name': 'Stark Industries',
        'num_employees': 5215,
        'country': 'USA',
      };
      when(mockApiCall.post("/collections/companies/documents",
              bodyParameters: document, queryParams: {"action": "update"}))
          .thenAnswer((realInvocation) => Future.value(document));
      expect(await documents.update(document), equals(document));
    });
    test("update() with filter_by still calls ApiCall.post()", () async {
      final document = {'id': '124', 'country': 'USA'};
      when(mockApiCall.post("/collections/companies/documents",
          bodyParameters: document,
          queryParams: {
            'filter_by': 'num_employees:>1000',
            'action': 'update'
          })).thenAnswer((realInvocation) => Future.value(document));
      expect(
          await documents
              .update(document, options: {'filter_by': 'num_employees:>1000'}),
          equals(document));
      verifyNever(mockApiCall.patch(any,
          bodyParameters: anyNamed('bodyParameters'),
          queryParams: anyNamed('queryParams')));
    });
    test("updateByFilter() calls ApiCall.patch()", () async {
      final document = {'country': 'USA'};
      final queryParameters = {'filter_by': 'num_employees:>1000'};
      when(mockApiCall.patch("/collections/companies/documents",
              bodyParameters: document, queryParams: queryParameters))
          .thenAnswer((realInvocation) => Future.value({"num_updated": 2}));
      expect(await documents.updateByFilter(document, queryParameters),
          equals({"num_updated": 2}));
      verifyNever(mockApiCall.post(any,
          bodyParameters: anyNamed('bodyParameters'),
          queryParams: anyNamed('queryParams')));
    });
    test("delete() calls ApiCall.post()", () async {
      when(mockApiCall.delete("/collections/companies/documents",
              queryParams: {'filter_by': 'num_employees:>100'}))
          .thenAnswer((realInvocation) => Future.value({"num_deleted": 24}));
      expect(await documents.delete({'filter_by': 'num_employees:>100'}),
          equals({"num_deleted": 24}));
    });
    test('importDocuments() calls DocumentsApiCall.post()', () async {
      when(mockDocumentsApiCall.post(
        "/collections/companies/documents/import",
        bodyParameters:
            '{"id":"124","company_name":"Stark Industries","num_employees":5215,"country":"USA"}',
        additionalHeaders: {contentType: 'text/plain'},
      )).thenAnswer((realInvocation) => Future.value('{"success": true}'));
      expect(
          await documents.importDocuments([
            {
              "id": "124",
              "company_name": "Stark Industries",
              "num_employees": 5215,
              "country": "USA"
            }
          ]),
          equals([
            {"success": true}
          ]));
    });
    test("importJsonlDocuments() calls DocumentsApiCall.post()", () async {
      final documentJsonl = '''
{"id": "124", "company_name": "Stark Industries", "num_employees": 5215, "country": "US"}
{"id": "125", "company_name": "Future Technology", "num_employees": 1232, "country": "UK"}
{"id": "126", "company_name": "Random Corp.", "num_employees": 531, "country": "AU"}''',
          result = '''
{"success": true}
{"success": true}
{"success": true}
''';
      when(mockDocumentsApiCall.post(
        "/collections/companies/documents/import",
        bodyParameters: documentJsonl,
        additionalHeaders: {contentType: 'text/plain'},
      )).thenAnswer((realInvocation) => Future.value(result));
      expect(await documents.importJSONL(documentJsonl), equals(result));
    });
    test('exportJSONL() rejects non-positive batch sizes before sending',
        () async {
      for (final size in [0, -1]) {
        await expectLater(
          documents.exportJSONL(
            queryParams: {'filter_by': 'num_employees:>100', 'batch_size': 10},
            batchSize: size,
          ),
          throwsArgumentError,
        );
      }
      verifyZeroInteractions(mockDocumentsApiCall);
    });

    test('exportJSONL() validates batch_size in queryParams', () async {
      for (final size in [0, '0', -1, '-1']) {
        await expectLater(
          documents.exportJSONL(queryParams: {'batch_size': size}),
          throwsArgumentError,
        );
      }
      verifyZeroInteractions(mockDocumentsApiCall);
    });

    test('exportJSONL() overrides batch_size without changing filters',
        () async {
      const params = {'filter_by': 'num_employees:>100', 'batch_size': 0};
      when(mockDocumentsApiCall.get(
        '/collections/companies/documents/export',
        queryParams: {'filter_by': 'num_employees:>100', 'batch_size': 50},
      )).thenAnswer((_) async => '{}');

      expect(await documents.exportJSONL(queryParams: params, batchSize: 50),
          '{}');
    });

    test("exportJsonlDocuments() calls DocumentsApiCall.get()", () async {
      final documentJsonl = '''
{"id": "124", "company_name": "Stark Industries", "num_employees": 5215, "country": "US"}
{"id": "125", "company_name": "Future Technology", "num_employees": 1232, "country": "UK"}
{"id": "126", "company_name": "Random Corp.", "num_employees": 531, "country": "AU"}
''';
      when(mockDocumentsApiCall.get(
        "/collections/companies/documents/export",
        queryParams: {'filter_by': 'num_employees:>100'},
      )).thenAnswer((realInvocation) => Future.value(documentJsonl));
      expect(
          await documents.exportJSONL(
            queryParams: {'filter_by': 'num_employees:>100'},
          ),
          equals(documentJsonl));
    });
    test('search() calls ApiCall.get with shouldCacheResult true', () async {
      final searchResult = {
        "facet_counts": [],
        "found": 1,
        "out_of": 1,
        "page": 1,
        "request_params": {"q": ""},
        "search_time_ms": 1,
        "grouped_hits": [
          {
            "group_key": ["USA"],
            "hits": [
              {
                "highlights": [
                  {
                    "field": "company_name",
                    "snippet": "<mark>Stark</mark> Industries"
                  }
                ],
                "document": {
                  "id": "124",
                  "company_name": "Stark Industries",
                  "num_employees": 5215,
                  "country": "USA"
                }
              }
            ]
          }
        ]
      };

      when(mockApiCall.get(
        "/collections/companies/documents/search",
        queryParams: {
          'q': 'stark',
          'query_by': 'company_name',
          'filter_by': 'num_employees:>100',
          'sort_by': 'num_employees:desc',
          'group_by': 'country',
          'group_limit': '1'
        },
        shouldCacheResult: true,
      )).thenAnswer((realInvocation) => Future.value(searchResult));
      expect(
          await documents.search({
            'q': 'stark',
            'query_by': 'company_name',
            'filter_by': 'num_employees:>100',
            'sort_by': 'num_employees:desc',
            'group_by': 'country',
            'group_limit': '1'
          }),
          equals(searchResult));
    });
  });

  test('Documents.importDocuments throws ImportError if "success" is false',
      () async {
    when(mockDocumentsApiCall.post(
      "/collections/companies/documents/import",
      bodyParameters:
          '''{"id":"124","company_name":"Stark Industries","num_employees":"5215","country":"USA"}
{"id":"125","company_name":"Acme Corp","num_employees":2133,"country":"CA"}''',
      additionalHeaders: {contentType: 'text/plain'},
    )).thenAnswer((realInvocation) => Future.value(
        '''{"code":400,"document":"{\\"id\\": \\"124\\",\\"company_name\\": \\"Stark Industries\\",\\"num_employees\\": \\"5215\\",\\"country\\": \\"USA\\"}","error":"Field `num_employees` must be an int32.","success":false}
{"success":true}'''));
    expect(() async {
      await documents.importDocuments([
        {
          "id": "124",
          "company_name": "Stark Industries",
          "num_employees": "5215",
          "country": "USA"
        },
        {
          "id": "125",
          "company_name": "Acme Corp",
          "num_employees": 2133,
          "country": "CA"
        }
      ]);
    },
        throwsA(isA<ImportError>()
            .having(
          (e) => e.message,
          'message',
          '1 documents imported successfully, 1 documents failed during import. Use `error.importResults` from the raised exception to get a detailed error reason for each document.',
        )
            .having((e) => e.importResults, 'importResults', [
          {
            'code': 400,
            'document':
                '{"id": "124","company_name": "Stark Industries","num_employees": "5215","country": "USA"}',
            'error': 'Field `num_employees` must be an int32.',
            'success': false
          },
          {'success': true}
        ])));
  });
}
