import 'dart:ui';

import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:bead_bloom/game/components/bead_sprite.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';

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
    game.handleTap(l.cellCenter(0, 3)); // ignored while beads fly
    await runUntilIdle(game);
    expect(game.controller.selection!.size, 6);
    expectSpritesMatchModel(game);

    // Second target, then storage for the last 3.
    game.handleTap(l.cellCenter(0, 3));
    await runUntilIdle(game);
    game.handleTap(l.slotsRect.center);
    await runUntilIdle(game);
    expect(game.controller.selection, isNull);
    expect(game.puzzle.storageBeads, hasLength(3));
    expectSpritesMatchModel(game);

    // Yellow row home; stored blues drop in; the picture completes.
    game.handleTap(l.cellCenter(3, 0));
    game.handleTap(l.cellCenter(0, 2));
    await runUntilIdle(game);
    for (var i = 0; i < 60; i++) {
      game.update(1 / 60);
      await Future<void>.delayed(Duration.zero);
    }
    expect(game.puzzle.isSolved, isTrue);
    expectSpritesMatchModel(game);
    expect(solved.single.taps, 4);
    expect(solved.single.stars, greaterThanOrEqualTo(1));

    // It still draws without errors at the end.
    final rec = PictureRecorder();
    game.render(Canvas(rec));
    rec.endRecording().dispose();
  });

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
      final hint = game.showHint();
      expect(hint, isNotNull);
      expect(hint!.anchor, isNull, reason: 'the board starts full');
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
}
