import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../engine/engine.dart';
import 'bead_symbols.dart';

/// Colours for a palette index.
abstract final class BeadColors {
  static Color of(int color) => Color(BeadPalette.colors[color].argb);

  /// The cell background: the target colour lightened about 55%.
  static Color tint(int color) =>
      Color.lerp(of(color), const Color(0xFFFFFFFF), 0.55)!;

  /// The darker bottom edge of a raised bead and the target ring colour.
  static Color edge(int color) =>
      Color.lerp(of(color), const Color(0xFF000000), 0.3)!;
}

/// Pre-drawn bead images, one per colour and state, reused by every bead
/// (docs/PLAN.md → Rendering notes). Redrawn only when the bead size changes.
class BeadArt {
  BeadArt({required this.pixelRatio});

  final double pixelRatio;
  double _size = 0;
  bool _symbols = false;
  final Map<int, ui.Image> _cache = {};

  /// Colour-blind mode: each bead shows its colour's symbol.
  bool get symbols => _symbols;
  set symbols(bool on) {
    if (on == _symbols) return;
    _symbols = on;
    dispose(); // redrawn on next use
  }

  /// Logical size the images are drawn at.
  double get size => _size;

  void resize(double logicalSize) {
    if ((logicalSize - _size).abs() < 0.5) return;
    dispose();
    _size = logicalSize;
  }

  /// [raised]: misplaced or moving (darker bottom edge). Otherwise flat (home).
  ui.Image image(int color, {required bool raised}) {
    return _cache.putIfAbsent(color * 2 + (raised ? 1 : 0), () {
      final px = (_size * pixelRatio).ceil().clamp(4, 512);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(px / _size);
      paintBead(
        canvas,
        Offset.zero & Size.square(_size),
        color,
        raised: raised,
        symbol: _symbols,
      );
      final picture = recorder.endRecording();
      final img = picture.toImageSync(px, px);
      picture.dispose();
      return img;
    });
  }

  void dispose() {
    for (final img in _cache.values) {
      img.dispose();
    }
    _cache.clear();
  }

  /// Draws one bead into [rect]: a rounded square with a white top
  /// highlight; raised beads get a darker 3 px-style bottom edge. With
  /// [symbol], the colour's colour-blind symbol sits in the middle.
  static void paintBead(
    Canvas canvas,
    Rect rect,
    int color, {
    required bool raised,
    bool symbol = false,
  }) {
    final s = rect.width;
    final radius = Radius.circular(s * 0.24);
    final edge = raised ? (s * 0.09).clamp(1.5, 4.0) : 0.0;
    if (raised) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        Paint()..color = BeadColors.edge(color),
      );
    }
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(rect.left, rect.top, s, s - edge),
      radius,
    );
    canvas.drawRRect(body, Paint()..color = BeadColors.of(color));
    canvas.drawOval(
      Rect.fromLTWH(
        rect.left + s * 0.16,
        rect.top + s * 0.1,
        s * 0.36,
        s * 0.2,
      ),
      Paint()..color = const Color(0x73FFFFFF),
    );
    // Hairline so pale beads (white, peach) still read on pale cells.
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.5), radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = BeadColors.edge(color).withValues(alpha: 0.35),
    );
    if (symbol) {
      BeadSymbols.paint(
        canvas,
        BeadSymbols.of(color),
        body.outerRect.center,
        s * 0.46,
        BeadSymbols.inkFor(BeadColors.of(color)),
      );
    }
  }
}
