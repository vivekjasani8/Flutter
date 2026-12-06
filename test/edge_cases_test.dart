// Edge cases from docs/PLAN.md → Phase 7: the app closed or the level left
// at awkward moments.
import 'dart:convert';

import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test.dart';

BeadBoardGame boardOf(WidgetTester tester) => tester
    .widget<GameWidget<BeadBoardGame>>(find.byType(GameWidget<BeadBoardGame>))
    .game!;

/// Plays with the hints until the move that completes the picture has
/// been made. Returns at once after it: the beads are still flying and the
/// win zoom hasn't started.
Future<void> playToTheLastMove(WidgetTester tester, BeadBoardGame g) async {
  for (var moves = 0; moves < 400; moves++) {
    final h = g.puzzle.hint()!;
    final lifted = g.controller.selection?.beadIds ?? const <int>[];
    if (!lifted.contains(g.puzzle.beadAt(h.tap.row, h.tap.col))) {
      g.handleTap(g.layout.cellCenter(h.tap.row, h.tap.col));
    }
    final a = h.anchor;
    g.handleTap(
      a == null ? g.layout.slotsRect.center : g.layout.cellCenter(a.row, a.col),
    );
    if (g.puzzle.isSolved) return;
    while (g.busy) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
  fail('the hints never finished the picture');
}

Map<String, Object?> playerJson(MemoryStore store) =>
    jsonDecode(store.data['player']!) as Map<String, Object?>;

void main() {
  testWidgets('leaving during the win zoom keeps the win', (tester) async {
    final store = returningPlayer(coins: 100, checkedInToday: true);
    await pumpApp(tester, store);
    await openLevel(tester, 1);
    final g = boardOf(tester);
    await playToTheLastMove(tester, g);

    // The last beads are still flying: the player taps Back at once.
    await tester.tap(find.byTooltip('Back to the Journey'));
    await settle(tester);
    expect(find.text('Picture complete!'), findsNothing);

    final player = playerJson(store);
    expect((player['stars']! as Map)['c01_l02'], greaterThan(0));
    expect(player['coins'], greaterThan(100));
    expect(store.data['game.c01_l02'], isNull, reason: 'the board is done');
    expectNode(tester, 2, 'Level 3, play'); // the Journey moved on
  });

  testWidgets('the app closing mid-win keeps the win', (tester) async {
    final store = returningPlayer(coins: 100, checkedInToday: true);
    await pumpApp(tester, store);
    await openLevel(tester, 1);
    await playToTheLastMove(tester, boardOf(tester));

    // The app is killed: no more frames, no popup, nothing after this.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect((playerJson(store)['stars']! as Map)['c01_l02'], greaterThan(0));

    // Opened again: level 2 is done and level 3 is next.
    await pumpApp(tester, store);
    expectNode(tester, 2, 'Level 3, play');
  });

  testWidgets('a move is saved before its beads land', (tester) async {
    final store = returningPlayer(checkedInToday: true);
    await pumpApp(tester, store);
    await openLevel(tester, 1);
    final g = boardOf(tester);
    final h = g.puzzle.hint()!;
    g.handleTap(g.layout.cellCenter(h.tap.row, h.tap.col));
    final a = h.anchor;
    g.handleTap(
      a == null ? g.layout.slotsRect.center : g.layout.cellCenter(a.row, a.col),
    );
    expect(g.busy, isTrue, reason: 'beads in the air');
    final saved = store.data['game.c01_l02'];
    expect(saved, isNotNull);

    // Killed mid-flight, opened again: the level resumes after the move.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    await pumpApp(tester, store);
    await openLevel(tester, 1);
    expect(
      find.text('Welcome back! Your picture is just as you left it.'),
      findsOneWidget,
    );
    expect(jsonEncode(boardOf(tester).puzzle.toJson()), saved);
  });
}
