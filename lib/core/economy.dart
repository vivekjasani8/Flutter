/// Starting economy values (docs/PLAN.md → Economy and progression).
/// Phase 6 moves these into Remote Config; these stay as the defaults.
abstract final class Economy {
  static const int startingCoins = 500;
  static const int startingToolCount = 3;
  static const int levelRewardBase = 40;
  static const int levelRewardPerStar = 10;

  /// Coins for finishing a level. The first clear pays the base plus 10 per
  /// star; a replay pays 10 per star above the previous best only, so
  /// replaying easy levels isn't a coin farm.
  static int levelReward({required int stars, required int previousBest}) =>
      previousBest == 0
      ? levelRewardBase + levelRewardPerStar * stars
      : levelRewardPerStar * (stars > previousBest ? stars - previousBest : 0);
}
