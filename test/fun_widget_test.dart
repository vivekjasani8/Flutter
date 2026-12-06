// The level chest on the Journey, and a brain level's popup and chip.
import 'dart:convert';

import 'package:bead_bloom/core/meta/meta_rules.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'engine/helpers.dart';
import 'widget_test.dart';

MemoryStore _player({int chestPoints = 0, Map<String, int>? stars}) {
  final p = PlayerData.newPlayer().copyWith(
    coins: 500,
    stars: stars ?? {'c01_l01': 2},
    tutorialDone: true,
    checkInDay: 1,
    checkInLast: '2026-12-05', // checked in today: no popup
    chestPoints: chestPoints,
  );
  return MemoryStore()..data['player'] = jsonEncode(p.toJson());
}

void main() {
  testWidgets('a full level chest opens on the Journey', (tester) async {
    final store = _player(chestPoints: 3);
    await pumpApp(tester, store);
    expect(find.text('Open!'), findsOneWidget);
    await tester.tap(find.byKey(const Key('level-chest')));
    await settle(tester);
    await settle(tester);
    final coins = levelChestReward(0).coins;
    expect(find.text('+$coins'), findsWidgets);
    await tester.tap(find.byKey(const Key('chest-great')));
    await settle(tester);
    final saved = savedPlayer(store);
    expect(saved['coins'], 500 + coins);
    expect(saved['chest'], {'points': 0, 'opened': 1});
    expect(find.text('0/$chestGoal'), findsOneWidget);
  });

  testWidgets('a chest not yet full says how many pictures are left', (
    tester,
  ) async {
    await pumpApp(tester, _player(chestPoints: 1));
    await tester.tap(find.byKey(const Key('level-chest')));
    await settle(tester);
    expect(find.textContaining('Finish 2 more new pictures'), findsOneWidget);
  });

  testWidgets('a brain level shows its limit, then counts taps left', (
    tester,
  ) async {
    final levels = sampleLevels();
    await pumpApp(
      tester,
      _player(stars: {for (final l in levels.take(16)) l.id: 3}),
    );
    expect(find.byKey(const Key('brain-16')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('level-16')));
    await tester.tap(find.byKey(const Key('level-16')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await settle(tester);
    final limit = brainTapLimit(levels[16].difficulty.parTaps);
    expect(
      find.text('Finish this picture in $limit taps or fewer.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('brain-go')));
    await settle(tester);
    expect(find.text('$limit left'), findsOneWidget);
    // Leave the level: end the game loop before the test closes.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}
