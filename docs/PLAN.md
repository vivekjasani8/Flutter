# Bead Sort Puzzle – Flutter + Firebase Build Plan

Dec 3, 2026 · @Krishna

## Summary

We will build a relaxing colour-sorting puzzle for Android and iOS. The player rebuilds a piece of pixel art by moving scrambled beads onto cells whose background colour matches. The stack is **Flutter** for the app, the **Flame** game engine for the board, and **Firebase** for accounts, saves, leaderboards and live config. The plan runs in 8 phases, from project setup to store release, with a playable core loop by the end of phase 3.

**Core loop:** open a level → tap a bead to lift its group → tap a target cell (or storage) → beads fly there → stored beads drop in once their cells free up → picture complete → coins and stars → next level.

**Working name:** *Bead Bloom* (placeholder). We use our own name, art, characters and UI. The reference game is a model for mechanics and flow only, so we do not copy its branding or images.

| Decision | Choice |
| --- | --- |
| Platforms | Android 8+ and iOS 15+, portrait only |
| App framework | Flutter (latest stable), Dart |
| Board rendering | Flame engine inside a Flutter screen; menus are plain Flutter widgets |
| State management | Riverpod |
| Local save | Hive (or Isar), offline-first |
| Backend | Firebase Auth, Cloud Firestore, Cloud Functions, Remote Config, Analytics, Crashlytics, Cloud Messaging |
| Levels | Hand-drawn pixel art in JSON, scrambled at runtime by a seeded generator |
| Money | Soft currency (coins) first; ads and in-app purchases after launch |

## Game analysis

The 20 screenshots show one gameplay screen, 7 menu screens and 4 kinds of popup. They are tied together by a coin economy and three tools. Below is what each one does and how we will handle it.

| Screen in the reference | What it does | Our version |
| --- | --- | --- |
| Journey map | Winding path of level nodes on a scenic map. The next level glows with a PLAY button; done levels show a tick; locked ones show a padlock. Chapter gate at level 40. Coin balance at top right. | Keep. Original scene and mascot. |
| Gameplay (Lv.32) | Pixel-art board. Each cell has a target colour; beads sit on top in the wrong places. A 2×15 storage tray (30 slots) with a dashed 2-row "Expand" area underneath. Hint and fullscreen buttons; three tool buttons with counts. | Keep. This is the core. |
| Tool popup | Tabs for Magic Box, Fly Back and Magnet. Shows what the tool does, how many you own and your balance. Buy 1 for 150 coins, or use 1. | Keep. |
| Chapters | Grid of chapters, 10 levels each. Shows an art thumbnail and progress (e.g. 1/10). Finished chapters give a gift: 2 of each tool. | Keep. |
| Daily Check-in | 7-day reward track with coins and tools, one claim per day. | Keep, with our own reward values. |
| Daily Challenge | Month calendar with one puzzle per day, and chests at 7, 15 and 31 days played. | Keep. |
| Daily Tasks | Points for actions such as finishing artworks, sharing or using tools. Chests unlock at 30, 60 and 100 points. | Keep (phase 6). |
| Trophies | Badges with progress bars (First Puzzle, Bead Fan, ...). Monthly and Hall of Fame tabs. | Keep badges; Monthly and Hall of Fame come later. |
| Leaderboard | Weekly and All Time tabs. Top 3 on podiums with coin prizes; your own rank pinned at the bottom; tap a player for details. | Keep, with Firebase plus a Cloud Function for weekly reset and payouts. |
| Settings | Music, sound, vibration and notifications. | Keep, plus account and restore purchases. |

**How the mechanic works (from the screenshots):** tapping one black bead lifted the whole connected black group. 30 of them filled the tray. Their cells were left empty and showed their target colours. Black beads already in the tray then flew into the empty black cells on their own, and the tray dropped from 30 to 25. While beads are lifted, the game shows “Tap a circled slot to place the beads”. That means the player chooses where the beads go. We follow that: see the final rules below.

**What we change:** our own name, mascot and art; a clear win screen and star rating; and a level generator, so we don't need to hand-scramble every level.

## Core gameplay rules

A level is solved when every cell holds a bead of its own target colour. One rule makes the game always solvable: **beads are never created or destroyed, only moved.** Because of that, the number of beads in the tray always equals the number of empty cells.

**Board model**

- `Cell { row, col, targetColor, beadColor? }`. Cells outside the picture shape don't exist.
- A cell is **locked** when `beadColor == targetColor`. Locked beads can't be tapped.
- At the start, every cell is full. For each colour, the bead count equals the number of cells with that target colour.
- `Tray { capacity: 30, beads: List<Color> }`. Expanding adds 30 more slots (60 total), once per level.

**One tap, step by step**

> **Final rules, agreed Dec 5, 2026.** These replace the earlier auto-place design. The player always chooses where lifted beads go. A clickable prototype of these rules was reviewed in chat.

The interaction has two steps: **lift** a group, then **place** it on a target the player picks. All neighbour checks use **8 directions** (up, down, left, right and the 4 diagonals).

1. **Lift.** The player taps an unlocked bead of colour X. A flood fill in 8 directions collects the **group**: every connected, unlocked bead of colour X. The whole group rises (about 6 px, scale 1.1, white outline) and a count badge (×N) shows its size. Every empty cell with target X gets a pulsing dashed circle.
2. **Source order.** The group's beads are ordered by straight-line distance from the bead the player tapped, nearest first (ties: row, then column). The tapped bead always leaves first.
3. **Place on the board.** The player taps a circled cell, the **anchor**. The fill region is the set of empty X cells reachable from the anchor through empty X cells in 8 directions. Filled or locked cells block it. Region cells are ordered by BFS steps from the anchor (ties: straight-line distance, then row, then column). Source bead *k* flies to region cell *k*. The anchor always fills first.
4. **Extras stay lifted.** If the group has more beads than the region has cells, the leftover beads stay lifted, in their original source order. The player can tap another circled cell, which starts a new region from that anchor, or tap storage.
5. **The player always chooses.** Nothing places itself, even when only one region or one cell is valid.
6. **Storage as a target.** Tapping storage while beads are lifted sends as many lifted beads as fit there, in source order. The rest stay lifted. If storage is full, show “Storage full” and pulse the Expand button.
7. **Switch or cancel.** Tapping the lifted group again puts it back down. Tapping a different unlocked bead puts the current group down and lifts the new one. Tapping a locked bead does nothing.
8. **Storage drops in automatically (settle).** After each placement lands, check every empty cell. If storage holds a bead of that cell's target colour, the bead flies in. Repeat until nothing changes. The player never taps stored beads. *Option (Dec 6, 2026):* Settings → Auto-fill from storage (on by default) can turn this off. Then stored beads wait: tapping a colour in storage lifts all its stored beads, tapping a circled cell places them (rules 3 and 4), and tapping storage again puts them back. Those placements are not taps, so stars and leaderboards stay the same either way. Settle never touches the colour of the lifted group, because the cells that free up are where misplaced beads were sitting, and those cells have other target colours.
9. **Storage is sorted by colour.** Stored beads sit in colour blocks, and a new bead joins its colour's block. Blocks appear in the order their colour first arrived. Each block can show a small count.
10. **Win check** after every settle: all cells locked.

Bead flights: about 250 ms each on a Bézier arc, 25 ms apart, in source order.

**Why the player never gets stuck:** if storage holds N beads, then N cells are empty. Settle (rule 8) guarantees that no stored bead matches an empty cell. So each empty cell of colour X has a misplaced X bead somewhere on the board. Lifting that bead's group and tapping the empty cell always moves at least one bead home. So we don't need a fail state; a tight storage only costs extra taps. This fits the cozy tone. If you want pressure later, add a move limit or a timer as a separate mode.

**Why storage drops in automatically:** a stored bead can only go to a cell of its own colour, and that is always a correct, final move. So there is no decision to make by hand. Automatic drop keeps storage free, keeps the never-stuck guarantee simple, and makes the satisfying chain reactions. Players who prefer to move stored beads by hand can turn auto-drop off (rule 8's option), while the Remote Config flag `feature_manual_storage` offers that setting. The never-stuck argument still holds: a stored bead with an empty cell waiting can always be lifted and placed.

**Engine API (pure Dart)**

- `lift(r, c) → Selection?` returns the ordered group, or null for a locked or empty cell.
- `placeAt(selection, anchorR, anchorC) → MoveResult` returns the moves, the updated selection (leftover beads) and the settle moves.
- `placeInStorage(selection) → MoveResult`
- A `Selection` is UI-side state. It is never saved. On resume, nothing is lifted.

**Tools**

All three tools use one helper, `completeCell(c)`, which never breaks the bead-count rule:

- Find a bead of colour `c.target`. Look in the tray first, then in an unlocked board cell `d`.
- From the tray: swap. The tray slot takes `c`'s old bead, or is removed if `c` was empty.
- From cell `d`: swap the beads of `c` and `d`. Then run settle.

| Tool | Effect | Implementation |
| --- | --- | --- |
| Magic Box (wand) | Completes every cell of one colour | Pick the colour with the most beads in the tray (or else the most misplaced beads) and call `completeCell` on each of its unlocked cells |
| Fly Back (feather) | Sends every stored bead home | For each tray bead of colour X, find an unlocked X cell. If it's empty, place the bead; if it holds a wrong bead, swap them. Loop until nothing changes. This always ends, because each step locks a cell |
| Magnet | Completes 30 random cells | Shuffle the unlocked cells with a seeded RNG and call `completeCell` on 30 of them |
| Expand | Tray grows from 30 to 60 | Costs coins, once per level |
| Hint (bulb) | Shows the best next lift and target | Pick the (group, anchor) pair that sends the most beads home in one placement, i.e. the largest min(group size, region size). If no group has an empty target, pick the largest group and point at storage. Pulse the group and the anchor cell for 2 seconds |

**Edge cases to handle**

- Taps during an animation go into a queue, or are ignored until the board is idle. Never change the model halfway through a move.
- A group bigger than the region or the free storage: move as many beads as fit; the rest stay lifted.
- The app is closed while beads are lifted: nothing has moved yet, so on resume the group is simply put down.
- Beads that start in their correct cell are locked from the start. The generator keeps this under 5%.
- The app is closed mid-level: save the board after every move so the level resumes exactly.
- Undo: keep the last move only, free once per level, or for coins later.

## End-to-end user flow

The Journey map is the hub: every session starts there and every finished level returns there, one node further on. Daily loops branch off it to bring players back each day.

&#91;embedded content: user flow · launch to level complete, plus daily loops\]

**Step by step, first launch to level complete**

1. **Launch:** splash screen; sign in anonymously with Firebase in the background; load the local save, Remote Config and the level index. With no network, use cached or default values and carry on.
2. **New player?** Grant 500 coins and 3 of each tool, then go straight into level 1 with a 3-step pointing-hand tutorial. No menus first. Returning players land on the Journey map, which scrolls to their current level.
3. **Once a day on opening:** show the Check-in popup if today hasn't been claimed. Also claim any weekly leaderboard prizes waiting in the inbox.
4. **Tap PLAY:** build the board from the level file plus its seed, or restore the saved game in progress.
5. **Play:** tap a bead to lift its group → tap a circled target cell or storage → beads fly there → stored beads settle into freed cells. Repeat. When a group has nowhere to go, offer Expand or a tool. Hint, tools and Settings are always available.
6. **Solved:** the art zooms out, confetti plays, and the stars and coins popup appears. The completion is queued for `completeLevel` (leaderboard and cloud save). Badges and daily-task progress are checked.
7. **Chapter end** (every 10th level): a chapter gift popup, and the next chapter's art is unlocked on the Chapters screen.
8. **Back to Journey:** the mascot hops to the next node. From here the player can also open Daily Challenge, Tasks, Trophies or Ranking from the bottom nav.

## Screens and UI design

The app has 6 full screens and 9 popups, all on one shared set of components. Design them in Figma first, at 390×844 (phone) and 360×800 (small Android), and test on a tablet at 820×1180.

**Full screens**

| Screen | Key elements | Notes |
| --- | --- | --- |
| Splash / loading | Logo, progress bar | Sign in anonymously, load Remote Config and the level pack here |
| Home – Journey | Scrolling map, level nodes, mascot on the current level, coin pill, Settings, Check-in and Chapters buttons, bottom nav | Lazy-build nodes; auto-scroll to the current level |
| Gameplay | Top bar (back/settings, “Lv.N”, hint, zoom), board, tray, Expand button, 3 tool buttons with count badges | The board fills about 55% of the height; pinch-zoom for boards wider than 20 cells |
| Chapters | Grid of chapter cards: art thumbnail, progress bar, “Claim gift”, locked state | 10 levels per chapter |
| Daily Challenge | Month calendar, today highlighted, three reward chests, Play Today | Arrows to switch months |
| Profile / Trophies | Badge grid with progress, Badges / Monthly / Hall of Fame tabs |  |

**Popups (one shared `GameDialog` frame: title ribbon, close button, body, primary button)**

Settings · Daily Check-in · Daily Tasks · Leaderboard · Player card · Tool info / buy · Level complete · Out of space (Expand offer) · Gift claimed.

**Bottom navigation:** Tasks · Daily · Journey (the large centre button) · Trophies · Ranking. Show a red dot when there is something to claim.

**Design tokens (put them in `lib/core/theme/`)**

| Token | Value |
| --- | --- |
| Font | One rounded display font such as Fredoka or Baloo 2 (Google Fonts), bundled in the app |
| Text sizes | 28 titles · 20 popup titles · 16 body · 13 labels |
| Primary button | Green #2E9E6B, 3 px darker bottom edge, 16 px radius, 56 px tall |
| Secondary button | Lavender #D9C8F5 with purple text #4B2A7B |
| Accent / reward | Gold #F6C443 with dark gold edge #C98F1C |
| Panel | Light: white cards with a soft purple shadow on lilac #F4EDFB, purple ribbon #4B2A7B on popups. Dark: #221A2F cards with a border on #15101E. Both live in `AppPalette` (`context.colors`); Settings → Theme picks Auto, Light or Dark |
| Bead palette | 12–16 bead colours, each clearly different for colour-blind players (check with a simulator); every bead gets a top highlight and a bottom shadow |
| Spacing / radius | 4-pt grid; radius 12 for cards, 20 for popups |

**Bead and cell look:** the cell shows its target colour lightened about 45% with a 1 px dark outline. A bead is a rounded square, about 80% of the cell, with a gradient and a white highlight, so the background shows around it. A locked bead sits flat; a misplaced bead casts a slight shadow. That way the player sees at a glance what is still wrong.

**Animation and feel**

- Bead flight: a quadratic Bézier arc, 250 ms, ease-out, a small squash on landing, 25 ms stagger within a group.
- Lift: the group rises 6 px and scales to 1.1 before flying.
- Settle: tray beads drop in with a “plink” whose pitch rises with each bead in a chain.
- Colour done: when the last bead of a colour lands home, its beads bump and light up in a wave out from that bead (about 0.4 s), a two-bell chime plays, and a pill over the board says “Red done! · 4 colours left” for under 2 seconds. Play never pauses for it. The last colour gets the win instead.
- Win: confetti, a zoom-out of the finished art, coins counting up into the coin pill.
- Rewards: claiming coins (check-in, trophies, chests, gifts) sends coins bursting out of the reward and flying into the coin pill on screen with a clink each; the pill bumps and counts up as they land, and a “+150” rises from the reward.
- Combo: placements in a row without using storage build a streak, shown as a warm “x5” badge in the board's corner. At 3, 5, 8, 12, 16, 20, 25 and 30 a callout springs up over the board (“Nice!”, “Great!”, “Amazing!”, “Incredible!”, “Unstoppable!”) with a bright chime. A storage tap ends the streak quietly; undo brings it back.
- Star meter: under the level name, three stars drop one by one as the taps pass par (or a tool is used) and 1.5x par, beside a bar of taps with a mark at par and “12/40”.
- Popups: scale from 0.9 to 1 with a back-ease, 200 ms; a 60% scrim behind.
- Haptics: light impact on tap, selection click on landing, medium impact on win (if vibration is on).
- Sound: tap, lift, land, chain, tool, win and button sounds plus one looping music track. Use short OGG/M4A files under 50 KB each.

**Accessibility:** tap targets of at least 44×44 dp (zoom in on large boards); an optional colour-blind mode that draws a small symbol on each bead colour; respect the system text scale in menus.

## Level design and generation

Each level is hand-made pixel art saved as a small JSON file; the bead scramble is generated from a seed. That gives us 100+ levels without placing beads by hand, and lets us change difficulty without new art.

**1. Make the art**

- Draw each picture in Aseprite, Piskel or Pixilart as a PNG. Sizes: 8×8 up to about 32×32, using 3–10 colours from the shared bead palette.
- Transparent pixels = no cell, so the picture can have any shape (a cat, a trophy, a house).
- Use only original, generic subjects: animals, food, plants, objects, scenes. No known characters or logos.

**2. Convert to JSON with a build script** (`tool/png_to_level.dart` or a Python script)

- Snap each pixel to the nearest palette colour, report colours used fewer than 3 times, and write:

```json
{
  "id": "c04_l02",
  "name": "Windmill",
  "chapter": 4,
  "w": 16, "h": 18,
  "palette": ["K","O","Y","G","R"],
  "rows": ["....OO..........", "...ROOR.....KKK.", "..."],
  "difficulty": { "chunkMin": 4, "chunkMax": 14, "traySize": 30, "parTaps": 0 },
  "seed": 1832
}
```

- `rows` uses one character per palette key; `.` means no cell. Bundle the files in `assets/levels/`. Later levels can download from Firebase Storage as packs.

**3. Scramble algorithm (runs on the device, deterministic from `seed`)**

The goal is to place beads in blobs of one colour, as in the reference, rather than as random noise. Blobs give satisfying group taps.

1. List every cell's target colour and count each colour.
2. Make a space-filling walk over the cells. Split the bounding box into 4×4 blocks, visit the blocks in a seeded serpentine order, and go serpentine inside each block. Nearby cells then sit next to each other in the walk.
3. Split each colour's count into chunks, sized at random between `chunkMin` and `chunkMax`. Shuffle all the chunks with the seeded RNG.
4. Lay the chunks along the walk: each chunk paints its colour onto the next k cells.
5. Fix-up pass: when a cell gets its own target colour, swap it with a random cell where both beads end up wrong. Stop after 200 tries; up to 5% correct cells is fine.
6. Check: each colour's bead count equals its cell count. This always holds by construction, but assert it in tests.

Use one RNG in the whole game (for example a `xorshift32` from a single seed). Then the same seed gives the same board on Android and iOS, which daily challenges and leaderboards need.

**4. Difficulty knobs**

| Levels | Board size | Colours | Chunk size | Tray | New element |
| --- | --- | --- | --- | --- | --- |
| 1–3 (tutorial) | 6×6 to 8×8 | 2–3 | 6–12 | 30 | Tap, fly, settle |
| 4–10 | 8×8 to 12×12 | 3–5 | 5–12 | 30 | Hint, first Magnet given free |
| 11–30 | 12×12 to 18×18 | 4–7 | 4–12 | 30 | Tray fills up; Expand introduced |
| 31–60 | 16×16 to 24×24 | 6–9 | 3–10 | 30 | Larger art, pinch-zoom |
| 61+ | 20×20 to 32×32 | 7–12 | 2–8 | 30 | Small chunks; tools matter |

The main difficulty driver is **total cells divided by tray size**. Smaller chunks mean more taps; more colours mean more stored beads.

**5. Stars and par**

- `parTaps` = the number of taps a greedy bot needs (it always follows the hint), rounded up by 10%. A “tap” for stars and par is one placement (on the board or into storage). Lifting, switching and cancelling don't count.
- 3 stars: no more than par and no tools used. 2 stars: no more than 1.5× par. 1 star: finished.

**6. Daily challenge**

- `seed = fnv1a("daily-" + yyyy-MM-dd)`. Pick the art with `seed % dailyPool.length` and scramble it with the same seed, so every player gets the same puzzle that day.
- Use the server date from a Cloud Function, or check device time against it, so players can't play future days by changing the phone clock.

**7. Validation tool (run in CI)**

A Dart CLI in `tool/validate_levels.dart` loads every level, runs the greedy bot and fails the build if any level:

- can't be solved
- has a colour with fewer than 3 cells
- is above the size limit for its chapter
- has a par that jumps more than 40% (and more than 5 taps) from the level before; the 3 tutorial levels are exempt
- starts with more than 5% of cells already home (a colour covering more than half the picture can't be fully scrambled)

Par depends a lot on the seed: the same art can range from par 44 to 88 with different seeds. When a level breaks the curve, try other seeds before redrawing it.

It also writes a CSV of level, size, colours and par, so you can check the difficulty curve.

## Economy and progression

Coins are the only currency at launch. You earn them by playing and coming back each day, and spend them on tools and Expand. All the numbers below are starting values. Keep them in Remote Config so you can tune them without an app update.

**Sources and sinks**

| Item | Starting value |
| --- | --- |
| Starting coins | 500 |
| Starting tools | 3 of each |
| Level complete | 40 coins + 10 per star on the first clear; a replay pays 10 per star above the previous best (so easy levels aren't a coin farm) |
| Chapter complete gift | 2 of each tool + 200 coins |
| Daily challenge | 100 coins per day; chests at 7, 15 and month-end |
| Daily tasks | Points chests at 30, 60 and 100 points |
| Weekly leaderboard prizes | Top 1: 2,000 · 2: 1,500 · 3: 1,200 · 4–5: 900 · 6–10: 600 · 11–50: 200 |
| Tool price | 150 coins each |
| Expand tray (per level) | 200 coins |
| Undo (after the free one) | 50 coins |
| Combo bonus (first clear) | Best streak 5 or more: 3 coins a step above 3, at most 30 (a streak of 13) |
| Level chest | Every 3 new pictures (Journey or daily first clears): 60–150 coins, and one time in three a tool (seeded per chest) |
| Extra taps (brain levels) | 5 taps for 100 coins, or a rewarded ad |

**Daily check-in (7-day loop):** day 1: 100 · day 2: 150 · day 3: 100 + Magic Box · day 4: 100 + Fly Back · day 5: 100 + Magnet · day 6: 250 · day 7: 200 + 1 of each tool. **Decided Dec 5, 2026: missing a day restarts the track at day 1.** After day 7 the track starts again at day 1.

**Daily tasks (reset at local midnight):** finish 1 artwork (10 pts) · finish 5 artworks (50) · play the daily challenge (20) · check in (10) · share an artwork (10) · use each tool once (10).

**Brain levels (Dec 6, 2026):** the 7th picture of every chapter from chapter 2 (levels 17, 27, ... 77) has a tap limit of par + 40%, rounded up. Tools and placing stored beads by hand are free, and undo gives the tap back. Out of taps, placing and storing stop (lifting still works) and a popup offers 5 more taps for coins or an ad, or a fresh start. The Journey marks them with a purple brain, and they open with a short popup that gives the limit.

**Trophies:** First Puzzle (1 level) · Bead Fan (10) · Bead Expert (50) · Artisan (25 three-star levels) · Bead Ace (30 daily challenges) · Bead Master (all chapters). Each badge gives a one-time coin reward.

**Leaderboard score** = levels completed this week (weekly board) and total levels completed (all-time board), as in the reference. Ties are broken by whoever reached the score first.

**Later money (phase 8):** rewarded ads for double level coins or one free tool; in-app coin packs and a “no ads” purchase; maybe a season pass. To guard against cheating, coin totals that matter for the leaderboard or purchases are checked on the server (see Firebase).

## Flutter architecture

The most important decision: write the game rules as **pure Dart with no Flutter imports**. The rules return a list of move events, and the Flame layer only animates those events. That keeps the rules unit-testable, deterministic and reusable by the level-validator CLI.

**Layers**

1. **Engine (pure Dart):** `Board`, `Tray`, `lift(r, c) → Selection`, `placeAt(selection, r, c) → MoveResult`, `placeInStorage(selection) → MoveResult`, `settle()`, tools, hint, generator, RNG, serialisation.
2. **Game view (Flame):** `BoardComponent` (a grid of `BeadComponent`s), `TrayComponent`, input handling, flight effects, particles.
3. **App UI (Flutter widgets):** menus, popups, HUD over the Flame `GameWidget` (using `overlayBuilderMap` or a `Stack`).
4. **State (Riverpod):** `playerProvider` (coins, tools, progress, stars), `sessionProvider` (current level, taps, tools used), `settingsProvider`, `dailyProvider`.
5. **Data:** a local repository (Hive CE, Isar or Drift) as the source of truth, plus a sync service to Firestore.

**How one tap moves through the layers:** a `BeadComponent` reports the tap → `GameController.onTap(r, c)` → the engine's `lift` returns the group to highlight; a second tap on a target calls `placeAt`, which returns `[Move(from: cell(3,4), to: tray(7), delayMs: 0), ...]` → the Flame layer plays `MoveEffect`s along an arc → when the last one finishes, it calls `engine.settle()` and animates those moves too → the session state updates the tap count → the board is saved locally → on a win, the Level Complete overlay opens.

**Folder structure (organised by feature)**

```text
lib/
  main.dart                 // Firebase init, ProviderScope, runApp
  app/                      // router (go_router), theme, app shell, bottom nav
  core/                     // constants, rng, extensions, sound, haptics
  engine/                   // PURE DART: board, tray, rules, tools, hint, generator, level_model
  game/                     // Flame: bead_game.dart, components/, effects/, game_controller.dart
  features/
    journey/  chapters/  daily_challenge/  checkin/  tasks/
    trophies/  leaderboard/  settings/  shop/  level_complete/
      (each: data/, providers/, widgets/, screen.dart)
  data/
    local/                  // Hive boxes / adapters
    remote/                 // Firestore, Functions, Remote Config wrappers
    repositories/           // PlayerRepository, LevelRepository, LeaderboardRepository
assets/
  levels/  images/  audio/  fonts/
tool/
  png_to_level.dart  validate_levels.dart
test/
  engine/  (the most tests go here)
```

**Packages (check pub.dev for the current versions when you start)**

| Purpose | Package |
| --- | --- |
| Game engine | `flame`, `flame_audio` |
| State | `flutter_riverpod` (with `riverpod_generator` if you like code generation) |
| Navigation | `go_router` |
| Local storage | `hive_ce` + `hive_ce_flutter`, or `isar` / `drift` |
| Firebase | `firebase_core`, `firebase_auth`, `cloud_firestore`, `cloud_functions`, `firebase_remote_config`, `firebase_analytics`, `firebase_crashlytics`, `firebase_messaging` |
| Sign-in | `google_sign_in`, `sign_in_with_apple` |
| UI polish | `flutter_animate`, `confetti`, `google_fonts` (or bundled fonts) |
| Haptics, sharing | `HapticFeedback` (built in), `share_plus` |
| Money (phase 8) | `google_mobile_ads`, `in_app_purchase` (or `purchases_flutter` from RevenueCat) |
| Models | `freezed` + `json_serializable` |

**Rendering notes**

- Size the board to the screen: `cell = min(availableWidth / cols, availableHeight / rows)`. Above 20 columns, allow pinch-zoom and pan with a minimum of 28 dp per cell.
- Pre-draw each bead colour once and reuse it. A 32×32 board is 1,024 beads, which is fine at 60 fps if beads don't rebuild every frame and aren't drawn one call each: on a low-end phone the number of draw calls matters more than the pixels. Done: every bead colour sits in one atlas image and all still beads go out in one `drawRawAtlas` call; the cells are one triangle mesh (`drawVertices`); target rings and colour-blind cell symbols are atlas calls too. A 32×32 board is about a dozen draws a frame (it was about 3,000), and `test/game/frame_cost_test.dart` keeps it there.
- The tray is part of the Flame world, so beads can fly between the board and the tray in one coordinate space.
- Lock input while moves are playing. Tools and hint also wait until the board is idle.

**Offline-first:** the game must play fully with no network. Every change (level done, coins, tools) is written locally first. A sync queue then pushes it to Firestore when online, and the server copy wins only for leaderboard-related fields.

## Firebase backend

Firebase covers 4 jobs: who the player is (Auth), their cloud save and the leaderboards (Firestore), anything that must be trusted (Cloud Functions), and tuning without app updates (Remote Config). The game itself never waits on the network.

**Services**

| Service | Used for |
| --- | --- |
| Authentication | Anonymous sign-in on first launch; later link Google or Apple with `linkWithCredential`, so progress carries over to a new phone |
| Cloud Firestore | Profile, progress, inbox rewards, weekly and all-time leaderboards |
| Cloud Functions (2nd gen, TypeScript) | Level completion and scoring, check-in, weekly reset and prize payout, daily reminders |
| Remote Config | Prices, rewards, difficulty overrides, feature flags (manual-storage hard mode, ads) |
| App Check | Blocks requests that don't come from your real app (Play Integrity / App Attest) |
| Analytics + Crashlytics | Funnels, level drop-off, crash reports |
| Cloud Messaging | “Your daily puzzle is ready” and “leaderboard ends soon” notifications |
| Storage (optional) | Downloadable level packs after launch |

**Firestore data model**

```text
users/{uid}
  displayName, avatarId, createdAt, lastSeenAt, platform
  coins, tools: { magicBox, flyBack, magnet }
  levelReached, totalLevels, totalStars          // levelReached/totalLevels: written by Functions only
  checkIn: { dayIndex, lastClaimDate }
  badges: { firstPuzzle: true, beadFan: false, ... }

users/{uid}/progress/main
  stars: { "c01_l01": 3, "c01_l02": 2, ... }     // one map; a few KB even at 500 levels
  chapterGiftsClaimed: [1, 2, 3]

users/{uid}/daily/{yyyy-MM}
  days: { "03": { taps: 41, completedAt } }, chestsClaimed: [7]

users/{uid}/inbox/{rewardId}                      // prizes from the weekly reset
  type: "weeklyPrize", coins: 1500, week: "2026-W49", claimed: false

leaderboards/weekly_{yyyy-Www}/entries/{uid}
  name, avatarId, score, updatedAt
leaderboards/allTime/entries/{uid}
  name, avatarId, score, updatedAt
```

- **Top 50:** `entries.orderBy('score', descending).orderBy('updatedAt').limit(50)`. Add a composite index on `score desc, updatedAt asc`.
- **Your own rank** (the pinned “505 You” row): a `count()` aggregate query on `score > myScore`, plus 1. That costs about one read, not hundreds.
- Cache the top-50 list for 60 seconds on the device to cut reads.

**Security rules (outline)**

```text
match /users/{uid} {
  allow read: if request.auth.uid == uid;
  allow create: if request.auth.uid == uid;
  allow update: if request.auth.uid == uid
    && !request.resource.data.diff(resource.data).affectedKeys()
        .hasAny(['levelReached', 'totalLevels']);   // server-only fields
  match /{sub=**} { allow read, write: if request.auth.uid == uid; }
  match /inbox/{id} { allow write: if false; }       // only Functions write prizes
}
match /leaderboards/{board}/entries/{uid} {
  allow read: if request.auth != null;
  allow write: if false;                             // only Functions
}
```

**Cloud Functions**

| Function | Trigger | What it does |
| --- | --- | --- |
| `completeLevel` | Callable | Gets `levelId`, `taps`, `toolsUsed`, `durationMs`. Checks that the level is the next one (or a replay), that the duration is believable (at least about 1.5 s per tap) and that taps ≥ the minimum. Then, in one transaction, updates progress, `totalLevels` and the weekly and all-time entries |
| `completeDaily` | Callable | Same checks, using the server date; marks the day in `daily/{month}` |
| `claimCheckIn` | Callable | Uses the server date to advance `dayIndex` and grant the reward. Stops clock-change cheating |
| `getServerDay` | Callable (or included in the above) | Returns today's date and the daily seed |
| `weeklyReset` | Scheduled, Monday 00:00 UTC | Reads the top 50 of last week, writes prizes to each winner's `inbox`, and opens the next week's board |
| `claimInbox` | Callable | Moves inbox coins into `users.coins` and marks them claimed |
| `dailyReminder` | Scheduled, hourly | Sends an FCM message to users whose local time is 18:00 and who haven't played today (store each user's time-zone offset) |
| `deleteAccount` | Callable | Deletes the caller's account (Settings → Delete account): `users/{uid}` with its cloud save and inbox, their entry on every leaderboard, `reminders/{uid}`, then the sign-in account. Safe to run again. Not behind App Check, so deleting always works |

**Offline completions:** completing a level offline saves it locally and adds `completeLevel` to a retry queue. Leaderboard score updates when the device is back online.

**Remote Config keys:** `tool_price`, `expand_price`, `undo_price`, `level_reward_base`, `level_reward_per_star`, `starting_coins`, `starting_tool_count`, `checkin_rewards` (JSON), `weekly_prizes` (JSON), `tray_size_default`, `expand_slots`, `feature_manual_storage`, `feature_ads`, `min_supported_build`. The in-app defaults live in `GameConfig` (`lib/core/economy.dart`).

**Analytics events:** `level_start`, `level_complete` (level, taps, stars, tools\_used, duration), `level_quit`, `tool_used`, `tool_bought`, `tray_full`, `expand_bought`, `hint_used`, `checkin_claim`, `daily_complete`, `leaderboard_open`, `share_art`. Build a funnel from `level_start` to `level_complete` for each level to find the hard spikes.

## Step-by-step build roadmap

Build in 9 phases, numbered 0 to 8. Each one ends with something you can run and check. The rules come before any graphics, and Firebase comes after the game is fun offline. The durations are rough guesses for one developer working full-time, about 11–13 weeks to launch. Part-time, expect roughly double.

**Phase 0 – Setup (2–3 days)**

- [ ] Install Flutter (stable), Android Studio, Xcode (Mac needed for iOS builds), the Firebase CLI and the FlutterFire CLI
- [ ] `flutter create`, set the bundle IDs, portrait lock, app icon placeholder. **App icon done (Dec 6, 2026):** a bloom drawn from the game's own beads (`BeadArt.paintBead`): four pink petals round a yellow centre on lilac, with one petal bead still hovering into its pale cell, the game in one picture. `flutter test tool/gen_icon.dart` draws the sources into `assets/icon/` (full icon, adaptive background and foreground, a one-colour layer for Android 13 themed icons, and the 512 px Play Store icon) and a preview at launcher sizes into `build/icon_preview.png`; `dart run flutter_launcher_icons` makes every Android and iOS size (`flutter_launcher_icons.yaml`). It can be replaced when the artist's art arrives. **First install on a real phone (Dec 6, 2026):** a release build of the dev flavor (`flutter build apk --release --flavor dev`) installs and runs on a realme GT 7T with the new icon (copied over USB file transfer and installed from Downloads; USB debugging wasn't on, so no on-device profiling yet)
- [x] Create two Firebase projects (`beadbloom-dev`, `beadbloom-prod`); run `flutterfire configure` for each; set up dev and prod build flavors (done Dec 6, 2026: Android flavors `dev`/`prod`; iOS config files are in `ios/flavors/`, and the iOS schemes are set up on a Mac)
- [ ] Add lints (`very_good_analysis` or `flutter_lints`), a Git repo, and GitHub Actions running `flutter analyze` and `flutter test`

Done when: an empty app with Firebase initialised runs on an Android phone and an iPhone.

**Phase 1 – Engine in pure Dart (1 week)**

- [x] Models: `LevelDef`, `Puzzle` (board), `Storage`, `Move`, `MoveBatch`, `MoveResult`, `Selection`, `Hint` (plain immutable Dart classes; no freezed, so the engine has no code generation and no dependencies)
- [x] Seeded RNG (`Xorshift32`, `fnv1a32`), `generateScramble`
- [x] `lift` (8-direction group), `placeAt` (8-direction region fill from the anchor), `placeInStorage`, `settle`, sorted storage, `isSolved`
- [x] `completeCell`, Magic Box, Fly Back, Magnet, hint, expand
- [x] JSON save and restore of a game in progress (self-contained, validated on load)
- [x] Unit tests: bead counts never change; tray count = empty cells; no stuck states over 10,000 random games; the same seed gives the same board
- [x] `tool/png_to_level.dart` and `tool/validate_levels.dart` with a greedy bot (validator runs in CI), plus `tool/play.dart` to play a level in the terminal

Done when: a console game solves 10 sample levels and every test passes. **Done Dec 5, 2026:** 10 sample levels in chapter 1 (par 6 to 55), 81 tests passing.

**Phase 2 – Board on screen (1–1.5 weeks)**

- [x] Flame `BeadBoardGame` inside a Flutter screen (`PlayScreen`); board sized to the screen
- [x] Cell and bead drawing as in the UI section; tray with 30 slots and the Expand area
- [x] Tap → lift → arc flight → land squash; settle chains; input lock while moving (plus count badge, target rings, hint, storage-full shake)
- [x] Pinch-zoom for large boards (boards with cells under 40 px zoom up to 40 px)
- [ ] Test pinch-zoom and 1,024 cells at 60 fps on a low-end Android phone (needs a real device)

Done when: one level is fully playable and feels good to tap. **Dec 5, 2026:** all 10 levels playable start to finish (checked in a browser preview); feel and speed still need a check on real phones.

**Phase 3 – Core loop: playable milestone (1 week)**

- [x] Load levels from `assets/levels/`; draw and convert the first 10 levels
- [x] Level Complete popup with stars and coins; next-level button (plus Journey and Replay)
- [x] Local save (Hive CE, JSON strings, no adapters): progress, coins, tools, the game in progress (saved after every move; a damaged save is dropped)
- [x] Simple Journey screen listing the levels with locked, current and done states (winding path, level 1 at the bottom, "Continue" on a level in progress)
- [x] A 3-step tutorial on level 1 (pointing hand: tap a bead to lift its group, tap the circled cell, watch stored beads come home). The hand follows the game state: a bead to lift, storage when the colour has no empty cell, the nearest circled cell, or a different group when storage is full. It ends after 3 placements.

Done when: someone who has never seen it can go from level 1 to 10 with no help. **Put it in front of 5 people now.** (Built Dec 5, 2026; the 5-person test is still to do, on real phones.)

**Phase 4 – Tools, economy, settings (1 week)**

- [x] Tool bar with count badges, tool info and buy popup, Use and Buy flows (a tool is spent only if it changed the board; using one caps the level at 2 stars)
- [x] Hint button, Expand (coins), “Storage full” feedback, single undo (first undo per level free, then 50 coins; tools can't be undone; undo keeps a bought Expand)
- [x] Coin pill with count-up animation; Remote Config defaults stored in the app
- [x] Settings: music, sound, vibration, notifications; audio and haptics service (sound effects generated by `tool/gen_sounds.dart`, including the rising settle "plinks"; the music track came in Phase 7)

**Phase 5 – Meta screens (1.5–2 weeks)**

- [x] Final Journey map (scenic background, path, mascot, chapter gates). Scenery and the placeholder mascot "Bloomy" (a pink bead with a sprout) are drawn in code, original; Phase 7 can swap in painted art.
- [x] Chapters screen and chapter gifts
- [x] Daily Check-in (7-day track; the popup opens once per session when today is unclaimed)
- [x] Daily Challenge calendar and month chests (today and missed days of this month are playable; chests: 7 days = 300 coins + Magic Box, 15 days = 500 + 1 of each tool, every day = 1,000 + 2 of each). Uses the phone's date until Phase 6 adds the server date.
- [x] Trophies badge grid; bottom navigation with red dots (Tasks and Ranking tabs show "coming with the online update" until Phase 6)

**Phase 6 – Firebase online features (1.5–2 weeks)**

- [ ] Anonymous auth on launch; account linking (Google, Apple) in Settings. **Anonymous sign-in done** (background, never blocks offline play). **Linking written (Dec 6, 2026):** Settings → Account links Google (Android and iOS) and Apple (iOS) to the guest account; if the account already has a game, the player confirms before it loads (the game with more finished levels is kept, as in cloud save). Google sign-in is on in both projects and the config files carry its client IDs (Dec 6, 2026); not tried on a phone yet. iOS and Apple need a Mac (docs/FIREBASE_SETUP.md → 6)
- [ ] User document plus a sync queue from local to Firestore; restore on a new device. **Done except the new-phone case**, which needs account linking: the save goes to `users/{uid}` and `users/{uid}/save/main`, uploads are debounced (3 s, and at once when the app goes to the background), Firestore keeps queued writes while offline, and `chooseSave` picks the save after sign-in (fresh install takes the cloud; otherwise more levels wins, then newer)
- [ ] Functions: `completeLevel`, `completeDaily`, `claimCheckIn`, `getServerDay`, `weeklyReset`, `claimInbox`. **Written and tested in the emulator (Dec 6, 2026), not deployed (needs Blaze):** `completeLevel`, `weeklyReset`, `claimInbox`, and `getServerTime` in place of `getServerDay`; later also `dailyReminder` and `deleteAccount` (Phase 8). **Decided:** the server owns leaderboard progress and prizes; the phone owns the coin balance, and corrects its clock with `getServerTime`, which covers what `completeDaily` and `claimCheckIn` were for (no clock-change cheating) without server-side coins. **The app calls them** (Dec 6, 2026): completions are queued on the phone and sent in order when online (refused ones dropped, offline ones kept), with real play time that survives leaving a level; prizes are claimed on launch and on return to the app; the phone's clock is corrected by `getServerTime` (ignored within 2 minutes). Checked end to end with the Auth, Functions and Firestore emulators. **Known limit:** levels finished before online play don't count, because the server only accepts levels in order; real players start online, testers who already played restart the ranking from level 1.
- [x] Leaderboard popup (Weekly / All Time, top 50, pinned own rank, player card): the Ranking tab, with a podium and prizes for the top 3, the own rank from a `count()` query, and a 60-second cache
- [x] Daily Tasks with points chests (Dec 6, 2026): the Tasks tab with the six tasks, points, and chests at 30 (100 coins), 60 (200 + Magnet) and 100 (300 + 1 of each tool), reset at local midnight by the corrected clock; kept on the phone with the rest of the save. Sharing: the Level complete popup has a Share button that sends a PNG of the finished picture through the system share sheet (`share_plus`)
- [ ] Security rules plus tests in the Firebase Emulator Suite; App Check on. **Rules written, tested in the emulator (16 tests with the Functions) and live on dev** (own documents only; leaderboard fields, inbox and leaderboards server-written; leaderboards readable when signed in; no deletes; everything else closed); prod still deny-all. **App Check written (Dec 6, 2026):** Play Integrity / App Attest in the store build, the debug provider in dev and debug builds; `completeLevel` and `claimInbox` require it (not in the emulator). The dev Android app is registered (Play Integrity, a debug token; Dec 6, 2026); prod and iOS register before release; Firestore enforcement waits until after release
- [ ] Analytics events, Crashlytics, FCM daily reminder. **Analytics and Crashlytics done** (Dec 6, 2026): all the events in Analytics events below, plus crash reports for Flutter and uncaught async errors; both collect in release builds only. Google Analytics is linked on dev; prod still needs it linked in the console. **FCM daily reminder written and tested (Dec 6, 2026), not deployed (Blaze):** the app keeps `reminders/{uid}` (Firebase installation ID, time-zone offset, last local day opened) up to date, only after the first finished level and while Settings → Notifications is on; the system permission prompt is shown once (turning the setting on asks again). `dailyReminder` runs hourly and sends to players for whom it is 18:00 to 19:00 and who haven't opened the game today (half-hour time zones included), one message per phone, and removes uninstalled phones. Tapping it opens the Daily tab. Android has a "Daily reminder" channel and a bead notification icon; iOS needs the APNs key and Push capability on a Mac (docs/FIREBASE_SETUP.md)

**Phase 7 – Content and polish (2 weeks)**

- [x] 60–100 levels in 6–10 chapters; run the validator and tune the difficulty curve. **80 levels in 8 chapters (Dec 6, 2026); the curve may still be retuned after the playtest on real phones.** Chapter names: First Blooms, Fruit Garden, Seaside, Forest Friends, Sweet Bakery, Winter Village, City Trip, Night Sky (`chapterNames` in `meta_rules.dart`). Chapter 2, Fruit Garden (levels 11–20, 12×12 to 16×16, par 46–93); chapter 3, Seaside (levels 21–30: Lighthouse to Sandcastle, 14×14 to 18×18, par 86–118); chapter 4, Forest Friends (levels 31–40: Pine Tree, Toadstool, Fox, Ladybird, Frog, Honey Bear, Squirrel, Hedgehog, Bunny, Owl; 16×20 to 24×17, par 74–123). Chapter 5, Sweet Bakery (levels 41–50: Gingerbread, Teapot, Donut, Ice Cream, Croissant, Cupcake, Cake Slice, Macarons, Cherry Pie, Birthday Cake; 16×24 to 24×18, par 83–142), also shaped (the Donut has a hole). Chapter 6, Winter Village (levels 51–60: Snowflake, Snowman, Hot Cocoa, Mitten, Penguin, Ice Skate, Winter Tree, Sled, Log Cabin, Snow Globe; 18×22 to 24×22, par 88–180), shaped, with snow split into white and light blue. Chapter 7, City Trip (levels 61–70: Taxi, Traffic Light, Bicycle, Camera, Ferris Wheel, Suitcase, Hot Dog, Clock Tower, Tram, City Skyline; 14×24 to 26×16, par 90–198), shaped, chunks of 2–8; boards stay at 24–30 cells a side rather than 32 so the step up from chapter 6 stays small. Chapter 8, Night Sky (levels 71–80: Crescent Moon, Shooting Star, Telescope, Rocket, Astronaut, Paper Lantern, Campfire, Flying Saucer, Firefly Jar, Ringed Planet; 16×26 to 28×24, par 90–207), shaped, chunks of 2–8. From chapter 4 the boards are shaped: the board follows the picture's outline instead of a square with a background (the format's `.` cells, which the engine and UI already supported), with each animal split into two tones and chunks of 3–10. All are drawn with the Python helpers in `tool/art/` (one script per chapter; `--sheet` draws a preview). Seeds are picked with `tool/try_seeds.dart` so par climbs gently through each chapter; a new chapter may start a little easier than the last one ended. The Journey is one path through every chapter with a gate after each (locked, gift ready, or "next chapter"), and the header and Chapters screen show the chapter names
- [ ] Final art, mascot, sounds and music; confetti and win zoom. **Confetti and win zoom done (Dec 6, 2026):** when the picture completes, the tray fades and the picture grows to fill the screen (from the player's zoom, if any) while a ripple runs out from its centre across the beads; then the Level complete popup grows in over bead-shaped confetti in the picture's colours (seeded, so a level's burst is always the same; skipped when the system turns animations off), and its coin pill counts up to the new total. All popups now grow in from 90% with a back-ease. **Sounds and music done (Dec 6, 2026):** the sound effects are redesigned as glass beads on wood and music-box bells in C major (`tool/gen_sounds.dart`), and an original looping music track (`tool/gen_music.dart`: a music-box tune over pads and a light bass, 16 bars at 92 bpm, about 42 s, seamless) plays while the Music setting is on and pauses in the background. Both are built from a small synth in `tool/audio/synth.dart`. Every effect is under 50 KB; the music is a 16 kHz WAV of about 1.3 MB, because no OGG/M4A encoder is set up (an OGG would be about a tenth of that). Sounds now mix with other apps' audio instead of stopping it. Still to do: final art and the mascot (painted art needs an artist; the code-drawn scenery and Bloomy stay until then).
- [ ] Colour-blind mode, small-screen and tablet layouts, low-end device performance. **Colour-blind mode done (Dec 6, 2026):** a Settings switch (off by default) puts a small shape on every bead, one per palette colour (black ■, white ○, grey —, red ♥, orange ▲, yellow ★, peach ··, brown ◆, green +, dark green ▼, sky ●, blue ×, navy □, purple ^, pink |), so the colours that are easy to mix up look nothing alike. Empty cells show the shape they want, faintly, under where the bead sits. Shapes go by palette index, so a colour keeps its shape in every level, and the symbol is dark on light beads and light on dark ones. It can be switched mid-level. **Small-screen and tablet layouts done (Dec 6, 2026):** every screen was checked at 320×568, 360×640, 360×740 with 130% text, 390×844, 768×1024 and 1024×1366 with real fonts; nothing overflows. On a tablet the lists, cards, calendar, chapter grid, Journey path and the level's tool bar keep to a centred column 560 wide (`AppLayout` in `core/theme/tokens.dart`), and popups are at most 440 wide; the board itself still uses the whole screen. On narrow phones the Journey title shrinks to fit. `test/layout_test.dart` opens every screen at four sizes (small phone, large text, two tablets) with the SDK's Roboto and fails on any overflow or a stretched layout. The app stays portrait-only. **Low-end performance done in code (Dec 6, 2026):** a full 32×32 board drew about 3,000 times a frame (1,024 beads one by one, two rectangles per cell, ten arcs per target ring, 77 dashes and two text layouts for the tray), even standing still. Now still beads are one atlas call, the cells one mesh, the rings one atlas call, and the tray's text and dashes are kept between frames: about 12 draws a frame at rest, while zoomed or in colour-blind mode, and every bead still drawn exactly once (`test/game/frame_cost_test.dart`). On a desktop test run a frame's CPU time fell from 1.9 ms to 0.4 ms at rest and from 3.6 ms to 1.2 ms while pinch-zooming. Pixel comparisons against the old drawing match, apart from the cell grid lines, which are now crisp one-pixel runs. Start-up loads the levels in parallel and runs Hive, levels, sounds, music and Firebase side by side instead of one after another. Bloomy's bob has its own layer and stops when the phone asks for reduced motion. **Phone lag fixed (Dec 6, 2026):** on the realme GT 7T moves felt slow and sometimes jerky. The cause was the sounds: `FlameAudio.play` made a new audio player for every sound and never freed it, and on Android a low-latency player never hears that its sound ended, so every one of them kept asking for its position on every frame. After a few dozen moves that was hundreds of calls to the phone per frame. Now `SoundBank` loads each sound once into one to three players and restarts them in turn, nothing polls positions (the music player included), and `test/feedback_test.dart` checks that 600 sounds make no new players. Taps made while beads fly are no longer dropped: with nothing lifted a tap lifts at once, and a tap that may move beads runs as soon as they land. Flights are a little quicker (0.22 s, a group leaves within 0.3 s). Still to measure on a real low-end Android phone: 60 fps and cold start under 3 s (below).
- [x] Edge cases: app killed mid-flight, no network, clock changes, many fast taps (Dec 6, 2026). **App killed or level left mid-move:** the board was already saved the moment the model changed, so a kill mid-flight resumes after the move (lifted beads are never saved, so they are simply put down). But the win was only recorded after the win zoom, and the solved board was thrown away on resume: leaving or the app closing in those 1.5–2.5 s lost the win. Now the win (stars, coins, next level, the leaderboard queue) is recorded on the move that completes the picture, and the popup comes after the zoom. **Clock changes:** setting the clock back a day and forward again used to pay the check-in again and refill the Daily Tasks and their chests, any number of times. Now a new check-in day and a new task day start only when the date moves forward; if the clock goes back (or a flight goes west), today's reward waits until the clock passes the last day again. Moving the clock forward offline can still open future daily puzzles early (each still pays once); online, the server clock corrects it. **No network:** the game plays fully offline (unchanged); the Ranking tab now gives up on a request after 12 s and offers Try again (it could spin for ever on a weak connection), and shows the spinner while retrying. **Fast taps:** taps during flights were already ignored and every claim checks and updates the save in one step; double taps on popup buttons and level nodes do nothing extra (checked); Expand now takes the coins only once the slots are added. Tests: `test/edge_cases_test.dart` (Back and app kill during the win, a kill mid-flight), `test/game/fast_taps_test.dart` (thousands of seeded random taps, undos, hints, tools and pinches, mid-flight and at rest, model checked after every one), clock tests in `meta_test` and `tasks_test`, the hanging ranking in `leaderboard_test`

- [x] Fun and retention (Dec 6, 2026). **Rewards that feel like rewards:** the check-in tiles show every day's reward (a coin pile that grows with the amount, or the tool in a badge); today's tile is gold with a red "TODAY" tag and gently pulses, claimed days get a green check stamp that pops in, and after claiming the popup says what tomorrow brings. Trophies ready to claim get a gold card, a glowing trophy and a breathing green Claim button with the amount above it; claimed ones show a "Claimed" chip and a tick on the trophy. Every coin claim (check-in, trophies, task, daily and chapter chests, the level chest) sends coins flying into the balance (`CoinBurst` in `app/widgets/reward_fx.dart`), and the balance waits for them before it counts up. New sounds: coin, combo, chest. **Play that rewards thinking:** combo streaks with callouts and a first-clear bonus, a live star meter in the top bar, brain levels with a tap limit (all above), and the **level chest**: a chest button on the Journey whose gold ring fills with each new picture; at 3 it hops and says "Open!", and opening it wobbles, throws the lid open with a burst of light and sends the coins flying. Level complete shows the best combo and the chest's progress. Engine: `Puzzle.combo`, `bestCombo`, `tapLimit`, `tapsLeft`, `outOfTaps`, `addTaps` (all saved with the game); the controller's `OutOfTaps`. Tests: `test/engine/combo_test.dart`, `test/data/fun_test.dart`, `test/game/combo_game_test.dart`, `test/fun_widget_test.dart`, and the new popups in `layout_test`

**Phase 8 – Release (1 week, then ongoing)**

- [ ] Privacy policy URL; data safety form (Play) and privacy labels (App Store); account-deletion option in the app (required by both stores). **Account deletion done in code (Dec 6, 2026):** Settings → Account → **Delete account** (for guests too) asks first, listing what goes (progress, stars, coins, tools, trophies, rewards, cloud save, ranking places) and that it can't be undone. Then the `deleteAccount` Cloud Function deletes everything online for the player and the sign-in account itself (on the server, so no recent sign-in is needed). Saves still on their way are allowed to land first, so they can't bring the data back. The phone then lets go of Google, signs out, erases its own save (everything but the sound, music and colour-blind settings), resets the Analytics ID, and the app starts over as a new guest at level 1 (`AppRoot.restart`). Offline, or if anything fails, nothing is deleted and the player is told why. Apple: deleting asks for Sign in with Apple once more and revokes the app's Apple token, as the App Store requires (written, not yet tried: needs a Mac). Tested in the emulator (the Function's four tests, and end to end with the Auth, Functions and Firestore emulators: a guest finishes a level, deletes, and their progress, save, leaderboard place and sign-in account are gone) and in the app (`test/account_test.dart`). Still to do: deploy the Function (needs Blaze), and Google Play's data safety form also asks for a **web page** where people can ask for deletion without the app (for example a section of the privacy policy page with a contact address). **Privacy policy and deletion page drafted (Dec 6, 2026):** `site/` on Firebase Hosting (`/privacy`, `/delete-account`, a home page), in plain language and true to what the app does now, with four placeholders to fill (name, support email, date, Analytics retention) and two decisions marked (target age; Analytics consent in the EU/UK). The Android app no longer collects the advertising ID (no ads), so the policy can say so. Settings → Privacy policy opens it in a browser tab inside the app (Apple wants it reachable from the app). Still to do: fill in, publish (`firebase deploy --only hosting --project prod`), enter the URLs in both stores, and a way to act on emailed deletion requests (docs/FIREBASE_SETUP.md → 8)
- [ ] Store listing: icon, 6–8 screenshots, short video, description. The 512 px icon is `assets/icon/play_store.png` (Dec 6, 2026)
- [ ] Internal testing (Play) and TestFlight (iOS), then closed testing. New Google Play personal developer accounts must run a closed test with testers for a set period before going to production, so check Play Console's current rules early
- [ ] Launch; watch Crashlytics and the level funnel; tune with Remote Config
- [ ] After launch: rewarded ads, coin packs, weekly events, more chapters every 2–4 weeks. **Ads and Remove ads done in code (Dec 6, 2026), for launch:** AdMob (`google_mobile_ads`) with Google's consent form for the EU and UK. Rewarded ads, which the player chooses: double coins on Level complete, a free Expand when storage is full, and a free tool (5 a day). An occasional ad between Journey levels: none in chapter 1, then at most one every 3 levels and 3 minutes (a rewarded ad counts), never mid-level and never after a daily puzzle. No banners. **Remove ads** (`remove_ads`, a one-time purchase through `in_app_purchase`) in Settings stops the ads between levels; rewarded ads stay. Restore purchases sits beside it, and Ad privacy choices appears where the law asks for it. All limits are `GameConfig` values with Remote Config keys. Every build shows Google's test ads until the owner adds the real AdMob IDs and creates the product in both stores (docs/ADS_SETUP.md); the privacy policy draft has Ads and Purchases sections, and `site/app-ads.txt` waits for the publisher ID. Tests: `test/ads_test.dart`. Next for money: coin packs, then a subscription with monthly picture packs.

## Testing, risks and open decisions

**Testing plan**

| Layer | What to test | How |
| --- | --- | --- |
| Engine | Bead counts never change, settle, tools, hint, generator determinism, no stuck states | `dart test` with property tests (random taps over 10,000 games) |
| Levels | Every level solvable, par, size and colour limits | `validate_levels.dart` in CI |
| Widgets | Popups, coin pill, buttons, navigation | Flutter widget tests and golden screenshots |
| Game flow | Start a level, solve it, win, next level; resume after the app is killed | `integration_test` on a real Android phone and an iPhone |
| Backend | Security rules, `completeLevel` checks, weekly reset | Firebase Emulator Suite plus Functions unit tests |
| Performance | 60 fps on 32×32 boards; cold start under 3 s | Flutter DevTools on a low-end Android phone |

**Risks**

| Risk | Effect | Mitigation |
| --- | --- | --- |
| Too close to the reference game | Store rejection or a takedown | Original name, art, mascot, UI and level art; tell your own visual story |
| Large boards are fiddly on small phones | Mis-taps, frustration | Max 24×24 before chapter 6, pinch-zoom, 28 dp minimum cell size |
| Too easy without a fail state | Players get bored | Stars and par, smaller chunks later, timed or limited-move side modes |
| Leaderboard cheating | Unfair rankings | Score only through Functions, a believability check, App Check |
| Firestore cost from leaderboard reads | Bills grow with players | Cache top 50, `count()` for rank, one entry document per player per week |
| Colour confusion | Players can't tell beads apart | Tested palette plus symbol mode |
| Art takes the most time | Launch slips | Make levels at 16×16 first; batch-draw one chapter at a time |

**Open decisions (decide before phase 4)**

- [ ] Final game name and mascot
- [x] Should a missed check-in day reset the streak? **Yes: back to day 1.**
- [x] Auto-place or player choice? **Decided Dec 5, 2026: the player always chooses the target; storage drops in automatically.**
- [ ] Should coins be checked on the server for every change, or only for the leaderboard?
- [x] Ads at launch or after launch? **At launch (Dec 6, 2026):** rewarded ads and Remove ads are in the first release; coin packs and a subscription come later.
- [ ] Number of levels at launch (60 is the minimum suggested)
