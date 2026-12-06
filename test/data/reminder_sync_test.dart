import 'dart:async';
import 'dart:convert';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/data/sync/reminder_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../engine/helpers.dart';

/// The phone's notification permission and installation ID.
class FakePush implements PushService {
  /// What the player answers when asked.
  bool answer = true;
  bool granted = false;
  int prompts = 0;
  String? fid = 'fid-1';
  final ids = StreamController<String>.broadcast();

  @override
  Future<bool> allowed({required bool ask}) async {
    if (ask) {
      prompts++;
      granted = answer;
    }
    return granted;
  }

  @override
  Future<String?> installationId() async => fid;

  @override
  Stream<String> get idChanges => ids.stream;

  @override
  Stream<String> get openedRoutes => const Stream.empty();
}

class FakeReminders implements ReminderStore {
  final saved = <String, ReminderInfo>{};
  int writes = 0;

  @override
  Future<void> save(String uid, ReminderInfo info) async {
    writes++;
    saved[uid] = info;
  }

  @override
  Future<void> remove(String uid) async {
    writes++;
    saved.remove(uid);
  }
}

void main() {
  var now = DateTime(2026, 12, 6, 10);
  late FakePush push;
  late FakeReminders online;
  late MemoryStore local;
  late bool wanted;
  late ReminderSync sync;

  setUp(() {
    now = DateTime(2026, 12, 6, 10);
    push = FakePush();
    online = FakeReminders();
    local = MemoryStore();
    wanted = true;
    sync = ReminderSync(
      push: push,
      store: online,
      local: local,
      wanted: () => wanted,
      now: () => now,
    );
    addTearDown(sync.dispose);
  });

  ReminderInfo info({String fid = 'fid-1', String day = '2026-12-06'}) =>
      ReminderInfo(
        fid: fid,
        tzOffset: now.timeZoneOffset.inMinutes,
        playedDay: day,
      );

  test('nothing until signed in and a level is finished', () async {
    await sync.refresh();
    expect(push.prompts, 0);
    wanted = false;
    await sync.signedIn('me');
    expect(push.prompts, 0, reason: 'not on the very first launch');
    expect(online.saved, isEmpty);
  });

  test('asks once, then sends where and when to remind', () async {
    await sync.signedIn('me');
    expect(push.prompts, 1);
    expect(online.saved, {'me': info()});

    await sync.refresh(); // back in the app, same day
    expect(push.prompts, 1);
    expect(online.writes, 1, reason: 'nothing changed');

    now = DateTime(2026, 12, 7, 8);
    await sync.refresh();
    expect(online.saved['me'], info(day: '2026-12-07'));
    expect(online.writes, 2);

    push.fid = 'fid-2';
    push.ids.add('fid-2');
    await pumpEventQueue();
    await sync.refresh();
    expect(online.saved['me']!.fid, 'fid-2');
  });

  test('a "no" is respected until Notifications is turned on again', () async {
    push.answer = false;
    await sync.signedIn('me');
    expect(push.prompts, 1);
    expect(online.saved, isEmpty);
    await sync.refresh();
    expect(push.prompts, 1, reason: 'never nag');

    push.answer = true;
    await sync.refresh(ask: true);
    expect(push.prompts, 2);
    expect(online.saved, {'me': info()});
  });

  test('turning Notifications off removes the reminder', () async {
    await sync.signedIn('me');
    expect(online.saved, hasLength(1));
    wanted = false;
    await sync.refresh();
    expect(online.saved, isEmpty);
    await sync.refresh();
    expect(online.writes, 2, reason: 'removed once');

    wanted = true;
    await sync.refresh(ask: true);
    expect(online.saved, {'me': info()});
  });

  test('permission taken away in the system settings', () async {
    await sync.signedIn('me');
    push.granted = false;
    await sync.refresh();
    expect(online.saved, isEmpty);
  });

  test('remembers what was sent across app starts', () async {
    await sync.signedIn('me');
    final again = ReminderSync(
      push: push,
      store: online,
      local: local,
      wanted: () => true,
      now: () => now,
    );
    addTearDown(again.dispose);
    await again.signedIn('me');
    expect(push.prompts, 1);
    expect(online.writes, 1);
  });

  test('the app sends reminders once level 1 is done', () async {
    final store = MemoryStore()
      ..data['player'] = jsonEncode(
        PlayerData.newPlayer().copyWith(stars: {'c01_l01': 3}).toJson(),
      );
    final c = ProviderContainer(
      overrides: [
        storeProvider.overrideWithValue(store),
        levelsProvider.overrideWithValue(sampleLevels()),
        clockProvider.overrideWithValue(() => now),
        pushServiceProvider.overrideWithValue(push),
        reminderStoreProvider.overrideWithValue(online),
        authUidProvider.overrideWith((ref) => Stream.value('me')),
      ],
    );
    addTearDown(c.dispose);
    c.listen(reminderSyncProvider, (_, _) {});
    await pumpEventQueue();
    expect(online.saved, {'me': info()});

    c
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(notifications: false));
    await pumpEventQueue();
    expect(online.saved, isEmpty);
  });
}
