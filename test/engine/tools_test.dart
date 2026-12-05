import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('Fly Back empties storage and every stored bead ends up home', () {
    final p = example();
    final stored = p.storageBeads;
    final r = p.useFlyBack()!;
    expect(r.batches.first.kind, MoveKind.tool);
    expect(p.storageBeads, isEmpty);
    expect(p.emptyCount, 0);
    for (final id in stored) {
      final at = p.cellOfBead(id)!;
      expect(p.isLocked(at.row, at.col), isTrue, reason: 'bead $id');
    }
    expect(p.toolsUsed, 1);
    expect(p.checkInvariants(), isEmpty);
    expect(p.useFlyBack(), isNull, reason: 'nothing left to send');
  });

  test('Magic Box completes the colour with the most stored beads', () {
    final p = example(); // storage holds 6 yellow
    p.useMagicBox();
    for (var r = 0; r < p.rows; r++) {
      for (var c = 0; c < p.cols; c++) {
        if (p.targetAt(r, c) == k('Y')) expect(p.isLocked(r, c), isTrue);
      }
    }
    expect(p.checkInvariants(), isEmpty);
  });

  test('Magic Box with empty storage picks the colour with most work', () {
    final p = board(
      ['RRRB', 'BBBB'],
      ['BBBR', 'RRBB'],
    ); // 3 wrong of each colour
    expect(p.storageBeads, isEmpty);
    p.useMagicBox();
    expect(
      p.isSolved,
      isTrue,
      reason: 'completing one colour fixes the other too',
    );
    expect(p.checkInvariants(), isEmpty);
  });

  test('Magnet completes the requested number of cells, reproducibly', () {
    final level = sampleLevels()[4];
    final a = Puzzle.fromLevel(level), b = Puzzle.fromLevel(level);
    final before = a.lockedCount;
    final ra = a.useMagnet(count: 10)!, rb = b.useMagnet(count: 10)!;
    expect(a.lockedCount - before, greaterThanOrEqualTo(10));
    expect(
      [for (final m in ra.batches.first.moves) '${m.beadId}${m.to}'],
      [for (final m in rb.batches.first.moves) '${m.beadId}${m.to}'],
    );
    expect(a.checkInvariants(), isEmpty);
  });

  test('Expand adds 30 slots once per level', () {
    final p = example();
    expect(p.expandStorage(), isTrue);
    expect(p.storageCapacity, 60);
    expect(p.expandStorage(), isFalse);
    expect(p.storageCapacity, 60);
  });

  group('hint', () {
    test('points at the move that sends the most beads home', () {
      final h = example().hint()!;
      // Blue group to the nearer empty blue column (col 3), lifted from
      // the blue bead closest to it.
      expect(h.anchor, const CellPos(0, 3));
      expect(h.tap, const CellPos(0, 2));
      expect(h.beadsHome, 3);
    });

    test('says "use storage" when nothing has an empty target', () {
      final p = Puzzle.fromLevel(sampleLevels().first);
      final h = p.hint()!;
      expect(h.anchor, isNull);
      expect(p.lift(h.tap.row, h.tap.col), isNotNull);
    });

    test('is null once the picture is complete', () {
      final p = example();
      solveWithBot(p);
      expect(p.isSolved, isTrue);
      expect(p.hint(), isNull);
    });
  });
}
