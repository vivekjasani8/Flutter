import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../engine/engine.dart';
import 'bead_symbols.dart';
import 'tile_atlas.dart';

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

/// Pre-drawn beads (docs/PLAN.md → Rendering notes): every colour the
/// level uses, flat, raised and shining (the colour-done wave), side by
/// side in one image ([atlas]). Beads
/// at rest are drawn from it all at once ([BeadBatch]); moving beads draw
/// their own tile. Redrawn only when the bead size or colour-blind mode
/// changes.
class BeadArt {
  /// [colors]: the palette indices the level uses (all of them if null).
  BeadArt({required this.pixelRatio, Iterable<int>? colors})
    : _colors =
          (colors ?? Iterable.generate(BeadPalette.colors.length))
              .toSet()
              .toList()
            ..sort();

  final double pixelRatio;

  final List<int> _colors;

  /// Colour → its tiles (flat, raised, shining) in the atlas.
  late final Map<int, int> _tile = {for (final (i, c) in _colors.indexed) c: i};
  double _size = 0;
  bool _symbols = false;
  TileAtlas? _atlas;

  /// How beads are smoothed when drawn bigger or smaller than their tile.
  static final Paint paint = Paint()..filterQuality = FilterQuality.medium;

  /// Colour-blind mode: each bead shows its colour's symbol.
  bool get symbols => _symbols;
  set symbols(bool on) {
    if (on == _symbols) return;
    _symbols = on;
    dispose(); // redrawn on next use
  }

  /// Logical size the beads are drawn at.
  double get size => _size;

  void resize(double logicalSize) {
    if ((logicalSize - _size).abs() < 0.5) return;
    dispose();
    _size = logicalSize;
  }

  TileAtlas get _tiles => _atlas ??= TileAtlas.draw(
    count: _tile.length * 3,
    size: _size,
    pixelRatio: pixelRatio,
    paint: (canvas, i, rect) => paintBead(
      canvas,
      rect,
      _colors[i ~/ 3],
      raised: i % 3 == 1,
      shine: i % 3 == 2,
      symbol: _symbols,
    ),
  );

  /// The image holding every bead.
  ui.Image get atlas => _tiles.image;

  /// Where the bead of [color] sits in [atlas]. [raised]: misplaced or
  /// moving (darker bottom edge). Otherwise flat (home). [shine]: a home
  /// bead lit up by the colour-done wave.
  Rect source(int color, {required bool raised, bool shine = false}) =>
      _tiles.source(_tile[color]! * 3 + (shine ? 2 : (raised ? 1 : 0)));

  /// One bead of [color] by itself, at the drawn size (for tests).
  ui.Image image(int color, {required bool raised}) {
    final src = source(color, raised: raised);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(atlas, src, Offset.zero & src.size, Paint());
    final picture = recorder.endRecording();
    final img = picture.toImageSync(src.width.round(), src.height.round());
    picture.dispose();
    return img;
  }

  void dispose() {
    _atlas?.dispose();
    _atlas = null;
  }

  /// Draws one bead into [rect]: a rounded square with a white top
  /// highlight; raised beads get a darker 3 px-style bottom edge. A
  /// [shine] bead is lit up (a flat bead washed with white). With [symbol],
  /// the colour's colour-blind symbol sits in the middle.
  static void paintBead(
    Canvas canvas,
    Rect rect,
    int color, {
    required bool raised,
    bool shine = false,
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
    canvas.drawRRect(
      body,
      Paint()
        ..color = shine
            ? Color.lerp(BeadColors.of(color), const Color(0xFFFFFFFF), 0.45)!
            : BeadColors.of(color),
    );
    canvas.drawOval(
      Rect.fromLTWH(
        rect.left + s * 0.16,
        rect.top + s * 0.1,
        s * 0.36,
        s * 0.2,
      ),
      Paint()..color = Color(shine ? 0xE6FFFFFF : 0x73FFFFFF),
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
