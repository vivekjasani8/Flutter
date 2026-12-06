import 'dart:async';
import 'dart:convert';

import '../../core/analytics.dart';
import '../../core/economy.dart';
import '../../core/meta/meta_rules.dart' show dayKey;
import '../local/key_value_store.dart';
import 'ad_service.dart';

/// What a rewarded ad gives the player.
enum AdReward { doubleCoins, freeExpand, freeTool, extraTaps }

/// Between-levels ads this session: none for the first few levels after
/// the app opens, then at most one every few levels and minutes.
class AdPacer {
  int levelsSinceAd = 0;
  DateTime? lastAdAt;

  void adShown(DateTime at) {
    levelsSinceAd = 0;
    lastAdAt = at;
  }
}

/// Whether a between-levels ad may show after Journey level [levelIndex]
/// (0-based). Never in the first chapter, then at most one every
/// `interstitialEveryLevels` levels and `interstitialGapSeconds` seconds.
bool interstitialDue({
  required GameConfig config,
  required int levelIndex,
  required int levelsSinceAd,
  required Duration? sinceLastAd,
}) =>
    levelIndex >= config.interstitialFromLevel &&
    levelsSinceAd >= config.interstitialEveryLevels &&
    (sinceLastAd == null ||
        sinceLastAd.inSeconds >= config.interstitialGapSeconds);

/// The game's ads (docs/ADS_SETUP.md → Rules): rewarded ads the player
/// chooses to watch, and a gentle ad between Journey levels unless ads are
/// removed. With no ad network (tests, the web preview) nothing shows and
/// nothing is offered.
class Ads {
  Ads({
    required this.service,
    required this.config,
    required this.noAds,
    required this.store,
    required this.now,
    required this.analytics,
    required this.pacer,
  });

  final AdService? service;
  final GameConfig config;

  /// The player bought Remove Ads: no between-levels ads.
  final bool noAds;
  final KeyValueStore store;
  final DateTime Function() now;
  final GameAnalytics analytics;
  final AdPacer pacer;

  /// Saved on the phone: free tools taken from ads today.
  static const storeKey = 'ads';

  bool get enabled => config.featureAds && service != null;

  /// The saved day and its count of free tools.
  ({String day, int count})? get _saved {
    final raw = store.read(storeKey);
    if (raw == null) return null;
    try {
      final saved = jsonDecode(raw) as Map<String, Object?>;
      final day = saved['day'];
      final count = saved['freeTools'];
      return day is String && count is int ? (day: day, count: count) : null;
    } on Object {
      return null;
    }
  }

  /// Free tools from ads already taken today. The count only starts again
  /// when the date moves forward, so setting the clock back gives nothing.
  int get freeToolsToday {
    final saved = _saved;
    return saved != null && saved.day.compareTo(dayKey(now())) >= 0
        ? saved.count
        : 0;
  }

  int get freeToolsLeft => enabled
      ? (config.freeToolAdsPerDay - freeToolsToday).clamp(0, 1 << 20)
      : 0;

  /// Shows a rewarded ad for [reward]. True only if the player watched it
  /// through; the caller then hands out the reward.
  Future<bool> watch(AdReward reward) async {
    final ads = service;
    if (!enabled || ads == null) return false;
    if (reward == AdReward.freeTool && freeToolsLeft <= 0) return false;
    final earned = await ads.showRewarded();
    // A rewarded ad counts as an ad: no between-levels ad right after it.
    pacer.adShown(now());
    analytics.log('ad_reward', {'kind': reward.name, 'earned': earned ? 1 : 0});
    if (earned && reward == AdReward.freeTool) {
      final today = dayKey(now());
      final saved = _saved;
      // A later saved date (the clock was set back) keeps its count.
      final day = saved != null && saved.day.compareTo(today) > 0
          ? saved.day
          : today;
      await store.write(
        storeKey,
        jsonEncode({'day': day, 'freeTools': freeToolsToday + 1}),
      );
    }
    return earned;
  }

  /// The player finished Journey level [levelIndex] and is moving on: shows
  /// a between-levels ad when one is due. Returns once it has closed (at
  /// once when none shows).
  Future<bool> afterLevel(int levelIndex) async {
    pacer.levelsSinceAd++;
    final ads = service;
    if (!enabled || ads == null || noAds) return false;
    final last = pacer.lastAdAt;
    if (!interstitialDue(
      config: config,
      levelIndex: levelIndex,
      levelsSinceAd: pacer.levelsSinceAd,
      sinceLastAd: last == null ? null : now().difference(last),
    )) {
      return false;
    }
    final shown = await ads.showInterstitial();
    if (shown) {
      pacer.adShown(now());
      analytics.log('ad_interstitial', {'level_index': levelIndex});
    }
    return shown;
  }
}
