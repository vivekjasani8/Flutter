import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/animation.dart' show Curves;

import '../../core/theme/tokens.dart';
import '../bead_art.dart';
import '../bead_game.dart';
import '../tile_atlas.dart';

/// One bead. Bead ids are stable for a level, so each bead keeps one sprite
/// and only its visual state changes. Movement is driven by [flyTo]; the
/// model has always changed already, the sprite just catches up.
class BeadSprite extends Component with HasGameReference<BeadBoardGame> {
  BeadSprite({
    required this.beadId,
    required this.color,
    required Offset center,
    required double size,
  }) : _center = center,
       _size = size,
       super(priority: restingPriority);

  static const int restingPriority = 10;
  static const int storedPriority = 16;
  static const int liftedPriority = 20;
  static const int flyingPriority = 30;

  final int beadId;
  final int color;

  Offset _center;
  double _size;
  bool _lifted = false;
  double _liftT = 0; // 0 = resting, 1 = fully lifted
  double _squash = 0; // landing squash, decays to 0
  double _shake = 0; // "storage full" wiggle, decays to 0
  double _pulse = 0; // hint pulse, counts down
  double? _popAt; // a bump: seconds since it started (< 0: waiting)
  bool _shine = false; // the bump lights the bead up (colour-done wave)
  _Flight? _flight;

  Offset get center => _center;
  bool get isFlying => _flight != null;
  bool get isLifted => _lifted;

  set lifted(bool value) {
    if (_lifted == value) return;
    _lifted = value;
    _updatePriority();
  }

  void shake() => _shake = 1;
  void pulse() => _pulse = Motion.hintSeconds;

  /// One quick bump after [delay] seconds: the win ripple, or with
  /// [shine] the colour-done wave (the bead lights up while it bumps).
  void pop({double delay = 0, bool shine = false}) {
    _popAt = -delay;
    _shine = shine;
  }

  /// True while the colour-done wave lights this bead up.
  bool get shining => _shine && (_popAt ?? 0) > 0;

  /// Snaps to a resting place (no animation), e.g. after a zoom.
  void snapTo(Offset center, double size) {
    if (_flight != null) return;
    _center = center;
    _size = size;
    // A restored game puts beads straight into storage: draw them above
    // the tray panel, not under it.
    _updatePriority();
  }

  /// Flies along an arc to [to] after [delay] seconds. Returns when landed.
  Future<void> flyTo(
    Offset to,
    double size, {
    double delay = 0,
    double? seconds,
    bool arc = true,
  }) {
    final old = _flight;
    if (old != null && !old.done.isCompleted) old.done.complete();
    // Take off from where the bead is drawn, lift included.
    final from = _center + Offset(0, -Motion.liftRise * _liftT);
    _size *= 1 + (Motion.liftScale - 1) * _liftT;
    _liftT = 0;
    final dist = (to - from).distance;
    final lift = arc ? math.min(90.0, 24 + dist * 0.25) : 0.0;
    final control = Offset(
      (from.dx + to.dx) / 2,
      math.min(from.dy, to.dy) - lift,
    );
    final flight = _Flight(
      from: from,
      control: control,
      to: to,
      fromSize: _size,
      toSize: size,
      delay: delay,
      duration: seconds ?? Motion.flightSeconds,
    );
    _flight = flight;
    _updatePriority();
    return flight.done.future;
  }

  void _updatePriority() {
    final p = _flight != null
        ? flyingPriority
        : _lifted
        ? liftedPriority
        : game.puzzle.cellOfBead(beadId) == null
        ? storedPriority
        : restingPriority;
    if (p != priority) priority = p;
  }

  @override
  void update(double dt) {
    final targetLift = _lifted && _flight == null ? 1.0 : 0.0;
    final step = dt / Motion.liftSeconds;
    _liftT = _liftT < targetLift
        ? math.min(targetLift, _liftT + step)
        : math.max(targetLift, _liftT - step);
    if (_squash > 0) _squash = math.max(0, _squash - dt / Motion.squashSeconds);
    if (_shake > 0) _shake = math.max(0, _shake - dt / 0.35);
    if (_pulse > 0) _pulse = math.max(0, _pulse - dt);
    final popAt = _popAt;
    if (popAt != null) {
      _popAt = popAt + dt >= Motion.popSeconds ? null : popAt + dt;
      if (_popAt == null) _shine = false;
    }

    final f = _flight;
    if (f == null) return;
    f.elapsed += dt;
    final t = ((f.elapsed - f.delay) / f.duration).clamp(0.0, 1.0);
    if (f.elapsed < f.delay) return;
    final e = Curves.easeOutCubic.transform(t);
    final u = 1 - e;
    _center = f.from * (u * u) + f.control * (2 * u * e) + f.to * (e * e);
    _size = f.fromSize + (f.toSize - f.fromSize) * e;
    if (t >= 1) {
      _center = f.to;
      _size = f.toSize;
      _flight = null;
      _squash = 1;
      _updatePriority();
      f.done.complete();
    }
  }

  /// True when nothing about the bead is moving, so [BeadBatch] draws it
  /// together with every other still bead in one call.
  bool get still => _flight == null && !_lifted && _liftT == 0 && _squash == 0;

  /// Misplaced or moving: drawn with the darker bottom edge.
  bool get _raised {
    if (_flight != null) return true;
    final cell = game.puzzle.cellOfBead(beadId);
    return cell == null || !game.puzzle.isLocked(cell.row, cell.col);
  }

  /// The drawn size: lift, the hint pulse and the win ripple included.
  double get _drawnSize {
    var size = _size * (1 + (Motion.liftScale - 1) * _liftT);
    if (_pulse > 0) size *= 1 + 0.08 * math.sin(_pulse * 10).abs();
    final popAt = _popAt;
    if (popAt != null && popAt > 0) {
      size *= 1 + 0.22 * math.sin(math.pi * popAt / Motion.popSeconds);
    }
    return size;
  }

  double get _shakeX => _shake > 0 ? math.sin(_shake * 40) * 4 * _shake : 0;

  /// Adds this (still) bead to [batch].
  void addTo(AtlasBatch batch) => batch.add(
    game.art.source(color, raised: _raised, shine: shining),
    _center + Offset(_shakeX, 0),
    _drawnSize,
  );

  @override
  void render(Canvas canvas) {
    if (still) return; // drawn by BeadBatch
    final size = _drawnSize;
    final sx = 1 + 0.12 * _squash, sy = 1 - 0.12 * _squash;
    final c =
        _center +
        Offset(_shakeX, -Motion.liftRise * _liftT + size * (1 - sy) / 2);
    final rect = Rect.fromCenter(
      center: c,
      width: size * sx,
      height: size * sy,
    );

    final art = game.art;
    // A bead lifted on the board stays inside the board's window (zoomed
    // in, part of its group may be out of view). Flying beads go anywhere.
    final inWindow = _flight == null && game.puzzle.cellOfBead(beadId) != null;
    if (inWindow) {
      canvas
        ..save()
        ..clipRRect(game.layout.panel.inflate(Motion.liftRise));
    }
    canvas.drawImageRect(
      art.atlas,
      art.source(color, raised: _raised, shine: shining),
      rect,
      BeadArt.paint,
    );
    if (_liftT > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.inflate(1.5),
          Radius.circular(size * 0.28),
        ),
        _ring..color = const Color(0xFFFFFFFF).withValues(alpha: _liftT),
      );
    }
    if (inWindow) canvas.restore();
  }

  static final Paint _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
}

/// Draws every still bead of one layer in a single call (docs/PLAN.md →
/// Rendering notes): resting on the board ([BeadSprite.restingPriority],
/// kept inside the board's view when zoomed) or sitting in storage
/// ([BeadSprite.storedPriority], above the tray panel). A 32×32 board is
/// one draw instead of 1,024. Moving beads draw themselves.
class BeadBatch extends Component with HasGameReference<BeadBoardGame> {
  BeadBatch(int layer) : super(priority: layer);

  final _batch = AtlasBatch();

  @override
  void render(Canvas canvas) {
    _batch.clear();
    for (final s in game.beadSprites) {
      if (s.priority == priority && s.still) s.addTo(_batch);
    }
    if (_batch.length == 0) return;
    final onBoard = priority == BeadSprite.restingPriority;
    if (onBoard) {
      canvas
        ..save()
        ..clipRRect(game.layout.panel);
    }
    _batch.draw(canvas, game.art.atlas, BeadArt.paint);
    if (onBoard) canvas.restore();
  }
}

class _Flight {
  _Flight({
    required this.from,
    required this.control,
    required this.to,
    required this.fromSize,
    required this.toSize,
    required this.delay,
    required this.duration,
  });

  final Offset from, control, to;
  final double fromSize, toSize, delay, duration;
  double elapsed = 0;
  final done = Completer<void>();
}
