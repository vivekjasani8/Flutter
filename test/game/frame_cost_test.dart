// What a frame costs on the biggest board: on a low-end phone each draw
// call is expensive, so a 32×32 board must not draw bead by bead or cell by
// cell (docs/PLAN.md → Rendering notes). Every bead is still drawn exactly
// once per frame.
import 'dart:typed_data';
import 'dart:ui';

import 'package:bead_bloom/core/theme/tokens.dart';
import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records what one frame draws instead of drawing it.
class FrameCounter implements Canvas {
  FrameCounter(this.beadAtlas);

  /// The image every bead comes from.
  final Image beadAtlas;
  final calls = <String, int>{};
  int beads = 0;
  int _saves = 1;

  /// Draw calls (save, clip and transform calls are not draws).
  int get draws => calls.entries
      .where((e) => e.key.startsWith('draw'))
      .fold(0, (sum, e) => sum + e.value);

  @override
  dynamic noSuchMethod(Invocation call) {
    final name = call.memberName.toString().split('"')[1];
    calls[name] = (calls[name] ?? 0) + 1;
    final args = call.positionalArguments;
    switch (name) {
      case 'drawRawAtlas' when args[0] == beadAtlas:
        beads += (args[2] as Float32List).length ~/ 4;
      case 'drawImageRect' when args[0] == beadAtlas:
        beads++;
      case 'save' || 'saveLayer':
        _saves++;
      case 'restore':
        _saves--;
      case 'getSaveCount':
        return _saves;
    }
    return null;
  }
}

/// A full 32×32 picture: 1,024 beads in ten colours, the biggest board.
LevelDef fullBoard() {
  const keys = ['R', 'O', 'Y', 'G', 'B', 'P', 'M', 'C', 'T', 'S'];
  return LevelDef.fromJson({
    'id': 'full32',
    'name': 'Full board',
    'chapter': 1,
    'w': 32,
    'h': 32,
    'seed': 7,
    'palette': keys,
    'rows': [
      for (var r = 0; r < 32; r++)
        [for (var c = 0; c < 32; c++) keys[(r ~/ 3 + c ~/ 5) % 10]].join(),
    ],
  });
}

FrameCounter frame(BeadBoardGame game) {
  game.update(1 / 60);
  final counter = FrameCounter(game.art.atlas);
  game.render(counter);
  return counter;
}

void main() {
  final level = fullBoard();

  testWithGame<BeadBoardGame>(
    'a 32×32 board costs about a dozen draws a frame, whatever happens',
    () => BeadBoardGame(level: level),
    (game) async {
      game.onGameResize(Vector2(390, 700));
      game.update(0);
      final beads = game.puzzle.beadCount;
      expect(beads, 1024);

      // At rest: one call for every bead, one for every cell.
      var f = frame(game);
      expect(f.beads, beads);
      expect(f.draws, lessThanOrEqualTo(14), reason: '${f.calls}');
      expect(f.calls['drawImageRect'], isNull);

      // A lifted group draws itself; the rest stay in one call.
      game.handleTap(game.layout.cellCenter(0, 0));
      final lifted = game.controller.selection!.size;
      for (var i = 0; i < 10; i++) {
        game.update(1 / 60);
      }
      f = frame(game);
      expect(f.beads, beads);
      expect(f.calls['drawImageRect'], lifted);
      expect(f.draws, lessThanOrEqualTo(16 + 2 * lifted));

      // Mid-flight into storage: still every bead once.
      game.handleTap(game.layout.slotsRect.center);
      for (var i = 0; i < 6; i++) {
        game.update(1 / 60);
      }
      f = frame(game);
      expect(f.beads, beads);
      expect(f.draws, lessThanOrEqualTo(16 + lifted));

      // Settled: stored beads join the second batch.
      for (var i = 0; i < 120 && game.busy; i++) {
        game.update(1 / 60);
        await Future<void>.delayed(Duration.zero);
      }
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      expect(game.puzzle.storageBeads, isNotEmpty);
      f = frame(game);
      expect(f.beads, beads);
      expect(f.draws, lessThanOrEqualTo(14), reason: '${f.calls}');

      // Pinch-zoomed in: the cells are rebuilt, still one call.
      game.handleScaleUpdate(
        factor: 2,
        focal: game.layout.boardArea.center,
        delta: Offset.zero,
      );
      f = frame(game);
      expect(f.beads, beads);
      expect(f.draws, lessThanOrEqualTo(14), reason: '${f.calls}');
      game.handleScaleEnd();

      // Colour-blind mode adds one call for the cells' symbols.
      game.symbols = true;
      f = frame(game);
      expect(f.beads, beads);
      expect(f.draws, lessThanOrEqualTo(15), reason: '${f.calls}');

      // Dark mode: outlines instead of shadows, the same cost.
      game.palette = AppPalette.dark;
      f = frame(game);
      expect(f.beads, beads);
      expect(f.draws, lessThanOrEqualTo(15), reason: '${f.calls}');
    },
  );
}
