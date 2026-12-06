import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  final levels = sampleLevels();

  test('levels come in chapters of 10', () {
    expect(levels.length, greaterThanOrEqualTo(20));
    expect(levels.length % 10, 0);
  });

  for (final def in levels) {
    group('${def.id} ${def.name}', () {
      test('every colour gets exactly as many beads as cells', () {
        final beads = generateScramble(
          rows: def.height,
          cols: def.width,
          targets: def.targets(),
          seed: def.seed,
        );
        final targets = def.targets();
        final have = <int, int>{};
        for (var i = 0; i < beads.length; i++) {
          expect(beads[i] < 0, targets[i] < 0, reason: 'cell $i');
          if (beads[i] >= 0) have[beads[i]] = (have[beads[i]] ?? 0) + 1;
        }
        expect(have, def.colorCounts());
      });

      test('the same seed gives the same board; another seed does not', () {
        String snapshot(Puzzle p) => [
          for (var r = 0; r < p.rows; r++)
            for (var c = 0; c < p.cols; c++) p.colorAt(r, c),
        ].join(',');
        final a = Puzzle.fromLevel(def), b = Puzzle.fromLevel(def);
        expect(snapshot(a), snapshot(b));
        expect(
          snapshot(Puzzle.fromLevel(def, seed: def.seed + 1)),
          isNot(snapshot(a)),
        );
      });

      test('starts full, with storage empty and at most 5% home', () {
        final p = Puzzle.fromLevel(def);
        expect(p.emptyCount, 0);
        expect(p.storageBeads, isEmpty);
        expect(p.checkInvariants(), isEmpty);
        expect(p.lockedCount / p.cellCount, lessThanOrEqualTo(0.05));
      });

      test('the bot solves it and par matches the file', () {
        final result = solveWithBot(Puzzle.fromLevel(def));
        expect(result.solved, isTrue);
        expect(parFromBotTaps(result.taps), def.difficulty.parTaps);
      });
    });
  }
}
