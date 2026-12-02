@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('lib/ does not import dart:io, which web builds do not support', () {
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            RegExp('''^import ['"]dart:io['"]''', multiLine: true)
                .hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(offenders, isEmpty);
  });
}
