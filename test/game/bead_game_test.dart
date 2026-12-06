import 'dart:ui';

import 'package:bead_bloom/core/feedback.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:bead_bloom/game/components/bead_sprite.dart';
import 'package:flame/game.dart' show Vector2;
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';
import 'frame_cost_test.dart' show fullBoard;

/// Runs frames until the beads stop moving.
Future<void> runUntilIdle(BeadBoardGame game) async {
  for (var i = 0; i < 1200; i++) {
    game.update(1 / 60);
    await Future<void>.delayed(Duration.zero); // let animation awaits resume
    if (!game.busy) {
      game.update(1 / 60);
      await Future<void>.delayed(Duration.zero);
      if (!game.busy) return;
    }
  }
  fail('the board never settled');
}

void expectNear(Offset a, Offset b) {
  expect((a - b).distance, lessThan(0.5), reason: '$a vs $b');
}

/// Every bead sprite rests where the model says the bead is, and stored
/// beads draw above the tray panel (not hidden under it).
void expectSpritesMatchModel(BeadBoardGame game) {
  for (var id = 0; id < game.puzzle.beadCount; id++) {
    final s = game.sprite(id);
    expectNear(s.center, game.restingCenter(id));
    if (game.puzzle.cellOfBead(id) == null && !s.isLifted) {
      expect(s.priority, BeadSprite.storedPriority, reason: 'bead $id');
    }
  }
}

void main() {
  final level = sampleLevels().first;
  final events = <String>[];
  final solved = <LevelOutcome>[];

  BeadBoardGame create({Puzzle? puzzle}) => BeadBoardGame(
    level: level,
    puzzle: puzzle ?? example(),
    events: GameEvents(
      onStatus: events.add,
      onMessage: events.add,
      onSolved: solved.add,
    ),
  );

  setUp(() {
    events.clear();
    solved.clear();
  });

  testWithGame<BeadBoardGame>('plays the agreed example to the end', create, (
    game,
  ) async {
    game.update(0); // first layout
    final l = game.layout;
    expectSpritesMatchModel(game);

    // Lift the blue block: 9 beads rise; status asks for a target.
    game.handleTap(l.cellCenter(1, 0));
    expect(game.controller.selection!.size, 9);
    expect(
      game.sprite(game.controller.selection!.beadIds.first).isLifted,
      isTrue,
    );
    expect(events.last, contains('Tap a circled cell'));

    // Place on the right-hand column: 3 fly, 6 stay lifted, yellows settle.
    game.handleTap(l.cellCenter(2, 5));
    expect(game.busy, isTrue);
    // The second target, tapped while beads fly: it waits for them to land
    // instead of being lost.
    game.handleTap(l.cellCenter(0, 3));
    expect(game.controller.selection!.size, 6, reason: 'not yet');
    await runUntilIdle(game);
    expect(game.controller.selection!.size, 3);
    expectSpritesMatchModel(game);

    // Storage for the last 3.
    game.handleTap(l.slotsRect.center);
    await runUntilIdle(game);
    expect(game.controller.selection, isNull);
    expect(game.puzzle.storageBeads, hasLength(3));
    expectSpritesMatchModel(game);

    // Yellow row home; stored blues drop in; the picture completes.
    game.handleTap(l.cellCenter(3, 0));
    game.handleTap(l.cellCenter(0, 2));
    await runUntilIdle(game);
    expect(game.puzzle.isSolved, isTrue);
    // The win showcase runs first: the picture grows to fill the screen
    // and the tray fades; only then is the level reported solved.
    for (var i = 0; i < 60 && solved.isEmpty; i++) {
      game.update(1 / 60);
      await Future<void>.delayed(Duration.zero);
    }
    expect(solved, isEmpty, reason: 'still showing the picture');
    expect(game.layout.showcase, greaterThan(0));
    for (var i = 0; i < 120 && solved.isEmpty; i++) {
      game.update(1 / 60);
      await Future<void>.delayed(Duration.zero);
    }
    expect(game.layout.showcase, 1);
    expect(game.layout.cell, game.layout.showcaseCell);
    expect(game.layout.cell, greaterThanOrEqualTo(l.baseCell));
    expect(game.layout.fullArea.contains(game.layout.gridRect.center), isTrue);
    expectSpritesMatchModel(game);
    expect(solved.single.taps, 4);
    expect(solved.single.stars, greaterThanOrEqualTo(1));

    // It still draws without errors at the end.
    final rec = PictureRecorder();
    game.render(Canvas(rec));
    rec.endRecording().dispose();
  });

  testWithGame<BeadBoardGame>(
    'while beads fly, a bead lifts at once and its target waits its turn',
    create,
    (game) async {
      game.update(0);
      final l = game.layout;
      game.handleTap(l.cellCenter(1, 0)); // the blue block
      game.handleTap(l.cellCenter(2, 5));
      await runUntilIdle(game);
      game.handleTap(l.cellCenter(0, 3));
      await runUntilIdle(game);
      game.handleTap(l.slotsRect.center); // the last 3 blues to storage
      expect(game.busy, isTrue);
      expect(game.controller.selection, isNull);

      // Nothing lifted, so this tap can only lift: answered at once.
      game.handleTap(l.cellCenter(3, 0));
      final yellows = game.controller.selection!;
      expect(game.sprite(yellows.beadIds.first).isLifted, isTrue);
      expect(game.waitingTaps, 0);

      // Its target waits for the blues to land; extra taps beyond three
      // are dropped, as before.
      game.handleTap(l.cellCenter(0, 2));
      expect(game.waitingTaps, 1);
      for (var i = 0; i < 4; i++) {
        game.handleTap(l.cellCenter(3, 0));
      }
      expect(game.waitingTaps, 3);
      expect(game.puzzle.isSolved, isFalse);
      await runUntilIdle(game);
      expect(game.waitingTaps, 0);
      expect(game.puzzle.isSolved, isTrue, reason: 'the yellows went home');
      expect(game.puzzle.checkInvariants(), isEmpty);
      expectSpritesMatchModel(game);
    },
  );

  testWithGame<BeadBoardGame>(
    'storage full shakes the group and offers Expand',
    () => create(
      puzzle: board(
        ['YYYBBB', 'YYYBBB', 'YYYBBB', 'BBBTTT'],
        ['BBB_B_', 'BBB_B_', 'BBB_B_', 'YYYTTT'],
        storage: 'YYYYYY',
        capacity: 6,
      ),
    ),
    (game) async {
      game.update(0);
      game.handleTap(game.layout.cellCenter(1, 0));
      game.handleTap(game.layout.slotsRect.center);
      expect(events.last, contains('Storage is full'));
      expect(game.controller.selection!.size, 9);

      game.handleTap(game.layout.expandRect!.center);
      expect(game.puzzle.storageCapacity, 36);
      expect(game.layout.expandRect, isNull, reason: 'Expand is once only');
      game.handleTap(game.layout.slotsRect.center);
      await runUntilIdle(game);
      expect(game.puzzle.storageFree, greaterThan(0));
      expect(game.puzzle.checkInvariants(), isEmpty);
      expectSpritesMatchModel(game);
    },
  );

  testWithGame<BeadBoardGame>(
    'a real level renders, and the hint points somewhere useful',
    () => BeadBoardGame(level: sampleLevels()[6]),
    (game) async {
      game.update(0);
      final rec = PictureRecorder();
      game.render(Canvas(rec));
      rec.endRecording().dispose();
      expect(game.showHint(), isTrue);
      expect(
        game.puzzle.hint()!.anchor,
        isNull,
        reason: 'the board starts full',
      );
    },
  );

  var tutorialDone = 0;
  final changed = <int>[];
  testWithGame<BeadBoardGame>(
    'the tutorial hand follows the rules, then hands over',
    () => BeadBoardGame(
      level: level,
      tutorial: true,
      events: GameEvents(
        onTutorialDone: () => tutorialDone++,
        onBoardChanged: (p) => changed.add(p.placements),
      ),
    ),
    (game) async {
      game.update(0);
      final l = game.layout;
      expect(game.statusText(), 'Tap a bead to pick up its whole group.');

      // Step 1: the hand points at the hint's bead.
      final hint = game.puzzle.hint()!;
      expectNear(
        game.tutorialTarget()!,
        l.cellCenter(hint.tap.row, hint.tap.col),
      );
      game.handleTap(l.cellCenter(hint.tap.row, hint.tap.col));

      // Step 2: a full board means no targets yet, so it points at storage.
      expect(game.controller.targets, isEmpty);
      expectNear(game.tutorialTarget()!, l.slotsRect.center);
      expect(game.statusText(), contains('Tap storage'));
      game.handleTap(game.tutorialTarget()!);
      expect(game.tutorialTarget(), isNull, reason: 'hidden while beads fly');
      await runUntilIdle(game);
      expect(changed, [1], reason: 'the move was handed over for saving');

      // Follow the hand until the tutorial ends.
      for (var i = 0; i < 20 && game.tutorialActive; i++) {
        game.handleTap(game.tutorialTarget()!);
        await runUntilIdle(game);
      }
      expect(game.tutorialActive, isFalse);
      expect(tutorialDone, 1);
      expect(game.puzzle.placements, BeadBoardGame.tutorialPlacements);
      expect(game.tutorialTarget(), isNull);
      expect(game.puzzle.checkInvariants(), isEmpty);
    },
  );

  final sounds = <String>[];
  testWithGame<BeadBoardGame>(
    'undo takes back one move; tools work and clear undo',
    () => BeadBoardGame(
      level: level,
      puzzle: example(),
      feedback: _RecordingFeedback(sounds),
    ),
    (game) async {
      game.update(0);
      final l = game.layout;
      expect(game.canUndo, isFalse);

      game.handleTap(l.cellCenter(1, 0));
      expect(game.canUndo, isFalse, reason: 'lifting is not a move');
      game.handleTap(l.cellCenter(2, 5));
      await runUntilIdle(game);
      expect(game.canUndo, isTrue);
      expect(game.puzzle.placements, 1);
      expect(sounds, containsAll(['lift', 'land', 'plink']));

      expect(game.undo(), isTrue);
      await runUntilIdle(game);
      expect(game.puzzle.placements, 0);
      expect(game.controller.selection, isNull);
      expect(game.canUndo, isFalse, reason: 'one step only');
      expectSpritesMatchModel(game);
      expect(game.puzzle.checkInvariants(), isEmpty);

      // Tools: Fly Back empties storage; tools can't be undone.
      game.handleTap(l.cellCenter(1, 0));
      game.handleTap(l.cellCenter(2, 5));
      await runUntilIdle(game);
      expect(game.canUseTool(ToolType.flyBack), isTrue);
      expect(game.useTool(ToolType.flyBack), isTrue);
      await runUntilIdle(game);
      expect(game.puzzle.storageBeads, isEmpty);
      expect(game.puzzle.toolsUsed, 1);
      expect(game.canUndo, isFalse);
      expect(game.canUseTool(ToolType.flyBack), isFalse);
      expect(game.useTool(ToolType.flyBack), isFalse);
      expect(sounds, contains('tool'));
      expectSpritesMatchModel(game);

      expect(game.useTool(ToolType.magicBox), isTrue);
      await runUntilIdle(game);
      // On this small board Magic Box may finish the picture; then Magnet
      // has nothing to do and must say so (so no tool is spent).
      final solved = game.puzzle.isSolved;
      expect(game.useTool(ToolType.magnet), !solved);
      await runUntilIdle(game);
      expect(game.puzzle.checkInvariants(), isEmpty);
      expectSpritesMatchModel(game);
    },
  );

  var expandAsked = 0;
  testWithGame<BeadBoardGame>(
    'Expand goes through the screen (which charges coins)',
    () => BeadBoardGame(
      level: level,
      puzzle: example(),
      events: GameEvents(onExpandRequested: () => expandAsked++),
    ),
    (game) async {
      game.update(0);
      game.handleTap(game.layout.expandRect!.center);
      expect(expandAsked, 1);
      expect(game.puzzle.storageCapacity, 30, reason: 'not until paid');
      expect(game.expandStorage(), isTrue);
      expect(game.puzzle.storageCapacity, 60);
    },
  );

  testWithGame<BeadBoardGame>(
    'zoomed in, a button can zoom back out to the whole board',
    () => BeadBoardGame(level: fullBoard()),
    (game) async {
      game.onGameResize(Vector2(390, 700));
      game.update(0);
      expect(game.zoomed.value, isFalse);

      game.handleScaleUpdate(
        factor: 3,
        focal: game.layout.boardArea.center,
        delta: Offset.zero,
      );
      game.handleScaleEnd();
      expect(game.zoomed.value, isTrue);
      expect(game.layout.clipped, isTrue);

      game.zoomOut();
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      expect(game.layout.zoom, 1);
      expect(game.zoomed.value, isFalse);
      expect(game.layout.clipped, isFalse);
      // The beads follow the board back.
      expectSpritesMatchModel(game);
    },
  );
}

class _RecordingFeedback implements GameFeedback {
  _RecordingFeedback(this.played);

  final List<String> played;

  @override
  void play(Sfx sfx, {int step = 0}) => played.add(sfx.name);

  @override
  void haptic(Haptic kind) {}
}
