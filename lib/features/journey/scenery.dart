import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';

/// The Journey's backdrop: a soft sky, drifting clouds, rolling hills and
/// scattered bead flowers; at night (dark mode) a deep sky with stars.
/// Original and drawn in code; Phase 7 can swap in painted art. Kept pale
/// (or dim) so the path and labels stay easy to read.
class SceneryPainter extends CustomPainter {
  const SceneryPainter(this.colors);

  final AppPalette colors;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors.sky,
        ).createShader(Offset.zero & size),
    );

    // Stars, at night only.
    if (colors.isDark) {
      final rng = math.Random(11);
      final star = Paint();
      for (var i = 0; i < 60; i++) {
        final p = Offset(rng.nextDouble() * w, rng.nextDouble() * h * 0.7);
        star.color = Colors.white.withValues(
          alpha: 0.25 + 0.5 * rng.nextDouble(),
        );
        canvas.drawCircle(p, 0.6 + rng.nextDouble() * 1.1, star);
      }
    }

    // Clouds.
    final cloud = Paint()..color = colors.cloud;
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

    hill(0.74, 18, 0.6, colors.hills[0]);
    hill(0.82, 14, 2.1, colors.hills[1]);
    hill(0.9, 10, 4.0, colors.hills[2]);

    // Bead flowers dotted on the hills.
    final rng = math.Random(7);
    const petals = [
      Color(0xFFEC6FAE),
      Color(0xFFF6C443),
      Color(0xFF5EC8F2),
      Color(0xFF8E4FC2),
    ];
    final alpha = colors.isDark ? 0.45 : 0.7;
    final middle = Colors.white.withValues(alpha: colors.isDark ? 0.6 : 1);
    for (var i = 0; i < 22; i++) {
      final p = Offset(
        rng.nextDouble() * w,
        h * (0.8 + rng.nextDouble() * 0.18),
      );
      final color = petals[i % petals.length].withValues(alpha: alpha);
      for (var k = 0; k < 5; k++) {
        final a = k * 2 * math.pi / 5;
        canvas.drawCircle(
          p + Offset(math.cos(a), math.sin(a)) * 3.2,
          2.2,
          Paint()..color = color,
        );
      }
      canvas.drawCircle(p, 1.8, Paint()..color = middle);
    }
  }

  @override
  bool shouldRepaint(SceneryPainter old) => old.colors != colors;
}
