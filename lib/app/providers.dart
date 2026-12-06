import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics.dart';
import '../core/economy.dart';
import '../core/feedback.dart';
import '../core/links.dart';
import '../core/meta/meta_rules.dart';
import '../core/music.dart';
import '../data/account/account_service.dart';
import '../data/ads/ad_service.dart';
import '../data/ads/ads.dart';
import '../data/local/key_value_store.dart';
import '../data/models/player_data.dart';
import '../data/models/settings_data.dart';
import '../data/purchases/purchase_service.dart';
import '../data/remote/leaderboard_repository.dart';
import '../data/repositories/player_repository.dart';
import '../data/sync/online_sync.dart';
import '../data/sync/reminder_sync.dart';
import '../data/sync/save_sync.dart';
import '../engine/engine.dart';

/// The local save. Overridden in main() (Hive) and in tests (memory).
final storeProvider = Provider<KeyValueStore>(
  (ref) => throw UnimplementedError('storeProvider must be overridden'),
);

/// All bundled levels in play order. Loaded in main() before the app starts.
final levelsProvider = Provider<List<LevelDef>>(
  (ref) => throw UnimplementedError('levelsProvider must be overridden'),
);

final playerRepositoryProvider = Provider<PlayerRepository>(
  (ref) => PlayerRepository(ref.watch(storeProvider)),
);

final playerProvider = NotifierProvider<PlayerNotifier, PlayerData>(
  PlayerNotifier.new,
);

/// Prices, rewards and flags. The built-in defaults until Phase 6 adds
/// Firebase Remote Config.
final configProvider = Provider<GameConfig>((ref) => GameConfig.defaults);

/// What finishing a level paid out.
class LevelReward {
  const LevelReward({
    required this.coins,
    required this.stars,
    required this.firstClear,
    required this.newBest,
    this.bestCombo = 0,
    this.comboCoins = 0,
    this.chestPoints,
  });

  /// Every coin this win paid, [comboCoins] included.
  final int coins;
  final int stars;
  final bool firstClear;
  final bool newBest;

  /// The longest placement streak, and the bonus it paid (first clears).
  final int bestCombo;
  final int comboCoins;

  /// The level chest's points after this win (a first clear adds one), or
  /// null when the chest isn't shown.
  final int? chestPoints;
}

/// The player's coins, tools and progress. Every change is saved at once.
class PlayerNotifier extends Notifier<PlayerData> {
  PlayerRepository get _repo => ref.read(playerRepositoryProvider);

  @override
  PlayerData build() {
    final saved = ref.read(playerRepositoryProvider).loadPlayer();
    if (saved != null) return saved;
    final fresh = PlayerData.newPlayer(ref.read(configProvider));
    unawaited(ref.read(playerRepositoryProvider).savePlayer(fresh));
    return fresh;
  }

  void _set(PlayerData next) {
    state = next.copyWith(
      updatedAt: ref.read(clockProvider)().millisecondsSinceEpoch,
    );
    unawaited(_repo.savePlayer(state));
  }

  /// Replaces the whole save with [restored] (a cloud save that won over
  /// the local one). Keeps its timestamp, so it isn't pushed straight back.
  void restore(PlayerData restored) {
    state = restored;
    unawaited(_repo.savePlayer(restored));
  }

  /// Records a finished level: best stars and the coin reward.
  /// A first clear also pays the combo bonus for [bestCombo] and adds a
  /// point to the level chest.
  LevelReward completeLevel(String levelId, int stars, {int bestCombo = 0}) {
    final best = state.starsFor(levelId);
    final first = best == 0;
    final combo = first ? comboBonus(bestCombo) : 0;
    final coins =
        ref.read(configProvider).levelReward(stars: stars, previousBest: best) +
        combo;
    _set(
      state.copyWith(
        coins: state.coins + coins,
        stars: {...state.stars, levelId: stars > best ? stars : best},
        tasks: _tasksToday.copyWith(pictures: _tasksToday.pictures + 1),
        chestPoints: first ? state.chestPoints + 1 : null,
      ),
    );
    return LevelReward(
      coins: coins,
      stars: stars,
      firstClear: first,
      newBest: stars > best,
      bestCombo: bestCombo,
      comboCoins: combo,
      chestPoints: state.chestPoints,
    );
  }

  /// Opens the level chest once it has [chestGoal] points. Null if not.
  Reward? openLevelChest() {
    if (state.chestPoints < chestGoal) return null;
    final reward = levelChestReward(state.chestsOpened);
    _set(
      state
          .withReward(reward)
          .copyWith(
            chestPoints: state.chestPoints - chestGoal,
            chestsOpened: state.chestsOpened + 1,
          ),
    );
    return reward;
  }

  /// Today's Daily Tasks (a new day starts from zero).
  TaskDay get _tasksToday => state.tasks.on(dayKey(ref.read(clockProvider)()));

  /// The player shared a picture (a Daily Task).
  void recordShare() {
    if (!_tasksToday.shared) {
      _set(state.copyWith(tasks: _tasksToday.copyWith(shared: true)));
    }
  }

  /// Opens today's Daily Tasks chest for [points]. Null if not ready.
  Reward? claimTaskChest(int points) {
    final today = _tasksToday;
    if (!claimableTaskChests(today).contains(points)) return null;
    final reward = taskChestReward(points);
    _set(
      state
          .withReward(reward)
          .copyWith(tasks: today.copyWith(chests: [...today.chests, points])),
    );
    return reward;
  }

  void markTutorialDone() {
    if (!state.tutorialDone) _set(state.copyWith(tutorialDone: true));
  }

  /// Adds [amount] coins (weekly prizes from the server).
  void addCoins(int amount) {
    if (amount > 0) _set(state.copyWith(coins: state.coins + amount));
  }

  /// Spends [amount] coins. False (and nothing spent) if there aren't enough.
  bool spendCoins(int amount) {
    if (amount < 0 || state.coins < amount) return false;
    _set(state.copyWith(coins: state.coins - amount));
    return true;
  }

  /// Buys one [tool] at the configured price.
  bool buyTool(ToolType tool) {
    final price = ref.read(configProvider).toolPrice;
    if (state.coins < price) return false;
    _set(
      state.copyWith(
        coins: state.coins - price,
        tools: {...state.tools, tool: (state.tools[tool] ?? 0) + 1},
      ),
    );
    return true;
  }

  /// Claims today's check-in. Null if already claimed today.
  Reward? claimCheckIn(DateTime now) {
    final status = checkInStatus(state, now);
    if (!status.canClaim) return null;
    _set(
      state
          .withReward(status.reward)
          .copyWith(
            checkInDay: status.day + 1,
            checkInLast: dayKey(now),
            tasks: _tasksToday.copyWith(checkIn: true),
          ),
    );
    return status.reward;
  }

  /// Marks [day]'s daily challenge done. Returns the coins (0 if it was
  /// already done). The first time it also pays the combo bonus for
  /// [bestCombo] and adds a point to the level chest.
  int completeDaily(DateTime day, {int bestCombo = 0}) {
    final month = monthKey(day);
    final done = state.dailyDone[month] ?? const <int>[];
    final isToday = dayKey(day) == dayKey(ref.read(clockProvider)());
    final tasks = _tasksToday.copyWith(
      pictures: _tasksToday.pictures + 1,
      daily: _tasksToday.daily || isToday,
    );
    if (done.contains(day.day)) {
      _set(state.copyWith(tasks: tasks)); // a replay still counts as a picture
      return 0;
    }
    final coins = dailyReward + comboBonus(bestCombo);
    _set(
      state
          .withReward(Reward(coins))
          .copyWith(
            dailyDone: {
              ...state.dailyDone,
              month: [...done, day.day]..sort(),
            },
            tasks: tasks,
            chestPoints: state.chestPoints + 1,
          ),
    );
    return coins;
  }

  /// Opens the month chest for playing [days] days. Null if not ready.
  Reward? claimDailyChest(int year, int month, int days) {
    if (!claimableDailyChests(state, year, month).contains(days)) return null;
    final key = monthKey(DateTime(year, month));
    final index = dailyChestDays(year, month).indexOf(days);
    final reward = dailyChestReward(index);
    _set(
      state
          .withReward(reward)
          .copyWith(
            dailyChests: {
              ...state.dailyChests,
              key: [...?state.dailyChests[key], days],
            },
          ),
    );
    return reward;
  }

  /// Claims a finished chapter's gift. Null if not ready or claimed.
  Reward? claimChapterGift(Chapter chapter) {
    if (!chapter.giftClaimable(state)) return null;
    _set(
      state
          .withReward(chapterGift)
          .copyWith(chapterGifts: {...state.chapterGifts, chapter.number}),
    );
    return chapterGift;
  }

  /// Claims a reached trophy's coins. Null if not reached or claimed.
  int? claimTrophy(Trophy trophy, List<Chapter> chapters) {
    if (!trophy.claimable(state, chapters)) return null;
    _set(
      state
          .withReward(Reward(trophy.coins))
          .copyWith(badges: {...state.badges, trophy.id}),
    );
    return trophy.coins;
  }

  /// Gives one free [tool] (a rewarded ad).
  void giveTool(ToolType tool) => _set(state.withReward(Reward(0, {tool: 1})));

  /// Uses up one [tool]. False if the player has none.
  bool useTool(ToolType tool) {
    final owned = state.tools[tool] ?? 0;
    if (owned <= 0) return false;
    _set(
      state.copyWith(
        tools: {...state.tools, tool: owned - 1},
        tasks: _tasksToday.copyWith(tools: {..._tasksToday.tools, tool.key}),
      ),
    );
    return true;
  }
}

/// Progress through the level list, derived from the player's stars.
class Progress {
  const Progress(this.levels, this.player);

  final List<LevelDef> levels;
  final PlayerData player;

  bool isDone(int index) => player.isDone(levels[index].id);

  /// The first level not yet done (the last level once all are done).
  int get currentIndex {
    for (var i = 0; i < levels.length; i++) {
      if (!isDone(i)) return i;
    }
    return levels.length - 1;
  }

  /// A level is open once the one before it is done.
  bool isUnlocked(int index) => index == 0 || isDone(index - 1);

  /// First launch: nothing played yet, so go straight into level 1.
  bool get isNewPlayer => player.stars.isEmpty && !player.tutorialDone;
}

final progressProvider = Provider<Progress>(
  (ref) => Progress(ref.watch(levelsProvider), ref.watch(playerProvider)),
);

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsData>(
  SettingsNotifier.new,
);

/// Music, sound, vibration and notifications. Saved on every change.
class SettingsNotifier extends Notifier<SettingsData> {
  /// Kept when the account is deleted: sound and music are the phone's.
  static const storeKey = 'settings';

  @override
  SettingsData build() {
    final raw = ref.read(storeProvider).read(storeKey);
    if (raw == null) return const SettingsData();
    try {
      return SettingsData.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } on Object {
      return const SettingsData();
    }
  }

  void update(SettingsData Function(SettingsData s) change) {
    state = change(state);
    unawaited(
      ref.read(storeProvider).write(storeKey, jsonEncode(state.toJson())),
    );
  }
}

/// Sounds and haptics, following the settings. Tests use SilentFeedback.
final feedbackProvider = Provider<GameFeedback>(
  (ref) => AppFeedback(() => ref.read(settingsProvider)),
);

/// The music track. Silent by default (tests); main() plays the real one.
/// The app turns it on and off with the Music setting.
final musicProvider = Provider<MusicPlayer>((ref) => const SilentMusic());

/// How far the phone's clock is from the server's (zero offline, or when
/// they agree within two minutes). Set by [OnlineSync].
final clockOffsetProvider = NotifierProvider<ClockOffset, Duration>(
  ClockOffset.new,
);

class ClockOffset extends Notifier<Duration> {
  @override
  Duration build() => Duration.zero;

  void set(Duration offset) => state = offset;
}

/// "Now", corrected by the server clock when online, so changing the
/// phone's clock doesn't unlock future days. Tests set it directly.
final clockProvider = Provider<DateTime Function()>((ref) {
  final offset = ref.watch(clockOffsetProvider);
  return () => DateTime.now().add(offset);
});

final chaptersProvider = Provider<List<Chapter>>(
  (ref) => chaptersOf(ref.watch(levelsProvider)),
);

/// What has a reward waiting, for the red dots on the bottom bar.
class Claimables {
  const Claimables({
    required this.checkIn,
    required this.daily,
    required this.trophies,
    required this.chapterGifts,
    this.tasks = false,
    this.chest = false,
  });

  final bool checkIn;

  /// The level chest is full and ready to open (on the Journey).
  final bool chest;

  /// A Daily Tasks chest is ready to open.
  final bool tasks;

  /// Today's daily challenge not played yet, or a month chest ready.
  final bool daily;
  final bool trophies;
  final bool chapterGifts;
}

final claimablesProvider = Provider<Claimables>((ref) {
  final p = ref.watch(playerProvider);
  final chapters = ref.watch(chaptersProvider);
  final now = ref.watch(clockProvider)();
  return Claimables(
    checkIn: checkInStatus(p, now).canClaim,
    daily:
        dailyDayState(p, now, now) != DailyDay.done ||
        claimableDailyChests(p, now.year, now.month).isNotEmpty,
    trophies: trophies.any((t) => t.claimable(p, chapters)),
    chapterGifts: chapters.any((c) => c.giftClaimable(p)),
    tasks: claimableTaskChests(p.tasks.on(dayKey(now))).isNotEmpty,
    chest: p.chestPoints >= chestGoal,
  );
});

/// Cloud saves (Firestore). Null when Firebase isn't running: offline
/// start, the web preview, tests. main() overrides it once Firebase starts.
final cloudSaveStoreProvider = Provider<CloudSaveStore?>((ref) => null);

/// The signed-in player's id (anonymous now; Google or Apple once linked).
/// Null while signed out. main() overrides it with Firebase Auth.
final authUidProvider = StreamProvider<String?>((ref) => Stream.value(null));

/// Uploads the local save to the cloud and restores a cloud save on a new
/// phone (see [SaveSync]). Null when there's no cloud store.
final saveSyncProvider = Provider<SaveSync?>((ref) {
  final store = ref.watch(cloudSaveStoreProvider);
  if (store == null) return null;
  final sync = SaveSync(
    store: store,
    readPlayer: () => ref.read(playerProvider),
    restore: (cloud) => ref.read(playerProvider.notifier).restore(cloud),
  );
  ref.listen(playerProvider, (_, _) => sync.playerChanged());
  ref.listen(authUidProvider, (_, next) {
    final uid = next.value;
    if (uid != sync.uid) unawaited(sync.signedIn(uid));
  }, fireImmediately: true);
  ref.onDispose(sync.dispose);
  return sync;
});

/// The Cloud Functions. Null when Firebase isn't running; main() overrides.
final onlineApiProvider = Provider<OnlineApi?>((ref) => null);

/// Finished levels waiting to be sent to the server.
final completionQueueProvider = Provider<CompletionQueue>(
  (ref) => CompletionQueue(ref.watch(storeProvider)),
);

/// Weekly prizes claimed from the server, waiting to be shown.
final prizePopupsProvider = NotifierProvider<PrizePopups, List<Prize>>(
  PrizePopups.new,
);

class PrizePopups extends Notifier<List<Prize>> {
  @override
  List<Prize> build() => const [];

  void add(List<Prize> prizes) => state = [...state, ...prizes];
  void clear() => state = const [];
}

/// Server time, level completions and prizes (see [OnlineSync]). Null when
/// Firebase isn't running.
final onlineSyncProvider = Provider<OnlineSync?>((ref) {
  final api = ref.watch(onlineApiProvider);
  if (api == null) return null;
  final sync = OnlineSync(
    api: api,
    queue: ref.watch(completionQueueProvider),
    onClockOffset: (offset) =>
        ref.read(clockOffsetProvider.notifier).set(offset),
    onPrizes: (prizes) {
      ref
          .read(playerProvider.notifier)
          .addCoins(prizes.fold(0, (sum, p) => sum + p.coins));
      ref.read(prizePopupsProvider.notifier).add(prizes);
    },
  );
  ref.listen(authUidProvider, (_, next) {
    final uid = next.value;
    if (uid != sync.uid) unawaited(sync.signedIn(uid));
  }, fireImmediately: true);
  return sync;
});

/// The leaderboards. Null when Firebase isn't running; main() overrides.
final leaderboardRepoProvider = Provider<LeaderboardRepository?>((ref) => null);

/// Analytics events. Logs nothing until main() provides Firebase Analytics.
final analyticsProvider = Provider<GameAnalytics>((ref) => const NoAnalytics());

/// Opens web pages (the privacy policy). Tests record them instead.
final linkOpenerProvider = Provider<LinkOpener>((ref) => openInBrowser);

/// Push notifications. Null when Firebase isn't running; main() overrides.
final pushServiceProvider = Provider<PushService?>((ref) => null);

/// Where the daily reminder settings go online. Null when Firebase isn't
/// running; main() overrides.
final reminderStoreProvider = Provider<ReminderStore?>((ref) => null);

/// Keeps the daily reminder pointed at this phone (see [ReminderSync]).
/// Null when there's no push service.
final reminderSyncProvider = Provider<ReminderSync?>((ref) {
  final push = ref.watch(pushServiceProvider);
  final store = ref.watch(reminderStoreProvider);
  if (push == null || store == null) return null;
  final sync = ReminderSync(
    push: push,
    store: store,
    local: ref.watch(storeProvider),
    wanted: () =>
        ref.read(settingsProvider).notifications &&
        ref.read(playerProvider).stars.isNotEmpty,
    now: () => ref.read(clockProvider)(),
  );
  // Turned on in Settings: ask for permission again if needed.
  ref.listen(
    settingsProvider.select((s) => s.notifications),
    (_, on) => unawaited(sync.refresh(ask: on)),
  );
  ref.listen(authUidProvider, (_, next) {
    final uid = next.value;
    if (uid != sync.uid) unawaited(sync.signedIn(uid));
  }, fireImmediately: true);
  ref.onDispose(sync.dispose);
  return sync;
});

/// The phone's ad network (AdMob). Null in tests, on the web preview and
/// on desktops; main() overrides.
final adServiceProvider = Provider<AdService?>((ref) => null);

/// Google Play or the App Store. Null in tests, on the web preview and on
/// desktops; main() overrides.
final purchaseServiceProvider = Provider<PurchaseService?>((ref) => null);

/// Products this player owns (Remove Ads). Saved on the phone, so it holds
/// offline; the store's answer is added when it comes.
final ownedProductsProvider = NotifierProvider<OwnedProducts, Set<String>>(
  OwnedProducts.new,
);

class OwnedProducts extends Notifier<Set<String>> {
  static const storeKey = 'purchases';

  @override
  Set<String> build() {
    final raw = ref.read(storeProvider).read(storeKey);
    final saved = <String>{};
    try {
      if (raw != null) saved.addAll((jsonDecode(raw) as List).cast<String>());
    } on Object {
      // An unreadable list: the store tells us again.
    }
    final service = ref.watch(purchaseServiceProvider);
    if (service != null) {
      final sub = service.ownedChanges.listen(_add);
      ref.onDispose(() => unawaited(sub.cancel()));
    }
    return saved;
  }

  void _add(Set<String> ids) {
    if (state.containsAll(ids)) return;
    state = {...state, ...ids};
    unawaited(
      ref
          .read(storeProvider)
          .write(storeKey, jsonEncode(state.toList()..sort())),
    );
  }
}

/// The player bought Remove Ads.
final noAdsProvider = Provider<bool>(
  (ref) => ref.watch(ownedProductsProvider).contains(Products.removeAds),
);

/// Whether a rewarded ad can be offered right now.
final rewardedReadyProvider = NotifierProvider<RewardedReady, bool>(
  RewardedReady.new,
);

class RewardedReady extends Notifier<bool> {
  @override
  bool build() {
    final service = ref.watch(adServiceProvider);
    if (service == null || !ref.watch(configProvider).featureAds) return false;
    final sub = service.rewardedReadyChanges.listen((ready) => state = ready);
    ref.onDispose(() => unawaited(sub.cancel()));
    return service.rewardedReady;
  }
}

/// Between-levels ad pacing for this session.
final adPacerProvider = Provider<AdPacer>((ref) => AdPacer());

final adsProvider = Provider<Ads>((ref) {
  final service = ref.watch(adServiceProvider);
  final config = ref.watch(configProvider);
  final noAds = ref.watch(noAdsProvider);
  // Remove Ads: stop keeping a between-levels ad loaded.
  service?.interstitialsWanted = config.featureAds && !noAds;
  return Ads(
    service: service,
    config: config,
    noAds: noAds,
    store: ref.watch(storeProvider),
    now: ref.watch(clockProvider),
    analytics: ref.watch(analyticsProvider),
    pacer: ref.watch(adPacerProvider),
  );
});

/// Google and Apple sign-in. Null when Firebase isn't running; main()
/// overrides.
final accountServiceProvider = Provider<AccountService?>((ref) => null);

/// The signed-in account: a guest until a sign-in method is linked. Null
/// offline and while signing in.
final accountProvider = StreamProvider<Account?>((ref) {
  final service = ref.watch(accountServiceProvider);
  return service == null ? Stream.value(null) : service.changes;
});
