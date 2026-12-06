import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'spec.dart';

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
        problems.add('$section > $id has new gaps. Fix them, or add them '
            'to $path: $added');
      }
      if (fixed.isNotEmpty) {
        problems.add('$section > $id no longer has these gaps. Remove them '
            'from $path: $fixed');
      }
    }
    if (problems.isNotEmpty) fail(problems.join('\n'));
  }
}
