import 'dart:async';
import 'dart:convert';

import 'package:bead_bloom/app/app_root.dart';
import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/core/analytics.dart';
import 'package:bead_bloom/core/economy.dart';
import 'package:bead_bloom/core/feedback.dart';
import 'package:bead_bloom/core/meta/meta_rules.dart' show chapterName;
import 'package:bead_bloom/core/music.dart';
import 'package:bead_bloom/core/theme/tokens.dart';
import 'package:bead_bloom/data/account/account_service.dart';
import 'package:bead_bloom/data/ads/ad_service.dart';
import 'package:bead_bloom/data/local/key_value_store.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/data/purchases/purchase_service.dart';
import 'package:bead_bloom/data/sync/reminder_sync.dart';
import 'package:bead_bloom/engine/engine.dart';
import 'package:bead_bloom/features/journey/mascot.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'engine/helpers.dart';

/// Every app test runs on this day.
final today = DateTime(2026, 12, 5, 10);

/// Remembers every analytics event.
class FakeAnalytics implements GameAnalytics {
  final events = <(String, Map<String, Object>)>[];

  Iterable<String> get names => events.map((e) => e.$1);

  int resets = 0;

  @override
  void log(String event, [Map<String, Object> params = const {}]) =>
      events.add((event, params));

  @override
  void reset() => resets++;
}

/// Notifications the player taps (no permission, no installation ID).
class TappedPush implements PushService {
  final taps = StreamController<String>.broadcast();

  @override
  Future<bool> allowed({required bool ask}) async => false;

  @override
  Future<String?> installationId() async => null;

  @override
  Stream<String> get idChanges => const Stream.empty();

  @override
  Stream<String> get openedRoutes => taps.stream;
}

/// Remembers each time the music was turned on or off.
class RecordingMusic implements MusicPlayer {
  final calls = <bool>[];

  @override
  void setOn(bool on) => calls.add(on);
}

Future<void> pumpApp(
  WidgetTester tester,
  MemoryStore store, {
  GameAnalytics analytics = const NoAnalytics(),
  PushService? push,
  MusicPlayer music = const SilentMusic(),
  AccountService? accounts,
  AdService? ads,
  PurchaseService? purchases,
  GameConfig? config,
}) async {
  tester.view.physicalSize = const Size(1170, 2532); // a 390x844 phone
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppRoot(
      overrides: [
        storeProvider.overrideWithValue(store),
        levelsProvider.overrideWithValue(sampleLevels()),
        feedbackProvider.overrideWithValue(const SilentFeedback()),
        clockProvider.overrideWithValue(() => today),
        analyticsProvider.overrideWithValue(analytics),
        pushServiceProvider.overrideWithValue(push),
        musicProvider.overrideWithValue(music),
        if (accounts != null)
          accountServiceProvider.overrideWithValue(accounts),
        adServiceProvider.overrideWithValue(ads),
        purchaseServiceProvider.overrideWithValue(purchases),
        if (config != null) configProvider.overrideWithValue(config),
      ],
    ),
  );
  // Let a Flame game (if any) load, then draw.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await settle(tester);
}

/// A store with a returning player (level 1 done, tutorial seen).
MemoryStore returningPlayer({
  int coins = 560,
  Map<String, int>? stars,
  bool checkedInToday = false,
}) {
  final player = PlayerData.newPlayer().copyWith(
    coins: coins,
    stars: stars ?? {'c01_l01': 2},
    tutorialDone: true,
    checkInDay: checkedInToday ? 1 : 0,
    checkInLast: checkedInToday ? '2026-12-05' : null,
  );
  return MemoryStore()..data['player'] = jsonEncode(player.toJson());
}

/// The Journey node for level index [i] says [label] to screen readers.
void expectNode(WidgetTester tester, int i, String label) {
  final node = tester.getSemantics(find.byKey(Key('level-$i')));
  expect(node.label, startsWith(label)); // then the level's name
}

/// Pumps for a while. (pumpAndSettle never ends while a game loop runs.)
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> openLevel(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(Key('level-$index')));
  await settle(tester);
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await settle(tester);
}

Map<String, Object?> savedPlayer(MemoryStore store) =>
    jsonDecode(store.data['player']!) as Map<String, Object?>;

void main() {
  testWidgets('new player: level 1 tutorial, then Journey and check-in', (
    tester,
  ) async {
    final store = MemoryStore();
    await pumpApp(tester, store);
    expect(find.textContaining('Lv.1'), findsOneWidget);
    expect(find.text('Tap a bead to pick up its whole group.'), findsOneWidget);
    expect(find.text('Daily Check-in'), findsNothing, reason: 'no menus first');

    await tester.tap(find.byKey(const Key('action-Hint')));
    await tester.pump();
    expect(
      find.text('Lift the pulsing beads, then tap storage.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3)); // message timer runs out

    // Back to the Journey: the check-in popup opens once.
    await tester.tap(find.byTooltip('Back to the Journey'));
    await settle(tester);
    expect(find.text('Daily Check-in'), findsOneWidget);
    await tester.tap(find.byKey(const Key('claim-checkin')));
    await settle(tester);
    expect(find.text('Claimed! See you tomorrow.'), findsOneWidget);
    expect(savedPlayer(store)['coins'], 600);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);

    expect(find.text('Bead Bloom'), findsOneWidget);
    expectNode(tester, 0, 'Level 1, play');
    expectNode(tester, 1, 'Level 2, locked');
    expect(find.byKey(const Key('tab-Journey')), findsOneWidget);
    expect(find.byKey(const Key('tab-Daily')), findsOneWidget);
    expect(find.byType(Mascot), findsOneWidget);
  });

  testWidgets('returning player: Journey, then resume a game', (tester) async {
    final levels = sampleLevels();
    final inProgress = Puzzle.fromLevel(levels[1]);
    final h = inProgress.hint()!;
    inProgress.placeInStorage(inProgress.lift(h.tap.row, h.tap.col)!);
    final store = returningPlayer(checkedInToday: true)
      ..data['game.c01_l02'] = jsonEncode(inProgress.toJson());

    final analytics = FakeAnalytics();
    await pumpApp(tester, store, analytics: analytics);
    expect(find.text('Daily Check-in'), findsNothing, reason: 'claimed today');
    expectNode(tester, 0, 'Level 1, done');
    expectNode(tester, 1, 'Level 2, play');
    expect(find.text('Chapter 1 · First Blooms'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('560'), findsOneWidget);

    await openLevel(tester, 1);
    expect(find.textContaining('Lv.2'), findsOneWidget);
    expect(
      find.text('Welcome back! Your picture is just as you left it.'),
      findsOneWidget,
    );
    final (event, params) = analytics.events.single;
    expect(event, 'level_start');
    expect(params, {'level': 'c01_l02', 'daily': 0, 'resumed': 1});
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Tasks tab: points today and a chest to open', (tester) async {
    final store = returningPlayer(coins: 100, checkedInToday: true);
    final player = PlayerData.fromJson(savedPlayer(store)).copyWith(
      tasks: const TaskDay(
        day: '2026-12-05',
        pictures: 1,
        daily: true,
        checkIn: true,
      ),
    );
    store.data['player'] = jsonEncode(player.toJson());
    final analytics = FakeAnalytics();
    await pumpApp(tester, store, analytics: analytics);
    expect(
      tester.getSemantics(find.byKey(const Key('tab-Tasks'))).label,
      'Tasks, something to claim',
    );

    await tester.tap(find.byKey(const Key('tab-Tasks')));
    await settle(tester);
    expect(find.text('Daily Tasks'), findsOneWidget);
    expect(find.byKey(const Key('task-points')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('task-points'))).data,
      '40',
    );

    await tester.tap(find.byKey(const Key('task-chest-60')));
    await settle(tester);
    expect(find.text('Great!'), findsNothing, reason: 'not enough points');
    await tester.tap(find.byKey(const Key('task-chest-30')));
    await settle(tester);
    await tester.tap(find.text('Great!'));
    await settle(tester);
    expect(savedPlayer(store)['coins'], 200);
    expect(
      tester.getSemantics(find.byKey(const Key('tab-Tasks'))).label,
      'Tasks',
    );

    await tester.tap(find.byKey(const Key('tab-Ranking')));
    await settle(tester);
    expect(analytics.names, contains('leaderboard_open'));
  });

  testWidgets('tools: buy one, use one; settings are saved', (tester) async {
    final store = returningPlayer(coins: 500, stars: {'c01_l01': 3});
    final music = RecordingMusic();
    await pumpApp(tester, store, music: music);
    expect(music.calls, [true], reason: 'music is on by default');
    await tester.tap(find.byTooltip('Close')); // today's check-in: later
    await settle(tester);
    await openLevel(tester, 1);
    expect(find.textContaining('Lv.2'), findsOneWidget);

    // The Magnet button opens the tool popup on the Magnet tab.
    await tester.tap(find.byKey(const Key('action-Magnet')));
    await settle(tester);
    expect(find.text('You have 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('buy-tool')));
    await settle(tester);
    expect(find.text('You have 4'), findsOneWidget);
    expect(find.text('Bought 1 Magnet.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('use-tool')));
    await settle(tester);
    expect(find.text('You have 4'), findsNothing, reason: 'popup closed');

    final saved = savedPlayer(store);
    expect(saved['coins'], 500 - 150);
    expect((saved['tools']! as Map)['magnet'], 3, reason: '3 + 1 bought - 1');
    final game =
        jsonDecode(store.data['game.c01_l02']!) as Map<String, Object?>;
    expect(game['toolsUsed'], 1);

    // Settings: turn sound off; it is saved.
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    await tester.tap(find.text('Sound'));
    await settle(tester);
    expect(
      (jsonDecode(store.data['settings']!) as Map<String, Object?>)['sound'],
      isFalse,
    );
    expect(find.text('Restart level'), findsOneWidget);

    // Colour-blind mode: saved, and the open level shows the symbols.
    final board = tester
        .widget<GameWidget<BeadBoardGame>>(
          find.byType(GameWidget<BeadBoardGame>),
        )
        .game!;
    expect(board.symbols, isFalse);
    await tester.ensureVisible(find.text('Colour-blind mode'));
    await tester.tap(find.text('Colour-blind mode'));
    await settle(tester);
    expect(
      (jsonDecode(store.data['settings']!)
          as Map<String, Object?>)['colorBlind'],
      isTrue,
    );
    expect(board.symbols, isTrue);

    // Theme: Dark is saved, and the screens and the board turn dark.
    expect(board.palette.isDark, isFalse);
    await tester.ensureVisible(find.text('Dark'));
    await tester.tap(find.text('Dark'));
    await settle(tester);
    expect(
      (jsonDecode(store.data['settings']!) as Map<String, Object?>)['theme'],
      'dark',
    );
    expect(
      Theme.of(tester.element(find.text('Music'))).brightness,
      Brightness.dark,
    );
    expect(board.palette, AppPalette.dark);
    await tester.tap(find.text('Auto'));
    await settle(tester);
    expect(board.palette, AppPalette.light, reason: 'the test phone is light');

    // Auto-fill from storage: on by default; off is saved and reaches the
    // open level, and back on again.
    expect(board.autoFill, isTrue);
    await tester.ensureVisible(find.text('Auto-fill from storage'));
    await tester.tap(find.text('Auto-fill from storage'));
    await settle(tester);
    expect(
      (jsonDecode(store.data['settings']!) as Map<String, Object?>)['autoFill'],
      isFalse,
    );
    expect(board.autoFill, isFalse);
    expect(
      find.text('Tap a colour in storage, then a circled cell.'),
      findsOne,
    );
    await tester.tap(find.text('Auto-fill from storage'));
    await settle(tester);
    expect(board.autoFill, isTrue);

    // Music off: it stops at once and stays off.
    await tester.ensureVisible(find.text('Music'));
    await tester.tap(find.text('Music'));
    await settle(tester);
    expect(music.calls, [true, false]);
    expect(
      (jsonDecode(store.data['settings']!) as Map<String, Object?>)['music'],
      isFalse,
    );
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);

    // A finished colour shows a pill over the board for a moment.
    board.events.onColorDone!(BeadPalette.indexOf('R'), 3);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('color-done')), findsOneWidget);
    expect(find.text('Red done!'), findsOneWidget);
    expect(find.text('3 colours left'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('color-done')), findsNothing);
  });

  testWidgets('Daily tab: calendar, chests, and today\'s puzzle', (
    tester,
  ) async {
    final store = returningPlayer(checkedInToday: true);
    await pumpApp(tester, store);
    await tester.tap(find.byKey(const Key('tab-Daily')));
    await settle(tester);
    expect(find.text('Daily Challenge'), findsOneWidget);
    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Played 0 days this month'), findsOneWidget);
    expect(find.text('31 days'), findsOneWidget, reason: 'month-end chest');

    await tester.tap(find.byKey(const Key('play-today')));
    await settle(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await settle(tester);
    expect(find.text('Daily · Dec 5'), findsOneWidget);
    await tester.tap(find.byTooltip('Back to the Journey'));
    await settle(tester);
    expect(find.text('Daily Challenge'), findsOneWidget);
  });

  testWidgets('a tapped reminder opens the Daily tab', (tester) async {
    final push = TappedPush();
    final analytics = FakeAnalytics();
    await pumpApp(
      tester,
      returningPlayer(checkedInToday: true),
      push: push,
      analytics: analytics,
    );
    expect(find.text('Daily Challenge'), findsNothing);
    push.taps.add('/play/7'); // not a screen notifications may open
    await settle(tester);
    expect(find.text('Daily Challenge'), findsNothing);
    push.taps.add('/daily');
    await settle(tester);
    expect(find.text('Daily Challenge'), findsOneWidget);
    expect(analytics.names, contains('notification_open'));
  });

  testWidgets('Trophies and Chapters: claim rewards', (tester) async {
    final all = {for (final l in sampleLevels()) l.id: 3};
    final store = returningPlayer(coins: 100, stars: all, checkedInToday: true);
    await pumpApp(tester, store);

    // Every picture done: the Journey shows the last chapter, and First
    // Puzzle and Bead Fan can be claimed.
    final last = all.length ~/ 10;
    expect(find.text('Chapter $last · ${chapterName(last)}'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tab-Trophies')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('claim-firstPuzzle')));
    await settle(tester);
    expect(savedPlayer(store)['coins'], 150);
    expect(find.byKey(const Key('claim-firstPuzzle')), findsNothing);

    // Chapter 1 is complete: its gift opens once.
    await tester.tap(find.byKey(const Key('tab-Journey')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('open-chapters')));
    await settle(tester);
    expect(find.text('10/10'), findsWidgets);
    expect(find.text('Fruit Garden'), findsOneWidget);
    await tester.tap(find.byKey(const Key('claim-chapter-1')));
    await settle(tester);
    expect(find.text('Chapter 1 gift'), findsOneWidget);
    await tester.tap(find.text('Great!'));
    await settle(tester);
    expect(find.text('Gift claimed'), findsOneWidget);
    final saved = savedPlayer(store);
    expect(saved['coins'], 350);
    expect((saved['tools']! as Map)['magicBox'], 5);
  });
}
