import 'dart:collection';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:typesense/typesense.dart';

import 'registry.dart';
import 'spec.dart';

/// Runs [call] for [op] against a fake server and returns the request it sent.
/// Fails, with what the call threw, if it sent none. [flag] and [option] are
/// passed to [Spec.sample] for the request and response bodies.
Future<http.Request> send(Spec spec, Operation op, Call call,
    {bool flag = true, int option = 0}) async {
  http.Request? sent;
  final client = Client(Configuration(
    'xyz',
    nodes: {
      Node(
        Protocol.http,
        'localhost',
        port: 8108,
        client: MockClient((request) async {
          sent ??= request;
          return http.Response(
            responseBodies[Op.values.asNameMap()[op.id]] ??
                json.encode(op.sampleResponse(spec, option: option)),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    },
    numRetries: 0,
  ));

  Object? error;
  StackTrace? stack;
  try {
    await call(client, op.sampleQuery(spec),
        op.sampleBody(spec, flag: flag, option: option));
  } catch (e, s) {
    // Once the request is sent, only it matters: a response the client cannot
    // parse is not drift in what it sends.
    error = e;
    stack = s;
  }
  return sent ??
      fail('${op.id}: the call in registry.dart sent no request'
          '${option == 0 ? '' : ' for option ${option + 1} of a oneOf in the '
              'request body. A call must send each option, with the client '
              'method for that shape'}. It threw: $error\n$stack');
}

/// How a query param value goes over the wire: once, with the items of a
/// list joined by commas.
String queryValue(Object? value) => value is List ? value.join(',') : '$value';

/// Whether [sent], every value a request gave a query param, is [value] sent
/// the way [queryValue] says.
bool sentAs(List<String>? sent, Object? value) =>
    sent != null && sent.length == 1 && sent.single == queryValue(value);

/// Drops the paths whose parent is in [paths] too: when `embed` is missing,
/// `embed.from` adds nothing.
Set<String> outermost(Set<String> paths) => {
      for (final path in paths)
        if (!paths.any((other) =>
            path.startsWith('$other.') || path.startsWith('$other[].')))
          path,
    };

/// A map that records the keys read from it with `[]`, and from maps nested
/// in it.
///
/// Only a lookup counts as a read. Checking a key with [containsKey], or
/// iterating the map, as `Map.from` does when a model copies it, reads
/// nothing. Values handed out by iteration are wrapped too, so lookups on maps
/// nested inside a copy are still recorded. Lookups on the copy itself cannot
/// be seen, so a nested schema that a model copies needs its own read check.
class ReadRecorder extends MapBase<String, dynamic> {
  final Map<String, dynamic> _map;
  final Set<String> _reads;
  final String _prefix;

  ReadRecorder(this._map, this._reads, [this._prefix = '']);

  @override
  dynamic operator [](Object? key) {
    if (!_map.containsKey(key)) return null;
    _reads.add('$_prefix$key');
    return _wrap(key as String);
  }

  /// The value of [key], with maps wrapped to record reads under its path.
  dynamic _wrap(String key) {
    final path = '$_prefix$key';
    return switch (_map[key]) {
      Map<String, dynamic> map => ReadRecorder(map, _reads, '$path.'),
      List list => [
          for (final item in list)
            item is Map<String, dynamic>
                ? ReadRecorder(item, _reads, '$path[].')
                : item,
        ],
      final value => value,
    };
  }

  @override
  bool containsKey(Object? key) => _map.containsKey(key);

  @override
  void forEach(void Function(String key, dynamic value) action) {
    for (final key in _map.keys) {
      action(key, _wrap(key));
    }
  }

  @override
  Iterable<MapEntry<String, dynamic>> get entries =>
      _map.keys.map((key) => MapEntry(key, _wrap(key)));

  @override
  Iterable<dynamic> get values => _map.keys.map(_wrap);

  @override
  Map<K2, V2> map<K2, V2>(
          MapEntry<K2, V2> Function(String key, dynamic value) convert) =>
      Map.fromEntries(entries.map((e) => convert(e.key, e.value)));

  @override
  void operator []=(String key, dynamic value) => _map[key] = value;

  @override
  void clear() => _map.clear();

  @override
  Iterable<String> get keys => _map.keys;

  @override
  dynamic remove(Object? key) => _map.remove(key);
}
