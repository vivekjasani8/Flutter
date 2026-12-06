// Ads and Remove ads (docs/ADS_SETUP.md → Rules): rewarded ads pay only
// when watched through, the free-tool limit holds, ads between levels
// stay rare and stop for good with Remove ads.
import 'dart:async';
import 'dart:convert';

import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/economy.dart';
import 'package:bead_bloom/data/ads/ad_service.dart';
import 'package:bead_bloom/data/ads/ads.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/data/purchases/purchase_service.dart';
import 'package:bead_bloom/features/play/play_screen.dart';
import 'package:bead_bloom/features/settings/ads_section.dart';
import 'package:bead_bloom/features/settings/settings_dialog.dart';
import 'package:bead_bloom/features/shop/tool_dialog.dart';
import 'package:bead_bloom/game/bead_game.dart' show LevelOutcome;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'edge_cases_test.dart' show boardOf, playToTheLastMove, playerJson;
import 'engine/helpers.dart';
import 'widget_test.dart';

/// An ad network that answers at once.
class FakeAds implements AdService {
  FakeAds({this.ready = true, this.watchedThrough = true});

  bool ready;

  /// Whether the player watches a rewarded ad to the end.
  bool watchedThrough;
  bool interstitialReady = true;
  bool wantInterstitials = true;
  bool privacyRequired = false;
  int rewardedShown = 0;
  int interstitialsShown = 0;
  int privacyOpened = 0;
  final _changes = StreamController<bool>.broadcast();

  void setReady(bool value) {
    ready = value;
    _changes.add(value);
  }

  @override
  Future<void> start() async {}

  @override
  bool get rewardedReady => ready;

  @override
  Stream<bool> get rewardedReadyChanges => _changes.stream;

  @override
  Future<bool> showRewarded() async {
    if (!ready) return false;
    rewardedShown++;
    return watchedThrough;
  }

  @override
  set interstitialsWanted(bool wanted) => wantInterstitials = wanted;

  @override
  Future<bool> showInterstitial() async {
    if (!interstitialReady || !wantInterstitials) return false;
    interstitialsShown++;
    return true;
  }

  @override
  Future<bool> privacyOptionsRequired() async => privacyRequired;

  @override
  Future<void> showPrivacyOptions() async => privacyOpened++;
}

/// A store that sells Remove ads for ₹299.
class FakePurchases implements PurchaseService {
  FakePurchases({
    this.price = '₹299',
    this.outcome = PurchaseOutcome.bought,
    Set<String> inStoreAccount = const {},
  }) : _account = {...inStoreAccount};

  final String? price;
  PurchaseOutcome outcome;

  /// What this store account owns (found by a restore).
  final Set<String> _account;
  final _owned = <String>{};
  final _changes = StreamController<Set<String>>.broadcast();
  int purchases = 0;
  int restores = 0;

  @override
  Future<void> start() async {}

  @override
  Stream<Set<String>> get ownedChanges async* {
    yield {..._owned};
    yield* _changes.stream;
  }

  @override
  Future<String?> priceOf(String productId) async => price;

  @override
  Future<PurchaseOutcome> buy(String productId) async {
    purchases++;
    if (outcome == PurchaseOutcome.bought) {
      _account.add(productId);
      _owned.add(productId);
      _changes.add({..._owned});
    }
    return outcome;
  }

  @override
  Future<void> restore() async {
    restores++;
    _owned.addAll(_account);
    _changes.add({..._owned});
  }
}

void main() {
  group('rules', () {
    const config = GameConfig.defaults;
    test('no ad between levels in chapter 1, then one every 3 levels '
        'and 3 minutes', () {
      bool due(int level, int since, int? seconds) => interstitialDue(
        config: config,
        levelIndex: level,
        levelsSinceAd: since,
        sinceLastAd: seconds == null ? null : Duration(seconds: seconds),
      );
      expect(due(9, 9, null), isFalse, reason: 'chapter 1');
      expect(due(10, 3, null), isTrue);
      expect(due(10, 2, null), isFalse);
      expect(due(30, 5, 179), isFalse);
      expect(due(30, 5, 180), isTrue);
    });

    late MemoryStore store;
    late FakeAds service;
    late DateTime now;
    late FakeAnalytics analytics;
    late AdPacer pacer;
    Ads ads({bool noAds = false, GameConfig config = config}) => Ads(
      service: service,
      config: config,
      noAds: noAds,
      store: store,
      now: () => now,
      analytics: analytics,
      pacer: pacer,
    );

    setUp(() {
      store = MemoryStore();
      service = FakeAds();
      now = DateTime(2026, 12, 6, 10);
      analytics = FakeAnalytics();
      pacer = AdPacer();
    });

    test('ads between levels keep their distance', () async {
      final a = ads();
      final shown = <int>[];
      for (var level = 8; level < 30; level++) {
        if (await a.afterLevel(level)) shown.add(level);
        now = now.add(const Duration(seconds: 70)); // a quick picture
      }
      // From level index 10, every 3 levels, and 3 minutes apart.
      expect(shown, [10, 13, 16, 19, 22, 25, 28]);
      expect(
        analytics.names.where((n) => n == 'ad_interstitial'),
        hasLength(7),
      );

      // Quicker than 3 minutes a picture: the time limit decides.
      pacer = AdPacer();
      shown.clear();
      final b = ads();
      for (var level = 10; level < 30; level++) {
        if (await b.afterLevel(level)) shown.add(level);
        now = now.add(const Duration(seconds: 20));
      }
      expect(shown, [12, 21]);
    });

    test('a rewarded ad counts: no ad between levels right after it', () async {
      final a = ads();
      pacer.levelsSinceAd = 5;
      expect(await a.watch(AdReward.doubleCoins), isTrue);
      expect(await a.afterLevel(20), isFalse);
    });

    test('Remove ads and the off switch stop the ads between levels', () async {
      for (final a in [
        ads(noAds: true),
        ads(config: const GameConfig(featureAds: false)),
      ]) {
        for (var level = 10; level < 40; level++) {
          now = now.add(const Duration(minutes: 5));
          expect(await a.afterLevel(level), isFalse);
        }
      }
      expect(service.interstitialsShown, 0);
      // Rewarded ads stay with Remove ads: they are the player's choice.
      expect(await ads(noAds: true).watch(AdReward.freeExpand), isTrue);
      expect(
        await ads(
          config: const GameConfig(featureAds: false),
        ).watch(AdReward.freeExpand),
        isFalse,
      );
    });

    test('only a watched-through ad pays; 5 free tools a day', () async {
      final a = ads();
      service.watchedThrough = false;
      expect(await a.watch(AdReward.freeTool), isFalse);
      expect(a.freeToolsLeft, 5, reason: 'nothing earned, nothing counted');
      service.watchedThrough = true;
      for (var i = 0; i < 5; i++) {
        expect(await a.watch(AdReward.freeTool), isTrue);
      }
      expect(a.freeToolsLeft, 0);
      final shown = service.rewardedShown;
      expect(await a.watch(AdReward.freeTool), isFalse);
      expect(service.rewardedShown, shown, reason: 'no ad is even shown');

      // Setting the clock back a day gives nothing.
      now = DateTime(2026, 12, 5, 10);
      expect(a.freeToolsLeft, 0);
      // The next real day starts again.
      now = DateTime(2026, 12, 7, 9);
      expect(a.freeToolsLeft, 5);
      expect(analytics.events.where((e) => e.$1 == 'ad_reward').last.$2, {
        'kind': 'freeTool',
        'earned': 1,
      });
    });
  });

  group('in the game', () {
    testWidgets('Level complete: watch an ad, get the coins twice', (
      tester,
    ) async {
      var watched = 0;
      var earn = false;
      Future<void> pump() => tester.pumpWidget(
        MaterialApp(
          home: LevelCompleteDialog(
            levelName: 'Rocket',
            outcome: const LevelOutcome(taps: 100, par: 119, toolsUsed: 0),
            reward: const LevelReward(
              coins: 70,
              stars: 3,
              firstClear: true,
              newBest: true,
            ),
            coins: 630,
            hasNext: true,
            onDoubleCoins: () async {
              watched++;
              return earn;
            },
          ),
        ),
      );
      await pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Watch an ad: +70 more'), findsOneWidget);

      // The ad didn't finish: no coins, and the offer stays.
      await tester.tap(find.byKey(const Key('double-coins')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('+70'), findsOneWidget);
      expect(find.textContaining('didn’t finish'), findsOneWidget);

      earn = true;
      await tester.tap(find.byKey(const Key('double-coins')));
      await tester.pump(const Duration(seconds: 1));
      expect(watched, 2);
      expect(find.text('+140'), findsOneWidget);
      expect(find.byKey(const Key('double-coins')), findsNothing);
    });

    testWidgets('a finished level pays twice for an ad, and the next '
        'level comes after an ad between levels', (tester) async {
      final ads = FakeAds();
      final store = returningPlayer(coins: 100, checkedInToday: true);
      await pumpApp(
        tester,
        store,
        ads: ads,
        // Ads between levels from the start, after every level.
        config: const GameConfig(
          interstitialFromLevel: 0,
          interstitialEveryLevels: 1,
        ),
      );
      await openLevel(tester, 1);
      await playToTheLastMove(tester, boardOf(tester));
      for (
        var i = 0;
        i < 40 && find.text('Next level').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final won = playerJson(store)['coins']! as int;
      final reward = won - 100;
      expect(reward, greaterThan(0));

      await tester.tap(find.byKey(const Key('double-coins')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(playerJson(store)['coins'], won + reward);
      expect(find.text('+${reward * 2}'), findsOneWidget);

      // A rewarded ad was just shown, so no ad between levels yet.
      await tester.tap(find.text('Next level'));
      await settle(tester);
      expect(ads.interstitialsShown, 0);
      expect(find.textContaining('Lv.3'), findsOneWidget);
    });

    testWidgets('an ad between levels when one is due, never with Remove '
        'ads', (tester) async {
      for (final owned in [false, true]) {
        final ads = FakeAds();
        final store = returningPlayer(coins: 100, checkedInToday: true);
        if (owned) {
          store.data[OwnedProducts.storeKey] = jsonEncode([Products.removeAds]);
        }
        await pumpApp(
          tester,
          store,
          ads: ads,
          config: const GameConfig(
            interstitialFromLevel: 0,
            interstitialEveryLevels: 1,
          ),
        );
        await openLevel(tester, 1);
        await playToTheLastMove(tester, boardOf(tester));
        for (
          var i = 0;
          i < 40 && find.text('Next level').evaluate().isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(find.text('Next level'));
        await settle(tester);
        expect(ads.interstitialsShown, owned ? 0 : 1);
        expect(
          ads.wantInterstitials,
          !owned,
          reason: 'none loaded for nothing',
        );
        expect(find.textContaining('Lv.3'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      }
    });

    testWidgets('storage full: an ad expands it for free', (tester) async {
      final ads = FakeAds();
      final store = returningPlayer(coins: 0, checkedInToday: true);
      // A game in progress with storage nearly full (6 slots, all taken).
      final saved = board(
        ['YYYBBB', 'YYYBBB', 'YYYBBB', 'BBBTTT'],
        ['BBB_B_', 'BBB_B_', 'BBB_B_', 'YYYTTT'],
        storage: 'YYYYYY',
        capacity: 6,
      ).toJson()..['levelId'] = 'c01_l02';
      store.data['game.c01_l02'] = jsonEncode(saved);
      await pumpApp(tester, store, ads: ads);
      await openLevel(tester, 1);
      final g = boardOf(tester);
      g.handleTap(g.layout.cellCenter(1, 0)); // 9 blues
      g.handleTap(g.layout.slotsRect.center);
      await settle(tester);
      expect(find.text('Storage is full'), findsOneWidget);
      expect(find.byKey(const Key('expand-ad')), findsOneWidget);
      await tester.tap(find.byKey(const Key('expand-ad')));
      await settle(tester);
      expect(g.puzzle.storageCapacity, 36);
      expect(playerJson(store)['coins'], 0, reason: 'no coins needed');
      expect(ads.rewardedShown, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    Future<void> pumpTools(
      WidgetTester tester,
      MemoryStore store,
      FakeAds ads,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeProvider.overrideWithValue(store),
            levelsProvider.overrideWithValue(sampleLevels()),
            clockProvider.overrideWithValue(() => today),
            adServiceProvider.overrideWithValue(ads),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ToolDialog(initial: ToolType.magnet, canUse: (_) => true),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('the tool popup gives a free tool for an ad, 5 a day', (
      tester,
    ) async {
      final ads = FakeAds();
      final store = returningPlayer(coins: 0);
      await pumpTools(tester, store, ads);
      int magnets() =>
          ((playerJson(store)['tools']! as Map)['magnet']! as num).toInt();
      final before = magnets();

      ads.watchedThrough = false;
      await tester.tap(find.byKey(const Key('ad-tool')));
      await tester.pump();
      expect(magnets(), before);
      expect(find.textContaining('didn’t finish'), findsOneWidget);

      ads.watchedThrough = true;
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(const Key('ad-tool')));
        await tester.pump();
      }
      expect(magnets(), before + 5);
      expect(find.text('Got 1 free Magnet.'), findsOneWidget);
      expect(find.byKey(const Key('ad-tool')), findsNothing, reason: 'limit');

      // No ad loaded: no offer.
      await tester.pumpWidget(const SizedBox());
      await pumpTools(tester, MemoryStore(), ads..setReady(false));
      expect(find.byKey(const Key('ad-tool')), findsNothing);
      ads.setReady(true);
      await tester.pump();
      expect(find.byKey(const Key('ad-tool')), findsOneWidget);
    });

    Future<void> pumpSettings(
      WidgetTester tester, {
      required MemoryStore store,
      FakePurchases? purchases,
      FakeAds? ads,
      FakeAnalytics? analytics,
    }) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeProvider.overrideWithValue(store),
            levelsProvider.overrideWithValue(sampleLevels()),
            purchaseServiceProvider.overrideWithValue(purchases),
            adServiceProvider.overrideWithValue(ads),
            if (analytics != null)
              analyticsProvider.overrideWithValue(analytics),
          ],
          child: const MaterialApp(home: Scaffold(body: SettingsDialog())),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('Settings: Remove ads, bought once, stays bought', (
      tester,
    ) async {
      final store = MemoryStore();
      final shop = FakePurchases();
      final analytics = FakeAnalytics();
      await pumpSettings(
        tester,
        store: store,
        purchases: shop,
        ads: FakeAds(),
        analytics: analytics,
      );
      expect(find.text('₹299'), findsOneWidget);
      await tap(tester, 'remove-ads');
      expect(shop.purchases, 1);
      expect(find.byKey(const Key('ads-removed')), findsOneWidget);
      expect(find.text('Ads removed. Thank you!'), findsOneWidget);
      expect(analytics.names, contains('purchase'));
      expect(jsonDecode(store.data[OwnedProducts.storeKey]!), ['remove_ads']);

      // Offline next time, with a store that hasn't answered: still bought.
      await tester.pumpWidget(const SizedBox());
      await pumpSettings(tester, store: store, purchases: FakePurchases());
      expect(find.byKey(const Key('ads-removed')), findsOneWidget);
    });

    testWidgets('Settings: a cancelled purchase changes nothing; Restore '
        'finds one made before', (tester) async {
      final shop = FakePurchases(
        outcome: PurchaseOutcome.cancelled,
        inStoreAccount: {Products.removeAds},
      );
      await pumpSettings(tester, store: MemoryStore(), purchases: shop);
      await tap(tester, 'remove-ads');
      expect(find.byKey(const Key('remove-ads')), findsOneWidget);
      expect(find.byKey(const Key('ads-note')), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('restore-purchases')));
      await tester.tap(find.byKey(const Key('restore-purchases')));
      await tester.pump(AdsSection.restoreWait);
      await tester.pumpAndSettle();
      expect(shop.restores, 1);
      expect(find.text('Purchases restored.'), findsOneWidget);
      expect(find.byKey(const Key('ads-removed')), findsOneWidget);
    });

    testWidgets('Settings: not on sale yet; ad privacy choices where '
        'required', (tester) async {
      final ads = FakeAds()..privacyRequired = true;
      await pumpSettings(
        tester,
        store: MemoryStore(),
        purchases: FakePurchases(price: null),
        ads: ads,
      );
      expect(find.text('Not available in this version yet.'), findsOneWidget);
      await tap(tester, 'ad-privacy');
      expect(ads.privacyOpened, 1);

      // No store and no ads (tests, the web preview): nothing to show.
      await tester.pumpWidget(const SizedBox());
      await pumpSettings(tester, store: MemoryStore());
      expect(find.byKey(const Key('remove-ads')), findsNothing);
      expect(find.byKey(const Key('restore-purchases')), findsNothing);
    });
  });
}
