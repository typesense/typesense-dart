import 'dart:io';

import 'package:yaml/yaml.dart';

/// One operation of the spec: a method on a path.
class Operation {
  final String id, method, path;
  final Map<String, dynamic> definition;

  Operation(this.id, this.method, this.path, this.definition);

  List<Map<String, dynamic>> get _params =>
      ((definition['parameters'] as List?) ?? const [])
          .cast<Map<String, dynamic>>();

  /// Query params as they go over the wire: a param whose schema is an object
  /// is spread into its properties.
  Map<String, Map<String, dynamic>> queryParams(Spec spec) => {
        for (final param in _params.where((p) => p['in'] == 'query'))
          ...switch (spec.resolve(param['schema'])) {
            {'properties': final Map<String, dynamic> properties} =>
              properties.cast<String, Map<String, dynamic>>(),
            final schema => {param['name'] as String: schema},
          },
      };

  Map<String, dynamic> sampleQuery(Spec spec) => {
        for (final MapEntry(:key, :value) in queryParams(spec).entries)
          key: spec.sample(value),
      };

  dynamic sampleBody(Spec spec, {bool flag = true}) {
    final schema = requestSchema;
    return schema == null ? null : spec.sample(schema, flag: flag);
  }

  dynamic sampleResponse(Spec spec) {
    final schema = responseSchema;
    return schema == null ? {} : spec.sample(schema);
  }

  /// The JSON schema of the request body, if the operation takes one.
  Map<String, dynamic>? get requestSchema => definition['requestBody']
      ?['content']?['application/json']?['schema'] as Map<String, dynamic>?;

  /// The JSON schema of the first 2xx response, if it has one.
  Map<String, dynamic>? get responseSchema {
    final responses = definition['responses'] as Map<String, dynamic>;
    final ok = responses.entries.firstWhere((e) => e.key.startsWith('2'));
    return ok.value['content']?['application/json']?['schema']
        as Map<String, dynamic>?;
  }

  String samplePath(Spec spec) =>
      path.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
        final param = _params.firstWhere((p) => p['name'] == match[1]);
        return spec.resolve(param['schema'])['type'] == 'integer'
            ? '1'
            : match[1]!;
      });
}

/// The parts of an OpenAPI document the drift test needs.
class Spec {
  final String path;
  final Map<String, dynamic> document;

  /// Sample values for properties, by schema name and then property name,
  /// used where the generic sample would be invalid for the client.
  final Map<String, Map<String, Object>> sampleOverrides;

  Spec(this.path, this.document, {this.sampleOverrides = const {}});

  factory Spec.load(String path,
          {Map<String, Map<String, Object>> sampleOverrides = const {}}) =>
      Spec(path, plain(loadYaml(File(path).readAsStringSync())),
          sampleOverrides: sampleOverrides);

  Map<String, dynamic> get _schemas =>
      document['components']['schemas'] as Map<String, dynamic>;

  Iterable<String> get schemaNames => _schemas.keys;

  Map<String, dynamic> schema(String name) =>
      _schemas[name] as Map<String, dynamic>? ??
      (throw ArgumentError('No schema "$name" in $path'));

  /// A `$ref` to the schema [name], so that [sample] knows which schema it is
  /// sampling.
  Map<String, dynamic> ref(String name) {
    schema(name);
    return {r'$ref': '#/components/schemas/$name'};
  }

  List<Operation> get operations => [
        for (final MapEntry(key: path, value: methods)
            in (document['paths'] as Map<String, dynamic>).entries)
          for (final MapEntry(key: method, value: definition)
              in (methods as Map<String, dynamic>).entries)
            Operation(definition['operationId'] as String, method, path,
                definition as Map<String, dynamic>),
      ];

  /// The schema name [schema] refers to, if it is a `$ref`.
  static String? refName(Map<String, dynamic> schema) =>
      (schema[r'$ref'] as String?)?.split('/').last;

  /// The named schema a response is made of: [schema] itself, the items of an
  /// array, or, like [sample], the first option of a `oneOf` or `anyOf`. Null
  /// for an inline schema.
  String? modelName(Map<String, dynamic> schema) {
    if (refName(schema) case final name?) return name;
    final resolved = resolve(schema);
    if (resolved['oneOf'] ?? resolved['anyOf'] case [final first, ...]) {
      return modelName(first as Map<String, dynamic>);
    }
    return resolved['type'] == 'array'
        ? modelName(resolved['items'] as Map<String, dynamic>)
        : null;
  }

  /// Follows `$ref`s and merges `allOf` parts into one schema.
  Map<String, dynamic> resolve(dynamic schema) {
    var current = schema as Map<String, dynamic>;
    for (var name = refName(current); name != null; name = refName(current)) {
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
  /// [flag]. A `oneOf` or `anyOf` takes its first option only, so the other
  /// options are not checked.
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
        final overrides = sampleOverrides[refName(schema)] ?? const {};
        return {
          if (depth <= 6)
            for (final MapEntry(:key, :value) in properties.entries)
              key:
                  overrides[key] ?? sample(value, flag: flag, depth: depth + 1),
        };
      case 'object':
        return <String, dynamic>{};
      default:
        return 'x';
    }
  }

  /// Every key of [schema], with nested keys as `parent.child` and keys of
  /// array items as `parent[].child`. Schemas named in [skip] are not
  /// descended into.
  Set<String> keyPaths(Map<String, dynamic> schema,
      {Set<String> skip = const {}, String prefix = ''}) {
    final paths = <String>{};
    final properties = resolve(schema)['properties'] as Map<String, dynamic>?;
    for (final MapEntry(:key, value: property) in (properties ?? {}).entries) {
      final path = '$prefix$key';
      paths.add(path);
      final (child, suffix) = _child(property as Map<String, dynamic>, skip);
      if (child != null) {
        paths.addAll(keyPaths(child, skip: skip, prefix: '$path$suffix.'));
      }
    }
    return paths;
  }

  /// Compares the keys of [json] with those of [schema], descending the same
  /// way as [keyPaths].
  ({Set<String> missing, Set<String> extra}) diffKeys(
      Map<String, dynamic> schema, Map<String, dynamic> json,
      {Set<String> skip = const {}, String prefix = ''}) {
    final missing = <String>{}, extra = <String>{};
    final properties = resolve(schema)['properties'] as Map<String, dynamic>?;
    if (properties == null) return (missing: missing, extra: extra);

    for (final MapEntry(:key, value: property) in properties.entries) {
      final path = '$prefix$key';
      if (!json.containsKey(key)) {
        missing.add(path);
        continue;
      }
      final (child, suffix) = _child(property as Map<String, dynamic>, skip);
      final value = json[key];
      final nested = suffix.isEmpty
          ? value
          : (value is List && value.isNotEmpty ? value.first : null);
      if (child != null && nested is Map<String, dynamic>) {
        final diff =
            diffKeys(child, nested, skip: skip, prefix: '$path$suffix.');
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
  (Map<String, dynamic>?, String) _child(
      Map<String, dynamic> property, Set<String> skip) {
    var suffix = '';
    var target = property;
    if (resolve(property)['type'] == 'array') {
      target = resolve(property)['items'] as Map<String, dynamic>;
      suffix = '[]';
    }
    if (skip.contains(refName(target))) return (null, suffix);
    final resolved = resolve(target);
    return resolved['properties'] == null ? (null, suffix) : (resolved, suffix);
  }
}

/// Converts parsed YAML into plain Dart maps and lists.
dynamic plain(dynamic yaml) => switch (yaml) {
      YamlMap map => <String, dynamic>{
          for (final MapEntry(:key, :value) in map.entries)
            '$key': plain(value),
        },
      YamlList list => [for (final item in list) plain(item)],
      final value => value,
    };
