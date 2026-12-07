/// Checks the client against the Typesense OpenAPI spec in
/// `test/fixtures/openapi.yml`, without a running server.
///
/// Four kinds of drift are checked:
///
/// - **operations**: every spec operation has a client call that sends the
///   right method to the right path.
/// - **query params**: each call can send every query param the spec lists for
///   it, with the value the caller gave.
/// - **request bodies**: each call sends every key of the spec's request body,
///   and nothing the spec does not know, as the body goes over the wire.
/// - **model reads**: a response model's `fromJson`/`fromMap` reads every key
///   of its spec schema.
///
/// What the test knows about the client lives in `registry.dart`, and known
/// gaps in `allowlist.yaml`. A gap that is not listed fails the test, and so
/// does a listed gap that has been fixed: the entry must be removed in the
/// same change. See CONTRIBUTING.md.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import 'allowlist.dart';
import 'harness.dart';
import 'registry.dart';
import 'spec.dart';

const _specPath = 'test/fixtures/openapi.yml';
const _allowlistPath = 'test/spec_drift/allowlist.yaml';

final _ops = Op.values.asNameMap();

String _specName(String checkId) => checkId.split('/').last;

String _label(Operation op) =>
    '${op.id} (${op.method.toUpperCase()} ${op.path})';

Map<String, dynamic> _jsonBody(http.Request request) {
  final body = request.body.isEmpty ? null : json.decode(request.body);
  return body is Map<String, dynamic>
      ? body
      : fail('Expected a JSON object body, got: ${request.body}');
}

void main() {
  final spec = Spec.load(_specPath, sampleOverrides: sampleOverrides);
  final allowlist = Allowlist.load(_allowlistPath);

  // Spec schemas that have their own read check, so other read checks do not
  // descend into them and report the same gap twice.
  final checkedSchemas = reads.keys.map(_specName).toSet();
  final operations = {for (final op in spec.operations) op.id: op};

  // The schema a read check parses: a named spec schema, or the inline
  // response of the operation it names.
  Map<String, dynamic> readSchema(String id) =>
      operations[_specName(id)]?.responseSchema ?? spec.ref(_specName(id));

  group('operations', () {
    for (final op in spec.operations) {
      final call = calls[_ops[op.id]];
      test(op.id, () async {
        if (call == null) {
          allowlist.expectGaps(
              op.id,
              {
                'operations': {'not implemented'}
              },
              label: _label(op));
          return;
        }
        allowlist.expectGaps(op.id, {'operations': const {}},
            label: _label(op));

        final request = await send(spec, op, call);
        expect(request.method, op.method.toUpperCase(),
            reason: '${op.id}: wrong HTTP method.');
        expect(request.url.path, op.samplePath(spec),
            reason: '${op.id}: wrong path.');
      });
    }
  });

  group('query params', () {
    for (final op in spec.operations) {
      final call = calls[_ops[op.id]];
      if (call == null) continue;

      // Runs for operations without query params too, so a call that sends
      // params the spec does not list is caught.
      test(op.id, () async {
        final expected = op.sampleQuery(spec);
        final request = await send(spec, op, call);
        final sent = request.url.queryParameters;

        allowlist.expectGaps(op.id, {
          'query_params': {
            for (final MapEntry(:key, :value) in expected.entries)
              if (sent[key] != queryValue(value)) key,
          },
          'query_extras': {
            for (final key in sent.keys)
              if (!expected.containsKey(key)) key,
          },
        });
      });
    }
  });

  group('request bodies', () {
    for (final op in spec.operations) {
      final call = calls[_ops[op.id]];
      final schema = op.requestSchema;
      if (call == null || schema == null) continue;

      test(op.id, () async {
        // Models often leave out a flag that holds its default, so a key
        // counts as sent when either value of every flag sends it.
        final diffs = [
          for (final flag in [true, false])
            spec.diffKeys(
                schema, _jsonBody(await send(spec, op, call, flag: flag))),
        ];
        allowlist.expectGaps(
            op.id,
            {
              'request_missing':
                  diffs.first.missing.intersection(diffs.last.missing),
              'request_extras': diffs.first.extra.union(diffs.last.extra),
            },
            schema: spec.modelName(schema) ?? 'an inline schema');
      });
    }
  });

  group('model reads', () {
    for (final MapEntry(key: id, value: read) in reads.entries) {
      test(id, () {
        final schema = readSchema(id);
        final recorded = <String>{};
        read(ReadRecorder(
          spec.sample(schema) as Map<String, dynamic>,
          recorded,
        ));
        allowlist.expectGaps(id, {
          'model_reads': outermost(
              spec.keyPaths(schema, skip: checkedSchemas).difference(recorded)),
        });
      });
    }
  });

  test('every response is read by a checked model, or marked untyped', () {
    final unchecked = <String, String>{}, wronglyUntyped = <String>{};
    for (final op in spec.operations) {
      final schema = op.responseSchema;
      if (!calls.containsKey(_ops[op.id]) || schema == null) continue;
      final model = spec.modelName(schema);
      final checked =
          checkedSchemas.contains(model) || checkedSchemas.contains(op.id);
      if (untypedResponses.contains(_ops[op.id])) {
        if (checked) wronglyUntyped.add(op.id);
      } else if (!checked) {
        unchecked[op.id] = model ?? 'an inline schema';
      }
    }
    expect(unchecked, isEmpty,
        reason: 'These responses are not checked. Add the model the client '
            'parses each into to `reads` in registry.dart, or, if the client '
            'returns it untyped, add the operation to `untypedResponses`: '
            '$unchecked');
    expect(wronglyUntyped, isEmpty,
        reason: 'These responses have a read check. Remove them from '
            '`untypedResponses` in registry.dart: $wronglyUntyped');
    final unknown = untypedResponses.difference(calls.keys.toSet());
    expect(unknown, isEmpty,
        reason: 'These have no entry in `calls`. Remove them from '
            '`untypedResponses` in registry.dart: $unknown');
  });

  test('the Op enum matches the spec', () {
    final ids = spec.operations.map((op) => op.id).toList();
    final source = File(_specPath).readAsLinesSync().first;
    final sha = RegExp(r'[0-9a-f]{40}').firstMatch(source)?[0] ?? '<commit>';
    expect(Op.values.map((op) => op.name).toList(), ids,
        reason: 'operations.g.dart does not match the spec. Regenerate it '
            'with `dart run tool/update_spec.dart $sha`. Then fix any '
            'compile errors in registry.dart: they point at calls for '
            'operations the spec no longer has.');
  });

  test('allowlist names only known operations and models', () {
    final implemented = calls.keys.map((op) => op.name).toSet();
    final known = {
      'operations': spec.operations.map((op) => op.id).toSet(),
      'query_params': implemented,
      'query_extras': implemented,
      'request_missing': implemented,
      'request_extras': implemented,
      'model_reads': reads.keys.toSet(),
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
