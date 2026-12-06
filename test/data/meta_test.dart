import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/meta/meta_rules.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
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

DateTime day(int d, {int month = 12}) => DateTime(2026, month, d, 10);

void main() {
  test('date keys', () {
    expect(dayKey(DateTime(2026, 3, 7)), '2026-03-07');
    expect(monthKey(DateTime(2026, 3, 7)), '2026-03');
    expect(daysInMonth(2026, 2), 28);
    expect(daysInMonth(2028, 2), 29);
  });

  group('check-in', () {
    test('7-day track; one claim a day; then it starts again', () {
      final c = containerWith(MemoryStore());
      final n = c.read(playerProvider.notifier);
      final rewards = [for (var d = 1; d <= 8; d++) n.claimCheckIn(day(d))!];
      expect(rewards.map((r) => r.coins), [
        100, 150, 100, 100, 100, 250, 200, 100, //
      ]);
      expect(rewards[2].tools[ToolType.magicBox], 1);
      expect(rewards[6].tools.values, everyElement(1));
      expect(n.claimCheckIn(day(8)), isNull, reason: 'once a day');
      final s = checkInStatus(c.read(playerProvider), day(8));
      expect(s.claimedToday, isTrue);
      expect(s.day, 0);
      expect(s.claimedDays, 1);
    });

    test('a missed day restarts the track at day 1', () {
      final c = containerWith(MemoryStore());
      final n = c.read(playerProvider.notifier);
      n.claimCheckIn(day(1));
      n.claimCheckIn(day(2));
      expect(checkInStatus(c.read(playerProvider), day(3)).day, 2);
      expect(checkInStatus(c.read(playerProvider), day(4)).day, 0);
      expect(n.claimCheckIn(day(4))!.coins, 100);
    });

    test('moving the clock back and forth pays nothing extra', () {
      final c = containerWith(MemoryStore());
      final n = c.read(playerProvider.notifier);
      expect(n.claimCheckIn(day(6))!.coins, 100); // day 1
      // Clock set back a day (by hand, or flying west): nothing to claim
      // until the clock passes the 6th again.
      expect(checkInStatus(c.read(playerProvider), day(5)).claimedToday, true);
      expect(n.claimCheckIn(day(5)), isNull);
      expect(n.claimCheckIn(day(1)), isNull);
      expect(n.claimCheckIn(day(6)), isNull, reason: 'back to the real day');
      // The next real day continues the track.
      expect(checkInStatus(c.read(playerProvider), day(7)).day, 1);
      expect(n.claimCheckIn(day(7))!.coins, 150); // day 2
    });

    test('works across month and year ends', () {
      final c = containerWith(MemoryStore());
      final n = c.read(playerProvider.notifier);
      n.claimCheckIn(DateTime(2026, 12, 31, 23));
      expect(checkInStatus(c.read(playerProvider), DateTime(2027)).day, 1);
    });
  });

  group('daily challenge', () {
    final pool = sampleLevels();

    test('same day, same puzzle; different days differ', () {
      final a = dailyLevel(day(5), pool), b = dailyLevel(day(5), pool);
      expect(a.toJson(), b.toJson());
      expect(a.id, 'daily-2026-12-05');
      final others = {for (var d = 1; d <= 10; d++) dailySeed(day(d))};
      expect(others.length, 10);
    });

    test('every daily level is solvable and has a par', () {
      for (var d = 1; d <= 31; d++) {
        final level = dailyLevel(day(d), pool);
        expect(level.difficulty.parTaps, greaterThan(0));
        expect(solveWithBot(Puzzle.fromLevel(level)).solved, isTrue);
      }
    });

    test('only today and earlier this month can be played', () {
      expect(canPlayDaily(day(5), day(5)), isTrue);
      expect(canPlayDaily(day(3), day(5)), isTrue);
      expect(canPlayDaily(day(6), day(5)), isFalse);
      expect(canPlayDaily(day(30, month: 11), day(5)), isFalse);
    });

    test('playing pays once per day; chests at 7, 15 and month end', () {
      final c = containerWith(MemoryStore());
      final n = c.read(playerProvider.notifier);
      final start = c.read(playerProvider).coins;
      expect(n.completeDaily(day(1)), 100);
      expect(n.completeDaily(day(1)), 0);
      for (var d = 2; d <= 7; d++) {
        n.completeDaily(day(d));
      }
      final p = c.read(playerProvider);
      expect(p.coins, start + 700);
      expect(claimableDailyChests(p, 2026, 12), [7]);
      expect(n.claimDailyChest(2026, 12, 7)!.coins, 300);
      expect(n.claimDailyChest(2026, 12, 7), isNull);
      expect(n.claimDailyChest(2026, 12, 15), isNull);
      expect(dailyChestDays(2026, 12), [7, 15, 31]);
      expect(
        dailyDayState(c.read(playerProvider), day(7), day(9)),
        DailyDay.done,
      );
      expect(
        dailyDayState(c.read(playerProvider), day(8), day(9)),
        DailyDay.missedButPlayable,
      );
      expect(
        dailyDayState(c.read(playerProvider), day(10), day(9)),
        DailyDay.future,
      );
    });
  });

  test('chapters group the levels; the gift opens once', () {
    final c = containerWith(MemoryStore());
    final chapters = c.read(chaptersProvider);
    expect(chapters.length, greaterThanOrEqualTo(2));
    expect(chapters.map((c) => c.levels.length), everyElement(10));
    expect(chapters.map((c) => c.number), [
      for (var i = 1; i <= chapters.length; i++) i,
    ]);
    expect(chapters.map((c) => c.first).take(2), [0, 10]);
    expect(chapters.first.name, 'First Blooms');
    expect(chapters[1].name, 'Fruit Garden');
    for (final ch in chapters) {
      expect(ch.levels.map((l) => l.chapter), everyElement(ch.number));
    }
    final first = chapters.first;
    final n = c.read(playerProvider.notifier);
    expect(n.claimChapterGift(first), isNull);
    for (final l in first.levels) {
      n.completeLevel(l.id, 3);
    }
    expect(c.read(claimablesProvider).chapterGifts, isTrue);
    final coins = c.read(playerProvider).coins;
    expect(n.claimChapterGift(first)!.coins, 200);
    expect(c.read(playerProvider).coins, coins + 200);
    expect(c.read(playerProvider).tools[ToolType.magnet], 5);
    expect(n.claimChapterGift(first), isNull);
    expect(n.claimChapterGift(chapters[1]), isNull, reason: 'not done yet');
  });

  test('trophies: progress, claim once', () {
    final c = containerWith(MemoryStore());
    final n = c.read(playerProvider.notifier);
    final chapters = c.read(chaptersProvider);
    final first = trophies.firstWhere((t) => t.id == 'firstPuzzle');
    final master = trophies.firstWhere((t) => t.id == 'beadMaster');
    expect(first.claimable(c.read(playerProvider), chapters), isFalse);
    n.completeLevel('c01_l01', 2);
    expect(c.read(claimablesProvider).trophies, isTrue);
    expect(n.claimTrophy(first, chapters), 50);
    expect(n.claimTrophy(first, chapters), isNull);
    expect(master.target(chapters), chapters.length);
    expect(master.progress(c.read(playerProvider), chapters), 0);
  });
}
