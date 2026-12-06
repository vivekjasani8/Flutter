import 'dart:typed_data';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/meta/meta_rules.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/features/share/share_picture.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';

DateTime now = DateTime(2026, 12, 6, 10);

ProviderContainer container([MemoryStore? store]) {
  final c = ProviderContainer(
    overrides: [
      storeProvider.overrideWithValue(store ?? MemoryStore()),
      levelsProvider.overrideWithValue(sampleLevels()),
      clockProvider.overrideWithValue(() => now),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

TaskDay today(ProviderContainer c) =>
    c.read(playerProvider).tasks.on(dayKey(now));

void main() {
  setUp(() => now = DateTime(2026, 12, 6, 10));

  test('six tasks worth 110 points; chests at 30, 60 and 100', () {
    expect(dailyTasks, hasLength(6));
    expect(dailyTasks.fold(0, (s, t) => s + t.points), 110);
    const t = TaskDay(day: 'x', pictures: 5, daily: true, checkIn: true);
    expect(taskPoints(t), 90);
    expect(claimableTaskChests(t), [30, 60]);
    expect(taskChestReward(100).tools.values, everyElement(1));
  });

  test('playing fills the tasks; chests open once', () {
    final c = container();
    final n = c.read(playerProvider.notifier);
    n.completeLevel('c01_l01', 3);
    expect(today(c).pictures, 1);
    n.claimCheckIn(now);
    expect(today(c).checkIn, isTrue);
    n.completeDaily(now);
    expect(today(c).daily, isTrue);
    expect(today(c).pictures, 2);
    n.completeDaily(now); // a replay still counts as a picture
    expect(today(c).pictures, 3);
    n.completeDaily(DateTime(2026, 12, 2)); // an earlier day's puzzle
    expect(today(c).pictures, 4);
    for (final tool in ToolType.values) {
      n.useTool(tool);
    }
    expect(today(c).tools, hasLength(3));
    n.recordShare();
    // 10 (1 picture) + 20 + 10 + 10 + 10 = 60 so far.
    expect(taskPoints(today(c)), 60);
    expect(c.read(claimablesProvider).tasks, isTrue);

    final coins = c.read(playerProvider).coins;
    expect(n.claimTaskChest(30)!.coins, 100);
    expect(n.claimTaskChest(30), isNull, reason: 'once a day');
    expect(n.claimTaskChest(100), isNull, reason: 'not enough points');
    expect(n.claimTaskChest(60)!.tools[ToolType.magnet], 1);
    expect(c.read(playerProvider).coins, coins + 300);
    expect(c.read(claimablesProvider).tasks, isFalse);
  });

  test('a new day starts from zero', () {
    final store = MemoryStore();
    final c = container(store);
    c.read(playerProvider.notifier).completeLevel('c01_l01', 2);
    expect(today(c).pictures, 1);
    now = DateTime(2026, 12, 7, 0, 5);
    expect(today(c).pictures, 0);
    expect(taskPoints(today(c)), 0);
    c.read(playerProvider.notifier).completeLevel('c01_l02', 2);
    expect(today(c).pictures, 1);
    expect(c.read(playerProvider).tasks.day, '2026-12-07');
  });

  test('setting the clock back keeps the day instead of a fresh one', () {
    final c = container();
    final n = c.read(playerProvider.notifier);
    for (final id in ['c01_l01', 'c01_l02', 'c01_l03']) {
      n.completeLevel(id, 2);
    }
    n.claimCheckIn(now);
    n.completeDaily(now);
    final points = taskPoints(today(c));
    final chests = claimableTaskChests(today(c));
    expect(chests, isNotEmpty);
    for (final p in chests) {
      expect(n.claimTaskChest(p), isNotNull);
    }
    // A day back: the tasks don't start over, so the chests can't be
    // filled and opened a second time.
    now = DateTime(2026, 12, 5, 10);
    expect(taskPoints(today(c)), points);
    expect(claimableTaskChests(today(c)), isEmpty);
    for (final p in chests) {
      expect(n.claimTaskChest(p), isNull);
    }
    n.completeLevel('c01_l04', 2);
    expect(c.read(playerProvider).tasks.day, '2026-12-06');
    // The real next day does start over.
    now = DateTime(2026, 12, 7, 10);
    expect(taskPoints(today(c)), 0);
  });

  test('a shared picture is a real PNG of the finished art', () async {
    final png = await renderPicturePng(sampleLevels()[4], size: 200);
    expect(
      png.sublist(0, 8),
      Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
    );
  });
}
