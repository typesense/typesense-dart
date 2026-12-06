import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'spec.dart';

/// What closes a gap, by allowlist section.
const _howToFix = {
  'operations': 'implement it, and add its call to `calls` in registry.dart',
  'query_params': 'let the client call take and send them, and pass them '
      'from its `calls` entry in registry.dart',
  'query_extras': 'stop the client call sending them',
  'request_missing': 'make the request model send them',
  'request_extras': 'stop the request model sending them',
  'model_reads': 'make the model read them',
};

/// The known gaps between the client and the spec, by section and then by
/// operationId or check id.
class Allowlist {
  final String path;
  final Map<String, Map<String, Set<String>>> sections;

  Allowlist(this.path, this.sections);

  factory Allowlist.load(String path) {
    final document = plain(loadYaml(File(path).readAsStringSync())) as Map?;
    return Allowlist(path, {
      for (final MapEntry(key: section, value: entries)
          in (document ?? {}).entries)
        section as String: {
          for (final MapEntry(key: id, value: gaps)
              in ((entries as Map?) ?? {}).entries)
            id as String: switch (gaps) {
              List list => list.map((gap) => '$gap').toSet(),
              _ => {'not implemented'},
            },
        },
    });
  }

  /// Fails unless, in each section, the gaps found for [id] are exactly the
  /// allowlisted ones.
  void expectGaps(String id, Map<String, Set<String>> found) {
    final problems = <String>[];
    for (final MapEntry(key: section, value: gaps) in found.entries) {
      final allowed = sections[section]?[id] ?? const <String>{};
      final added = gaps.difference(allowed).toList()..sort();
      final fixed = allowed.difference(gaps).toList()..sort();
      if (added.isNotEmpty) {
        problems.add('$section > $id has new gaps: $added\n'
            '  To fix: ${_howToFix[section] ?? 'close them'}.\n'
            '  To leave them open: add them to $path with a comment saying '
            'why.');
      }
      if (fixed.isNotEmpty) {
        problems.add('$section > $id no longer has these gaps: $fixed\n'
            '  Remove them from $path.');
      }
    }
    if (problems.isNotEmpty) fail(problems.join('\n'));
  }
}
