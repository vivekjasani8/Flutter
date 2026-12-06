import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/feedback.dart';
import '../../core/theme/tokens.dart';
import '../../engine/engine.dart' show Xorshift32;
import 'coin_pill.dart';

/// Coins that burst out of a reward and fly into the coin balance on
/// screen ([CoinPill.visibleTarget]); each one bumps the pill and clinks as
/// it lands. With no balance showing they burst and fade where they are.
/// A "+150" rises from the reward too. It paints over everything (the root
/// overlay), ignores taps and plays once.
///
/// With animations turned off (accessibility) the pill just bumps.
abstract final class CoinBurst {
  /// Seconds from the start until the last coin lands.
  static const seconds = 1.45;

  static void play(
    BuildContext context, {
    required Rect from,
    required int coins,
    int seed = 1,
    GameFeedback? feedback,
  }) {
    if (coins <= 0) {
      CoinPill.release();
      return;
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null ||
        MediaQuery.maybeDisableAnimationsOf(context) == true) {
      CoinPill.bump();
      return;
    }
    final box = overlay.context.findRenderObject();
    Rect local(Rect r) => box is RenderBox && box.hasSize
        ? box.globalToLocal(r.topLeft) & r.size
        : r;
    final target = CoinPill.visibleTarget();
    if (target != null) CoinPill.expectCoins();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _CoinBurstLayer(
        from: local(from),
        target: target == null ? null : local(target),
        coins: coins,
        seed: seed,
        feedback: feedback,
        onDone: () {
          if (entry.mounted) entry.remove();
        },
      ),
    );
    overlay.insert(entry);
  }

  /// Where [context]'s widget is on screen (global coordinates).
  static Rect rectOf(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return Rect.zero;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}

class _Coin {
  _Coin({
    required this.burst,
    required this.delay,
    required this.spin,
    required this.bend,
  });

  /// Where the coin bursts out to, from the reward's centre.
  final Offset burst;
  final double delay; // seconds
  final double spin; // turns per second
  final double bend; // sideways curve of the flight, -1..1
  bool landed = false;
}

class _CoinBurstLayer extends StatefulWidget {
  const _CoinBurstLayer({
    required this.from,
    required this.target,
    required this.coins,
    required this.seed,
    required this.feedback,
    required this.onDone,
  });

  final Rect from;
  final Rect? target;
  final int coins;
  final int seed;
  final GameFeedback? feedback;
  final VoidCallback onDone;

  @override
  State<_CoinBurstLayer> createState() => _CoinBurstLayerState();
}

class _CoinBurstLayerState extends State<_CoinBurstLayer>
    with SingleTickerProviderStateMixin {
  static const _burstSeconds = 0.3;
  static const _holdSeconds = 0.08;
  static const _flySeconds = 0.52;

  late final AnimationController _clock;
  late final List<_Coin> _coins;

  @override
  void initState() {
    super.initState();
    final rng = Xorshift32(widget.seed);
    double unit() => rng.nextU32() / 4294967296.0;
    final n = (widget.coins / 20).round().clamp(6, 14);
    _coins = [
      for (var i = 0; i < n; i++)
        () {
          final a = (i / n + 0.12 * unit()) * 2 * math.pi;
          final r = 34 + 40 * unit();
          return _Coin(
            burst: Offset(math.cos(a) * r, math.sin(a) * r * 0.8),
            delay: 0.035 * i,
            spin: 1.2 + 1.6 * unit(),
            bend: unit() * 2 - 1,
          );
        }(),
    ];
    _clock = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (CoinBurst.seconds * 1000).round()),
    )..addListener(_tick);
    _clock.forward().whenComplete(widget.onDone);
  }

  double get _now => _clock.value * CoinBurst.seconds;

  void _tick() {
    if (widget.target == null) return;
    final landAt = _burstSeconds + _holdSeconds + _flySeconds;
    for (final c in _coins) {
      if (!c.landed && _now - c.delay >= landAt) {
        c.landed = true;
        CoinPill.bump();
        widget.feedback?.play(Sfx.coin);
      }
    }
  }

  @override
  void dispose() {
    // Gone early (the app closed the overlay): still count every coin in.
    if (widget.target != null && _coins.any((c) => !c.landed)) {
      CoinPill.bump();
    }
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.from.center;
    // Material gives the label the app's font (the overlay sits above the
    // screens' own Material).
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _CoinsPainter(
                  clock: _clock,
                  coins: _coins,
                  from: start,
                  to: widget.target?.centerLeft.translate(
                    (widget.target!.height) / 2,
                    0,
                  ),
                ),
              ),
            ),
            // "+150" rising from the reward.
            AnimatedBuilder(
              animation: _clock,
              builder: (context, child) {
                final t = (_now / 1.1).clamp(0.0, 1.0);
                final grow = Curves.easeOutBack.transform(
                  (t / 0.25).clamp(0.0, 1.0),
                );
                return Positioned(
                  left: start.dx - 80,
                  width: 160,
                  top: start.dy - 26 - 46 * Curves.easeOut.transform(t),
                  child: Opacity(
                    opacity: (1 - (t - 0.7) / 0.3).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: 0.6 + 0.4 * grow,
                      child: child,
                    ),
                  ),
                );
              },
              child: Text(
                '+${widget.coins}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.gold,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  decoration: TextDecoration.none,
                  shadows: [
                    Shadow(color: AppColors.goldEdge, offset: Offset(0, 2)),
                    Shadow(color: Color(0x66000000), blurRadius: 6),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoinsPainter extends CustomPainter {
  _CoinsPainter({
    required this.clock,
    required this.coins,
    required this.from,
    required this.to,
  }) : super(repaint: clock);

  final Animation<double> clock;
  final List<_Coin> coins;
  final Offset from;
  final Offset? to;

  static const _size = 24.0;

  @override
  void paint(Canvas canvas, Size size) {
    const burstS = _CoinBurstLayerState._burstSeconds;
    const holdS = _CoinBurstLayerState._holdSeconds;
    const flyS = _CoinBurstLayerState._flySeconds;
    final now = clock.value * CoinBurst.seconds;
    final to = this.to;
    for (final c in coins) {
      final t = now - c.delay;
      if (t <= 0 || c.landed) continue;
      final out = from + c.burst;
      Offset pos;
      var scale = 1.0;
      var alpha = 1.0;
      if (t < burstS) {
        final k = Curves.easeOutCubic.transform(t / burstS);
        pos = Offset.lerp(from, out, k)!;
        scale = 0.4 + 0.6 * k;
      } else if (to == null) {
        // Nowhere to fly: drift down and fade.
        final k = ((t - burstS) / (flyS + holdS)).clamp(0.0, 1.0);
        pos = out + Offset(0, 24 * k);
        alpha = 1 - k;
      } else if (t < burstS + holdS) {
        pos = out;
      } else {
        final k = Curves.easeInCubic.transform(
          ((t - burstS - holdS) / flyS).clamp(0.0, 1.0),
        );
        // A gentle curve: the control point sits off the straight line.
        final mid = Offset.lerp(out, to, 0.5)!;
        final d = to - out;
        final normal = Offset(-d.dy, d.dx) / (d.distance + 0.001);
        final ctrl = mid + normal * (60 * c.bend);
        final a = Offset.lerp(out, ctrl, k)!;
        final b = Offset.lerp(ctrl, to, k)!;
        pos = Offset.lerp(a, b, k)!;
        scale = 1 - 0.3 * k;
      }
      _paintCoin(canvas, pos, _size * scale, t * c.spin * 2 * math.pi, alpha);
    }
  }

  void _paintCoin(Canvas canvas, Offset at, double d, double turn, double a) {
    final squeeze = 0.25 + 0.75 * math.cos(turn).abs();
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(squeeze, 1);
    final r = d / 2;
    canvas
      ..drawCircle(
        Offset.zero,
        r,
        Paint()..color = AppColors.goldEdge.withValues(alpha: a),
      )
      ..drawCircle(
        Offset.zero,
        r * 0.8,
        Paint()..color = AppColors.gold.withValues(alpha: a),
      )
      ..drawCircle(
        Offset.zero,
        r * 0.36,
        Paint()
          ..color = AppColors.goldEdge.withValues(alpha: a)
          ..style = PaintingStyle.stroke
          ..strokeWidth = d * 0.07,
      )
      ..drawCircle(
        Offset(-r * 0.32, -r * 0.34),
        r * 0.16,
        Paint()..color = Colors.white.withValues(alpha: 0.7 * a),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_CoinsPainter old) => false;
}
