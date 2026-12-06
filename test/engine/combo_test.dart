// Placement streaks (combos) and brain levels' tap limits.
import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/play_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  /// A row of five colours, each bead one cell to the right of home. The
  /// stored purple bead waits for its cell (yellow sits on it).
  Puzzle row() => board(['RGBYP'], ['_RGBY'], storage: 'P');

  void place(Puzzle p, int fromCol, int toCol) {
    final s = p.lift(0, fromCol)!;
    p.placeAt(s, 0, toCol);
  }

  group('combo', () {
    test('placements in a row build it; a storage tap breaks it', () {
      final p = row();
      expect((p.combo, p.bestCombo), (0, 0));
      place(p, 1, 0);
      place(p, 2, 1);
      expect((p.combo, p.bestCombo), (2, 2));
      final before = p.copy();

      // Storing blue breaks the streak (it settles home at once).
      p.placeInStorage(p.lift(0, 3)!);
      expect((p.combo, p.bestCombo, p.placements), (0, 2, 3));
      expect(p.checkInvariants(), isEmpty);

      // Undo brings the streak back with the taps.
      p.restoreFrom(before);
      expect((p.combo, p.bestCombo, p.placements), (2, 2, 2));
      expect(p.checkInvariants(), isEmpty);
    });

    test('saved and restored with the game', () {
      final p = row();
      place(p, 1, 0);
      place(p, 2, 1);
      p.placeInStorage(p.lift(0, 3)!);
      place(p, 4, 3);
      final again = Puzzle.fromJson(p.toJson());
      expect((again.combo, again.bestCombo), (1, 2));
      expect(again.isSolved, isTrue);
    });

    test('an older save without the fields starts at zero', () {
      final json = row().toJson()
        ..remove('combo')
        ..remove('bestCombo');
      final p = Puzzle.fromJson(json);
      expect((p.combo, p.bestCombo, p.tapLimit), (0, 0, null));
    });

    test('placing stored beads by hand leaves it as it is', () {
      final p = board(['RG'], ['_R'], storage: 'G')..autoSettle = false;
      place(p, 1, 0);
      expect(p.combo, 1);
      p.placeAt(p.liftFromStorage(k('G'))!, 0, 1);
      expect((p.combo, p.placements, p.isSolved), (1, 1, true));
    });
  });

  group('tap limit', () {
    test('no limit by default', () {
      final p = row();
      expect((p.tapLimit, p.tapsLeft, p.outOfTaps), (null, null, false));
      p.addTaps(5); // nothing to raise
      expect(p.tapLimit, isNull);
    });

    test('placing and storing stop at the limit until more taps', () {
      final p = row()..tapLimit = 2;
      expect(p.tapsLeft, 2);
      place(p, 1, 0);
      place(p, 2, 1);
      expect((p.tapsLeft, p.outOfTaps), (0, true));

      // Lifting still works; moving doesn't.
      final blue = p.lift(0, 3)!;
      expect(() => p.placeAt(blue, 0, 2), throwsStateError);
      expect(() => p.placeInStorage(blue), throwsStateError);
      final c = PlayController(p);
      expect(c.tapCell(0, 3), isA<Lifted>());
      expect(c.tapCell(0, 2), isA<OutOfTaps>());
      expect(c.tapStorage(), isA<OutOfTaps>());
      expect(p.checkInvariants(), isEmpty);

      // Two more taps finish it (blue, then yellow; purple settles).
      p.addTaps(2);
      expect((p.tapLimit, p.tapsLeft, p.outOfTaps), (4, 2, false));
      expect(c.tapCell(0, 2), isA<Moved>());
      expect(c.tapCell(0, 4), isA<Lifted>());
      expect(c.tapCell(0, 3), isA<Moved>());
      expect(p.isSolved, isTrue);
      expect(p.outOfTaps, isFalse, reason: 'a finished picture is not stuck');
    });

    test('kept by saves; undo keeps bought taps', () {
      final p = row()..tapLimit = 3;
      final before = p.copy();
      place(p, 1, 0);
      p.addTaps(5);
      p.restoreFrom(before);
      expect((p.tapLimit, p.tapsLeft), (8, 8));
      expect(Puzzle.fromJson(p.toJson()).tapLimit, 8);
      expect(row().toJson().containsKey('tapLimit'), isFalse);
    });

    test('placing stored beads by hand is free', () {
      final p = board(['RG'], ['_R'], storage: 'G')
        ..autoSettle = false
        ..tapLimit = 1;
      place(p, 1, 0);
      expect(p.outOfTaps, isTrue);
      p.placeAt(p.liftFromStorage(k('G'))!, 0, 1);
      expect(p.isSolved, isTrue);
    });
  });
}
