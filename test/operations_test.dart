import 'package:test/test.dart';
import 'package:mockito/mockito.dart';

import 'package:typesense/src/operations.dart';
import 'package:typesense/typesense.dart';

import 'test_utils.mocks.dart';

void main() {
  late Operations operations;
  late MockApiCall mock;

  setUp(() {
    mock = MockApiCall();
    operations = Operations(mock);
  });

  group('Operations', () {
    test('has a resourcepath', () {
      expect(Operations.resourcepath, equals('/operations'));
    });
    test('createSnapshot() calls ApiCall.post()', () async {
      when(
        mock.post(
          '/operations/snapshot',
          queryParams: {
            'snapshot_path': '/tmp/typesense-data-snapshot',
          },
        ),
      ).thenAnswer((realInvocation) => Future.value({"success": true}));
      expect(await operations.createSnapshot('/tmp/typesense-data-snapshot'),
          equals({"success": true}));
    });
    test('getSchemaChanges() calls ApiCall.getList()', () async {
      when(mock.getList('/operations/schema_changes')).thenAnswer(
        (realInvocation) => Future.value([
          {'collection': 'companies', 'validated_docs': 10, 'altered_docs': 4},
        ]),
      );
      final changes = await operations.getSchemaChanges();
      expect(changes.single.collection, equals('companies'));
      expect(changes.single.validatedDocs, equals(10));
      expect(changes.single.alteredDocs, equals(4));
    });
    test('clearCache() calls ApiCall.post()', () async {
      when(mock.post('/operations/cache/clear'))
          .thenAnswer((realInvocation) => Future.value({"success": true}));
      expect(
          await operations.clearCache(), equals(SuccessStatus(success: true)));
    });
    test('compactDb() calls ApiCall.post()', () async {
      when(mock.post('/operations/db/compact'))
          .thenAnswer((realInvocation) => Future.value({"success": true}));
      expect(
          await operations.compactDb(), equals(SuccessStatus(success: true)));
    });
    test('initLeaderElection() calls ApiCall.post()', () async {
      when(
        mock.post(
          '/operations/vote',
        ),
      ).thenAnswer((realInvocation) => Future.value({"success": true}));
      expect(await operations.initLeaderElection(), equals({"success": true}));
    });
    test('toggleSlowRequestLog() calls ApiCall.post()', () async {
      when(
        mock.post('/config',
            bodyParameters: {'log-slow-requests-time-ms': 2000}),
      ).thenAnswer((realInvocation) => Future.value({"success": true}));
      expect(await operations.toggleSlowRequestLog(Duration(seconds: 2)),
          equals({"success": true}));
    });
  });
}
