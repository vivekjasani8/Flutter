import 'dart:async';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/data/sync/save_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';

/// A cloud in memory. [offline] makes loads fail like a dead network.
class FakeCloud implements CloudSaveStore {
  final saves = <String, PlayerData>{};
  final uploads = <PlayerData>[];
  bool offline = false;

  @override
  Future<PlayerData?> load(String uid) async {
    if (offline) throw StateError('offline');
    return saves[uid];
  }

  @override
  Future<void> save(String uid, PlayerData player) async {
    uploads.add(player);
    saves[uid] = player;
  }
}

PlayerData player({int levels = 0, int updatedAt = 1, bool tutorial = true}) =>
    PlayerData.newPlayer().copyWith(
      stars: {for (var i = 0; i < levels; i++) 'c01_l0$i': 2},
      tutorialDone: tutorial,
      updatedAt: updatedAt,
    );

Future<void> tick([int ms = 30]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('chooseSave', () {
    test('no cloud save: keep (and upload) the local one', () {
      expect(chooseSave(player(levels: 2), null), SaveChoice.keepLocal);
    });

    test('a fresh install takes the cloud progress', () {
      final fresh = PlayerData.newPlayer().copyWith(updatedAt: 99);
      expect(chooseSave(fresh, player(levels: 5)), SaveChoice.useCloud);
    });

    test('both played: more levels wins, then the newer save', () {
      expect(
        chooseSave(
          player(levels: 3, updatedAt: 9),
          player(levels: 5, updatedAt: 2),
        ),
        SaveChoice.useCloud,
      );
      expect(
        chooseSave(
          player(levels: 5, updatedAt: 1),
          player(levels: 3, updatedAt: 9),
        ),
        SaveChoice.keepLocal,
      );
      expect(
        chooseSave(
          player(levels: 3, updatedAt: 9),
          player(levels: 3, updatedAt: 1),
        ),
        SaveChoice.keepLocal,
      );
      expect(
        chooseSave(
          player(levels: 3, updatedAt: 1),
          player(levels: 3, updatedAt: 9),
        ),
        SaveChoice.useCloud,
      );
      expect(
        chooseSave(player(updatedAt: 4), player(updatedAt: 4)),
        SaveChoice.same,
      );
    });
  });

  group('SaveSync', () {
    late FakeCloud cloud;
    late PlayerData local;
    PlayerData? restored;

    SaveSync sync() => SaveSync(
      store: cloud,
      readPlayer: () => local,
      restore: (p) => restored = local = p,
      debounce: const Duration(milliseconds: 10),
    );

    setUp(() {
      cloud = FakeCloud();
      local = player(levels: 2, updatedAt: 5);
      restored = null;
    });

    test('first sign-in uploads the local save', () async {
      final s = sync();
      await s.signedIn('u1');
      expect(s.reconciled, isTrue);
      expect(cloud.uploads.single.updatedAt, 5);
    });

    test(
      'changes are batched into one upload, and only real changes',
      () async {
        final s = sync();
        await s.signedIn('u1');
        cloud.uploads.clear();
        for (var i = 6; i < 10; i++) {
          local = local.copyWith(updatedAt: i);
          s.playerChanged();
        }
        expect(cloud.uploads, isEmpty, reason: 'waits for the debounce');
        await tick();
        expect(cloud.uploads.single.updatedAt, 9);
        s.flush();
        expect(cloud.uploads, hasLength(1), reason: 'nothing new to upload');
      },
    );

    test('a new phone gets its progress back', () async {
      cloud.saves['u1'] = player(levels: 7, updatedAt: 3);
      local = PlayerData.newPlayer().copyWith(updatedAt: 50);
      final s = sync();
      await s.signedIn('u1');
      expect(restored!.levelsDone, 7);
      s.playerChanged();
      await tick();
      expect(cloud.uploads, isEmpty, reason: 'not sent straight back');
    });

    test('cloud unreachable: nothing is overwritten; it tries again', () async {
      cloud.offline = true;
      cloud.saves['u1'] = player(levels: 9, updatedAt: 3);
      final s = sync();
      await s.signedIn('u1');
      expect(s.reconciled, isFalse);
      s.playerChanged();
      await tick();
      expect(cloud.uploads, isEmpty);
      expect(cloud.saves['u1']!.levelsDone, 9);

      cloud.offline = false;
      s.playerChanged();
      await tick();
      expect(s.reconciled, isTrue);
      expect(restored!.levelsDone, 9, reason: 'the cloud had more progress');
    });

    test('signed out: nothing is uploaded', () async {
      final s = sync();
      await s.signedIn(null);
      s.playerChanged();
      s.flush();
      await tick();
      expect(cloud.uploads, isEmpty);
    });
  });

  test('wired into the app: playing uploads the save after sign-in', () async {
    final cloud = FakeCloud();
    final auth = StreamController<String?>();
    addTearDown(auth.close);
    final c = ProviderContainer(
      overrides: [
        storeProvider.overrideWithValue(MemoryStore()),
        levelsProvider.overrideWithValue(sampleLevels()),
        cloudSaveStoreProvider.overrideWithValue(cloud),
        authUidProvider.overrideWith((ref) => auth.stream),
      ],
    );
    addTearDown(c.dispose);
    // Riverpod pauses providers nobody listens to; the app watches it.
    final sub = c.listen(saveSyncProvider, (_, _) {});
    addTearDown(sub.close);
    final sync = sub.read()!;
    auth.add('player-1');
    await tick();
    expect(sync.uid, 'player-1');
    expect(cloud.uploads, hasLength(1), reason: 'first sign-in uploads');

    c.read(playerProvider.notifier).completeLevel('c01_l01', 3);
    await tick(3200); // the real debounce is 3 seconds
    expect(cloud.saves['player-1']!.starsFor('c01_l01'), 3);
  });
}
