/// Tunable game values: prices, rewards, flags. These are the defaults built
/// into the app (docs/PLAN.md → Economy and progression); Phase 6 loads
/// overrides from Firebase Remote Config under the same keys, so the game
/// can be tuned without an app update.
class GameConfig {
  const GameConfig({
    this.toolPrice = 150,
    this.expandPrice = 200,
    this.undoPrice = 50,
    this.levelRewardBase = 40,
    this.levelRewardPerStar = 10,
    this.startingCoins = 500,
    this.startingToolCount = 3,
    this.traySizeDefault = 30,
    this.expandSlots = 30,
    this.featureManualStorage = true,
    this.featureAds = true,
    this.interstitialFromLevel = 10,
    this.interstitialEveryLevels = 3,
    this.interstitialGapSeconds = 180,
    this.freeToolAdsPerDay = 5,
    this.minSupportedBuild = 1,
    this.extraTaps = 5,
    this.extraTapsPrice = 100,
  });

  static const defaults = GameConfig();

  /// Remote Config key → default value, for Phase 6's `setDefaults`.
  Map<String, Object> get remoteDefaults => {
    'tool_price': toolPrice,
    'expand_price': expandPrice,
    'undo_price': undoPrice,
    'level_reward_base': levelRewardBase,
    'level_reward_per_star': levelRewardPerStar,
    'starting_coins': startingCoins,
    'starting_tool_count': startingToolCount,
    'tray_size_default': traySizeDefault,
    'expand_slots': expandSlots,
    'feature_manual_storage': featureManualStorage,
    'feature_ads': featureAds,
    'interstitial_from_level': interstitialFromLevel,
    'interstitial_every_levels': interstitialEveryLevels,
    'interstitial_gap_seconds': interstitialGapSeconds,
    'free_tool_ads_per_day': freeToolAdsPerDay,
    'min_supported_build': minSupportedBuild,
    'extra_taps': extraTaps,
    'extra_taps_price': extraTapsPrice,
  };

  final int toolPrice;
  final int expandPrice;

  /// After the one free undo per level.
  final int undoPrice;
  final int levelRewardBase;
  final int levelRewardPerStar;
  final int startingCoins;
  final int startingToolCount;
  final int traySizeDefault;
  final int expandSlots;

  /// Offers Settings → Auto-fill from storage, so a player can move stored
  /// beads by hand. Off, auto-fill is always on.
  final bool featureManualStorage;

  /// Ads on or off (docs/ADS_SETUP.md). Off, the game offers no rewarded
  /// ads and shows none between levels.
  final bool featureAds;

  /// Between-levels ads: none before this Journey level index (0-based;
  /// 10 is the second chapter), then at most one every
  /// [interstitialEveryLevels] levels and [interstitialGapSeconds] seconds.
  final int interstitialFromLevel;
  final int interstitialEveryLevels;
  final int interstitialGapSeconds;

  /// Free tools a player can get from rewarded ads in one day.
  final int freeToolAdsPerDay;
  final int minSupportedBuild;

  /// Brain levels: taps added when the player runs out, for
  /// [extraTapsPrice] coins or a rewarded ad.
  final int extraTaps;
  final int extraTapsPrice;

  /// Coins for finishing a level. The first clear pays the base plus 10 per
  /// star; a replay pays 10 per star above the previous best only, so
  /// replaying easy levels isn't a coin farm.
  int levelReward({required int stars, required int previousBest}) =>
      previousBest == 0
      ? levelRewardBase + levelRewardPerStar * stars
      : levelRewardPerStar * (stars > previousBest ? stars - previousBest : 0);
}
