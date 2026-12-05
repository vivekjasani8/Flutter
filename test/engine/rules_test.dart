import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

const p0 = CellPos(0, 0);

void main() {
  test('the example board is consistent', () {
    expect(example().checkInvariants(), isEmpty);
  });

  group('rule 1: lift', () {
    test('lifts the whole connected group', () {
      final s = example().lift(1, 0)!;
      expect(s.size, 9);
      expect(s.color, k('B'));
      expect(s.tapped, const CellPos(1, 0));
    });

    test('connects beads that touch only at a corner (8 directions)', () {
      final p = board(['YB', 'BY'], ['BY', 'YB']);
      expect(p.lift(0, 0)!.size, 2);
    });

    test('ignores locked beads, empty cells and non-cells', () {
      final p = example();
      expect(p.lift(0, 4), isNull, reason: 'locked');
      expect(p.lift(0, 3), isNull, reason: 'empty');
      expect(p.lift(9, 9), isNull, reason: 'off the board');
      expect(board(['B.'], ['B.']).lift(0, 1), isNull, reason: 'no cell');
    });
  });

  test('rule 2: beads leave nearest-first from the tapped bead', () {
    final p = example();
    expect(cellsOf(p, p.lift(1, 0)!), const [
      CellPos(1, 0), // the tapped bead
      CellPos(0, 0), CellPos(1, 1), CellPos(2, 0), // distance 1
      CellPos(0, 1), CellPos(2, 1), // distance sqrt 2
      CellPos(1, 2), // distance 2
      CellPos(0, 2), CellPos(2, 2), // distance sqrt 5
    ]);
  });

  group('rule 3: placing', () {
    test('fills from the anchor; a filled column blocks the spread', () {
      final p = example();
      expect(p.regionFrom(2, 5, k('B')), const [
        CellPos(2, 5),
        CellPos(1, 5),
        CellPos(0, 5),
      ]);
      expect(p.regionFrom(1, 3, k('B')), const [
        CellPos(1, 3),
        CellPos(0, 3),
        CellPos(2, 3),
      ]);
    });

    test('spreads diagonally between empty cells', () {
      final p = board(
        ['BRR', 'RBR', 'YYB'],
        ['_RY', 'R_R', 'BBB'],
        storage: 'YR',
      );
      expect(p.checkInvariants(), isEmpty);
      final s = p.lift(2, 0)!;
      expect(s.size, 2, reason: 'the locked blue at (2,2) is not lifted');
      expect(p.regionFrom(0, 0, k('B')), const [p0, CellPos(1, 1)]);
      final r = p.placeAt(s, 0, 0);
      expect(r.remaining, isNull);
      expect(p.isLocked(0, 0) && p.isLocked(1, 1), isTrue);
      expect(p.checkInvariants(), isEmpty);
    });

    test('source bead k goes to region cell k', () {
      final p = example();
      final s = p.lift(1, 0)!;
      final first3 = s.beadIds.take(3).toList();
      final r = p.placeAt(s, 2, 5);
      final placed = r.batches.first;
      expect(placed.kind, MoveKind.place);
      expect([for (final m in placed.moves) m.beadId], first3);
      expect(
        [for (final m in placed.moves) m.to],
        const [CellPos(2, 5), CellPos(1, 5), CellPos(0, 5)],
      );
    });

    test('rejects a cell that is not an empty target of the colour', () {
      final p = example();
      final s = p.lift(1, 0)!;
      expect(p.canPlaceAt(s, 0, 4), isFalse);
      expect(() => p.placeAt(s, 0, 4), throwsArgumentError);
      expect(() => p.placeAt(s, 3, 3), throwsArgumentError);
    });
  });

  test('rules 4, 6, 8, 10: the full example game, step by step', () {
    final p = example();

    // Lift the blue block and place at the right-hand column.
    var r = p.placeAt(p.lift(1, 0)!, 2, 5);
    expect(r.batches.first.moves, hasLength(3));
    var rest = r.remaining!;
    expect(rest.size, 6, reason: 'rule 4: extras stay lifted');
    expect(rest.tapped, const CellPos(2, 0));
    // Rule 8: 3 stored yellows drop into the freed yellow cells.
    expect(r.batches.last.kind, MoveKind.settle);
    expect(
      [for (final m in r.batches.last.moves) m.to],
      const [CellPos(0, 0), CellPos(1, 0), CellPos(1, 1)],
    );
    expect(p.storageBeads, hasLength(3));
    expect(p.checkInvariants(), isEmpty);

    // Second target tap: the left-hand column.
    expect(p.targetsFor(k('B')), const [
      CellPos(0, 3),
      CellPos(1, 3),
      CellPos(2, 3),
    ]);
    r = p.placeAt(rest, 0, 3);
    rest = r.remaining!;
    expect(rest.size, 3);
    expect(p.storageBeads, isEmpty, reason: 'all yellows settled');
    expect(p.targetsFor(k('B')), isEmpty);

    // Rule 6: no blue targets left, so the last 3 go to storage.
    r = p.placeInStorage(rest);
    expect(r.remaining, isNull);
    expect(r.batches.single.kind, MoveKind.store);
    expect(p.storageBeads, hasLength(3));
    expect(p.emptyCount, 3);
    expect(p.checkInvariants(), isEmpty);

    // Lift the yellow row; placing it frees blue cells, storage drops in.
    r = p.placeAt(p.lift(3, 0)!, 0, 2);
    expect(r.batches.last.kind, MoveKind.settle);
    expect(r.batches.last.moves, hasLength(3));
    expect(p.isSolved, isTrue);
    expect(p.placements, 4);
    expect(p.checkInvariants(), isEmpty);
  });

  test('rule 6: storage takes only what fits; full storage moves nothing', () {
    final p = board(
      ['YYYBBB', 'YYYBBB', 'YYYBBB', 'BBBTTT'],
      ['BBB_B_', 'BBB_B_', 'BBB_B_', 'YYYTTT'],
      storage: 'YYYYYY',
      capacity: 7,
    );
    final r = p.placeInStorage(p.lift(1, 0)!);
    expect(r.batches.first.moves, hasLength(1), reason: 'only 1 slot free');
    expect(r.remaining!.size, 8);
    // Settle: the stored blue fits an empty blue cell, and the yellow cell
    // it left takes a stored yellow. Storage ends with 2 free slots.
    final settled = r.batches.last;
    expect(settled.kind, MoveKind.settle);
    expect(
      [for (final m in settled.moves) p.colorOfBead(m.beadId)],
      [k('B'), k('Y')],
    );
    expect(p.storageFree, 2);

    final full = board(
      ['YYYBBB', 'YYYBBB', 'YYYBBB', 'BBBTTT'],
      ['BBB_B_', 'BBB_B_', 'BBB_B_', 'YYYTTT'],
      storage: 'YYYYYY',
      capacity: 6,
    );
    final none = full.placeInStorage(full.lift(1, 0)!);
    expect(none.isEmpty, isTrue);
    expect(none.remaining!.size, 9, reason: 'still lifted');
    expect(full.placements, 0, reason: 'a move that does nothing is no tap');
  });

  test('rule 9: storage keeps colour blocks', () {
    final p = board(['YYBR'], ['____'], storage: 'YBYR');
    final colors = [for (final id in p.storageBeads) p.colorOfBead(id)];
    expect(colors, [k('Y'), k('Y'), k('B'), k('R')]);
  });

  test('a used selection goes stale and is refused', () {
    final p = example();
    final s = p.lift(1, 0)!;
    p.placeInStorage(p.lift(3, 0)!); // move other beads around
    p.placeAt(s, 2, 5);
    expect(p.isSelectionValid(s), isFalse);
    expect(() => p.placeAt(s, 0, 3), throwsStateError);
  });
}
