import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/play_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';

void main() {
  test('tap a bead lifts its group; tap the group again puts it down', () {
    final c = PlayController(example());
    final lifted = c.tapCell(1, 0);
    expect(lifted, isA<Lifted>());
    expect(c.selection!.size, 9);
    expect(c.targets, hasLength(6));

    final down = c.tapCell(2, 2); // another bead of the same lifted group
    expect(down, isA<PutDown>());
    expect(c.selection, isNull);
  });

  test('tap a different bead switches groups (rule 7)', () {
    final c = PlayController(example());
    c.tapCell(1, 0);
    final o = c.tapCell(3, 1) as Lifted;
    expect(o.putDown!.color, k('B'));
    expect(o.selection.color, k('Y'));
    expect(c.targets, isEmpty, reason: 'no empty yellow cells yet');
  });

  test('taps that do nothing say why', () {
    final c = PlayController(example());
    expect((c.tapCell(0, 4) as Ignored).reason, IgnoreReason.locked);
    expect((c.tapCell(0, 3) as Ignored).reason, IgnoreReason.nothingLifted);
    expect((c.tapStorage() as Ignored).reason, IgnoreReason.nothingLifted);
    c.tapCell(3, 0); // lift yellow: no yellow targets
    expect((c.tapCell(0, 3) as Ignored).reason, IgnoreReason.notATarget);
    expect((c.tapCell(9, 9) as Ignored).reason, IgnoreReason.nothingThere);
  });

  test('placing keeps the leftover beads lifted (rule 4)', () {
    final c = PlayController(example());
    c.tapCell(1, 0);
    final o = c.tapCell(2, 5) as Moved;
    expect(o.previous.size, 9);
    expect(o.result.batches.first.moves, hasLength(3));
    expect(c.selection!.size, 6);
  });

  test('storage full: nothing moves and the group stays lifted', () {
    final c = PlayController(
      board(
        ['YYYBBB', 'YYYBBB', 'YYYBBB', 'BBBTTT'],
        ['BBB_B_', 'BBB_B_', 'BBB_B_', 'YYYTTT'],
        storage: 'YYYYYY',
        capacity: 6,
      ),
    );
    c.tapCell(1, 0);
    expect(c.tapStorage(), isA<StorageFull>());
    expect(c.selection!.size, 9);
  });

  group('auto-fill off', () {
    test('a stored colour lifts; tapped again it goes back down', () {
      final p = board(['RRB', 'RRB'], ['BR_', 'RR_'], storage: 'RB')
        ..autoSettle = false;
      final c = PlayController(p);
      expect(c.tapStorage(), isA<Ignored>(), reason: 'no colour under it');

      expect(c.tapStorage(color: k('B')), isA<Lifted>());
      expect(c.selection!.fromStorage, isTrue);
      expect(c.targets, const [CellPos(0, 2), CellPos(1, 2)]);

      // Another stored colour: switch to it.
      final switched = c.tapStorage(color: k('R')) as Lifted;
      expect(switched.putDown!.color, k('B'));
      expect(c.selection!.color, k('R'));

      // The same colour again: back down.
      expect(c.tapStorage(color: k('R')), isA<PutDown>());
      expect(c.selection, isNull);

      // A bead on the board while stored beads are lifted: switch to it.
      c.tapStorage(color: k('B'));
      final onBoard = c.tapCell(0, 0) as Lifted;
      expect(onBoard.putDown!.fromStorage, isTrue);
      expect(c.selection!.fromStorage, isFalse);

      // Board beads lifted: a tap on storage stores them (rule 6).
      expect(c.tapStorage(color: k('B')), isA<Moved>());
    });

    test('auto-fill on: tapping a stored colour does nothing', () {
      final c = PlayController(example());
      expect(c.tapStorage(color: k('Y')), isA<Ignored>());
      expect(c.selection, isNull);
    });
  });
}
