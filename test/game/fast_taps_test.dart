// Many fast taps (docs/PLAN.md → Edge cases): taps, undo, hints, tools and
// pinches arriving at random moments, mid-flight as well as at rest, never
// lose or duplicate a bead, and the sprites always end where the model
// says.

import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';
import 'bead_game_test.dart' show expectSpritesMatchModel, runUntilIdle;

void main() {
  // A board wide enough to pinch-zoom.
  final level = sampleLevels().firstWhere((l) => l.width > 20);

  for (final seed in [1, 2, 3]) {
    testWithGame<BeadBoardGame>(
      'a storm of fast taps keeps every bead (seed $seed)',
      () => BeadBoardGame(level: level),
      (game) async {
        game.onGameResize(Vector2(390, 700));
        game.update(0);
        final rng = Xorshift32(seed);
        int pick(int n) => rng.nextU32() % n;
        final p = game.puzzle;
        final beads = p.beadCount;

        Offset somewhere() {
          final l = game.layout;
          return switch (pick(10)) {
            0 || 1 => l.slotCenter(pick(p.storageCapacity)),
            2 => l.expandRect?.center ?? l.slotsRect.center,
            _ => l.cellCenter(pick(p.rows), pick(p.cols)),
          };
        }

        for (var i = 0; i < 4000 && !p.isSolved; i++) {
          switch (pick(400)) {
            case < 8:
              game.undo();
            case < 16:
              game.showHint();
            case 16: // tools finish pictures fast, so they are rare
              game.useTool(ToolType.values[pick(ToolType.values.length)]);
            case < 40:
              game.handleScaleUpdate(
                factor: pick(2) == 0 ? 1.15 : 1 / 1.15,
                focal: game.layout.boardArea.center,
                delta: Offset(pick(21) - 10.0, pick(21) - 10.0),
              );
            case < 44:
              game.handleScaleEnd();
            default:
              game.handleTap(somewhere());
          }
          // Usually 0 to 25 ms before the next tap, so many land while
          // beads fly; now and then long enough for the board to settle.
          game.update(pick(8) == 0 ? 0.4 : pick(4) / 120);
          await Future<void>.delayed(Duration.zero);
          expect(p.checkInvariants(), isEmpty, reason: 'after step $i');
          expect(p.beadCount, beads);
        }
        await runUntilIdle(game);
        game.handleScaleEnd();
        game.update(0);
        expectSpritesMatchModel(game);
      },
    );
  }
}
