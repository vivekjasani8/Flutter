import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plays 10,000 random games on random boards (random shapes, colours,
/// storage sizes) with a random player, and checks after every action that:
///
/// - no bead is created or destroyed and storage equals empty cells;
/// - storage stays settled and sorted in colour blocks;
/// - the player is never stuck (some action always makes progress);
/// - every game ends solved.
void main() {
  const games = 10000;

  test('$games random games keep every rule and never get stuck', () {
    final rng = Xorshift32(20261205);
    var totalActions = 0;
    for (var g = 0; g < games; g++) {
      final p = _randomPuzzle(rng, seed: g + 1);
      totalActions += _playRandomly(p, rng, game: g);
    }
    // Make sure the games were real games, not trivial ones.
    expect(totalActions, greaterThan(games * 5));
  });
}

Puzzle _randomPuzzle(Xorshift32 rng, {required int seed}) {
  final rows = rng.nextIntRange(2, 8), cols = rng.nextIntRange(2, 8);
  final colours = rng.nextIntRange(2, 5);
  final palette = [for (var i = 0; i < colours; i++) i * 2 + 1];
  final targets = [
    for (var i = 0; i < rows * cols; i++)
      rng.nextInt(100) < 15 ? -1 : palette[rng.nextInt(colours)],
  ];
  if (targets.every((t) => t < 0)) targets[0] = palette[0];
  final chunkMin = rng.nextIntRange(1, 5);
  final beads = generateScramble(
    rows: rows,
    cols: cols,
    targets: targets,
    seed: seed,
    chunkMin: chunkMin,
    chunkMax: chunkMin + rng.nextInt(8),
  );
  return Puzzle.fromColors(
    rows: rows,
    cols: cols,
    targets: targets,
    cellColors: beads,
    capacity: rng.nextIntRange(1, 12), // small storage: stress "full"
    seed: seed,
  );
}

int _playRandomly(Puzzle p, Xorshift32 rng, {required int game}) {
  final limit = p.cellCount * 20 + 50;
  var actions = 0;
  void check(String after) {
    final problems = p.checkInvariants();
    if (problems.isNotEmpty) {
      fail('Game $game, after $after: ${problems.join('; ')}');
    }
  }

  check('start');
  while (!p.isSolved) {
    if (actions++ > limit) fail('Game $game did not finish in $limit actions');

    // Unlocked beads, split by whether their colour has an empty target.
    final withTarget = <CellPos>[], any = <CellPos>[];
    for (var r = 0; r < p.rows; r++) {
      for (var c = 0; c < p.cols; c++) {
        if (p.beadAt(r, c) < 0 || p.isLocked(r, c)) continue;
        any.add(CellPos(r, c));
        if (p.targetsFor(p.colorAt(r, c)).isNotEmpty) {
          withTarget.add(CellPos(r, c));
        }
      }
    }
    // Never stuck: either a placement is possible or storage has room.
    if (withTarget.isEmpty && p.storageFree == 0) {
      fail('Game $game is stuck: no targets and storage full');
    }
    expect(p.hint(), isNotNull);

    // Now and then, use a tool.
    if (rng.nextInt(100) < 3) {
      switch (rng.nextInt(4)) {
        case 0:
          p.useMagnet(count: rng.nextIntRange(1, 6));
        case 1:
          p.useFlyBack();
          expect(p.storageBeads, isEmpty);
        case 2:
          p.useMagicBox();
        default:
          p.expandStorage(extra: 5);
      }
      check('a tool');
      continue;
    }

    final placeOnBoard =
        withTarget.isNotEmpty && (p.storageFree == 0 || rng.nextInt(100) < 85);
    final from = placeOnBoard
        ? withTarget[rng.nextInt(withTarget.length)]
        : any[rng.nextInt(any.length)];
    Selection? s = p.lift(from.row, from.col)!;
    if (placeOnBoard) {
      // Place, then keep placing leftovers while targets remain (rule 4).
      while (s != null && p.targetsFor(s.color).isNotEmpty) {
        final targets = p.targetsFor(s.color);
        final t = targets[rng.nextInt(targets.length)];
        final r = p.placeAt(s, t.row, t.col);
        expect(r.movedCount, greaterThan(0));
        check('placing');
        s = r.remaining;
        if (rng.nextBool()) break; // sometimes put the rest down
      }
    } else {
      final r = p.placeInStorage(s);
      expect(r.movedCount, greaterThan(0));
      check('storing');
    }
  }
  return actions;
}
