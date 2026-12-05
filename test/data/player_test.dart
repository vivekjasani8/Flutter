import 'dart:convert';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/economy.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/data/repositories/player_repository.dart';
import 'package:bead_bloom/engine/engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';

ProviderContainer containerWith(MemoryStore store) {
  final c = ProviderContainer(
    overrides: [
      storeProvider.overrideWithValue(store),
      levelsProvider.overrideWithValue(sampleLevels()),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  group('PlayerData', () {
    test('a new player gets 500 coins and 3 of each tool', () {
      final p = PlayerData.newPlayer();
      expect(p.coins, 500);
      expect(p.tools.values, everyElement(3));
      expect(p.stars, isEmpty);
      expect(p.tutorialDone, isFalse);
    });

    test('round-trips through JSON; missing fields get defaults', () {
      final p = PlayerData.newPlayer().copyWith(
        coins: 77,
        stars: {'c01_l01': 3},
        tutorialDone: true,
      );
      final back = PlayerData.fromJson(
        jsonDecode(jsonEncode(p.toJson())) as Map<String, Object?>,
      );
      expect(back.toJson(), p.toJson());
      final old = PlayerData.fromJson({'coins': 12});
      expect(old.coins, 12);
      expect(old.tools[ToolType.magnet], 3);
    });
  });

  test(
    'level rewards: first clear pays base + stars; replays pay new stars',
    () {
      expect(Economy.levelReward(stars: 3, previousBest: 0), 70);
      expect(Economy.levelReward(stars: 1, previousBest: 0), 50);
      expect(Economy.levelReward(stars: 3, previousBest: 1), 20);
      expect(Economy.levelReward(stars: 2, previousBest: 3), 0);
    },
  );

  group('PlayerNotifier', () {
    test('first launch saves a new player', () {
      final store = MemoryStore();
      final c = containerWith(store);
      expect(c.read(playerProvider).coins, 500);
      expect(store.read('player'), isNotNull);
      expect(c.read(progressProvider).isNewPlayer, isTrue);
    });

    test('completing levels pays coins, keeps best stars, and is saved', () {
      final store = MemoryStore();
      final c = containerWith(store);
      final n = c.read(playerProvider.notifier);

      final first = n.completeLevel('c01_l01', 2);
      expect(first.coins, 60);
      expect(first.firstClear, isTrue);
      final replay = n.completeLevel('c01_l01', 3);
      expect(replay.coins, 10);
      final worse = n.completeLevel('c01_l01', 1);
      expect(worse.coins, 0);
      expect(c.read(playerProvider).starsFor('c01_l01'), 3);
      expect(c.read(playerProvider).coins, 570);

      // A fresh start (app relaunch) reads the same save.
      final again = containerWith(store);
      expect(again.read(playerProvider).coins, 570);
      expect(again.read(progressProvider).isNewPlayer, isFalse);
    });
  });

  test('progress: next level unlocks when the one before is done', () {
    final c = containerWith(MemoryStore());
    var p = c.read(progressProvider);
    expect(p.currentIndex, 0);
    expect(p.isUnlocked(0), isTrue);
    expect(p.isUnlocked(1), isFalse);

    c.read(playerProvider.notifier).completeLevel('c01_l01', 1);
    p = c.read(progressProvider);
    expect(p.currentIndex, 1);
    expect(p.isUnlocked(1), isTrue);
    expect(p.isUnlocked(2), isFalse);
  });

  group('saved games', () {
    test('a game in progress resumes exactly', () {
      final repo = PlayerRepository(MemoryStore());
      final p = Puzzle.fromLevel(sampleLevels()[2]);
      final h = p.hint()!;
      p.placeInStorage(p.lift(h.tap.row, h.tap.col)!);
      repo.saveGame(p);

      final back = repo.loadGame('c01_l03')!;
      expect(jsonEncode(back.toJson()), jsonEncode(p.toJson()));
      expect(repo.loadGame('c01_l04'), isNull);
    });

    test('a damaged save is dropped and the level starts fresh', () {
      final store = MemoryStore()..data['game.c01_l03'] = '{"v":1,"oops":';
      final repo = PlayerRepository(store);
      expect(repo.loadGame('c01_l03'), isNull);
      expect(repo.hasGame('c01_l03'), isFalse);
    });
  });
}
