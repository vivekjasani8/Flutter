import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../ads/ad_service.dart';

/// AdMob (Google Mobile Ads), with Google's consent form (UMP) for players
/// in the EU and UK. One rewarded ad and one between-levels ad are kept
/// loaded; a failed load is retried later, waiting longer each time.
class AdMobAdService implements AdService {
  RewardedAd? _rewarded;
  DateTime? _rewardedAt;
  InterstitialAd? _interstitial;
  DateTime? _interstitialAt;
  bool _loadingRewarded = false, _loadingInterstitial = false;
  int _rewardedFails = 0, _interstitialFails = 0;
  bool _canLoad = false;
  bool _wantInterstitials = true;
  Future<void>? _starting;
  final _ready = StreamController<bool>.broadcast();

  /// A loaded ad is shown only within this time (AdMob's limit is 1 hour).
  static const _freshFor = Duration(minutes: 55);

  @override
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    try {
      await _askConsent();
      if (!await ConsentInformation.instance.canRequestAds()) return;
      await MobileAds.instance.initialize();
      _canLoad = true;
      _loadRewarded();
      _loadInterstitial();
    } on Object catch (e) {
      debugPrint('Ads: $e');
    }
  }

  /// Updates the consent status and shows Google's form if this player
  /// still has to answer it. Finishes either way.
  Future<void> _askConsent() {
    final done = Completer<void>();
    void finish([Object? _]) {
      if (!done.isCompleted) done.complete();
    }

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => unawaited(
        ConsentForm.loadAndShowConsentFormIfRequired(
          finish,
        ).then((_) {}, onError: finish),
      ),
      finish,
    );
    return done.future;
  }

  @override
  bool get rewardedReady => _rewarded != null;

  @override
  Stream<bool> get rewardedReadyChanges async* {
    yield rewardedReady;
    yield* _ready.stream;
  }

  @override
  set interstitialsWanted(bool wanted) {
    _wantInterstitials = wanted;
    if (wanted) {
      _loadInterstitial();
    } else {
      unawaited(_interstitial?.dispose());
      _interstitial = null;
    }
  }

  /// Waits longer after each failed load: 10 s, 20 s, 40 s ... up to 5 min.
  static Duration _backoff(int fails) =>
      Duration(seconds: math.min(300, 10 * (1 << math.min(fails - 1, 5))));

  void _loadRewarded() {
    if (!_canLoad || _rewarded != null || _loadingRewarded) return;
    _loadingRewarded = true;
    unawaited(
      RewardedAd.load(
        adUnitId: AdUnits.rewarded,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _loadingRewarded = false;
            _rewardedFails = 0;
            _rewarded = ad;
            _rewardedAt = DateTime.now();
            _ready.add(true);
          },
          onAdFailedToLoad: (error) {
            _loadingRewarded = false;
            _rewardedFails++;
            debugPrint('Ads: rewarded failed to load: ${error.message}');
            Timer(_backoff(_rewardedFails), _loadRewarded);
          },
        ),
      ).then(
        (_) {},
        onError: (Object e) {
          _loadingRewarded = false;
          debugPrint('Ads: $e');
        },
      ),
    );
  }

  void _loadInterstitial() {
    if (!_canLoad ||
        !_wantInterstitials ||
        _interstitial != null ||
        _loadingInterstitial) {
      return;
    }
    _loadingInterstitial = true;
    unawaited(
      InterstitialAd.load(
        adUnitId: AdUnits.interstitial,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _loadingInterstitial = false;
            _interstitialFails = 0;
            if (!_wantInterstitials) {
              unawaited(ad.dispose());
              return;
            }
            _interstitial = ad;
            _interstitialAt = DateTime.now();
          },
          onAdFailedToLoad: (error) {
            _loadingInterstitial = false;
            _interstitialFails++;
            debugPrint('Ads: interstitial failed to load: ${error.message}');
            Timer(_backoff(_interstitialFails), _loadInterstitial);
          },
        ),
      ).then(
        (_) {},
        onError: (Object e) {
          _loadingInterstitial = false;
          debugPrint('Ads: $e');
        },
      ),
    );
  }

  static bool _fresh(DateTime? loadedAt) =>
      loadedAt != null && DateTime.now().difference(loadedAt) < _freshFor;

  @override
  Future<bool> showRewarded() async {
    final ad = _rewarded;
    if (ad == null) return false;
    _rewarded = null;
    _ready.add(false);
    if (!_fresh(_rewardedAt)) {
      unawaited(ad.dispose());
      _loadRewarded();
      return false;
    }
    final done = Completer<bool>();
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        unawaited(ad.dispose());
        if (!done.isCompleted) done.complete(earned);
        _loadRewarded();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        unawaited(ad.dispose());
        if (!done.isCompleted) done.complete(false);
        _loadRewarded();
      },
    );
    try {
      await ad.show(onUserEarnedReward: (_, _) => earned = true);
    } on Object catch (e) {
      debugPrint('Ads: $e');
      if (!done.isCompleted) done.complete(false);
      _loadRewarded();
    }
    return done.future;
  }

  @override
  Future<bool> showInterstitial() async {
    final ad = _interstitial;
    if (ad == null) return false;
    _interstitial = null;
    if (!_fresh(_interstitialAt)) {
      unawaited(ad.dispose());
      _loadInterstitial();
      return false;
    }
    final done = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        unawaited(ad.dispose());
        if (!done.isCompleted) done.complete(true);
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        unawaited(ad.dispose());
        if (!done.isCompleted) done.complete(false);
        _loadInterstitial();
      },
    );
    try {
      await ad.show();
    } on Object catch (e) {
      debugPrint('Ads: $e');
      if (!done.isCompleted) done.complete(false);
      _loadInterstitial();
    }
    return done.future;
  }

  @override
  Future<bool> privacyOptionsRequired() async {
    try {
      return await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> showPrivacyOptions() async {
    final done = Completer<void>();
    try {
      await ConsentForm.showPrivacyOptionsForm((_) {
        if (!done.isCompleted) done.complete();
      });
    } on Object catch (e) {
      debugPrint('Ads: $e');
      if (!done.isCompleted) done.complete();
    }
    await done.future;
    // The answer may have changed: ads can start (or keep going) now.
    if (!_canLoad && await ConsentInformation.instance.canRequestAds()) {
      await MobileAds.instance.initialize();
      _canLoad = true;
      _loadRewarded();
      _loadInterstitial();
    }
  }
}
