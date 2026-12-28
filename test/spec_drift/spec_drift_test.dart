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
///   and nothing the spec does not know, as the body goes over the wire. A
///   `oneOf` is sent once per option.
/// - **model reads**: a response model's `fromJson`/`fromMap` reads every key
///   of its spec schema, and every object a response can be, in each option
///   of a `oneOf`, is read by a checked model.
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

/// The JSON body of [request], which must be an array if [array] and an
/// object otherwise.
dynamic _jsonBody(http.Request request, {required bool array}) {
  final body = request.body.isEmpty ? null : json.decode(request.body);
  return (array ? body is List : body is Map<String, dynamic>)
      ? body
      : fail('Expected a JSON ${array ? 'array' : 'object'} body, '
          'got: ${request.body}');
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
      final id = _ops[op.id];
      final call = bodyCalls[id] ?? calls[id];
      final schema = op.requestSchema;
      if (call == null || schema == null) continue;

      test(op.id, () async {
        final missing = <String>{}, extra = <String>{};
        // Each option of a `oneOf` is sent at least once.
        for (var option = 0; option < spec.optionCount(schema); option++) {
          final array = spec.isArray(schema, option: option);
          // Models often leave out a flag that holds its default, so a key
          // counts as sent when either value of every flag sends it.
          final diffs = [
            for (final flag in [true, false])
              spec.diffKeys(
                  schema,
                  _jsonBody(
                      await send(spec, op, call, flag: flag, option: option),
                      array: array),
                  option: option),
          ];
          missing.addAll(diffs.first.missing.intersection(diffs.last.missing));
          extra.addAll(diffs.first.extra.union(diffs.last.extra));
        }
        allowlist.expectGaps(
            op.id, {'request_missing': missing, 'request_extras': extra},
            hint: spec.modelName(schema) ?? 'an inline schema');
      });
    }
  });

  group('model reads', () {
    for (final read in reads) {
      test(read.id, () {
        final schema = readSchema(read);
        final unread = <String>{};
        // Each option of a `oneOf` inside the model is read at least once.
        for (var option = 0; option < spec.optionCount(schema); option++) {
          final recorded = <String>{};
          read.parse(ReadRecorder(
            spec.sample(schema, option: option) as Map<String, dynamic>,
            recorded,
          ));
          unread.addAll(spec
              .keyPaths(schema, skip: checkedElsewhere, option: option)
              .difference(recorded));
        }
        allowlist.expectGaps(read.id, {'model_reads': outermost(unread)});
      });
    }
  });

  // Whether a read check covers [object], which a response of [op] can be,
  // reached by the `at:` path [path].
  bool isRead(Operation op, String path, Map<String, dynamic> object) =>
      switch (Spec.refName(object)) {
        final name? => checkedSchemas.contains(name),
        _ => checkedInline.contains(object) ||
            (path.isEmpty && checkedResponses.contains(_ops[op.id])),
      };

  // The objects a response of [op] can be that no read check covers: a named
  // schema by its name, and an inline object by the `at:` path that reaches
  // it, or `response` for the whole response.
  Map<String, Map<String, dynamic>> unreadObjects(Operation op) => {
        for (final MapEntry(key: path, value: object)
            in spec.objects(op.responseSchema!).entries)
          if (!isRead(op, path, object))
            Spec.refName(object) ?? (path.isEmpty ? 'response' : path): object,
      };

  group('responses', () {
    for (final op in spec.operations) {
      if (!calls.containsKey(_ops[op.id]) ||
          op.responseSchema == null ||
          untypedResponses.contains(_ops[op.id])) {
        continue;
      }
      test(op.id, () {
        final unread = unreadObjects(op);
        final lines = [
          for (final MapEntry(key: key, value: object) in unread.entries)
            '    Read(YourModel.fromJson, ${switch (Spec.refName(object)) {
              final name? => 'schema: SpecSchema.$name',
              _ when key == 'response' => 'response: Op.${op.id}',
              _ => "response: Op.${op.id}, at: '$key'",
            }}),',
        ];
        allowlist.expectGaps(op.id, {'unread_responses': unread.keys.toSet()},
            hint: lines.join('\n'));
      });
    }
  });

  test('untypedResponses lists only untyped responses', () {
    final wronglyUntyped = <String>{};
    for (final op in spec.operations) {
      if (op.responseSchema == null ||
          !untypedResponses.contains(_ops[op.id])) {
        continue;
      }
      // Some object it can be has a read check, so it is typed.
      if (spec
          .objects(op.responseSchema!)
          .entries
          .any((entry) => isRead(op, entry.key, entry.value))) {
        wronglyUntyped.add(op.id);
      }
    }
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
    // Likewise only typed responses get a response check.
    final typed = {
      for (final op in spec.operations)
        if (implemented.contains(op.id) &&
            op.responseSchema != null &&
            !untypedResponses.contains(_ops[op.id]))
          op.id,
    };
    final known = {
      'operations': spec.operations.map((op) => op.id).toSet(),
      'query_params': implemented,
      'query_extras': implemented,
      'request_missing': withBody,
      'request_extras': withBody,
      'model_reads': reads.map((read) => read.id).toSet(),
      'unread_responses': typed,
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
