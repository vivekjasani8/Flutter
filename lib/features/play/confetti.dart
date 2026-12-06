import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../engine/engine.dart' show Xorshift32;

/// A burst of bead-shaped confetti in the finished picture's colours, shot
/// from both lower corners when a level is complete. It paints over
/// everything, ignores taps and plays once.
///
/// The pieces come from the game's seeded RNG, so a level's burst looks the
/// same every time.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({
    super.key,
    required this.colors,
    this.seed = 1,
    this.count = 90,
  });

  final List<Color> colors;
  final int seed;
  final int count;

  static const duration = Duration(milliseconds: 2800);

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: ConfettiBurst.duration,
  )..forward();
  late final List<_Piece> _pieces = _make();

  List<_Piece> _make() {
    final rng = Xorshift32(widget.seed);
    double unit() => rng.nextU32() / 4294967296.0;
    final colors = widget.colors.isEmpty
        ? const [Color(0xFFF06292)]
        : widget.colors;
    return [
      for (var i = 0; i < widget.count; i++)
        () {
          final left = i.isEven;
          // Up and inward, 55-82 degrees above the horizontal.
          final angle = (55 + 27 * unit()) * math.pi / 180;
          final speed = 2.2 + 0.8 * unit();
          return _Piece(
            left: left,
            vx: math.cos(angle) * speed * (left ? 1 : -1),
            vy: -math.sin(angle) * speed,
            delay: 0.25 * unit(),
            size: 7 + 5 * unit(),
            spin: (2 + 6 * unit()) * (unit() < 0.5 ? -1 : 1),
            tumble: 4 + 8 * unit(),
            angle: unit() * math.pi,
            color: colors[rng.nextInt(colors.length)],
          );
        }(),
    ];
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ConfettiPainter(_pieces, _clock),
      ),
    );
  }
}

class _Piece {
  const _Piece({
    required this.left,
    required this.vx,
    required this.vy,
    required this.delay,
    required this.size,
    required this.spin,
    required this.tumble,
    required this.angle,
    required this.color,
  });

  /// Shot from the left corner (else the right).
  final bool left;

  /// Launch velocity, in screen heights per second.
  final double vx, vy;
  final double delay, size, spin, tumble, angle;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.clock) : super(repaint: clock);

  final List<_Piece> pieces;
  final Animation<double> clock;

  static const double _gravity = 1.2; // screen heights per second²
  static const double _drag = 2.2; // per second: paper falls slowly

  @override
  void paint(Canvas canvas, Size size) {
    final seconds =
        clock.value * ConfettiBurst.duration.inMilliseconds / 1000.0;
    final total = ConfettiBurst.duration.inMilliseconds / 1000.0;
    final h = size.height;
    final paint = Paint();
    for (final p in pieces) {
      final t = seconds - p.delay;
      if (t <= 0) continue;
      // Linear drag: the pieces slow down, then drift down under gravity.
      final k = (1 - math.exp(-_drag * t)) / _drag;
      final x = (p.left ? 0.0 : size.width) + p.vx * h * k;
      final y =
          h * 0.85 +
          (p.vy - _gravity / _drag) * h * k +
          _gravity / _drag * h * t;
      if (y > h + 20) continue;
      final fade = ((total - seconds) / 0.6).clamp(0.0, 1.0);
      paint.color = p.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.angle + p.spin * t);
      // Tumbling: the piece turns edge-on and back.
      final w = p.size * (0.25 + 0.75 * math.cos(p.tumble * t).abs());
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: p.size),
          Radius.circular(p.size * 0.28),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.pieces != pieces;
}
