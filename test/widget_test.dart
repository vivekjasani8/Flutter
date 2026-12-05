import 'dart:convert';

import 'package:bead_bloom/app/app.dart';
import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/feedback.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'engine/helpers.dart';

Future<void> pumpApp(WidgetTester tester, MemoryStore store) async {
  tester.view.physicalSize = const Size(1170, 2532); // a 390x844 phone
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storeProvider.overrideWithValue(store),
        levelsProvider.overrideWithValue(sampleLevels()),
        feedbackProvider.overrideWithValue(const SilentFeedback()),
      ],
      child: const BeadBloomApp(),
    ),
  );
  // Let the Flame game load, then draw a frame.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pump(const Duration(milliseconds: 16));
}

/// The Journey node for level index [i] says [label] to screen readers.
void expectNode(WidgetTester tester, int i, String label) {
  final node = tester.getSemantics(find.byKey(Key('level-$i')));
  expect(node.label, startsWith(label)); // then the level's name
}

/// Pumps for a while. (pumpAndSettle never ends while the game loop runs.)
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a new player goes straight into level 1 with the tutorial', (
    tester,
  ) async {
    await pumpApp(tester, MemoryStore());
    expect(find.textContaining('Lv.1'), findsOneWidget);
    expect(find.text('Tap a bead to pick up its whole group.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('action-Hint')));
    await tester.pump();
    expect(
      find.text('Lift the pulsing beads, then tap storage.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3)); // message timer runs out

    // Back goes to the Journey: level 1 is current, level 2 locked.
    await tester.tap(find.byTooltip('Back to the Journey'));
    await tester.pumpAndSettle();
    expect(find.text('Bead Bloom'), findsOneWidget);
    expectNode(tester, 0, 'Level 1, play');
    expectNode(tester, 1, 'Level 2, locked');
    expect(find.byKey(const Key('coins')), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
  });

  testWidgets('a returning player lands on the Journey and resumes a game', (
    tester,
  ) async {
    final levels = sampleLevels();
    final player = PlayerData.newPlayer().copyWith(
      coins: 560,
      stars: {'c01_l01': 2},
      tutorialDone: true,
    );
    final inProgress = Puzzle.fromLevel(levels[1]);
    final h = inProgress.hint()!;
    inProgress.placeInStorage(inProgress.lift(h.tap.row, h.tap.col)!);
    final store = MemoryStore()
      ..data['player'] = jsonEncode(player.toJson())
      ..data['game.c01_l02'] = jsonEncode(inProgress.toJson());

    await pumpApp(tester, store);
    expectNode(tester, 0, 'Level 1, done');
    expectNode(tester, 1, 'Level 2, play');
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('560'), findsOneWidget);

    await tester.tap(find.byKey(const Key('level-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.textContaining('Lv.2'), findsOneWidget);
    expect(
      find.text('Welcome back! Your picture is just as you left it.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('tools: buy one, use one; settings are saved', (tester) async {
    final player = PlayerData.newPlayer().copyWith(
      stars: {'c01_l01': 3},
      tutorialDone: true,
    );
    final store = MemoryStore()..data['player'] = jsonEncode(player.toJson());
    await pumpApp(tester, store);
    await tester.tap(find.byKey(const Key('level-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.textContaining('Lv.2'), findsOneWidget);

    // The Magnet button opens the tool popup on the Magnet tab.
    await tester.tap(find.byKey(const Key('action-Magnet')));
    await settle(tester);
    expect(find.text('You have 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('buy-tool')));
    await settle(tester);
    expect(find.text('You have 4'), findsOneWidget);
    expect(find.text('Bought 1 Magnet.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('use-tool')));
    await settle(tester);
    expect(find.text('You have 4'), findsNothing, reason: 'popup closed');

    final saved = jsonDecode(store.data['player']!) as Map<String, Object?>;
    expect(saved['coins'], 500 - 150);
    expect((saved['tools']! as Map)['magnet'], 3, reason: '3 + 1 bought - 1');
    final game =
        jsonDecode(store.data['game.c01_l02']!) as Map<String, Object?>;
    expect(game['toolsUsed'], 1);

    // Settings: turn sound off; it is saved.
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tester.tap(find.text('Sound'));
    await settle(tester);
    expect(
      (jsonDecode(store.data['settings']!) as Map<String, Object?>)['sound'],
      isFalse,
    );
    expect(find.text('Restart level'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
  });
}
