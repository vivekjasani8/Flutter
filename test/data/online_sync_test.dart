import 'dart:async';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/meta/meta_rules.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/repositories/player_repository.dart';
import 'package:bead_bloom/data/sync/online_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';

/// A server in memory. [behaviour] decides each completion's fate.
class FakeApi implements OnlineApi {
  FakeApi({this.serverNow});

  int? serverNow;
  final sent = <String>[];
  final behaviour = <String, Object>{}; // levelId -> error to throw
  var prizes = <Prize>[];

  @override
  Future<int> serverTime() async =>
      serverNow ?? DateTime.now().millisecondsSinceEpoch;

  @override
  Future<void> completeLevel(PendingCompletion c) async {
    final error = behaviour[c.levelId];
    if (error != null) throw error;
    sent.add(c.levelId);
  }

  @override
  Future<List<Prize>> claimInbox() async {
    final out = prizes;
    prizes = [];
    return out;
  }
}

PendingCompletion done(String id) =>
    PendingCompletion(levelId: id, taps: 20, toolsUsed: 0, durationMs: 90000);

void main() {
  test('ISO week ids match the server', () {
    expect(isoWeekId(DateTime.utc(2026, 12, 6, 23, 59)), '2026-W49');
    expect(isoWeekId(DateTime.utc(2026, 12, 7)), '2026-W50');
    expect(isoWeekId(DateTime.utc(2026, 1, 1, 12)), '2026-W01');
    expect(isoWeekId(DateTime.utc(2027, 1, 1, 12)), '2026-W53');
    expect([1, 2, 3, 5, 10, 50, 51].map(weeklyPrize), [
      2000, 1500, 1200, 900, 600, 200, 0, //
    ]);
  });

  test('play time is kept across sessions of a level', () async {
    final repo = PlayerRepository(MemoryStore());
    expect(repo.loadElapsed('c01_l02'), Duration.zero);
    await repo.saveElapsed('c01_l02', const Duration(seconds: 95));
    expect(repo.loadElapsed('c01_l02'), const Duration(seconds: 95));
    await repo.clearGame('c01_l02');
    expect(repo.loadElapsed('c01_l02'), Duration.zero);
  });

  group('OnlineSync', () {
    late FakeApi api;
    late CompletionQueue queue;
    Duration? offset;
    final prizes = <Prize>[];

    OnlineSync sync({DateTime Function()? deviceNow}) => OnlineSync(
      api: api,
      queue: queue,
      onClockOffset: (o) => offset = o,
      onPrizes: prizes.addAll,
      deviceNow: deviceNow,
    );

    setUp(() {
      api = FakeApi();
      queue = CompletionQueue(MemoryStore());
      offset = null;
      prizes.clear();
    });

    test(
      'catches a phone clock set a day ahead; ignores small drift',
      () async {
        final real = DateTime.utc(2026, 12, 6, 10);
        api.serverNow = real.millisecondsSinceEpoch;
        await sync(
          deviceNow: () => real.add(const Duration(days: 1)),
        ).syncClock();
        expect(offset!.inHours, -24);

        await sync(
          deviceNow: () => real.add(const Duration(seconds: 40)),
        ).syncClock();
        expect(offset, Duration.zero);
      },
    );

    test(
      'sends completions in order; drops refused ones; keeps the rest offline',
      () async {
        for (final id in ['a', 'b', 'c', 'd']) {
          await queue.add(done(id));
        }
        api.behaviour['b'] = RefusedError('Too few taps for this level.');
        api.behaviour['c'] = StateError('offline');
        final s = sync();
        await s.signedIn('me');
        expect(api.sent, ['a']);
        expect(queue.items.map((c) => c.levelId), [
          'c',
          'd',
        ], reason: 'b refused');

        api.behaviour.remove('c'); // back online
        await s.flush();
        expect(api.sent, ['a', 'c', 'd']);
        expect(queue.items, isEmpty);
      },
    );

    test('signed out: nothing is sent', () async {
      await queue.add(done('a'));
      final s = sync();
      await s.signedIn(null);
      await s.flush();
      expect(api.sent, isEmpty);
      expect(queue.items, hasLength(1));
    });

    test('claims prizes once', () async {
      api.prizes = [const Prize(coins: 1500, week: '2026-W49', rank: 2)];
      final s = sync();
      await s.signedIn('me');
      expect(prizes.single.coins, 1500);
      await s.claimPrizes();
      expect(prizes, hasLength(1));
    });
  });

  test(
    'wired into the app: clock, completions and prizes after sign-in',
    () async {
      final api = FakeApi(
        serverNow: DateTime.now()
            .subtract(const Duration(days: 2))
            .millisecondsSinceEpoch,
      )..prizes = [const Prize(coins: 2000, week: '2026-W49', rank: 1)];
      final store = MemoryStore();
      final auth = StreamController<String?>();
      addTearDown(auth.close);
      final c = ProviderContainer(
        overrides: [
          storeProvider.overrideWithValue(store),
          levelsProvider.overrideWithValue(sampleLevels()),
          onlineApiProvider.overrideWithValue(api),
          authUidProvider.overrideWith((ref) => auth.stream),
        ],
      );
      addTearDown(c.dispose);
      await c.read(completionQueueProvider).add(done('c01_l01'));
      final coins = c.read(playerProvider).coins;
      final sub = c.listen(onlineSyncProvider, (_, _) {});
      addTearDown(sub.close);

      auth.add('me');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // The phone is 2 days ahead of the server: "today" moves back.
      final today = c.read(clockProvider)();
      expect(DateTime.now().difference(today).inHours, closeTo(48, 1));
      expect(api.sent, ['c01_l01']);
      expect(c.read(completionQueueProvider).items, isEmpty);
      expect(c.read(playerProvider).coins, coins + 2000);
      expect(c.read(prizePopupsProvider).single.rank, 1);
    },
  );
}
