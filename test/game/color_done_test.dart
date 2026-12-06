// The colour-done wave, and auto-fill off (lifting beads from the tray).
import 'package:bead_bloom/core/feedback.dart';
import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';
import 'bead_game_test.dart' show expectSpritesMatchModel, runUntilIdle;

class _Sounds implements GameFeedback {
  final played = <Sfx>[];

  @override
  void play(Sfx sfx, {int step = 0}) => played.add(sfx);

  @override
  void haptic(Haptic kind) {}
}

void main() {
  final level = sampleLevels().first;

  /// Three colours. The red bead on a green cell has one empty red cell
  /// waiting; a stored green bead drops in when that bead leaves.
  Puzzle threeColours() => board(['RRG', 'BBG'], ['_RB', 'GBR'], storage: 'G');

  final done = <(int, int)>[];
  final solved = <LevelOutcome>[];
  final sounds = _Sounds();
  setUp(() {
    done.clear();
    solved.clear();
    sounds.played.clear();
  });

  testWithGame<BeadBoardGame>(
    'finishing a colour runs a wave over its beads; the last one is the win',
    () => BeadBoardGame(
      level: level,
      puzzle: threeColours(),
      feedback: sounds,
      events: GameEvents(
        onColorDone: (color, left) => done.add((color, left)),
        onSolved: solved.add,
      ),
    ),
    (game) async {
      game.update(0);
      final l = game.layout;
      final red = [
        for (var id = 0; id < game.puzzle.beadCount; id++)
          if (game.puzzle.colorOfBead(id) == k('R')) id,
      ];

      // The last red bead goes home.
      game.handleTap(l.cellCenter(1, 2));
      game.handleTap(l.cellCenter(0, 0));
      for (var i = 0; i < 120 && done.isEmpty; i++) {
        game.update(1 / 60);
        await Future<void>.delayed(Duration.zero);
      }
      expect(done, [(k('R'), 2)]);
      expect(sounds.played, contains(Sfx.done));

      // Every red bead lights up in turn, and stays in the batched draw
      // (once the bead that just landed has finished its squash).
      final lit = <int>{};
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
        for (final id in red) {
          if (game.sprite(id).shining) lit.add(id);
          if (i >= 12) expect(game.sprite(id).still, isTrue);
        }
      }
      expect(lit, red.toSet());
      await runUntilIdle(game);
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      expect(red.where((id) => game.sprite(id).shining), isEmpty);
      expect(done, hasLength(1), reason: 'green is not done yet');

      // Blue to storage, then green home: green and blue finish together
      // with the picture, so the win celebrates them instead.
      game.handleTap(l.cellCenter(0, 2));
      game.handleTap(l.slotsRect.center);
      await runUntilIdle(game);
      game.handleTap(l.cellCenter(1, 0));
      game.handleTap(l.cellCenter(0, 2));
      await runUntilIdle(game);
      for (var i = 0; i < 200 && solved.isEmpty; i++) {
        game.update(1 / 60);
        await Future<void>.delayed(Duration.zero);
      }
      expect(game.puzzle.isSolved, isTrue);
      expect(solved, hasLength(1));
      expect(done, hasLength(1));
    },
  );

  testWithGame<BeadBoardGame>(
    'auto-fill off: tap a colour in storage, then a circled cell',
    () => BeadBoardGame(
      level: level,
      puzzle: board(['RRB', 'RRB'], ['BR_', 'RR_'], storage: 'RB'),
      autoFill: false,
    ),
    (game) async {
      game.update(0);
      final l = game.layout;
      expect(game.autoFill, isFalse);
      expect(game.puzzle.storageBeads, hasLength(2), reason: 'not settled');
      expect(game.statusText(), contains('Tap them in storage'));

      // Storage is red, then blue. Tap the blue bead: it lifts.
      game.handleTap(l.slotCenter(1));
      final s = game.controller.selection!;
      expect(s.fromStorage, isTrue);
      expect(s.color, k('B'));
      expect(game.sprite(s.beadIds.single).isLifted, isTrue);
      expect(game.statusText(), contains('picked up from storage'));

      // The hint points at stored beads first.
      expect(game.showHint(), isTrue);

      // A circled cell: it flies there, and it isn't a tap.
      game.handleTap(l.cellCenter(1, 2));
      await runUntilIdle(game);
      expect(game.puzzle.colorAt(1, 2), k('B'));
      expect(game.puzzle.placements, 0);
      expect(game.puzzle.storageBeads, hasLength(1));
      expectSpritesMatchModel(game);
      expect(game.puzzle.checkInvariants(), isEmpty);

      // Turned on mid-level: the stored red bead has no cell yet; once the
      // blue bead on a red cell moves, red drops in by itself again.
      game.autoFill = true;
      await runUntilIdle(game);
      expect(game.puzzle.storageBeads, hasLength(1));
      game.handleTap(l.cellCenter(0, 0));
      game.handleTap(l.cellCenter(0, 2));
      await runUntilIdle(game);
      expect(game.puzzle.isSolved, isTrue);
    },
  );

  testWithGame<BeadBoardGame>(
    'a game saved with auto-fill off settles at once when it is on',
    () => BeadBoardGame(
      level: level,
      puzzle: board(['RRB', 'RRB'], ['BR_', 'RR_'], storage: 'RB'),
    ),
    (game) async {
      game.update(0);
      expect(game.puzzle.storageBeads, hasLength(1));
      expect(game.puzzle.colorAt(0, 2), k('B'));
      expectSpritesMatchModel(game);
      expect(game.puzzle.checkInvariants(), isEmpty);
    },
  );

  testWithGame<BeadBoardGame>(
    'auto-fill turned on mid-level drops the waiting beads in',
    () => BeadBoardGame(
      level: level,
      puzzle: board(['RRB', 'RRB'], ['BR_', 'RR_'], storage: 'RB'),
      autoFill: false,
    ),
    (game) async {
      game.update(0);
      game.handleTap(game.layout.slotCenter(1)); // blue, lifted
      game.autoFill = true;
      expect(game.controller.selection, isNull, reason: 'put back down');
      await runUntilIdle(game);
      expect(game.puzzle.storageBeads, hasLength(1));
      expect(game.puzzle.colorAt(0, 2), k('B'));
      expectSpritesMatchModel(game);
      expect(game.puzzle.checkInvariants(), isEmpty);
    },
  );
}
