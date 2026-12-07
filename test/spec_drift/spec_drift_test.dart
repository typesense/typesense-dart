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

import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import 'allowlist.dart';
import 'harness.dart';
import 'registry.dart';
import 'spec.dart';

const _specPath = 'test/fixtures/openapi.yml';
const _allowlistPath = 'test/spec_drift/allowlist.yaml';

final _ops = Op.values.asNameMap();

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
  // descend into them and report the same gap twice. A check with an `at:`
  // path covers only the nested object it names, collected in `checkedInline`
  // below, not the schema or response it starts from.
  final topLevelReads = reads.where((read) => read.at == null);
  final checkedSchemas = {
    for (final read in topLevelReads)
      if (read.schema case final schema?) schema.name,
  };
  final checkedResponses = {
    for (final read in topLevelReads)
      if (read.response case final op?) op,
  };
  final operations = {for (final op in spec.operations) op.id: op};

  // The schema a read check parses: a named spec schema, or the inline
  // response of the operation it names.
  Map<String, dynamic> readSchema(Read read) {
    final base = switch (read) {
      Read(schema: final schema?) => spec.ref(schema.name),
      Read(response: final op?) => operations[op.name]?.responseSchema ??
          fail('${read.id}: ${op.name} has no JSON response to read.'),
      _ => throw StateError('unreachable'),
    };
    if (read.at case final at?) {
      try {
        return spec.at(base, at);
      } on ArgumentError catch (e) {
        fail('${read.id}: the spec has no "$at" here (${e.message}). '
            'Update or remove its `at:` path in `reads` in registry.dart.');
      }
    }
    return base;
  }

  // Inline schemas with their own read check, by identity: the same object
  // wherever the spec reaches it from. A check whose target is missing is
  // left out here, and fails on its own in `model reads`, so one stale entry
  // does not stop the file from loading.
  final checkedInline = Set<Map<String, dynamic>>.identity();
  for (final read in reads.where((read) => read.at != null)) {
    try {
      checkedInline.add(readSchema(read));
    } on TestFailure {
      // Reported by the read's own test.
    }
  }
  bool checkedElsewhere(Map<String, dynamic> schema) =>
      checkedSchemas.contains(Spec.refName(schema)) ||
      checkedInline.contains(schema);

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
        // Every value of each key, so a repeated key is seen.
        final sent = request.url.queryParametersAll;

        allowlist.expectGaps(op.id, {
          'query_params': {
            for (final MapEntry(:key, :value) in expected.entries)
              if (!sentAs(sent[key], value)) key,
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
    for (final read in reads) {
      test(read.id, () {
        final schema = readSchema(read);
        final recorded = <String>{};
        read.parse(ReadRecorder(
          spec.sample(schema) as Map<String, dynamic>,
          recorded,
        ));
        allowlist.expectGaps(read.id, {
          'model_reads': outermost(spec
              .keyPaths(schema, skip: checkedElsewhere)
              .difference(recorded)),
        });
      });
    }
  });

  test('every response is read by a checked model, or marked untyped', () {
    final unchecked = <String>[], wronglyUntyped = <String>{};
    for (final op in spec.operations) {
      final schema = op.responseSchema;
      if (!calls.containsKey(_ops[op.id]) || schema == null) continue;
      final model = spec.modelName(schema);
      final checked = checkedSchemas.contains(model) ||
          checkedResponses.contains(_ops[op.id]);
      if (untypedResponses.contains(_ops[op.id])) {
        if (checked) wronglyUntyped.add(op.id);
      } else if (!checked) {
        unchecked.add('  ${op.id}: Read(YourModel.fromJson, '
            '${model == null ? 'response: Op.${op.id}' : 'schema: SpecSchema.$model'}),');
      }
    }
    expect(unchecked, isEmpty,
        reason: 'These responses are not checked. Add the model the client '
            'parses each into to `reads` in registry.dart, as below. If the '
            'client returns it as a plain Map, add the operation to '
            '`untypedResponses` instead.\n${unchecked.join('\n')}');
    expect(wronglyUntyped, isEmpty,
        reason: 'These responses have a read check. Remove them from '
            '`untypedResponses` in registry.dart: $wronglyUntyped');
    final unknown = untypedResponses.difference(calls.keys.toSet());
    expect(unknown, isEmpty,
        reason: 'These have no entry in `calls`. Remove them from '
            '`untypedResponses` in registry.dart: $unknown');
  });

  test('the Op and SpecSchema enums match the spec', () {
    const reason = 'spec_ids.g.dart does not match the spec. Regenerate it '
        'with `dart run tool/update_spec.dart --regenerate`. Then fix any '
        'compile errors in registry.dart: they point at operations or '
        'schemas the spec no longer has.';
    expect(Op.values.map((op) => op.name).toList(),
        spec.operations.map((op) => op.id).toList(),
        reason: reason);
    expect(SpecSchema.values.map((schema) => schema.name).toList(),
        spec.schemaNames.toList(),
        reason: reason);
  });

  test('allowlist names only known operations and models', () {
    final implemented = calls.keys.map((op) => op.name).toSet();
    // Only operations with a JSON request body get a request check, so an
    // entry for any other could never be reported as fixed.
    final withBody = {
      for (final op in spec.operations)
        if (implemented.contains(op.id) && op.requestSchema != null) op.id,
    };
    final known = {
      'operations': spec.operations.map((op) => op.id).toSet(),
      'query_params': implemented,
      'query_extras': implemented,
      'request_missing': withBody,
      'request_extras': withBody,
      'model_reads': reads.map((read) => read.id).toSet(),
    };
    for (final MapEntry(key: section, value: entries)
        in allowlist.sections.entries) {
      expect(known.keys, contains(section),
          reason: 'Unknown allowlist section "$section".');
      expect(known[section]!.containsAll(entries.keys), isTrue,
          reason: 'Remove these from "$section" in $_allowlistPath. They '
              'name no operation or model that section checks: '
              '${entries.keys.toSet().difference(known[section]!)}');
    }
  });
}
