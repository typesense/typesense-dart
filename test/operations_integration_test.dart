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

  late Client client;

  setUpAll(() {
    client = Client(Configuration(
      apiKey,
      nodes: {Node(protocol, host, port: port)},
    ));
  });

  test('getSchemaChanges() returns an empty list when none are running',
      () async {
    expect(await client.operations.getSchemaChanges(), isEmpty);
  });

  test('clearCache() succeeds', () async {
    expect(await client.operations.clearCache(), equals({'success': true}));
  });

  test('compactDb() succeeds', () async {
    expect(await client.operations.compactDb(), equals({'success': true}));
  });
}
