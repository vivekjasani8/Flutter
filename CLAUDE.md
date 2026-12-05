# Bead Bloom

A relaxing bead colour-sorting pixel-art puzzle for Android and iOS (Flutter + Flame + Firebase).
The full build plan is in `docs/PLAN.md`. Read it before starting a phase.

## Current phase

**Phase 1 – Engine in pure Dart: done** (on branch `phase-1-engine`). Next: **Phase 2 – Board on screen (Flame).**
Phase 0 leftover: Firebase dev/prod projects and flavors (needs the owner's Firebase account).

## Engine map (`lib/engine/`, import `engine.dart`)

- `puzzle.dart`: the rules. `lift` → `Selection`; `placeAt` / `placeInStorage` → `MoveResult` (batches to animate: place/store, then settle); tools; `hint`; `toJson`/`fromJson`; `checkInvariants`.
- `scramble.dart`: seeded generator. `level_def.dart`: level file format. `storage.dart`: colour-block tray. `solver.dart`: greedy bot. `scoring.dart`: par and stars.
- Bead ids are stable for a level: the view keeps one sprite per bead id.
- Level tools: `dart run tool/validate_levels.dart [--write-par]`, `dart run tool/play.dart <level.json>`, `dart run tool/png_to_level.dart <art.png> --id … --name …`. After changing a level, run the validator with `--write-par`.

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

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
```
