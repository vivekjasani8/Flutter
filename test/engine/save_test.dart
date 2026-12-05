import 'dart:convert';

import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  Puzzle midGame() {
    final p = Puzzle.fromLevel(sampleLevels()[3]);
    for (var i = 0; i < 4; i++) {
      final h = p.hint()!;
      final s = p.lift(h.tap.row, h.tap.col)!;
      final a = h.anchor;
      a == null ? p.placeInStorage(s) : p.placeAt(s, a.row, a.col);
    }
    p.expandStorage();
    p.useMagnet(count: 3);
    return p;
  }

  test('a saved game restores exactly and plays on identically', () {
    final p = midGame();
    final saved = jsonEncode(p.toJson());
    final q = Puzzle.fromJson(jsonDecode(saved) as Map<String, Object?>);
    expect(jsonEncode(q.toJson()), saved);
    expect(q.checkInvariants(), isEmpty);
    expect(q.levelId, p.levelId);

    // Same next actions, including the seeded Magnet, give the same result.
    p.useMagnet(count: 5);
    q.useMagnet(count: 5);
    solveWithBot(p);
    solveWithBot(q);
    expect(jsonEncode(q.toJson()), jsonEncode(p.toJson()));
  });

  test('copy is independent of the original', () {
    final p = midGame();
    final before = jsonEncode(p.toJson());
    solveWithBot(p.copy());
    expect(jsonEncode(p.toJson()), before);
  });

  group('damaged saves are refused', () {
    Map<String, Object?> save() =>
        jsonDecode(jsonEncode(midGame().toJson())) as Map<String, Object?>;

    test('unknown version', () {
      expect(
        () => Puzzle.fromJson({...save(), 'v': 99}),
        throwsFormatException,
      );
    });

    test('a bead in two places', () {
      final s = save();
      final cells = (s['cells']! as List<Object?>).cast<int>().toList();
      final first = cells.indexWhere((b) => b >= 0);
      final second = cells.indexWhere((b) => b >= 0, first + 1);
      cells[second] = cells[first];
      expect(
        () => Puzzle.fromJson({...s, 'cells': cells}),
        throwsFormatException,
      );
    });

    test('colours that no longer match the picture', () {
      final s = save();
      final colors = (s['colors']! as List<Object?>).cast<int>().toList();
      colors[0] = colors[0] == 0 ? 1 : 0;
      expect(
        () => Puzzle.fromJson({...s, 'colors': colors}),
        throwsFormatException,
      );
    });

    test('a missing field', () {
      expect(
        () => Puzzle.fromJson({...save()}..remove('storage')),
        throwsFormatException,
      );
    });
  });
}
