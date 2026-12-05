import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';

/// The Journey's backdrop: a soft sky, drifting clouds, rolling hills and
/// scattered bead flowers. Original and drawn in code; Phase 7 can swap in
/// painted art. Kept pale so the path and labels stay easy to read.
class SceneryPainter extends CustomPainter {
  const SceneryPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFE9DDFB), AppColors.background, Color(0xFFFDF1E4)],
        ).createShader(Offset.zero & size),
    );

    // Clouds.
    final cloud = Paint()..color = Colors.white.withValues(alpha: 0.7);
    for (final (x, y, s) in [
      (0.18, 0.08, 1.0),
      (0.78, 0.18, 0.8),
      (0.35, 0.34, 0.7),
      (0.85, 0.48, 0.9),
      (0.12, 0.58, 0.75),
    ]) {
      final c = Offset(w * x, h * y);
      final r = 18.0 * s;
      canvas
        ..drawCircle(c, r, cloud)
        ..drawCircle(c + Offset(r * 0.9, r * 0.2), r * 0.8, cloud)
        ..drawCircle(c - Offset(r * 0.9, -r * 0.25), r * 0.7, cloud);
    }

    // Rolling hills, back to front.
    void hill(double baseY, double amp, double phase, Color color) {
      final path = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w; x += 8) {
        path.lineTo(x, h * baseY + amp * math.sin(x / w * 2 * math.pi + phase));
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    hill(0.74, 18, 0.6, const Color(0xFFDCEFD3));
    hill(0.82, 14, 2.1, const Color(0xFFCDE8C2));
    hill(0.9, 10, 4.0, const Color(0xFFBFE0B2));

    // Bead flowers dotted on the hills.
    final rng = math.Random(7);
    const petals = [
      Color(0xFFEC6FAE),
      Color(0xFFF6C443),
      Color(0xFF5EC8F2),
      Color(0xFF8E4FC2),
    ];
    for (var i = 0; i < 22; i++) {
      final p = Offset(
        rng.nextDouble() * w,
        h * (0.8 + rng.nextDouble() * 0.18),
      );
      final color = petals[i % petals.length].withValues(alpha: 0.7);
      for (var k = 0; k < 5; k++) {
        final a = k * 2 * math.pi / 5;
        canvas.drawCircle(
          p + Offset(math.cos(a), math.sin(a)) * 3.2,
          2.2,
          Paint()..color = color,
        );
      }
      canvas.drawCircle(p, 1.8, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(SceneryPainter old) => false;
}
