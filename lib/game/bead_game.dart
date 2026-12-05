import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';

import '../core/theme/tokens.dart';
import '../engine/engine.dart';
import 'bead_art.dart';
import 'board_layout.dart';
import 'components/bead_sprite.dart';
import 'components/board_layer.dart';
import 'components/tray_component.dart';
import 'play_controller.dart';

/// How a finished level went.
class LevelOutcome {
  const LevelOutcome({
    required this.taps,
    required this.par,
    required this.toolsUsed,
  });

  final int taps;
  final int par;
  final int toolsUsed;

  int get stars => starsFor(taps: taps, par: par, toolsUsed: toolsUsed);
}

/// Callbacks from the board to the Flutter screen around it.
class GameEvents {
  const GameEvents({this.onStatus, this.onMessage, this.onSolved});

  /// The one-line instruction under the top bar.
  final void Function(String status)? onStatus;

  /// A short toast ("Storage is full").
  final void Function(String message)? onMessage;

  /// The picture is complete.
  final void Function(LevelOutcome outcome)? onSolved;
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
  }) : puzzle = puzzle ?? Puzzle.fromLevel(level);

  /// Slots added by Expand (Phase 4 puts a coin price on it).
  static const int expandSlots = 30;

  final LevelDef level;
  final GameEvents events;
  final Puzzle puzzle;
  late final PlayController controller = PlayController(puzzle);
  final BeadArt art = BeadArt(pixelRatio: _pixelRatio());

  BoardLayout? _layout;
  bool _layoutDirty = true;
  bool _busy = false;
  final _sprites = <int, BeadSprite>{};
  final _timers = <(double, Completer<void>)>[];
  late final TargetRings _rings;
  late final TrayComponent _tray;

  BoardLayout get layout => _layout!;
  bool get hasBoardLayout => _layout != null;

  /// True while beads are moving; taps are ignored meanwhile.
  bool get busy => _busy;

  BeadSprite sprite(int beadId) => _sprites[beadId]!;

  static double _pixelRatio() {
    final views = PlatformDispatcher.instance.views;
    return views.isEmpty ? 2 : views.first.devicePixelRatio;
  }

  @override
  Color backgroundColor() => AppColors.background;

  @override
  Future<void> onLoad() async {
    _rings = TargetRings();
    _tray = TrayComponent();
    await addAll([BoardLayer(), _rings, _tray, CountBadge()]);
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
    if (!hasBoardLayout || _busy || puzzle.isSolved) return;
    final expand = layout.expandRect;
    if (expand != null && puzzle.canExpand && expand.contains(p)) {
      expandStorage();
      return;
    }
    if (layout.trayRect.contains(p)) {
      _apply(controller.tapStorage());
      return;
    }
    final cell = layout.cellAt(p);
    if (cell != null) _apply(controller.tapCell(cell.$1, cell.$2));
  }

  void _apply(TapOutcome outcome) {
    switch (outcome) {
      case Lifted(:final selection, :final putDown):
        if (putDown != null) _setLifted(putDown, false);
        _setLifted(selection, true);
        _emitStatus();
      case PutDown(:final selection):
        _setLifted(selection, false);
        _emitStatus();
      case Moved(:final result, :final previous):
        unawaited(_play(result, previous));
      case StorageFull(:final selection):
        for (final id in selection.beadIds) {
          sprite(id).shake();
        }
        _tray.pulseExpand();
        events.onMessage?.call(
          puzzle.canExpand
              ? 'Storage is full. Place beads on the board, or expand storage.'
              : 'Storage is full. Place beads on the board first.',
        );
      case Ignored():
        break;
    }
  }

  void _setLifted(Selection s, bool lifted) {
    for (final id in s.beadIds) {
      sprite(id).lifted = lifted;
    }
  }

  /// Animates a move: the player's beads first, then each later batch
  /// (storage settling) once the one before has landed.
  Future<void> _play(MoveResult result, Selection previous) async {
    _busy = true;
    final stillLifted = {...?result.remaining?.beadIds};
    for (final id in previous.beadIds) {
      if (!stillLifted.contains(id)) sprite(id).lifted = false;
    }
    for (final batch in result.batches) {
      if (batch.kind == MoveKind.settle) await _wait(0.06);
      await _animateBatch(batch);
      await _compactStorage(batch.storageAfter);
    }
    _busy = false;
    _emitStatus();
    if (puzzle.isSolved) {
      await _wait(0.35);
      events.onSolved?.call(
        LevelOutcome(
          taps: puzzle.placements,
          par: level.difficulty.parTaps,
          toolsUsed: puzzle.toolsUsed,
        ),
      );
    }
  }

  Future<void> _animateBatch(MoveBatch batch) {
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
      // A bead can move twice in one tool batch: play its moves in order.
      chains[m.beadId] = before == null
          ? s.flyTo(target, size, delay: delay)
          : before.then((_) => s.flyTo(target, size));
    }
    return Future.wait(chains.values);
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

  /// Adds the Expand slots (free until Phase 4 adds coins).
  bool expandStorage() {
    if (_busy || !puzzle.expandStorage(extra: expandSlots)) return false;
    _relayout();
    events.onMessage?.call(
      'Storage expanded to ${puzzle.storageCapacity} slots.',
    );
    return true;
  }

  /// Pulses the best next group and its target (or storage) for 2 seconds.
  Hint? showHint() {
    if (_busy || puzzle.isSolved) return null;
    final hint = puzzle.hint();
    if (hint == null) return null;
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
    return hint;
  }

  // -------------------------------------------------------------- pinch zoom

  void handleScaleUpdate({
    required double factor,
    required Offset focal,
    required Offset delta,
  }) {
    if (!hasBoardLayout || _busy || !layout.canZoom) return;
    if (layout.zoomAndPan(factor: factor, focal: focal, delta: delta)) {
      _snapAll();
    }
  }

  /// Redraws bead images at the new size once the pinch ends.
  void handleScaleEnd() {
    if (hasBoardLayout) art.resize(layout.beadSize);
  }

  // ----------------------------------------------------------------- status

  String statusText() {
    if (puzzle.isSolved) return 'Picture complete!';
    final s = controller.selection;
    if (s == null) {
      return puzzle.placements == 0
          ? 'Tap a bead to pick up its group.'
          : 'Tap a bead that isn’t home yet.';
    }
    final name = BeadPalette.colors[s.color].name;
    final what = '${s.size} $name ${s.size == 1 ? 'bead' : 'beads'}';
    return controller.targets.isEmpty
        ? '$what picked up. No empty $name cells yet, so tap storage.'
        : '$what picked up. Tap a circled cell, or tap storage.';
  }

  void _emitStatus() => events.onStatus?.call(statusText());
}
