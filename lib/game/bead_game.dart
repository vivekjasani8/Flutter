import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;

import '../core/feedback.dart';
import '../core/theme/tokens.dart';
import '../data/models/player_data.dart';
import '../engine/engine.dart';
import 'bead_art.dart';
import 'board_layout.dart';
import 'components/bead_sprite.dart';
import 'components/board_layer.dart';
import 'components/tray_component.dart';
import 'components/tutorial_hand.dart';
import 'play_controller.dart';

/// How a finished level went.
class LevelOutcome {
  const LevelOutcome({
    required this.taps,
    required this.par,
    required this.toolsUsed,
    this.bestCombo = 0,
  });

  final int taps;
  final int par;
  final int toolsUsed;

  /// The longest placement streak ([Puzzle.bestCombo]).
  final int bestCombo;

  int get stars => starsFor(taps: taps, par: par, toolsUsed: toolsUsed);
}

/// Callbacks from the board to the Flutter screen around it.
class GameEvents {
  const GameEvents({
    this.onStatus,
    this.onMessage,
    this.onSolved,
    this.onBoardChanged,
    this.onTutorialDone,
    this.onExpandRequested,
    this.onStorageFull,
    this.onColorDone,
    this.onCombo,
    this.onOutOfTaps,
  });

  /// The one-line instruction under the top bar.
  final void Function(String status)? onStatus;

  /// A short toast ("Storage is full").
  final void Function(String message)? onMessage;

  /// The picture is complete.
  final void Function(LevelOutcome outcome)? onSolved;

  /// The model changed (beads moved, storage expanded): save it now.
  final void Function(Puzzle puzzle)? onBoardChanged;

  /// The player has finished the level-1 tutorial steps.
  final void Function()? onTutorialDone;

  /// The Expand area was tapped. The screen charges coins, then calls
  /// [BeadBoardGame.expandStorage]. Without a handler, Expand is free.
  final void Function()? onExpandRequested;

  /// Storage was tapped while full (and Expand is still possible): the
  /// screen can offer Expand.
  final void Function()? onStorageFull;

  /// Every cell of [color] is now home (not called for the last colour:
  /// the win celebration covers that). [colorsLeft] are still to finish.
  final void Function(int color, int colorsLeft)? onColorDone;

  /// The placement streak changed ([Puzzle.combo]): it grew with a
  /// placement, broke on a storage tap, or went back with an undo.
  final void Function(int combo)? onCombo;

  /// A brain level has no taps left and the player tried to place or
  /// store. The screen offers more taps ([BeadBoardGame.addTaps]).
  final void Function()? onOutOfTaps;
}

/// The board for one level, drawn with Flame. Taps arrive from the Flutter
/// screen ([handleTap]); the engine decides, this class animates.
///
/// Input is locked while beads fly (docs/PLAN.md → Rendering notes).
class BeadBoardGame extends FlameGame {
  BeadBoardGame({
    required this.level,
    this.events = const GameEvents(),
    Puzzle? puzzle,
    bool tutorial = false,
    this.feedback = const SilentFeedback(),
    this.expandSlots = 30,
    bool symbols = false,
    bool autoFill = true,
  }) : puzzle = puzzle ?? Puzzle.fromLevel(level),
       _tutorial = tutorial {
    art.symbols = symbols;
    // A game saved with auto-fill off may have stored beads waiting.
    this.puzzle.autoSettle = autoFill;
    if (autoFill) this.puzzle.settleNow();
    _syncDone();
    _combo = this.puzzle.combo;
  }

  /// Auto-fill from storage (rule 8): stored beads drop into their empty
  /// cells by themselves. Off, the player taps a colour in storage to lift
  /// it. Can change mid-level (Settings); turned on, waiting beads drop in.
  bool get autoFill => puzzle.autoSettle;
  set autoFill(bool on) {
    if (on == puzzle.autoSettle) return;
    puzzle.autoSettle = on;
    if (!on) return _emitStatus();
    void settle() {
      final s = controller.selection;
      if (s != null && s.fromStorage) {
        controller.putDown();
        _setLifted(s, false);
      }
      final result = puzzle.settleNow();
      if (result.isEmpty) return _emitStatus();
      _undo = null; // the board before had beads waiting in storage
      events.onBoardChanged?.call(puzzle);
      unawaited(_play(result));
    }

    if (_busy) {
      _queued.add(settle);
    } else {
      settle();
    }
  }

  /// Colours whose every cell is home. A colour joining them gets the
  /// colour-done wave.
  final _doneColors = <int>{};

  /// The streak last reported to the screen.
  int _combo = 0;

  void _emitCombo() {
    if (puzzle.combo == _combo) return;
    _combo = puzzle.combo;
    events.onCombo?.call(_combo);
  }

  /// Brain levels: more taps (bought or from an ad). Placing works again.
  void addTaps(int extra) {
    puzzle.addTaps(extra);
    events.onBoardChanged?.call(puzzle);
    _emitStatus();
  }

  void _syncDone() => _doneColors
    ..clear()
    ..addAll(puzzle.colors.where(puzzle.isColorDone));

  /// Colour-blind mode: a symbol on each bead and, faintly, on each empty
  /// cell (its colour's shape). Can change mid-level (Settings).
  bool get symbols => art.symbols;
  set symbols(bool on) => art.symbols = on;

  /// The colours of the board, the tray and the badges (light or dark).
  /// The play screen sets it from the app's theme; it can change mid-level.
  AppPalette palette = AppPalette.light;

  /// True while the board is zoomed in (the screen shows a zoom-out button).
  final zoomed = ValueNotifier<bool>(false);

  // The zoom-out animation: from this view to the whole board.
  (double, Offset)? _zoomFrom;
  double _zoomT = 0;

  /// Slots added by Expand.
  final int expandSlots;

  /// Sounds and haptics.
  final GameFeedback feedback;

  /// The board before the last move, for a one-step undo. Cleared after a
  /// tool (tools can't be undone) and after an undo.
  Puzzle? _undo;

  /// The tutorial ends after this many placements: by then the player has
  /// lifted, stored, placed, and seen stored beads fly home.
  static const int tutorialPlacements = 3;

  bool _tutorial;
  int? _hintFor; // placements count the cached hint was made for
  Hint? _hintCache;

  /// True while the level-1 tutorial is guiding the player.
  bool get tutorialActive => _tutorial;

  final LevelDef level;
  final GameEvents events;
  final Puzzle puzzle;
  late final PlayController controller = PlayController(puzzle);
  late final BeadArt art = BeadArt(
    pixelRatio: _pixelRatio(),
    colors: [
      for (var id = 0; id < puzzle.beadCount; id++) puzzle.colorOfBead(id),
    ],
  );

  BoardLayout? _layout;
  bool _layoutDirty = true;
  bool _busy = false;

  /// Taps that may move beads, made while others were still flying. They
  /// run in order as soon as those beads land, so a quick player never
  /// loses a tap and two moves never fly at once.
  final _queued = <void Function()>[];
  static const _maxQueued = 3;
  double? _showT; // win showcase progress (0 to 1), null when not running
  final _sprites = <int, BeadSprite>{};
  final _timers = <(double, Completer<void>)>[];
  late final TargetRings _rings;
  late final TrayComponent _tray;

  BoardLayout get layout => _layout!;
  bool get hasBoardLayout => _layout != null;

  /// True while beads are moving. A bead can still be lifted meanwhile;
  /// a tap that may move beads waits until they land.
  bool get busy => _busy;

  /// Taps waiting for flying beads to land.
  @visibleForTesting
  int get waitingTaps => _queued.length;

  BeadSprite sprite(int beadId) => _sprites[beadId]!;

  /// Every bead's sprite.
  Iterable<BeadSprite> get beadSprites => _sprites.values;

  static double _pixelRatio() {
    final views = PlatformDispatcher.instance.views;
    return views.isEmpty ? 2 : views.first.devicePixelRatio;
  }

  /// See-through: the screen behind the game shows its own background.
  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Future<void> onLoad() async {
    _rings = TargetRings();
    _tray = TrayComponent();
    await addAll([
      BoardLayer(),
      BoardFrame(),
      _rings,
      _tray,
      CountBadge(),
      TutorialHand(),
      // Before the sprites, so a bead drawing itself (landing) goes on top.
      BeadBatch(BeadSprite.restingPriority),
      BeadBatch(BeadSprite.storedPriority),
    ]);
    for (var id = 0; id < puzzle.beadCount; id++) {
      final s = BeadSprite(
        beadId: id,
        color: puzzle.colorOfBead(id),
        center: Offset.zero,
        size: 0,
      );
      _sprites[id] = s;
      await add(s);
    }
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _layoutDirty = true;
  }

  @override
  void update(double dt) {
    if (_layoutDirty && hasLayout) {
      _layoutDirty = false;
      _relayout();
    }
    final showT = _showT;
    if (showT != null && hasBoardLayout) {
      final t = math.min(1.0, showT + dt / Motion.showcaseSeconds);
      _showT = t < 1 ? t : null;
      layout.showcase = Curves.easeInOutCubic.transform(t);
      _snapAll();
    }
    final from = _zoomFrom;
    if (from != null && hasBoardLayout) {
      _zoomT = math.min(1.0, _zoomT + dt / 0.25);
      final e = Curves.easeOutCubic.transform(_zoomT);
      layout.setView(
        from.$1 + (1 - from.$1) * e,
        Offset.lerp(from.$2, Offset.zero, e)!,
      );
      _snapAll();
      if (_zoomT >= 1) {
        _zoomFrom = null;
        art.resize(layout.beadSize);
        zoomed.value = false;
      }
    }
    for (var i = _timers.length - 1; i >= 0; i--) {
      final (left, done) = _timers[i];
      if (left - dt <= 0) {
        _timers.removeAt(i);
        done.complete();
      } else {
        _timers[i] = (left - dt, done);
      }
    }
    super.update(dt);
  }

  @override
  void onRemove() {
    art.dispose();
    zoomed.dispose();
    super.onRemove();
  }

  /// Waits [seconds] of game time.
  Future<void> _wait(double seconds) {
    final c = Completer<void>();
    _timers.add((seconds, c));
    return c.future;
  }

  void _relayout() {
    final old = _layout;
    final next = BoardLayout(
      gameSize: Size(size.x, size.y),
      rows: puzzle.rows,
      cols: puzzle.cols,
      capacity: puzzle.storageCapacity,
      expandedCapacity: puzzle.canExpand
          ? puzzle.storageCapacity + expandSlots
          : puzzle.storageCapacity,
    );
    if (old != null) next.copyViewFrom(old);
    _layout = next;
    art.resize(next.beadSize);
    _snapAll();
  }

  Offset restingCenter(int beadId) {
    final cell = puzzle.cellOfBead(beadId);
    if (cell != null) return layout.cellCenter(cell.row, cell.col);
    return layout.slotCenter(math.max(0, puzzle.storageBeads.indexOf(beadId)));
  }

  double restingSize(int beadId) => puzzle.cellOfBead(beadId) != null
      ? layout.beadSize
      : layout.storageBeadSize;

  void _snapAll() {
    for (final s in _sprites.values) {
      s.snapTo(restingCenter(s.beadId), restingSize(s.beadId));
    }
  }

  // ------------------------------------------------------------------ input

  /// A tap at [p] (game coordinates).
  void handleTap(Offset p) {
    if (!hasBoardLayout || puzzle.isSolved) return;
    final expand = layout.expandRect;
    if (expand != null && puzzle.canExpand && expand.contains(p)) {
      if (_busy) return;
      feedback.play(Sfx.button);
      final ask = events.onExpandRequested;
      if (ask == null) {
        expandStorage();
      } else {
        ask();
      }
      return;
    }
    if (layout.trayRect.contains(p)) {
      _tapAt(null, storedColor: _storedColorAt(p));
    } else {
      final cell = layout.cellAt(p);
      if (cell != null) _tapAt(cell);
    }
  }

  /// The colour of the stored bead under [p] (a tap on the tray), or null.
  int? _storedColorAt(Offset p) {
    final stored = puzzle.storageBeads;
    var best = -1;
    var bestD = double.infinity;
    for (var i = 0; i < stored.length; i++) {
      final d = (layout.slotCenter(i) - p).distanceSquared;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    final reach = layout.slot * 0.9;
    if (best < 0 || bestD > reach * reach) return null;
    return puzzle.colorOfBead(stored[best]);
  }

  /// A tap on board [cell], or on storage when it is null ([storedColor]:
  /// the stored colour under the finger).
  void _tapAt((int, int)? cell, {int? storedColor}) {
    // Only a lifted group can move beads. While beads fly, its taps wait
    // their turn; with nothing lifted, a tap can only lift, so it is
    // answered at once.
    if (_busy && (controller.selection != null || _queued.isNotEmpty)) {
      if (_queued.length < _maxQueued) {
        _queued.add(() => _tapAt(cell, storedColor: storedColor));
      }
      return;
    }
    // Keep the board for undo first.
    final before = controller.selection == null ? null : puzzle.copy();
    final outcome = cell == null
        ? controller.tapStorage(color: storedColor)
        : controller.tapCell(cell.$1, cell.$2);
    if (outcome is Moved) _undo = before;
    _apply(outcome);
  }

  /// Runs the waiting taps until one of them sets beads flying.
  void _runQueued() {
    while (!_busy && _queued.isNotEmpty) {
      if (puzzle.isSolved) {
        _queued.clear();
        return;
      }
      _queued.removeAt(0)();
    }
  }

  void _apply(TapOutcome outcome) {
    switch (outcome) {
      case Lifted(:final selection, :final putDown):
        if (putDown != null) _setLifted(putDown, false);
        _setLifted(selection, true);
        feedback.play(Sfx.lift);
        feedback.haptic(Haptic.light);
        _emitStatus();
      case PutDown(:final selection):
        _setLifted(selection, false);
        feedback.haptic(Haptic.selection);
        _emitStatus();
      case Moved(:final result, :final previous):
        events.onBoardChanged?.call(puzzle);
        _emitCombo();
        unawaited(_play(result, previous: previous));
      case OutOfTaps(:final selection):
        for (final id in selection.beadIds) {
          sprite(id).shake();
        }
        feedback.play(Sfx.full);
        feedback.haptic(Haptic.medium);
        final offer = events.onOutOfTaps;
        if (offer != null) {
          offer();
        } else {
          events.onMessage?.call('No taps left.');
        }
      case StorageFull(:final selection):
        for (final id in selection.beadIds) {
          sprite(id).shake();
        }
        _tray.pulseExpand();
        feedback.play(Sfx.full);
        feedback.haptic(Haptic.medium);
        final offer = events.onStorageFull;
        if (puzzle.canExpand && offer != null) {
          offer();
        } else {
          events.onMessage?.call(
            puzzle.canExpand
                ? 'Storage is full. Place beads on the board, or expand storage.'
                : 'Storage is full. Place beads on the board first.',
          );
        }
      case Ignored():
        break;
    }
  }

  void _setLifted(Selection s, bool lifted) {
    for (final id in s.beadIds) {
      sprite(id).lifted = lifted;
    }
  }

  /// Animates a move: the player's (or tool's) beads first, then each later
  /// batch (storage settling) once the one before has landed.
  Future<void> _play(MoveResult result, {Selection? previous}) async {
    _busy = true;
    final stillLifted = {...?result.remaining?.beadIds};
    for (final id in previous?.beadIds ?? const <int>[]) {
      if (!stillLifted.contains(id)) sprite(id).lifted = false;
    }
    var touched = false;
    // A colour is done once its last bead lands: after the last batch
    // that brings one of its beads to the board.
    final lastBatch = <int, int>{};
    for (final (i, batch) in result.batches.indexed) {
      for (final m in batch.moves) {
        if (m.to != null) lastBatch[m.color] = i;
      }
    }
    for (final (i, batch) in result.batches.indexed) {
      if (batch.kind == MoveKind.settle) await _wait(Motion.settlePause);
      if (batch.kind == MoveKind.tool) feedback.play(Sfx.tool);
      await _animateBatch(
        batch,
        onLand: (k) {
          if (batch.kind == MoveKind.settle) {
            // Each stored bead dropping home sounds one note higher.
            feedback.play(Sfx.plink, step: k);
          } else {
            feedback.play(Sfx.land);
            if (!touched) {
              touched = true;
              feedback.haptic(Haptic.selection);
            }
          }
        },
      );
      _colorsDone(batch, [
        for (final e in lastBatch.entries)
          if (e.value == i) e.key,
      ]);
      await _compactStorage(batch.storageAfter);
    }
    _busy = false;
    if (_tutorial &&
        (puzzle.placements >= tutorialPlacements || puzzle.isSolved)) {
      _tutorial = false;
      events.onTutorialDone?.call();
    }
    _emitStatus();
    if (!puzzle.isSolved) {
      _runQueued();
    } else {
      _queued.clear();
      _undo = null;
      await _wait(0.35);
      feedback.play(Sfx.win);
      feedback.haptic(Haptic.medium);
      await _showcase();
      events.onSolved?.call(
        LevelOutcome(
          taps: puzzle.placements,
          par: level.difficulty.parTaps,
          toolsUsed: puzzle.toolsUsed,
          bestCombo: puzzle.bestCombo,
        ),
      );
    }
  }

  Future<void> _animateBatch(
    MoveBatch batch, {
    void Function(int landed)? onLand,
  }) {
    final n = batch.moves.length;
    final stagger = math.min(
      Motion.staggerSeconds,
      Motion.maxGroupSpread / math.max(1, n),
    );
    final chains = <int, Future<void>>{};
    for (var k = 0; k < n; k++) {
      final m = batch.moves[k];
      final s = sprite(m.beadId);
      final to = m.to;
      final slot = batch.storageAfter.indexOf(m.beadId);
      final target = to != null
          ? layout.cellCenter(to.row, to.col)
          : layout.slotCenter(slot >= 0 ? slot : batch.storageAfter.length);
      final size = to != null ? layout.beadSize : layout.storageBeadSize;
      final delay = k * stagger;
      final before = chains[m.beadId];
      Future<void> fly({double delay = 0}) =>
          s.flyTo(target, size, delay: delay).then((_) => onLand?.call(k));
      // A bead can move twice in one tool batch: play its moves in order.
      chains[m.beadId] = before == null
          ? fly(delay: delay)
          : before.then((_) => fly());
    }
    return Future.wait(chains.values);
  }

  /// Starts the colour-done wave for each of [colors] that [batch] just
  /// finished. The last colour gets the win celebration instead.
  void _colorsDone(MoveBatch batch, List<int> colors) {
    if (puzzle.isSolved) return _syncDone();
    int? last;
    for (final color in colors) {
      if (_doneColors.contains(color) || !puzzle.isColorDone(color)) continue;
      _doneColors.add(color);
      final from = batch.moves
          .lastWhere((m) => m.color == color && m.to != null)
          .to!;
      _colorWave(color, from);
      last = color;
    }
    if (last == null) return;
    feedback.play(Sfx.done);
    feedback.haptic(Haptic.light);
    events.onColorDone?.call(last, puzzle.colorsLeft);
  }

  /// Every bead of [color] bumps and lights up, in a wave that runs out
  /// from [from] (where its last bead landed). Still beads stay in the one
  /// batched draw, so this costs no extra draw calls.
  void _colorWave(int color, CellPos from) {
    final beads = [
      for (final s in _sprites.values)
        if (s.color == color) (s, puzzle.cellOfBead(s.beadId)),
    ];
    double far = 0;
    double dist(CellPos? c) => c == null
        ? 0
        : math.sqrt(
            math.pow(c.row - from.row, 2) + math.pow(c.col - from.col, 2),
          );
    for (final (_, cell) in beads) {
      far = math.max(far, dist(cell));
    }
    final step = far == 0
        ? 0.0
        : math.min(Motion.waveStep, Motion.waveSeconds / far);
    for (final (s, cell) in beads) {
      s.pop(delay: dist(cell) * step, shine: true);
    }
  }

  /// Slides stored beads into their (sorted) slots.
  Future<void> _compactStorage(List<int> order) {
    final moves = <Future<void>>[];
    for (var i = 0; i < order.length; i++) {
      final s = sprite(order[i]);
      final target = layout.slotCenter(i);
      if ((s.center - target).distance > 0.5) {
        moves.add(
          s.flyTo(
            target,
            layout.storageBeadSize,
            seconds: Motion.compactSeconds,
            arc: false,
          ),
        );
      }
    }
    return Future.wait(moves);
  }

  // ---------------------------------------------------------------- actions

  /// Adds the Expand slots. The screen charges for it first.
  bool expandStorage() {
    if (_busy || !puzzle.expandStorage(extra: expandSlots)) return false;
    events.onBoardChanged?.call(puzzle);
    _relayout();
    feedback.play(Sfx.tool);
    events.onMessage?.call(
      'Storage expanded to ${puzzle.storageCapacity} slots.',
    );
    _emitStatus();
    return true;
  }

  /// Whether [tool] would do anything right now (Fly Back needs beads in
  /// storage). The screen only spends a tool when this is true.
  bool canUseTool(ToolType tool) =>
      !_busy &&
      !puzzle.isSolved &&
      (tool != ToolType.flyBack || puzzle.storageBeads.isNotEmpty);

  /// Uses [tool]: any lifted group goes down, then the tool's beads fly.
  /// Tools can't be undone. Returns false if the tool had nothing to do.
  bool useTool(ToolType tool) {
    if (!canUseTool(tool)) return false;
    final lifted = controller.putDown();
    if (lifted != null) _setLifted(lifted, false);
    final result = switch (tool) {
      ToolType.magicBox => puzzle.useMagicBox(),
      ToolType.flyBack => puzzle.useFlyBack(),
      ToolType.magnet => puzzle.useMagnet(),
    };
    if (result == null) return false;
    _undo = null;
    events.onBoardChanged?.call(puzzle);
    unawaited(_play(result));
    return true;
  }

  /// True when the last move can be taken back.
  bool get canUndo => _undo != null && !_busy && !puzzle.isSolved;

  /// Takes back the last move (one step): the beads fly back to where they
  /// were. The screen decides whether it costs coins.
  bool undo() {
    final snapshot = _undo;
    if (snapshot == null || !canUndo) return false;
    final lifted = controller.putDown();
    if (lifted != null) _setLifted(lifted, false);
    puzzle.restoreFrom(snapshot);
    _undo = null;
    _syncDone();
    events.onBoardChanged?.call(puzzle);
    _emitCombo();
    unawaited(_flyHome());
    return true;
  }

  /// Flies every bead that isn't where the model says back to its place.
  Future<void> _flyHome() async {
    _busy = true;
    feedback.play(Sfx.button);
    await Future.wait([
      for (final s in _sprites.values)
        if ((s.center - restingCenter(s.beadId)).distance > 0.5)
          s.flyTo(restingCenter(s.beadId), restingSize(s.beadId)),
    ]);
    _busy = false;
    _emitStatus();
    _runQueued();
  }

  /// Pulses the best next group and its target (or storage) for 2 seconds.
  /// With auto-fill off, stored beads that have cells waiting come first.
  /// Returns false when there was nothing to show.
  bool showHint() {
    if (_busy || puzzle.isSolved) return false;
    final waiting = autoFill ? null : puzzle.storageHint();
    if (waiting != null) {
      final (color, anchor) = waiting;
      for (final id in puzzle.storageBeads) {
        if (puzzle.colorOfBead(id) == color) sprite(id).pulse();
      }
      _rings.showHint(anchor);
      events.onMessage?.call(
        'Tap the pulsing beads in storage, then the circled cell.',
      );
      return true;
    }
    final hint = puzzle.hint();
    if (hint == null) return false;
    final group = puzzle.lift(hint.tap.row, hint.tap.col);
    for (final id in group?.beadIds ?? const <int>[]) {
      sprite(id).pulse();
    }
    final anchor = hint.anchor;
    if (anchor != null) {
      _rings.showHint(anchor);
      events.onMessage?.call(
        'Lift the pulsing beads, then tap the circled cell.',
      );
    } else {
      _tray.pulseExpand();
      events.onMessage?.call('Lift the pulsing beads, then tap storage.');
    }
    return true;
  }

  /// The win: the tray fades out and the finished picture grows to fill the
  /// screen, while a ripple runs out from its centre across the beads.
  Future<void> _showcase() async {
    if (!hasBoardLayout) return;
    _zoomFrom = null;
    zoomed.value = false;
    layout.beginShowcase();
    // Draw the bead images at their final size; they shrink while growing.
    art.resize(layout.showcaseCell * 0.8);
    _showT = 0;
    final midR = (puzzle.rows - 1) / 2, midC = (puzzle.cols - 1) / 2;
    final far = math.max(1.0, math.sqrt(midR * midR + midC * midC));
    for (final s in _sprites.values) {
      final cell = puzzle.cellOfBead(s.beadId);
      if (cell == null) continue;
      final d = math.sqrt(
        math.pow(cell.row - midR, 2) + math.pow(cell.col - midC, 2),
      );
      s.pop(delay: 0.2 + Motion.rippleSeconds * d / far);
    }
    await _wait(
      math.max(Motion.showcaseSeconds, 0.2 + Motion.rippleSeconds) +
          Motion.popSeconds,
    );
  }

  // -------------------------------------------------------------- pinch zoom

  void handleScaleUpdate({
    required double factor,
    required Offset focal,
    required Offset delta,
  }) {
    if (!hasBoardLayout || _busy || puzzle.isSolved || !layout.canZoom) {
      return;
    }
    _zoomFrom = null;
    if (layout.zoomAndPan(factor: factor, focal: focal, delta: delta)) {
      _snapAll();
      zoomed.value = layout.zoom > 1.01;
    }
  }

  /// Redraws bead images at the new size once the pinch ends.
  void handleScaleEnd() {
    if (hasBoardLayout) art.resize(layout.beadSize);
  }

  /// Zooms back out to the whole board, in a quarter of a second.
  void zoomOut() {
    if (!hasBoardLayout || layout.zoom <= 1) return;
    _zoomFrom = (layout.zoom, layout.pan);
    _zoomT = 0;
  }

  // ----------------------------------------------------------------- status

  /// True when the lifted beads can go nowhere: no empty cell of their
  /// colour and storage full. The way on is to lift a different group.
  bool get _liftedAreStuck =>
      controller.selection != null &&
      !controller.selection!.fromStorage &&
      controller.targets.isEmpty &&
      puzzle.storageFree == 0;

  /// Where the tutorial hand points (null: hidden). It follows the rules:
  /// a bead to lift, then storage if its colour has no empty cell, else the
  /// circled cell nearest the lifted group. If the lifted beads are stuck
  /// (storage full), it points at a different group to lift.
  Offset? tutorialTarget() {
    if (!_tutorial || _busy || !hasBoardLayout || puzzle.isSolved) return null;
    final s = controller.selection;
    if (s == null || _liftedAreStuck) {
      // The hint never picks a stuck colour: storage being full means empty
      // cells exist, so some other group has a target.
      if (_hintFor != puzzle.placements) {
        _hintFor = puzzle.placements;
        _hintCache = puzzle.hint();
      }
      final h = _hintCache;
      return h == null ? null : layout.cellCenter(h.tap.row, h.tap.col);
    }
    final targets = controller.targets;
    if (targets.isEmpty) return layout.slotsRect.center;
    final lead = puzzle.cellOfBead(s.beadIds.first);
    if (lead == null) {
      // Lifted from storage: the first circled cell.
      return layout.cellCenter(targets.first.row, targets.first.col);
    }
    int d(CellPos p) =>
        (p.row - lead.row) * (p.row - lead.row) +
        (p.col - lead.col) * (p.col - lead.col);
    final best = targets.reduce((a, b) => d(a) <= d(b) ? a : b);
    return layout.cellCenter(best.row, best.col);
  }

  String statusText() {
    if (puzzle.isSolved) return 'Picture complete!';
    if (puzzle.outOfTaps) return 'No taps left. Get more taps, or restart.';
    final s = controller.selection;
    if (_tutorial) {
      if (s == null) {
        return puzzle.placements == 0
            ? 'Tap a bead to pick up its whole group.'
            : autoFill
            ? 'Stored beads fly home by themselves once their cells are '
                  'free. Tap a bead to keep going.'
            : 'Tap a bead to keep going.';
      }
      if (_liftedAreStuck) {
        return 'Storage is full. Tap a different bead to pick up another '
            'group.';
      }
      return controller.targets.isEmpty
          ? 'Its cells are all taken. Tap storage to keep these beads there '
                'for now.'
          : 'Tap a circled cell. The beads fill it first, then the cells '
                'around it.';
    }
    if (s == null) {
      if (!autoFill && puzzle.storageHint() != null) {
        return 'Some stored beads have empty cells waiting. Tap them in '
            'storage to pick them up.';
      }
      return puzzle.placements == 0
          ? 'Tap a bead to pick up its group.'
          : 'Tap a bead that isn’t home yet.';
    }
    final name = BeadPalette.colors[s.color].name;
    final what = '${s.size} $name ${s.size == 1 ? 'bead' : 'beads'}';
    if (s.fromStorage) {
      return controller.targets.isEmpty
          ? '$what picked up from storage. No empty $name cells yet: tap '
                'storage to put them back.'
          : '$what picked up from storage. Tap a circled cell, or tap '
                'storage to put them back.';
    }
    if (_liftedAreStuck) {
      return puzzle.canExpand
          ? '$what picked up. Storage is full: tap a different bead, or '
                'expand storage.'
          : '$what picked up. Storage is full: tap a different bead.';
    }
    return controller.targets.isEmpty
        ? '$what picked up. No empty $name cells yet, so tap storage.'
        : '$what picked up. Tap a circled cell, or tap storage.';
  }

  void _emitStatus() => events.onStatus?.call(statusText());
}
