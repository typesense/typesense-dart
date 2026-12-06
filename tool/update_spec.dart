/// Downloads the Typesense OpenAPI spec into `test/fixtures/openapi.yml`, and
/// records the upstream commit it came from on the first line.
///
/// ```sh
/// dart run tool/update_spec.dart          # latest master
/// dart run tool/update_spec.dart 4803377  # a commit, branch or tag
/// ```
///
/// The commit is resolved through the GitHub API, which allows 60 requests an
/// hour without a token. Set `GITHUB_TOKEN` to raise that.
library;

import 'dart:io';

import 'package:http/http.dart' as http;

const _repo = 'typesense/typesense-api-spec';
const _output = 'test/fixtures/openapi.yml';

Future<void> main(List<String> args) async {
  if (args.length > 1) {
    stderr.writeln('Usage: dart run tool/update_spec.dart [ref]');
    exit(64);
  }
  final ref = args.isEmpty ? 'master' : args.single;

  final token = Platform.environment['GITHUB_TOKEN'];
  final sha = await _get(
    'https://api.github.com/repos/$_repo/commits/$ref',
    headers: {
      'Accept': 'application/vnd.github.sha',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    },
  );
  final spec =
      await _get('https://raw.githubusercontent.com/$_repo/$sha/openapi.yml');

  File(_output).writeAsStringSync(
      '# Source: https://github.com/$_repo/blob/$sha/openapi.yml\n$spec');
  stdout.writeln('Wrote $_output from $_repo@$sha');
}

Future<String> _get(String url, {Map<String, String>? headers}) async {
  final response = await http.get(Uri.parse(url), headers: headers);
  if (response.statusCode != 200) {
    stderr.writeln('GET $url failed: ${response.statusCode}');
    if (response.statusCode == 403 || response.statusCode == 429) {
      stderr.writeln('This is likely the GitHub API rate limit. '
          'Set GITHUB_TOKEN and try again.');
    }
    exit(1);
  }
  return response.body;
}
