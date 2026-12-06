// Every screen on a small phone, with large text, and on tablets: nothing
// may overflow, and on a tablet the content stays in a centred column
// instead of stretching edge to edge (docs/PLAN.md → Phase 7).
import 'dart:async';
import 'dart:io';

import 'package:bead_bloom/app/app.dart';
import 'package:bead_bloom/app/providers.dart';
import 'package:bead_bloom/app/router.dart';
import 'package:bead_bloom/app/widgets/game_dialog.dart';
import 'package:bead_bloom/core/feedback.dart';
import 'package:bead_bloom/core/theme/tokens.dart';
import 'package:bead_bloom/data/models/player_data.dart';
import 'package:bead_bloom/features/journey/level_chest.dart';
import 'package:bead_bloom/features/play/play_screen.dart';
import 'package:bead_bloom/game/bead_game.dart';
import 'package:bead_bloom/data/account/account_service.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'account_test.dart' show FakeAccounts;
import 'ads_test.dart' show FakeAds, FakePurchases;
import 'engine/helpers.dart';
import 'widget_test.dart' show returningPlayer, today;

/// The Flutter SDK's copy of Roboto and the Material icons. The test font
/// draws every letter as a wide square, which overflows where real text
/// fits, so this test needs the real one.
String? _fontDir() {
  final root = Platform.environment['FLUTTER_ROOT'];
  // flutter_tester lives in <sdk>/bin/cache/artifacts/engine/<platform>/.
  var dir = File(Platform.resolvedExecutable).parent;
  for (final candidate in [
    if (root != null) Directory('$root/bin/cache/artifacts'),
    for (var i = 0; i < 4; i++) dir = dir.parent,
  ]) {
    final fonts = Directory('${candidate.path}/material_fonts');
    if (File('${fonts.path}/roboto-regular.ttf').existsSync()) {
      return fonts.path;
    }
  }
  return null;
}

Future<void> _loadFonts(String dir) async {
  Future<ByteData> data(String file) async =>
      ByteData.sublistView(File('$dir/$file').readAsBytesSync());
  final roboto = FontLoader('Roboto');
  for (final weight in ['regular', 'medium', 'bold', 'black']) {
    roboto.addFont(data('roboto-$weight.ttf'));
  }
  await roboto.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(data('materialicons-regular.otf'))).load();
}

typedef _Screen = ({Size size, double ratio, double text});

const _screens = <String, _Screen>{
  'small phone 320x568': (size: Size(320, 568), ratio: 2, text: 1),
  'phone with 130% text': (size: Size(360, 740), ratio: 3, text: 1.3),
  'tablet 768x1024': (size: Size(768, 1024), ratio: 2, text: 1),
  'tablet 1024x1366': (size: Size(1024, 1366), ratio: 2, text: 1),
};

void main() {
  final fonts = _fontDir();
  setUpAll(() async {
    if (fonts != null) await _loadFonts(fonts);
  });
  final levels = sampleLevels();

  for (final MapEntry(key: name, value: screen) in _screens.entries) {
    testWidgets(
      'every screen fits a $name',
      skip: fonts == null, // no Flutter SDK fonts found
      (tester) async {
        tester.view
          ..physicalSize = screen.size * screen.ratio
          ..devicePixelRatio = screen.ratio;
        tester.platformDispatcher.textScaleFactorTestValue = screen.text;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final wide = screen.size.width > AppLayout.contentWidth + 32;
        final band = Rect.fromCenter(
          center: Offset(screen.size.width / 2, 0),
          width: AppLayout.contentWidth + 1,
          height: double.infinity,
        );

        // Everything but the last level is done, so it opens the biggest
        // board (32 wide) and the Journey's end.
        final store = returningPlayer(
          coins: 900,
          checkedInToday: true,
          stars: {for (final l in levels.take(levels.length - 1)) l.id: 3},
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              storeProvider.overrideWithValue(store),
              levelsProvider.overrideWithValue(levels),
              feedbackProvider.overrideWithValue(const SilentFeedback()),
              clockProvider.overrideWithValue(() => today),
              // Linked to both, so the delete popup has every line.
              // Every ad offer and the Remove ads section show.
              adServiceProvider.overrideWithValue(
                FakeAds()..privacyRequired = true,
              ),
              purchaseServiceProvider.overrideWithValue(FakePurchases()),
              accountServiceProvider.overrideWithValue(
                FakeAccounts(
                    methods: const [SignInMethod.google, SignInMethod.apple],
                  )
                  ..current = const Account(
                    uid: 'me',
                    linked: {SignInMethod.google, SignInMethod.apple},
                    email: 'a.rather.long.name@example.com',
                  ),
              ),
            ],
            child: const BeadBloomApp(),
          ),
        );

        // Overflows and other layout errors, with the screen they were on.
        final errors = <String>[];
        var where = 'start';
        final previous = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(
          '$where: ${details.exceptionAsString().split('\n').first}',
        );
        try {
          Future<void> wait() async {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)),
            );
            for (var i = 0; i < 12; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          }

          await wait();
          final router = ProviderScope.containerOf(
            tester.element(find.byType(BeadBloomApp)),
          ).read(routerProvider);
          for (final route in [
            '/',
            '/tasks',
            '/daily',
            '/trophies',
            '/ranking',
            '/chapters',
            '/challenge/2026-12-05',
            '/play/3',
            '/play/${levels.length - 1}',
          ]) {
            where = route;
            router.go(route);
            await wait();
            await tester.pump(const Duration(seconds: 2));
            if (!wide) continue;
            // On a tablet the content keeps to the centred column.
            switch (route) {
              case '/':
                final node = find.byKey(Key('level-${levels.length - 1}'));
                expect(band.contains(tester.getCenter(node)), isTrue);
              case '/daily':
                final play = find.byType(PrimaryButton);
                expect(
                  tester.getSize(play).width,
                  lessThanOrEqualTo(AppLayout.contentWidth),
                );
              case '/play/3':
                final left = tester.getCenter(find.text('Undo')).dx;
                final right = tester.getCenter(find.text('Magnet')).dx;
                expect(right - left, lessThan(AppLayout.contentWidth));
            }
          }

          // The settings popup over a level.
          where = 'settings';
          await tester.tap(find.byTooltip('Settings'));
          await wait();
          expect(
            tester
                .getSize(
                  find
                      .descendant(
                        of: find.byType(Dialog),
                        matching: find.byType(Material),
                      )
                      .first,
                )
                .width,
            lessThanOrEqualTo(AppLayout.dialogWidth),
          );
          await tester.tap(find.byTooltip('Close'));
          await wait();

          // The tool popup, with its free-tool ad.
          where = 'tools';
          await tester.tap(find.text('Magnet'));
          await wait();
          expect(find.byKey(const Key('ad-tool')), findsOneWidget);
          await tester.tap(find.byTooltip('Close'));
          await wait();

          // Level complete, with the double-coins ad and a long name.
          where = 'level complete';
          unawaited(
            showDialog<void>(
              context: tester.element(find.byType(Scaffold).first),
              builder: (_) => LevelCompleteDialog(
                levelName: 'Lighthouse at Dusk',
                outcome: const LevelOutcome(
                  taps: 214,
                  par: 207,
                  toolsUsed: 1,
                  bestCombo: 14,
                ),
                reward: const LevelReward(
                  coins: 100,
                  stars: 2,
                  firstClear: true,
                  newBest: true,
                  bestCombo: 14,
                  comboCoins: 30,
                  chestPoints: 3,
                ),
                coins: 123456,
                hasNext: true,
                onShare: () async {},
                onDoubleCoins: () async => false,
              ),
            ),
          );
          await wait();
          expect(find.byKey(const Key('double-coins')), findsOneWidget);
          // Each choice keeps its label on one line (no "Sha / re").
          for (final label in ['Journey', 'Replay', 'Share']) {
            expect(
              tester.getSize(find.text(label)).height,
              lessThan(2 * (AppText.label + 1) * screen.text),
              reason: label,
            );
          }
          expect(find.byKey(const Key('best-combo')), findsOneWidget);
          expect(find.byKey(const Key('chest-progress')), findsOneWidget);
          // On a small phone the popup scrolls to its last row.
          await tester.ensureVisible(find.text('Replay'));
          await tester.pump();
          await tester.tap(find.text('Replay'));
          await wait();

          // A brain level: its popup, the taps-left chip, then out of taps.
          where = 'brain level';
          router.go('/play/16');
          await wait();
          await tester.pump(const Duration(seconds: 2));
          expect(find.byKey(const Key('brain-limit')), findsOneWidget);
          await tester.tap(find.byKey(const Key('brain-go')));
          await wait();
          expect(find.byKey(const Key('taps-left')), findsOneWidget);
          where = 'out of taps';
          final brain = tester
              .widget<GameWidget<BeadBoardGame>>(
                find.byType(GameWidget<BeadBoardGame>),
              )
              .game!;
          brain.puzzle.tapLimit = brain.puzzle.placements;
          final h = brain.puzzle.hint()!;
          brain
            ..handleTap(brain.layout.cellCenter(h.tap.row, h.tap.col))
            ..handleTap(brain.layout.slotCenter(0));
          await wait();
          expect(find.byKey(const Key('taps-coins')), findsOneWidget);
          await tester.tap(find.byTooltip('Close'));
          await wait();

          // The level chest opening.
          where = 'level chest';
          unawaited(
            showDialog<void>(
              context: tester.element(find.byType(Scaffold).first),
              builder: (_) => const LevelChestDialog(
                reward: Reward(150, {ToolType.magicBox: 1}),
              ),
            ),
          );
          await wait();
          await tester.pump(const Duration(seconds: 2));
          expect(find.byKey(const Key('chest-coins')), findsOneWidget);
          await tester.tap(find.byKey(const Key('chest-great')));
          await wait();

          // Deleting the account: are you sure, then done.
          where = 'delete account';
          await tester.tap(find.byTooltip('Settings'));
          await wait();
          await tester.ensureVisible(find.byKey(const Key('delete-account')));
          await tester.tap(find.byKey(const Key('delete-account')));
          await wait();
          expect(find.text('Delete account?'), findsOneWidget);
          final confirm = find.byKey(const Key('confirm-delete-account'));
          await tester.ensureVisible(confirm);
          await tester.tap(confirm);
          await wait();
          expect(find.text('Account deleted'), findsOneWidget);
          await tester.tap(find.byKey(const Key('start-again')));
          await wait();
        } finally {
          FlutterError.onError = previous;
        }
        expect(errors.toSet(), isEmpty);

        // End the game loop and the timers before the test closes.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3));
      },
    );
  }
}
