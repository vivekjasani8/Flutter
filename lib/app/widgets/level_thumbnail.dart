import 'package:flutter/material.dart';

import '../../engine/engine.dart';

/// A level's finished picture, one square per cell.
class LevelThumbnail extends StatelessWidget {
  const LevelThumbnail({
    super.key,
    required this.level,
    this.size = 72,
    this.dimmed = false,
  });

  final LevelDef level;
  final double size;

  /// Greyed out (locked).
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _ThumbPainter(level, dimmed)),
    );
  }
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.level, this.dimmed);

  final LevelDef level;
  final bool dimmed;

  @override
  void paint(Canvas canvas, Size size) {
    // Fit inside the box even when it is not square.
    final cell = size.width / level.width < size.height / level.height
        ? size.width / level.width
        : size.height / level.height;
    final dx = (size.width - cell * level.width) / 2;
    final dy = (size.height - cell * level.height) / 2;
    final paint = Paint();
    final targets = level.targets();
    for (var r = 0; r < level.height; r++) {
      for (var c = 0; c < level.width; c++) {
        final t = targets[r * level.width + c];
        if (t < 0) continue;
        var color = Color(BeadPalette.colors[t].argb);
        if (dimmed) {
          final g = (color.r * 0.3 + color.g * 0.59 + color.b * 0.11);
          color = Color.lerp(
            Color.from(alpha: 1, red: g, green: g, blue: g),
            Colors.white,
            0.45,
          )!;
        }
        canvas.drawRect(
          Rect.fromLTWH(dx + c * cell, dy + r * cell, cell + 0.4, cell + 0.4),
          paint..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      old.level != level || old.dimmed != dimmed;
}
