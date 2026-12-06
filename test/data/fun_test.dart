// Streak bonuses, brain levels and the level chest.
import 'dart:convert';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/meta/meta_rules.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:flutter_test/flutter_test.dart';

import 'meta_test.dart' show containerWith, day;

void main() {
  test('combo callouts and bonus', () {
    expect(
      [for (var c = 1; c <= 9; c++) comboWord(c)],
      [
        null, null, 'Nice!', null, 'Great!', null, null, 'Amazing!', null, //
      ],
    );
    expect(comboWord(12), 'Incredible!');
    expect(comboWord(20), 'Unstoppable!');
    expect(
      [
        for (final c in [0, 4, 5, 8, 13, 40]) comboBonus(c),
      ],
      [
        0, 0, 6, 15, 30, 30, //
      ],
    );
  });

  test('brain levels: one per chapter from chapter 2', () {
    final brain = [
      for (var i = 0; i < 80; i++)
        if (isBrainLevel(i)) i + 1,
    ];
    expect(brain, [17, 27, 37, 47, 57, 67, 77]);
    expect(brainTapLimit(40), 56);
    expect(brainTapLimit(41), 58, reason: 'rounded up');
  });

  test('level chest rewards: the same every time, coins and some tools', () {
    final rewards = [for (var i = 0; i < 60; i++) levelChestReward(i)];
    expect([
      for (var i = 0; i < 60; i++) levelChestReward(i).coins,
    ], rewards.map((r) => r.coins));
    for (final r in rewards) {
      expect(r.coins, inInclusiveRange(60, 150));
      expect(r.coins % 10, 0);
      expect(r.tools.values.fold(0, (a, b) => a + b), lessThanOrEqualTo(1));
    }
    final withTool = rewards.where((r) => r.tools.isNotEmpty).length;
    expect(withTool, inInclusiveRange(10, 30), reason: 'about one in three');
  });

  group('PlayerNotifier', () {
    test('a first clear pays the combo bonus and fills the chest', () {
      final c = containerWith(MemoryStore());
      final n = c.read(playerProvider.notifier);
      final coins = c.read(playerProvider).coins;

      final first = n.completeLevel('c01_l01', 3, bestCombo: 8);
      expect((first.coins, first.comboCoins, first.chestPoints), (85, 15, 1));
      // A replay: stars only, no bonus, no chest point.
      final replay = n.completeLevel('c01_l01', 3, bestCombo: 20);
      expect((replay.coins, replay.comboCoins, replay.chestPoints), (0, 0, 1));
      expect(c.read(playerProvider).coins, coins + 85);

      // Dailies count too, the first time.
      expect(n.completeDaily(day(1), bestCombo: 5), 106);
      expect(n.completeDaily(day(1), bestCombo: 5), 0);
      expect(c.read(playerProvider).chestPoints, 2);
    });

    test('the chest opens at 3 points and keeps any extra', () {
      final store = MemoryStore();
      final c = containerWith(store);
      final n = c.read(playerProvider.notifier);
      expect(n.openLevelChest(), isNull);
      expect(c.read(claimablesProvider).chest, isFalse);
      for (final id in ['c01_l01', 'c01_l02', 'c01_l03', 'c01_l04']) {
        n.completeLevel(id, 1);
      }
      expect(c.read(claimablesProvider).chest, isTrue);

      final before = c.read(playerProvider);
      final reward = n.openLevelChest()!;
      expect(reward.coins, levelChestReward(0).coins);
      final after = c.read(playerProvider);
      expect(after.coins, before.coins + reward.coins);
      expect((after.chestPoints, after.chestsOpened), (1, 1));
      expect(n.openLevelChest(), isNull);
      expect(c.read(claimablesProvider).chest, isFalse);

      // Saved.
      final saved = jsonDecode(store.read('player')!) as Map<String, Object?>;
      expect(saved['chest'], {'points': 1, 'opened': 1});
      expect(PlayerData.fromJson(saved).chestsOpened, 1);
    });

    test('an older save has an empty chest', () {
      final json = PlayerData.newPlayer().toJson()..remove('chest');
      final p = PlayerData.fromJson(json);
      expect((p.chestPoints, p.chestsOpened), (0, 0));
    });
  });
}
