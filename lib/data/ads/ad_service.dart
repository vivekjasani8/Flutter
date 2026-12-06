import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

/// The phone's ad network (AdMob on Android and iOS). Null in tests, on the
/// web preview and on desktops; the game then simply shows no ads.
abstract class AdService {
  /// Asks for consent where the law requires it (EU, UK), then starts
  /// loading ads. Never throws.
  Future<void> start();

  /// Whether a rewarded ad is loaded and can be shown now.
  bool get rewardedReady;

  /// [rewardedReady] now, then each time it changes.
  Stream<bool> get rewardedReadyChanges;

  /// Shows a rewarded ad. True only if the player watched it through.
  Future<bool> showRewarded();

  /// Whether to keep a between-levels ad loaded (false once ads are
  /// removed, so none is requested for nothing).
  set interstitialsWanted(bool wanted);

  /// Shows a between-levels ad if one is loaded; returns once it closes.
  /// False if none was ready.
  Future<bool> showInterstitial();

  /// Whether the law asks for a way to change the ad consent (Settings).
  Future<bool> privacyOptionsRequired();

  /// Opens the ad consent form again.
  Future<void> showPrivacyOptions();
}

/// AdMob IDs. Until the real ones are filled in (docs/ADS_SETUP.md), and
/// always in the dev flavor and debug builds, Google's test ads are used:
/// they fill reliably and clicking them breaks no AdMob rules.
abstract final class AdUnits {
  // From the AdMob console (Apps → Bead Bloom → Ad units). Empty: test ads.
  static const _rewardedAndroid = '';
  static const _rewardedIos = '';
  static const _interstitialAndroid = '';
  static const _interstitialIos = '';

  // Google's published test ad units.
  static const _testRewardedAndroid = 'ca-app-pub-3940256099942544/5224354917';
  static const _testRewardedIos = 'ca-app-pub-3940256099942544/1712485313';
  static const _testInterstitialAndroid =
      'ca-app-pub-3940256099942544/1033173712';
  static const _testInterstitialIos = 'ca-app-pub-3940256099942544/4411468910';

  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  /// Real ads only in the store build.
  static bool get _real => kReleaseMode && appFlavor != 'dev';

  static String _pick(String real, String test) =>
      _real && real.isNotEmpty ? real : test;

  static String get rewarded => _ios
      ? _pick(_rewardedIos, _testRewardedIos)
      : _pick(_rewardedAndroid, _testRewardedAndroid);

  static String get interstitial => _ios
      ? _pick(_interstitialIos, _testInterstitialIos)
      : _pick(_interstitialAndroid, _testInterstitialAndroid);
}
