import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the most important architecture rule: `lib/engine/` is pure Dart,
/// so the level validator CLI can run it with plain `dart`.
void main() {
  test('lib/engine has no Flutter or Flame imports', () {
    final dir = Directory('lib/engine');
    expect(dir.existsSync(), isTrue);
    final banned = RegExp(r'''import\s+['"]package:(flutter|flame)[/_a-z]*''');
    final offenders = <String>[];
    for (final file in dir.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      if (banned.hasMatch(file.readAsStringSync())) offenders.add(file.path);
    }
    expect(offenders, isEmpty, reason: 'Engine files must stay pure Dart');
  });
}
