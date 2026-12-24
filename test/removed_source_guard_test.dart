import 'dart:io';

import 'package:anilord/core/settings/removed_source_migration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CI guard passes on the repository', () async {
    final ProcessResult result = await Process.run('python3', <String>[
      'tools/check_removed_source.py',
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
  });

  test('CI guard fails when the removed id or class name returns', () async {
    final Directory temp = await Directory.systemTemp.createTemp('guard_');
    addTearDown(() => temp.delete(recursive: true));
    await File('${temp.path}/sample.dart').writeAsString(
      "const x = '$kRemovedSourceId';\nconst y = 'Cartoon' 'Catalogue';\n",
    );
    // The class name check must also catch a joined token.
    await File('${temp.path}/bad.dart')
        .writeAsString("const z = '${'Cartoon'}${'Catalogue'}';\n");
    final ProcessResult result = await Process.run('python3', <String>[
      'tools/check_removed_source.py',
      temp.path,
    ]);
    expect(result.exitCode, isNot(0));
    expect(result.stdout.toString(), contains('Removed-source guard failed'));
  });
}
