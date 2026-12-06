// Auto-fill off (Settings → Auto-fill from storage): stored beads wait until
// the player lifts them, and finished colours.
import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Red on the left, blue on the right. A stored blue bead has an empty
/// blue cell waiting; with auto-fill on it would have dropped in already.
Puzzle waiting() =>
    board(['RRB', 'RRB'], ['BR_', 'RR_'], storage: 'RB')..autoSettle = false;

void main() {
  group('auto-fill off', () {
    test('stored beads wait: the board is still consistent', () {
      final p = waiting();
      expect(p.checkInvariants(), isEmpty);
      expect(p.targetsFor(k('B')), const [CellPos(0, 2), CellPos(1, 2)]);
    });

    test('lifting a stored colour, then placing it, is not a tap', () {
      final p = waiting();
      final s = p.liftFromStorage(k('B'))!;
      expect(s.fromStorage, isTrue);
      expect(s.tapped, isNull);
      expect(s.size, 1);
      expect(p.liftFromStorage(k('G')), isNull, reason: 'none stored');

      final r = p.placeAt(s, 1, 2);
      expect(r.remaining, isNull);
      final move = r.batches.single.moves.single;
      expect(move.fromStorage, isTrue);
      expect(move.to, const CellPos(1, 2));
      expect(p.placements, 0, reason: 'auto-fill would have done it free');
      expect([for (final id in p.storageBeads) p.colorOfBead(id)], [k('R')]);
      expect(p.checkInvariants(), isEmpty);
    });

    test('a move frees a cell, but nothing drops in by itself', () {
      final p = waiting();
      // The blue bead on a red cell goes to the empty blue cell.
      final r = p.placeAt(p.lift(0, 0)!, 0, 2);
      expect(r.batches.map((b) => b.kind), [MoveKind.place]);
      expect(p.placements, 1);
      expect(p.isEmptyCell(0, 0), isTrue);
      expect(p.storageCountOf(k('R')), 1, reason: 'it waits in storage');
      expect(p.checkInvariants(), isEmpty);

      // Turned back on: the waiting beads drop in at once.
      p.autoSettle = true;
      final settled = p.settleNow();
      expect(settled.batches.single.kind, MoveKind.settle);
      expect(settled.batches.single.moves, hasLength(2));
      expect(p.storageBeads, isEmpty);
      expect(p.isSolved, isTrue);
      expect(p.checkInvariants(), isEmpty);
      expect(p.settleNow().isEmpty, isTrue, reason: 'nothing more fits');
    });

    test('leftover stored beads stay lifted, still in storage', () {
      final p = example()..autoSettle = false;
      // Three blue beads leave the yellow cells; no yellow drops in.
      p.placeAt(p.lift(1, 0)!, 1, 3);
      expect(p.storageCountOf(k('Y')), 6);
      expect(p.storageHint(), (k('Y'), const CellPos(0, 0)));

      final r = p.placeAt(p.liftFromStorage(k('Y'))!, 0, 0);
      final rest = r.remaining!;
      expect(rest.fromStorage, isTrue);
      expect(rest.size, 3);
      expect(p.isSelectionValid(rest), isTrue);
      expect(p.storageBeads.length, 3);
      expect(() => p.placeInStorage(rest), throwsArgumentError);
      expect(p.checkInvariants(), isEmpty);
      expect(p.storageHint(), isNull, reason: 'no yellow cell is empty');
    });

    test('a copy keeps the setting (undo)', () {
      expect(waiting().copy().autoSettle, isFalse);
    });
  });

  test('auto-fill on: no stored bead ever has a cell waiting', () {
    expect(example().storageHint(), isNull);
  });

  test('colours are done when every cell of theirs is home', () {
    final p = board(['RRG', 'BBG'], ['_RB', 'GBR'], storage: 'G');
    expect(p.colors, [k('R'), k('G'), k('B')]..sort());
    expect(p.isColorDone(k('R')), isFalse);
    expect(p.colorsLeft, 3);

    p.placeAt(p.lift(1, 2)!, 0, 0); // the last red bead goes home
    expect(p.isColorDone(k('R')), isTrue);
    expect(p.isColorDone(k('G')), isFalse);
    expect(p.colorsLeft, 2);
    expect(board(['RB'], ['RB']).colorsLeft, 0);
  });
}
