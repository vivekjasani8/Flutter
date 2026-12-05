import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/player_data.dart';

/// Names, descriptions and icons for the three tools.
extension ToolInfo on ToolType {
  String get title => switch (this) {
    ToolType.magicBox => 'Magic Box',
    ToolType.flyBack => 'Fly Back',
    ToolType.magnet => 'Magnet',
  };

  String get description => switch (this) {
    ToolType.magicBox =>
      'Completes every cell of one colour: the colour with the most beads '
          'in storage.',
    ToolType.flyBack =>
      'Sends every stored bead home, swapping out any wrong bead in its '
          'way. Storage ends up empty.',
    ToolType.magnet => 'Puts the right bead into 30 random cells at once.',
  };

  Widget icon({double size = 28, Color color = const Color(0xFF4B2A7B)}) =>
      switch (this) {
        ToolType.magicBox => Icon(
          Icons.auto_fix_high_rounded,
          size: size,
          color: color,
        ),
        ToolType.flyBack => Icon(
          Icons.flight_land_rounded,
          size: size,
          color: color,
        ),
        ToolType.magnet => SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _MagnetPainter(color)),
        ),
      };
}

/// A horseshoe magnet (Material Icons has none).
class _MagnetPainter extends CustomPainter {
  _MagnetPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final w = s * 0.2;
    final arc = Rect.fromLTWH(
      s * 0.15 + w / 2,
      s * 0.12 + w / 2,
      s * 0.7 - w,
      s * 0.7 - w,
    );
    final body = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    final path = Path()
      ..moveTo(arc.left, s * 0.88)
      ..lineTo(arc.left, arc.center.dy)
      // Angles run clockwise from the right, so +pi from the left goes
      // over the top: a horseshoe opening downwards.
      ..arcTo(arc, math.pi, math.pi, false)
      ..lineTo(arc.right, s * 0.88);
    canvas.drawPath(path, body);
    final tips = Paint()..color = const Color(0xFFB8B8C8);
    canvas.drawRect(
      Rect.fromLTWH(arc.left - w / 2, s * 0.72, w, s * 0.18),
      tips,
    );
    canvas.drawRect(
      Rect.fromLTWH(arc.right - w / 2, s * 0.72, w, s * 0.18),
      tips,
    );
  }

  @override
  bool shouldRepaint(_MagnetPainter old) => old.color != color;
}
