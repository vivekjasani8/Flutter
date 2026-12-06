# Bead Bloom

A relaxing bead colour-sorting pixel-art puzzle for Android and iOS (Flutter + Flame + Firebase).
The full build plan is in `docs/PLAN.md`. Read it before starting a phase.

## Current phase

**Phase 7 – Content and polish: started** (branch `phase-7-content`). Levels: 80 of 60–100 (all eight chapters), chapters of 10 (`assets/levels/index.json` lists them in play order). Chapter names live in `chapterNames` (`core/meta/meta_rules.dart`); `Chapter.name`. Chapters 2–8 (Fruit Garden, Seaside, Forest Friends, Sweet Bakery, Winter Village, City Trip, Night Sky) are drawn in Python: `tool/art/art.py` has a text `Canvas` (`rect`, `circle`, `ellipse`, `poly`, `paste`, `fill_where`) and a `Chapter` runner; one script per chapter (`tool/art/ch3.py`). `python tool/art/ch3.py --sheet x.png` draws a preview; `python tool/art/ch3.py assets/levels` writes the files, then run the validator with `--write-par`. Par depends on the seed as much as the drawing: `dart run tool/try_seeds.dart <files>` lists par for 8 seeds, so pick seeds that make par climb gently through a chapter (chapter 3: 86 to 118; chapter 4: 74 to 123; chapter 5: 83 to 142; chapter 6: 88 to 180; chapter 7: 90 to 198; chapter 8: 90 to 207), and put the level with the best picture last (it is the chapter cover). Validator traps: each colour needs 3+ cells, at most 5% of cells may start home (no colour may cover about half the picture; split big backgrounds into two tones), par may not jump more than 40% between neighbours. Many thin stripes or wedges push par up a lot; small separate details (eyes, feet, spots) add a few taps each. Shaped boards: `.` cells are not part of the board, so from chapter 4 the board follows the picture's outline (a donut can even have a hole) (the engine, Flame board, thumbnails and share picture all skip them). With no background the subject is the biggest colour, so split it into two tones; from level 31 chunks are 3–10. The Journey is one path through every chapter with a gate (`chapter-gate-N`) after each. From level 61 chunks are 2–8 and boards may reach 32×32 (chapters 7–8 keep to 30 or less). The win celebration is in: the finished picture grows to fill the screen as the tray fades (`BoardLayout.showcase`, `BeadBoardGame._showcase`, a bead ripple via `BeadSprite.pop`), then `ConfettiBurst` (bead-shaped, the picture's colours, seeded) over the Level complete popup, whose coin pill counts up; popups grow in with `PopIn`. Sounds and music are now generated in code (`dart run tool/gen_sounds.dart`, `dart run tool/gen_music.dart`); the music is a 16 kHz WAV of about 1.3 MB because there is no audio encoder here. Colour-blind mode is in (Settings → Colour-blind mode, `SettingsData.colorBlind`): `game/bead_symbols.dart` gives each palette colour its own shape (by palette index, so it is the same in every level), drawn on the bead images (`BeadArt.symbols`) and faintly on empty cells (`BoardLayer`); `PlayScreen` switches `BeadBoardGame.symbols` when the setting changes mid-level. Small phones and tablets: on a tablet, lists, cards, the calendar, the chapter grid, the Journey path and the level's tool bar keep to a centred column (`AppLayout.contentWidth` 560, `AppLayout.side(width)` for list padding, in `core/theme/tokens.dart`); popups are at most `AppLayout.dialogWidth` 440 (the theme's `dialogTheme`). `test/layout_test.dart` opens every screen at 320×568, with 130% text, and on two tablets, using the SDK's real Roboto (the test font's wide squares overflow where real text fits), and fails on overflows or stretched layouts. Low-end performance: draw calls are what cost on a weak phone, so a frame on a 32×32 board is about a dozen. `game/tile_atlas.dart` has `TileAtlas` (small pictures drawn once into one image) and `AtlasBatch` (copies of them for one `drawRawAtlas` call). `BeadArt` keeps every bead colour in one atlas; `BeadBatch` draws all still beads in one call per layer (board, storage), and a moving bead (`BeadSprite.still` false) draws itself. `BoardLayer` is one `Vertices` mesh (cell fills, then one-pixel grid-line runs), `TargetRings` pre-draws its pulse sizes, and the tray keeps its text and paths. `test/game/frame_cost_test.dart` counts the draws and checks every bead is drawn once a frame. `main()` starts Hive, levels, sounds, music and Firebase side by side. Edge cases: the win is recorded on the move that completes the picture (`PlayScreen._recordWin`, from `onBoardChanged`), and the popup follows the win zoom (`_celebrate`), so leaving or a kill mid-win keeps it; a check-in or task day starts only when the date moves forward (`isBefore` in `meta_rules.dart`, `TaskDay.on`), so moving the clock back pays nothing; the Ranking gives up after `RankingScreenTimeout` (12 s); Expand charges only after it works. Tests: `test/edge_cases_test.dart`, `test/game/fast_taps_test.dart`. Next: art and mascot wait for an artist (docs/PLAN.md → Phase 7).

**Phase 6 – Firebase online features: done in code** (merged into `bead-bloom`): Firebase projects `beadbloom-dev` / `beadbloom-prod`, Android `dev`/`prod` flavors, config files, Firebase start + anonymous sign-in (`lib/firebase/online_services.dart`). Setup notes: `docs/FIREBASE_SETUP.md`. Firestore: `(default)` in **asia-south1** in both projects; `firebase.json` pins the location. Anonymous sign-in is on in both. `firestore.rules` and `firestore.indexes.json` are deployed to **dev only**; prod still runs deny-all. Cloud Functions in `functions/` (TypeScript, region asia-south1): `getServerTime`, `completeLevel` (the only writer of leaderboard progress), `weeklyReset` (Mondays 00:00 UTC, prizes to inboxes), `claimInbox`, `dailyReminder` (hourly). Logic in `src/logic.ts`, Firestore work in `src/store.ts` (takes a db, so tests use the emulator), level data generated from `assets/levels` at build. `cd functions; npm test` (unit) and `npm run test:emulator` (rules + Functions; needs Java, installed per-user). Not deployed: needs the Blaze plan. The phone keeps the coin balance; the server owns leaderboards and prizes. App side: `data/sync/online_sync.dart` (`OnlineSync`: server clock offset, `CompletionQueue` sent in order, prize claims), `data/remote/firebase_online_api.dart` (callables in asia-south1; `failed-precondition`/`invalid-argument` = `RefusedError`, dropped), `data/remote/leaderboard_repository.dart`, `features/leaderboard/ranking_screen.dart`; providers `onlineApiProvider`, `leaderboardRepoProvider` (null offline/tests), `onlineSyncProvider`, `clockOffsetProvider` (feeds `clockProvider`), `prizePopupsProvider`. Local end-to-end check: `firebase emulators:exec --only auth,functions,firestore --project demo-beadbloom "<script>"` (Functions at `http://127.0.0.1:5001/demo-beadbloom/asia-south1/<name>`). Cloud save: `data/sync/save_sync.dart` (`SaveSync`, `chooseSave`), `data/remote/firestore_cloud_save.dart`; providers `cloudSaveStoreProvider`, `authUidProvider`, `saveSyncProvider` are null/empty offline and in tests, and main() overrides them when Firebase starts. Daily Tasks: `TaskDay` in `PlayerData.tasks` (resets when the day key changes), rules `dailyTasks`/`taskPoints`/`taskChestReward` in `meta_rules.dart`, `features/tasks/tasks_screen.dart`; sharing in `features/share/share_picture.dart` (Share button on Level complete). Analytics: `core/analytics.dart` (`GameAnalytics`; `analyticsProvider` is `NoAnalytics` offline and in tests, `FirebaseGameAnalytics` when online); Crashlytics starts in `OnlineServices`; both collect in release builds only. Daily reminder: `data/sync/reminder_sync.dart` (`ReminderSync`, `PushService`, `ReminderStore`), `data/remote/firebase_push.dart` (FCM by installation ID, not tokens); providers `pushServiceProvider`, `reminderStoreProvider`, `reminderSyncProvider` (null offline and in tests); Function `dailyReminder` (hourly; `sendReminders` in `store.ts`); Android channel `daily_reminder` in `MainActivity.kt`. `reminders` rules are deployed to dev. Accounts: `data/account/account_service.dart` (`AccountService`, `LinkResult`), `data/remote/firebase_account_service.dart` (Google via google_sign_in + `linkWithCredential`, Apple on iOS), `features/settings/account_section.dart`; providers `accountServiceProvider` (null offline/tests), `accountProvider`. App Check starts in `OnlineServices` (debug provider unless prod release; token from the git-ignored `dart_defines/dev.json`: `flutter run --flavor dev --dart-define-from-file=dart_defines/dev.json`); dev Android is registered in App Check; Functions `completeLevel`/`claimInbox` use `enforceAppCheck` outside the emulator. Google sign-in is on in both projects (dev Android works with the debug key; prod needs the release SHA-1). Still waiting on the owner: Analytics (prod).
Leftovers: device test of pinch-zoom and 32x32 boards (Phase 2); the 5-person playtest on real phones (Phase 3).

## App map

- `main.dart` opens Hive, loads the levels and preloads the sounds, then overrides `storeProvider`, `levelsProvider` and `musicProvider` in the `ProviderScope` (tests override them with `MemoryStore` and the level files, and `feedbackProvider` with `SilentFeedback`).
- `app/providers.dart`: `playerProvider` (`PlayerNotifier`: coins, tools, best stars, tutorial flag; saved on every change), `progressProvider` (unlocks, current level, new player), `configProvider` (`GameConfig`: prices, rewards, flags; Remote Config defaults), `settingsProvider`, `feedbackProvider` (sound + haptics, gated by settings), `clockProvider` (today; tests fix it), `chaptersProvider`, `claimablesProvider` (red dots), `analyticsProvider`. `app/router.dart`: a 5-tab shell (`/tasks`, `/daily`, `/` Journey, `/trophies`, `/ranking`, see `app/shell.dart`) plus full-screen `/play/:index`, `/challenge/:yyyy-MM-dd` and `/chapters`; a new player starts at `/play/0`.
- `core/meta/meta_rules.dart`: date keys, 7-day check-in (a missed day restarts at day 1), daily seed/level/chests, chapters and gifts, trophies (`Trophy`, not `Badge`, to avoid Flutter's `Badge`). `PlayerNotifier` has the claim methods.
- `data/`: `KeyValueStore` (Hive or memory), `PlayerRepository` (player JSON under `player`, games in progress under `game.<levelId>`), `PlayerData`, `SettingsData`. `core/economy.dart`: `GameConfig`. `core/feedback.dart`: `Sfx`, `AppFeedback` (sound files in `assets/audio/`, made by `tool/gen_sounds.dart`; they mix with other apps' audio). `core/music.dart`: `MusicPlayer`, `AppMusic` (the looping `music.wav` from `tool/gen_music.dart`, through `FlameAudio.bgm`, which pauses in the background); `musicProvider` is `SilentMusic` in tests, and `BeadBloomApp` turns it on and off with the Music setting. Both generators use `tool/audio/synth.dart` (bells, FM, noise, reverb, WAV writer).
- `features/journey/` (path, `SceneryPainter`, `Mascot`, chapter gate, check-in popup once per session), `features/checkin/`, `features/daily_challenge/`, `features/chapters/`, `features/trophies/`, `features/play/` (screen, top bar, action bar, `LevelCompleteDialog`, `ConfettiBurst`), `features/tasks/`, `features/share/`, `features/shop/` (`ToolDialog`, tool names and icons), `features/settings/`. Popups use `GameDialog` and `PrimaryButton` (`app/widgets/game_dialog.dart`).
- Widget tests: `pumpAndSettle` never ends while a Flame game is on screen; pump fixed durations instead.

## Game map (`lib/game/`, Flame)

- `bead_game.dart`: `BeadBoardGame`. Taps arrive from `PlayScreen` (`handleTap`, `handleScaleUpdate`); the engine decides, the game animates `MoveResult` batches in order (placement, then settle), then slides storage into its sorted slots. When solved it runs the win showcase before calling `onSolved`. Input is locked while beads fly (`busy`).
- `play_controller.dart`: pure tap logic (lift, put down, switch, place, store, storage full) → `TapOutcome`.
- `board_layout.dart`: all screen positions (board above, storage tray below, Expand area, zoom/pan).
- `bead_art.dart`: every bead colour and state drawn once into one atlas image (redrawn when the size or colour-blind symbols change). `tile_atlas.dart`: `TileAtlas`, `AtlasBatch`. `bead_symbols.dart`: the colour-blind shapes. `components/`: bead sprite (flight, lift, squash, shake, pulse) and `BeadBatch` (all still beads in one call), board layer (one triangle mesh), target rings, tray, count badge. Keep a frame to a handful of draw calls (`test/game/frame_cost_test.dart`).
- Everything is added to the game root in screen coordinates (no Flame camera).

## Browser preview (local only)

`web/` is git-ignored. To preview: `flutter create --platforms web --org com.vivekjasani --project-name bead_bloom .` (once), then `flutter run -d web-server --web-port 8123 --web-hostname localhost`. Boards differ from phones on web: the RNG's 32-bit multiply loses precision in JavaScript, so seeds scramble differently there.

## Engine map (`lib/engine/`, import `engine.dart`)

- `puzzle.dart`: the rules. `lift` → `Selection`; `placeAt` / `placeInStorage` → `MoveResult` (batches to animate: place/store, then settle); tools; `hint`; `toJson`/`fromJson`; `checkInvariants`.
- `scramble.dart`: seeded generator. `level_def.dart`: level file format. `storage.dart`: colour-block tray. `solver.dart`: greedy bot. `scoring.dart`: par and stars.
- Bead ids are stable for a level: the view keeps one sprite per bead id.
- Level tools: `dart run tool/validate_levels.dart [--write-par]`, `dart run tool/try_seeds.dart <level.json>…`, `dart run tool/play.dart <level.json>`, `dart run tool/png_to_level.dart <art.png> --id … --name …`. After changing a level, run the validator with `--write-par`.

## Hard rules

- `lib/engine/` is **pure Dart**: no `package:flutter` or `package:flame` imports. The validator CLI in `tool/` imports it, so it must run with plain `dart`. The engine returns move events; the Flame layer only animates them.
- Beads are never created or destroyed, only moved. Beads in storage always equal empty cells. Assert this in tests.
- One seeded RNG (xorshift32) for everything random, so the same seed gives the same board on every device.
- Matrix indices in code are always `[row][col]`.
- The game must play fully offline. Local save is the source of truth; Firestore syncs later.

## Gameplay rules (final, agreed Dec 5, 2026; details in docs/PLAN.md → Core gameplay rules)

1. Lift: tapping an unlocked bead lifts its whole group, connected in **8 directions**. Show the count badge and circle the empty target cells.
2. Source order: nearest to the tapped bead first (straight-line distance).
3. Place: the player taps a target cell (the anchor). It fills first, then the fill spreads through empty same-colour cells connected in **8 directions**, nearest first by BFS steps. Filled cells block it.
4. Leftover beads stay lifted for another target tap or storage.
5. The player always picks the target. Nothing places itself.
6. Tapping storage sends lifted beads there (as many as fit).
7. Tap the lifted group again to put it down. Tap another bead to switch groups.
8. Storage drops beads in automatically (settle) when a matching cell is empty.
9. Storage is sorted into colour blocks.

## UI decisions

- Beads: rounded squares, about 80% of the cell, with a white top highlight. A misplaced bead has a darker 3 px bottom edge (raised). A bead that is home sits flat.
- Cells: target colour lightened about 55%, with a hairline border.
- Design tokens live in `lib/core/theme/` (see docs/PLAN.md → Screens and UI design).

## Git

- Repo: `git@github.com:vivekjasani8/Flutter.git`, branch **`bead-bloom`** (separate history). `main` in that repo is a different app (Idle Miner Sim). Never push to or merge into `main`.
- Feature work: branch off `bead-bloom` and open PRs into `bead-bloom`.
- Commit as `vivekjasani8` (set in this repo's local git config).

## Commands

Android builds need a flavor: `flutter run --flavor dev` (beadbloom-dev) or `--flavor prod` (beadbloom-prod, the store build).

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
```
