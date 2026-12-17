import 'package:test/test.dart';
import 'package:mockito/mockito.dart';

import 'package:typesense/src/document.dart';

import 'test_utils.mocks.dart';

void main() {
  group('Document', () {
    late Document document;
    late MockApiCall mock;
    final documentMap = {
      "id": "124",
      "company_name": "Stark Industries",
      "num_employees": 5215,
      "country": "USA"
    };

    setUp(() {
      mock = MockApiCall();
      document = Document(
        'companies',
        '124',
        mock,
      );
    });

    test('delete() calls ApiCall.delete()', () async {
      when(
        mock.delete(
          '/collections/companies/documents/124',
        ),
      ).thenAnswer((realInvocation) => Future.value(documentMap));
      expect(await document.delete(), equals(documentMap));
    });
    test('delete() sends ignore_not_found', () async {
      when(
        mock.delete(
          '/collections/companies/documents/124',
          queryParams: {'ignore_not_found': true},
        ),
      ).thenAnswer((realInvocation) => Future.value({'id': '124'}));
      expect(
          await document.delete(ignoreNotFound: true), equals({'id': '124'}));
    });
    test('retrieve() sends include_fields and exclude_fields', () async {
      when(
        mock.get(
          '/collections/companies/documents/124',
          queryParams: {
            'include_fields': ['company_name', 'country'],
            'exclude_fields': ['id'],
          },
        ),
      ).thenAnswer((realInvocation) => Future.value(documentMap));
      expect(
          await document.retrieve(
            includeFields: ['company_name', 'country'],
            excludeFields: ['id'],
          ),
          equals(documentMap));
    });
    test('retrieve() calls ApiCall.get()', () async {
      when(
        mock.get(
          '/collections/companies/documents/124',
        ),
      ).thenAnswer((realInvocation) => Future.value(documentMap));
      expect(await document.retrieve(), equals(documentMap));
    });
    test('update() calls ApiCall.patch()', () async {
      final partialDocument = {
        "company_name": "Stark Industries",
        "num_employees": 5500
      };
      when(
        mock.patch('/collections/companies/documents/124',
            bodyParameters: partialDocument),
      ).thenAnswer((realInvocation) => Future.value(partialDocument));
      expect(await document.update(partialDocument), equals(partialDocument));
    });
  });
}
