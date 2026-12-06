// The board's streak events and brain levels' tap limit, in the game.
import 'package:bead_bloom/core/feedback.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';
import 'bead_game_test.dart' show expectSpritesMatchModel, runUntilIdle;

void main() {
  final level = sampleLevels().first;
  final combos = <int>[];
  var outOfTaps = 0;
  final solved = <LevelOutcome>[];
  setUp(() {
    combos.clear();
    outOfTaps = 0;
    solved.clear();
  });

  testWithGame<BeadBoardGame>(
    'the streak grows, breaks on storage, comes back with undo; out of '
    'taps asks the screen',
    () => BeadBoardGame(
      level: level,
      // Five colours in a row, each one cell right of home.
      puzzle: board(['RGBYP'], ['_RGBY'], storage: 'P'),
      feedback: const SilentFeedback(),
      events: GameEvents(
        onCombo: combos.add,
        onOutOfTaps: () => outOfTaps++,
        onSolved: solved.add,
      ),
    ),
    (game) async {
      game.update(0);
      final l = game.layout;
      Future<void> move(int fromCol, int toCol) async {
        game
          ..handleTap(l.cellCenter(0, fromCol))
          ..handleTap(l.cellCenter(0, toCol));
        await runUntilIdle(game);
      }

      await move(1, 0);
      await move(2, 1);
      expect(combos, [1, 2]);

      // Blue to storage: the streak breaks (blue settles home).
      game
        ..handleTap(l.cellCenter(0, 3))
        ..handleTap(l.slotCenter(0));
      await runUntilIdle(game);
      expect(combos, [1, 2, 0]);
      expect(game.undo(), isTrue);
      await runUntilIdle(game);
      expect(combos.last, 2);
      expectSpritesMatchModel(game);

      // A brain level out of taps: blue lifts but can't land.
      game.puzzle.tapLimit = game.puzzle.placements;
      game
        ..handleTap(l.cellCenter(0, 3))
        ..handleTap(l.cellCenter(0, 2));
      await runUntilIdle(game);
      expect(outOfTaps, 1);
      expect(game.puzzle.colorAt(0, 3), k('B'), reason: 'blue stays put');
      expect(game.statusText(), startsWith('No taps left'));

      // Two more taps finish it, with the best streak in the outcome.
      game.addTaps(2);
      game.handleTap(l.cellCenter(0, 2));
      await runUntilIdle(game);
      await move(4, 3);
      for (var i = 0; i < 240 && solved.isEmpty; i++) {
        game.update(1 / 60);
        await Future<void>.delayed(Duration.zero);
      }
      expect(game.puzzle.isSolved, isTrue);
      expect(combos.last, 4);
      expect(solved.single.bestCombo, 4);
      expect(outOfTaps, 1);
    },
  );
}
