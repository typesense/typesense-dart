import 'dart:io';
import 'dart:math';

import 'package:yaml/yaml.dart';

/// Whether [keyPaths] should not descend into [schema], because it has its
/// own check.
typedef SkipSchema = bool Function(Map<String, dynamic> schema);

/// One operation of the spec: a method on a path.
class Operation {
  final String id, method, path;
  final Map<String, dynamic> definition;

  /// The operation's parameters, with `$ref`s resolved and the path-level
  /// ones it does not override included.
  final List<Map<String, dynamic>> _params;

  Operation(this.id, this.method, this.path, this.definition, this._params);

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

  /// A value for every query param. Arrays get two items, so a client that
  /// sends them other than as one comma-separated value is caught.
  Map<String, dynamic> sampleQuery(Spec spec) => {
        for (final MapEntry(:key, :value) in queryParams(spec).entries)
          key: switch (spec.resolve(value)) {
            {'type': 'array', 'items': final items} => [
                spec.sample(items),
                spec.sample(items),
              ],
            _ => spec.sample(value),
          },
      };

  dynamic sampleBody(Spec spec, {bool flag = true, int option = 0}) {
    final schema = requestSchema;
    return schema == null
        ? null
        : spec.sample(schema, flag: flag, option: option);
  }

  dynamic sampleResponse(Spec spec, {int option = 0}) {
    final schema = responseSchema;
    return schema == null ? {} : spec.sample(schema, option: option);
  }

  /// The JSON schema of the request body, if the operation takes one.
  Map<String, dynamic>? get requestSchema => definition['requestBody']
      ?['content']?['application/json']?['schema'] as Map<String, dynamic>?;

  /// The JSON schema of the first 2xx response, if it has one. Null too when
  /// the spec lists no 2xx response, as there is then no model to check.
  Map<String, dynamic>? get responseSchema {
    final responses = definition['responses'] as Map<String, dynamic>? ?? {};
    for (final MapEntry(:key, :value) in responses.entries) {
      if (key.startsWith('2')) {
        return value['content']?['application/json']?['schema']
            as Map<String, dynamic>?;
      }
    }
    return null;
  }

  String samplePath(Spec spec) =>
      path.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
        final param = _params.firstWhere(
            (p) => p['name'] == match[1] && p['in'] == 'path',
            orElse: () => throw ArgumentError(
                '$id: the spec declares no path param "${match[1]}" for $path'));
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

  /// The HTTP methods a path item can hold. Its other keys, such as
  /// `parameters` and `summary`, apply to the path as a whole.
  static const httpMethods = {
    'get', 'put', 'post', 'delete', 'options', 'head', 'patch', 'trace', //
  };

  List<Operation> get operations => [
        for (final MapEntry(key: path, value: item as Map<String, dynamic>)
            in (document['paths'] as Map<String, dynamic>).entries)
          for (final MapEntry(key: method, value: definition) in item.entries)
            if (httpMethods.contains(method))
              Operation(
                (definition as Map<String, dynamic>)['operationId'] as String,
                method,
                path,
                definition,
                _parameters(item['parameters'], definition['parameters']),
              ),
      ];

  /// [operationLevel] parameters, plus the [pathLevel] ones they do not
  /// override by name and location, with `$ref`s resolved.
  List<Map<String, dynamic>> _parameters(
      dynamic pathLevel, dynamic operationLevel) {
    final own = [for (final p in (operationLevel as List?) ?? []) _param(p)];
    bool overridden(Map<String, dynamic> p) =>
        own.any((o) => o['name'] == p['name'] && o['in'] == p['in']);
    return [
      for (final p in (pathLevel as List?) ?? [])
        if (_param(p) case final shared when !overridden(shared)) shared,
      ...own,
    ];
  }

  Map<String, dynamic> _param(dynamic param) {
    final map = param as Map<String, dynamic>;
    final ref = map[r'$ref'] as String?;
    if (ref == null) return map;
    final name = ref.split('/').last;
    return (document['components']?['parameters']?[name]
            as Map<String, dynamic>?) ??
        (throw ArgumentError('No parameter "$name" in $path'));
  }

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

  /// The schema at [path] inside [schema], written like a gap key: `params`
  /// for a property, `events[]` for the items of an array property, and
  /// `a.b` to go deeper. `oneOf[1]` (or `anyOf[1]`) is the second option of
  /// a `oneOf`, and `[]` alone the items of an array that is not a property,
  /// as in `oneOf[1][].oneOf[1]`. Otherwise, like [keyPaths], it takes the
  /// first option of a `oneOf` or `anyOf`. The schema is returned as the spec
  /// has it, so an inline schema is the same object wherever it is reached
  /// from.
  Map<String, dynamic> at(Map<String, dynamic> schema, String path) {
    var current = schema;
    for (final segment in path.split('.')) {
      final name = segment.endsWith('[]')
          ? segment.substring(0, segment.length - 2)
          : segment;
      if (RegExp(r'^(oneOf|anyOf)\[(\d+)\]$').firstMatch(name)
          case final match?) {
        final options = resolve(current)[match[1]] as List?;
        final index = int.parse(match[2]!);
        current = index < (options?.length ?? 0)
            ? options![index] as Map<String, dynamic>
            : throw ArgumentError('no option $name');
      } else if (name.isNotEmpty) {
        final properties =
            _shape(current)['properties'] as Map<String, dynamic>?;
        current = properties?[name] as Map<String, dynamic>? ??
            (throw ArgumentError('no property "$name"'));
      }
      if (segment.endsWith('[]')) {
        current = _shape(current)['items'] as Map<String, dynamic>? ??
            (throw ArgumentError(
                '"${name.isEmpty ? '(here)' : name}" is not an array'));
      }
    }
    return current;
  }

  /// Every object a response of [schema] can be, by the [at] path that
  /// reaches it: [schema] itself, or, for an array, its items, and for a
  /// `oneOf` or `anyOf`, each of its options, followed down to an object. A
  /// named object keeps its `$ref`, so [refName] gives its name.
  Map<String, Map<String, dynamic>> objects(Map<String, dynamic> schema,
      [String path = '']) {
    final resolved = resolve(schema);
    final keyword = resolved.containsKey('oneOf')
        ? 'oneOf'
        : (resolved.containsKey('anyOf') ? 'anyOf' : null);
    if (keyword != null) {
      final options = resolved[keyword] as List;
      return {
        for (var i = 0; i < options.length; i++)
          ...objects(options[i] as Map<String, dynamic>,
              '${path.isEmpty ? '' : '$path.'}$keyword[$i]'),
      };
    }
    if (resolved['type'] == 'array') {
      return objects(resolved['items'] as Map<String, dynamic>, '$path[]');
    }
    return {path: schema};
  }

  /// [resolve], and for a `oneOf` or `anyOf`, the option numbered [option]
  /// or, when it has fewer, its last: the shape [sample] fills in, so the key
  /// checks compare against the same one.
  Map<String, dynamic> _shape(dynamic schema, [int option = 0]) {
    final resolved = resolve(schema);
    if (resolved['oneOf'] ?? resolved['anyOf'] case final List options
        when options.isNotEmpty) {
      return _shape(options[min(option, options.length - 1)], option);
    }
    return resolved;
  }

  /// Whether [sample] makes [schema] a list, for [option].
  bool isArray(Map<String, dynamic> schema, {int option = 0}) =>
      _shape(schema, option)['type'] == 'array';

  /// How many samples it takes to try every option of every `oneOf` and
  /// `anyOf` in [schema]: the most options any of them has. Sampling with
  /// each `option` below it takes each option at least once, though not every
  /// combination of them.
  int optionCount(dynamic schema, [Set<String> seen = const {}]) {
    final name = refName(schema as Map<String, dynamic>);
    if (seen.contains(name)) return 1;
    final inside = {...seen, if (name != null) name};
    final resolved = resolve(schema);
    final options = (resolved['oneOf'] ?? resolved['anyOf']) as List? ?? [];
    return [
      ...options,
      if (resolved['items'] case final items?) items,
      ...?(resolved['properties'] as Map<String, dynamic>?)?.values,
    ].fold(max(1, options.length),
        (count, child) => max(count, optionCount(child, inside)));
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

  /// How deep [sample] fills in nested objects and arrays, and so how deep
  /// [keyPaths] lists keys. It keeps both finite on a recursive schema.
  static const maxDepth = 6;

  /// A value for [schema] with every property filled in, down to [maxDepth].
  /// Enums take their last value, so a client that forces the first one is
  /// caught, and booleans take [flag]. A `oneOf` or `anyOf` takes the option
  /// numbered [option], or its last when it has fewer: see [optionCount].
  dynamic sample(dynamic schema,
      {bool flag = true, int option = 0, int depth = 0}) {
    final resolved = resolve(schema);
    if (resolved['enum'] case final List values) return values.last;
    if (resolved['oneOf'] ?? resolved['anyOf'] case final List options
        when options.isNotEmpty) {
      return sample(options[min(option, options.length - 1)],
          flag: flag, option: option, depth: depth);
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
        return depth > maxDepth
            ? []
            : [
                sample(resolved['items'],
                    flag: flag, option: option, depth: depth + 1)
              ];
      case 'object' || null when properties != null:
        final overrides = sampleOverrides[refName(schema)] ?? const {};
        return {
          if (depth <= maxDepth)
            for (final MapEntry(:key, :value) in properties.entries)
              key: overrides[key] ??
                  sample(value, flag: flag, option: option, depth: depth + 1),
        };
      case 'object':
        return <String, dynamic>{};
      default:
        return 'x';
    }
  }

  /// Every key of [schema], with nested keys as `parent.child` and keys of
  /// array items as `parent[].child`. Schemas for which [skip] is true are not
  /// descended into, and nor is anything below [maxDepth], which [sample]
  /// leaves out too. A `oneOf` or `anyOf` takes [option], as in [sample].
  Set<String> keyPaths(Map<String, dynamic> schema,
      {SkipSchema? skip, int option = 0, String prefix = '', int depth = 0}) {
    final paths = <String>{};
    if (depth > maxDepth) return paths;
    final properties =
        _shape(schema, option)['properties'] as Map<String, dynamic>?;
    for (final MapEntry(:key, value: property) in (properties ?? {}).entries) {
      final path = '$prefix$key';
      paths.add(path);
      final (child, suffix) =
          _child(property as Map<String, dynamic>, skip, option);
      if (child != null) {
        // As in [sample], an array is one level and its items another.
        paths.addAll(keyPaths(child,
            skip: skip,
            option: option,
            prefix: '$path$suffix.',
            depth: depth + (suffix.isEmpty ? 1 : 2)));
      }
    }
    return paths;
  }

  /// Compares the keys of [json] with those of [schema], descending the same
  /// way as [keyPaths]. When [schema] is an array, [json] is a list, and its
  /// first item is compared, under `[].`.
  ({Set<String> missing, Set<String> extra}) diffKeys(
      Map<String, dynamic> schema, dynamic json,
      {int option = 0, String prefix = ''}) {
    final missing = <String>{}, extra = <String>{};
    final shape = _shape(schema, option);
    if (shape['type'] == 'array') {
      return json is List && json.isNotEmpty
          ? diffKeys(shape['items'] as Map<String, dynamic>, json.first,
              option: option, prefix: '$prefix[].')
          : (missing: missing, extra: extra);
    }
    final properties = shape['properties'] as Map<String, dynamic>?;
    if (properties == null || json is! Map<String, dynamic>) {
      return (missing: missing, extra: extra);
    }

    for (final MapEntry(:key, value: property) in properties.entries) {
      final path = '$prefix$key';
      if (!json.containsKey(key)) {
        missing.add(path);
        continue;
      }
      final (child, suffix) =
          _child(property as Map<String, dynamic>, null, option);
      final value = json[key];
      final nested = suffix.isEmpty
          ? value
          : (value is List && value.isNotEmpty ? value.first : null);
      if (child != null && nested is Map<String, dynamic>) {
        final diff =
            diffKeys(child, nested, option: option, prefix: '$path$suffix.');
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
      Map<String, dynamic> property, SkipSchema? skip, int option) {
    var suffix = '';
    var target = property;
    if (_shape(property, option)['type'] == 'array') {
      target = _shape(property, option)['items'] as Map<String, dynamic>;
      suffix = '[]';
    }
    if (skip?.call(target) ?? false) return (null, suffix);
    final resolved = _shape(target, option);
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
