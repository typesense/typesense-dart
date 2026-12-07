import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'spec.dart';

/// For each allowlist section: what a gap means, and what closes it.
/// `{schema}` is replaced by the spec schema of the request, when known.
const _sections = {
  'operations': (
    problem: 'has no client call',
    fix: 'implement it, and add its call to `calls` in registry.dart',
  ),
  'query_params': (
    problem: 'cannot send these query params',
    fix: 'let the client method take and send them, and pass them from its '
        '`calls` entry in registry.dart',
  ),
  'query_extras': (
    problem: 'sends query params the spec does not list',
    fix: 'stop the client method sending them',
  ),
  'request_missing': (
    problem: 'does not send these body keys',
    fix: 'make the request model send them. It is the model its `calls` '
        'entry in registry.dart builds, for spec schema {schema}',
  ),
  'request_extras': (
    problem: 'sends body keys the spec does not list',
    fix: 'stop the request model sending them. It is the model its `calls` '
        'entry in registry.dart builds, for spec schema {schema}',
  ),
  'model_reads': (
    problem: 'does not read these keys',
    fix: 'make the model\'s fromJson/fromMap read them',
  ),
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
            id as String: switch ((section, gaps)) {
              ('operations', null) => {'not implemented'},
              ('operations', _) => throw FormatException(
                  '$path: "operations: $id" takes no value. '
                  'Write it as "$id:" alone.'),
              // It would allow no gaps, so it could never be reported stale.
              (_, []) => throw FormatException(
                  '$path: "$section: $id" lists no keys. Delete the entry.'),
              (_, List list) => list.map((gap) => '$gap').toSet(),
              _ => throw FormatException(
                  '$path: "$section: $id" must be a list of keys, such as '
                  '"$id: [key]", even for one key.'),
            },
        },
    });
  }

  /// Fails unless, in each section, the gaps found for [id] are exactly the
  /// allowlisted ones. [label] names [id] in messages, and [schema] is the
  /// spec schema of the request body, if any.
  void expectGaps(String id, Map<String, Set<String>> found,
      {String? label, String? schema}) {
    final problems = <String>[];
    for (final MapEntry(key: section, value: gaps) in found.entries) {
      final allowed = sections[section]?[id] ?? const <String>{};
      final added = gaps.difference(allowed);
      final fixed = allowed.difference(gaps);
      final (:problem, :fix) = _sections[section]!;

      if (added.isEmpty && fixed.isEmpty) continue;

      final name = label ?? id;
      final lines = [
        if (added.isNotEmpty) ...[
          '$name $problem'
              '${section == 'operations' ? '' : ': ${_list(added)}'}',
          '  To fix: ${fix.replaceAll('{schema}', schema ?? '?')}.',
        ],
        if (fixed.isNotEmpty)
          section == 'operations'
              ? '$name now has a client call.'
              : '$name has closed these $section gaps: ${_list(fixed)}',
        // One entry, matching exactly the gaps found, whichever way they
        // changed.
        if (gaps.isEmpty)
          '  Delete its entry from $section in $path.'
        else ...[
          switch ((added.isEmpty, allowed.isEmpty)) {
            (true, _) => '  Change its entry in $path to:',
            (false, true) => '  To leave it open, put this in $path, with a '
                'comment saying why:',
            (false, false) => '  To leave the new gaps open, change its entry '
                'in $path to this, with a comment saying why:',
          },
          _entry(section, id, gaps),
        ],
      ];
      problems.add(lines.join('\n'));
    }
    if (problems.isNotEmpty) fail(problems.join('\n\n'));
  }

  static String _list(Set<String> keys) => (keys.toList()..sort()).join(', ');

  /// An allowlist entry, in YAML, indented to quote in a message.
  static String _entry(String section, String id, Set<String> gaps) {
    final lines = [
      '$section:',
      if (section == 'operations')
        '  $id:'
      else ...[
        '  $id:',
        for (final gap in gaps.toList()..sort()) '    - $gap',
      ],
    ];
    return lines.map((line) => '      $line').join('\n');
  }
}
