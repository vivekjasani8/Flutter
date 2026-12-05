import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/economy.dart';
import '../core/feedback.dart';
import '../data/local/key_value_store.dart';
import '../data/models/player_data.dart';
import '../data/models/settings_data.dart';
import '../data/repositories/player_repository.dart';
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
  });

  final int coins;
  final int stars;
  final bool firstClear;
  final bool newBest;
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
    state = next;
    unawaited(_repo.savePlayer(next));
  }

  /// Records a finished level: best stars and the coin reward.
  LevelReward completeLevel(String levelId, int stars) {
    final best = state.starsFor(levelId);
    final coins = ref
        .read(configProvider)
        .levelReward(stars: stars, previousBest: best);
    _set(
      state.copyWith(
        coins: state.coins + coins,
        stars: {...state.stars, levelId: stars > best ? stars : best},
      ),
    );
    return LevelReward(
      coins: coins,
      stars: stars,
      firstClear: best == 0,
      newBest: stars > best,
    );
  }

  void markTutorialDone() {
    if (!state.tutorialDone) _set(state.copyWith(tutorialDone: true));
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

  /// Uses up one [tool]. False if the player has none.
  bool useTool(ToolType tool) {
    final owned = state.tools[tool] ?? 0;
    if (owned <= 0) return false;
    _set(state.copyWith(tools: {...state.tools, tool: owned - 1}));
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
  static const _key = 'settings';

  @override
  SettingsData build() {
    final raw = ref.read(storeProvider).read(_key);
    if (raw == null) return const SettingsData();
    try {
      return SettingsData.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } on Object {
      return const SettingsData();
    }
  }

  void update(SettingsData Function(SettingsData s) change) {
    state = change(state);
    unawaited(ref.read(storeProvider).write(_key, jsonEncode(state.toJson())));
  }
}

/// Sounds and haptics, following the settings. Tests use SilentFeedback.
final feedbackProvider = Provider<GameFeedback>(
  (ref) => AppFeedback(() => ref.read(settingsProvider)),
);
