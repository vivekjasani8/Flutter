import 'dart:convert';

import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('restoreFrom puts every bead back, keeping a bought Expand', () {
    final p = example();
    final before = p.copy();
    final beforeJson = jsonEncode(before.toJson());

    p.placeAt(p.lift(1, 0)!, 2, 5);
    p.expandStorage();
    expect(jsonEncode(p.toJson()), isNot(beforeJson));

    p.restoreFrom(before);
    expect(p.checkInvariants(), isEmpty);
    expect(p.placements, 0);
    expect(p.storageCapacity, 60, reason: 'Expand was paid for; it stays');
    for (var id = 0; id < p.beadCount; id++) {
      expect(p.cellOfBead(id), before.cellOfBead(id));
    }
    expect(p.storageBeads, before.storageBeads);

    // The game plays on normally after an undo.
    p.placeAt(p.lift(1, 0)!, 0, 3);
    expect(p.checkInvariants(), isEmpty);
  });

  test('restoreFrom refuses a snapshot of another game', () {
    final p = example();
    final other = Puzzle.fromLevel(sampleLevels().first);
    expect(() => p.restoreFrom(other), throwsArgumentError);
  });
}
